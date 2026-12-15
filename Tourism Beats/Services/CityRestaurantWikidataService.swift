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

    /// How long a city's awards are kept. Michelin publishes once a year,
    /// so two weeks keeps stars current while sparing a query that takes
    /// Wikidata anywhere from 2 to 16 seconds for a large city.
    static let awardLifetime: TimeInterval = 60 * 60 * 24 * 14

    /// The city's awarded restaurants: the copy saved from Wikidata while it
    /// is fresh, then the snapshot shipped with the app, and only when the
    /// app has neither, Wikidata itself. An old snapshot is still used, and
    /// refreshed in the background for the next visit. The query runs in a
    /// task of its own, so a guide that stops waiting for it doesn't stop
    /// it, and what comes back is saved.
    static func awards(
        for city: CityModel,
        session: URLSession,
        directory: URL = Self.awardDirectory,
        snapshot: RestaurantAwardSnapshot = .bundled,
        now: Date = .now
    ) async -> [CityRestaurantAPIModels.WikidataRestaurantMatch]? {
        let file = directory.appending(path: "\(Self.awardFileName(for: city)).json", directoryHint: .notDirectory)
        if let saved = Self.savedAwards(at: file, now: now) { return saved }

        let query = { Task { () -> [CityRestaurantAPIModels.WikidataRestaurantMatch]? in
            guard let fetched = await self.fetchAwards(for: city, session: session) else { return nil }
            Self.save(fetched, at: file)
            return fetched
        } }
        guard let shipped = snapshot.matches(for: city) else { return await query().value }
        if now.timeIntervalSince(snapshot.generatedAt) >= Self.awardLifetime {
            _ = query()
        }
        return shipped
    }

    static let awardDirectory = URL.cachesDirectory.appending(path: "RestaurantAwards", directoryHint: .isDirectory)

    private struct SavedAwards: Codable {
        let savedAt: Date
        let matches: [CityRestaurantAPIModels.WikidataRestaurantMatch]
    }

    static func savedAwards(
        at file: URL,
        now: Date = .now
    ) -> [CityRestaurantAPIModels.WikidataRestaurantMatch]? {
        guard let data = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode(SavedAwards.self, from: data),
              now.timeIntervalSince(saved.savedAt) < Self.awardLifetime
        else { return nil }
        return saved.matches
    }

    static func save(_ matches: [CityRestaurantAPIModels.WikidataRestaurantMatch], at file: URL, now: Date = .now) {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(SavedAwards(savedAt: now, matches: matches)).write(to: file, options: .atomic)
        } catch {
            self.logger.info("Couldn't save awards: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func awardFileName(for city: CityModel) -> String {
        let identifier = city.id
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: "_")
        return "v1_\(identifier)"
    }

    /// Asks Wikidata, giving nil when it can't answer, which is unlike a
    /// city with no awarded restaurants and so isn't saved.
    static func fetchAwards(
        for city: CityModel,
        session: URLSession
    ) async -> [CityRestaurantAPIModels.WikidataRestaurantMatch]? {
        let sparqlQuery = self.sparqlQuery(
            latitude: city.coordinate.latitude,
            longitude: city.coordinate.longitude
        )

        var components = URLComponents(string: "https://query.wikidata.org/sparql")
        components?.queryItems = [
            URLQueryItem(name: "query", value: sparqlQuery),
            URLQueryItem(name: "format", value: "json")
        ]

        guard let url = components?.url else { return nil }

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
                return nil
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
            return nil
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
            enriched.wikipediaPage = match.wikipediaPage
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
        SELECT ?restaurantLabel ?lat ?lon ?awardLabel ?michelinStars ?article ?localArticle WHERE {
          {
            SELECT ?restaurant
                   (SAMPLE(?latitude) AS ?lat)
                   (SAMPLE(?longitude) AS ?lon)
                   (GROUP_CONCAT(DISTINCT ?awardName; SEPARATOR="|") AS ?awardLabel)
                   (MAX(?stars) AS ?michelinStars)
                   (SAMPLE(?enArticle) AS ?article)
                   (SAMPLE(?nativeArticle) AS ?localArticle)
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
              # Many restaurants, such as most of Tokyo's, are written about
              # only in their own country's language.
              OPTIONAL {
                ?restaurant wdt:P17/wdt:P37/wdt:P424 ?languageCode .
                FILTER(?languageCode != "en")
                ?nativeArticle schema:about ?restaurant ;
                               schema:inLanguage ?languageCode ;
                               schema:isPartOf ?wiki .
                FILTER(STRENDS(STR(?wiki), ".wikipedia.org/"))
              }
            }
            GROUP BY ?restaurant
            ORDER BY DESC(?michelinStars) DESC(?awardCount) DESC(BOUND(?article) || BOUND(?localArticle))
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
                wikipediaPage: (binding.article ?? binding.localArticle).flatMap { WikipediaPage(url: $0.value) }
            )
        }
    }
}
