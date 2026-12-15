import CoreLocation
import Foundation
import OSLog

// MARK: - CityRestaurantWikidataService

/// Pillar 2: Queries the free Wikidata SPARQL endpoint for award-winning
/// restaurants (Michelin stars, Bib Gourmand, James Beard, etc.) near a city.
enum CityRestaurantWikidataService {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "CityRestaurantWikidata"
    )

    static func fetchAwards(
        for city: CityModel,
        session: URLSession
    ) async -> [CityRestaurantAPIModels.WikidataRestaurantMatch] {
        let sparqlQuery = self.sparqlQuery(
            latitude: city.coordinate.latitude,
            longitude: city.coordinate.longitude
        )

        var components = URLComponents(string: "https://query.wikidata.org/sparql")
        components?.queryItems = [
            URLQueryItem(name: "query", value: sparqlQuery),
            URLQueryItem(name: "format", value: "json")
        ]

        guard let url = components?.url else { return [] }

        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .useProtocolCachePolicy
            request.timeoutInterval = 15
            request.setValue(
                "TourismBeats/1.0 (\(Bundle.main.bundleIdentifier ?? "city-restaurants"))",
                forHTTPHeaderField: "User-Agent"
            )

            let (data, response) = try await session.data(for: request)

            guard let http = response as? HTTPURLResponse,
                  200 ..< 300 ~= http.statusCode
            else {
                return []
            }

            let decoder = JSONDecoder()
            let sparqlResponse = try decoder.decode(
                CityRestaurantAPIModels.WikidataSPARQLResponse.self,
                from: data
            )
            return self.processBindings(sparqlResponse.results.bindings)
        } catch {
            self.logger.info(
                "Wikidata enrichment unavailable: \(error.localizedDescription, privacy: .public)"
            )
            return []
        }
    }

    static func enrichCandidates(
        _ candidates: [CityRestaurantCandidate],
        with wikidataMatches: [CityRestaurantAPIModels.WikidataRestaurantMatch]
    ) -> [CityRestaurantCandidate] {
        candidates.map { candidate in
            guard let match = wikidataMatches.first(where: { self.match($0, isSamePlaceAs: candidate) }) else {
                return candidate
            }

            var enriched = candidate
            enriched.wikidataAwardCount = match.awardCount
            enriched.isMichelinRecognized = match.isMichelinRecognized
            enriched.awardNames = match.awardNames
            enriched.michelinStars = match.michelinStars
            enriched.wikipediaTitle = match.wikipediaTitle
            return enriched
        }
    }

    /// Michelin-starred restaurants near the city that Apple Maps' searches
    /// didn't return. Apple Maps ranks by popularity, which can leave out a
    /// celebrated restaurant such as The French Laundry, so expert
    /// recognition adds the restaurant rather than only enriching one found.
    static func starredRestaurantsMissing(
        from wikidataMatches: [CityRestaurantAPIModels.WikidataRestaurantMatch],
        in candidates: [CityRestaurantCandidate]
    ) -> [CityRestaurantAPIModels.WikidataRestaurantMatch] {
        wikidataMatches.filter { match in
            (match.michelinStars ?? 0) > 0 && !candidates.contains { self.match(match, isSamePlaceAs: $0) }
        }
    }

    /// The same name, or one containing the other, within 500 m.
    static func match(
        _ wikiMatch: CityRestaurantAPIModels.WikidataRestaurantMatch,
        isSamePlaceAs candidate: CityRestaurantCandidate
    ) -> Bool {
        guard let latitude = candidate.latitude, let longitude = candidate.longitude else { return false }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let name = candidate.name.folding(options: options, locale: .current)
        let wikiName = wikiMatch.name.folding(options: options, locale: .current)
        guard name == wikiName || name.localizedStandardContains(wikiName) || wikiName.localizedStandardContains(name)
        else { return false }
        return CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: wikiMatch.latitude, longitude: wikiMatch.longitude)) < 500
    }

    /// "AOC (restaurant)" is Wikidata's way to tell apart two things called
    /// AOC; the restaurant is just AOC.
    static func withoutDisambiguation(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression)
    }

    /// The article's title from its URL, such as "The French Laundry".
    static func articleTitle(from url: String) -> String? {
        guard let last = URL(string: url)?.lastPathComponent, !last.isEmpty else { return nil }
        return last.replacingOccurrences(of: "_", with: " ").removingPercentEncoding
    }
}

// MARK: - SPARQL Query & Processing

extension CityRestaurantWikidataService {
    private static func sparqlQuery(
        latitude: Double,
        longitude: Double
    ) -> String {
        // Grouping happens in a subquery and labels are added outside it: the
        // label service inside a GROUP BY overflowed the endpoint's stack, so
        // every request failed. Awarded restaurants sort first so the limit
        // keeps them in dense cities.
        // Michelin records each star count as a qualifier (P1114) on the
        // "Michelin star" award, so the count is read from there.
        """
        SELECT ?restaurantLabel ?lat ?lon ?awardLabel ?michelinStars ?article WHERE {
          {
            SELECT ?restaurant
                   (SAMPLE(?latitude) AS ?lat)
                   (SAMPLE(?longitude) AS ?lon)
                   (GROUP_CONCAT(DISTINCT ?awardName; SEPARATOR="|") AS ?awardLabel)
                   (MAX(?stars) AS ?michelinStars)
                   (SAMPLE(?enArticle) AS ?article)
                   (COUNT(DISTINCT ?award) AS ?awardCount)
            WHERE {
              SERVICE wikibase:around {
                ?restaurant wdt:P625 ?location .
                bd:serviceParam wikibase:center "Point(\(longitude) \(latitude))"^^geo:wktLiteral .
                bd:serviceParam wikibase:radius "15" .
              }
              ?restaurant wdt:P31/wdt:P279* wd:Q11707 .
              FILTER NOT EXISTS { ?restaurant wdt:P576 ?dissolved . }
              FILTER NOT EXISTS { ?restaurant wdt:P3999 ?closed . }
              BIND(geof:latitude(?location) AS ?latitude)
              BIND(geof:longitude(?location) AS ?longitude)
              OPTIONAL {
                ?restaurant p:P166 ?statement .
                ?statement ps:P166 ?award .
                ?award rdfs:label ?awardName .
                FILTER(LANG(?awardName) = "en")
                # An award with an end date was lost or ended.
                FILTER NOT EXISTS { ?statement pq:P582 ?ended . }
                OPTIONAL { ?statement pq:P1114 ?stars . }
              }
              OPTIONAL {
                ?enArticle schema:about ?restaurant ;
                           schema:isPartOf <https://en.wikipedia.org/> .
              }
            }
            GROUP BY ?restaurant
            ORDER BY DESC(?michelinStars) DESC(?awardCount)
            LIMIT 60
          }
          SERVICE wikibase:label { bd:serviceParam wikibase:language "en,fr,de,es,it,ja,zh" . }
        }
        """
    }

    private static func processBindings(
        _ bindings: [CityRestaurantAPIModels.WikidataBinding]
    ) -> [CityRestaurantAPIModels.WikidataRestaurantMatch] {
        bindings.compactMap { binding in
            guard let name = binding.restaurantLabel?.value,
                  let latStr = binding.lat?.value,
                  let lonStr = binding.lon?.value,
                  let latitude = Double(latStr),
                  let longitude = Double(lonStr)
            else {
                return nil
            }

            let awards = binding.awardLabel?.value
                .split(separator: "|")
                .map(String.init)
                ?? []

            let hasMichelin = binding.michelinStars?.value != nil
                || awards.contains { award in
                    let lower = award.lowercased()
                    return lower.contains("michelin")
                        || lower.contains("bib gourmand")
                }

            return CityRestaurantAPIModels.WikidataRestaurantMatch(
                name: Self.withoutDisambiguation(name),
                latitude: latitude,
                longitude: longitude,
                awardCount: awards.count,
                isMichelinRecognized: hasMichelin,
                awardNames: awards,
                michelinStars: binding.michelinStars.flatMap { Double($0.value) }.map { Int($0) }
                    ??
                    (awards
                        .contains { $0.localizedCaseInsensitiveCompare("Michelin star") == .orderedSame } ? 1 : nil
                    ),
                wikipediaTitle: binding.article.flatMap { Self.articleTitle(from: $0.value) }
            )
        }
    }
}
