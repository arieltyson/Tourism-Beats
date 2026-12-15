import CoreLocation
import Foundation
import MapKit
import OSLog

// MARK: - MapKit Search (Multi-Query Cross-Referencing)

extension CityRestaurantService {
    /// Pillar 1: Runs several Apple Maps searches and fuses where each
    /// restaurant appears across them into one consensus score (see
    /// `RestaurantRankFusion`), alongside how many searches returned it.
    @MainActor
    static func multiQueryMapKitSearch(
        for city: CityModel
    ) async -> [RestaurantModels.MapKitRestaurantResult] {
        let queries = RestaurantRankFusion.queries

        var appearanceCounts: [String: Int] = [:]
        var foodQueryCounts: [String: Int] = [:]
        var fusedTotals: [String: Double] = [:]
        var bestResultByKey: [String: RestaurantModels.MapKitRestaurantResult] = [:]

        let resultsByQuery = await self.concurrentMapKitSearches(
            for: city,
            queries: queries.map(\.text)
        )

        // A search that found almost nothing matched names, not quality;
        // only the searches that returned a ranking take part.
        let isRanking = RestaurantRankFusion.ranks(resultCounts: resultsByQuery.map(\.count))
        let rankingQueries = zip(queries, isRanking).filter(\.1).map(\.0)

        // Fold in query order so ties resolve the same way on every load.
        for ((query, results), isRanked) in zip(zip(queries, resultsByQuery), isRanking) where isRanked {
            self.accumulateResults(
                from: results,
                into: &bestResultByKey,
                appearanceCounts: &appearanceCounts
            )

            for result in results {
                let key = self.coordinateKey(
                    latitude: result.latitude,
                    longitude: result.longitude
                )
                fusedTotals[key, default: 0] += RestaurantRankFusion.contribution(
                    position: result.popularityRank,
                    weight: query.weight
                )
                if query.isFoodQuality {
                    foodQueryCounts[key, default: 0] += 1
                }
            }
        }

        return bestResultByKey.values.map { result in
            let key = self.coordinateKey(
                latitude: result.latitude,
                longitude: result.longitude
            )
            return RestaurantModels.MapKitRestaurantResult(
                name: result.name,
                phoneNumber: result.phoneNumber,
                websiteURL: result.websiteURL,
                address: result.address,
                latitude: result.latitude,
                longitude: result.longitude,
                popularityRank: result.popularityRank,
                crossQueryAppearanceCount: appearanceCounts[key, default: 1],
                foodQueryAppearanceCount: foodQueryCounts[key, default: 0],
                appleMapsConsensus: RestaurantRankFusion.normalized(fusedTotals[key, default: 0], over: rankingQueries),
                mapItemIdentifier: result.mapItemIdentifier
            )
        }
        .sorted { $0.popularityRank < $1.popularityRank }
    }

    /// Runs every query at once and returns each query's results at its index,
    /// so the slowest search sets the pace instead of the sum of all of them.
    @MainActor
    static func concurrentMapKitSearches(
        for city: CityModel,
        queries: [String]
    ) async -> [[RestaurantModels.MapKitRestaurantResult]] {
        await withTaskGroup(of: (Int, [RestaurantModels.MapKitRestaurantResult]).self) { group in
            for (index, query) in queries.enumerated() {
                group.addTask {
                    await (index, self.singleMapKitSearch(for: city, query: query))
                }
            }

            var resultsByQuery = Array(repeating: [RestaurantModels.MapKitRestaurantResult](), count: queries.count)
            for await (index, results) in group {
                resultsByQuery[index] = results
            }
            return resultsByQuery
        }
    }

    @MainActor
    static func accumulateResults(
        from results: [RestaurantModels.MapKitRestaurantResult],
        into bestResultByKey: inout [String: RestaurantModels.MapKitRestaurantResult],
        appearanceCounts: inout [String: Int]
    ) {
        for result in results {
            let key = self.coordinateKey(
                latitude: result.latitude,
                longitude: result.longitude
            )

            appearanceCounts[key, default: 0] += 1

            if let existing = bestResultByKey[key] {
                if result.popularityRank < existing.popularityRank {
                    bestResultByKey[key] = result
                }
            } else {
                bestResultByKey[key] = result
            }
        }
    }

    /// One Apple Maps search for restaurants in `city`, held to the city's
    /// own area.
    static func searchRequest(for city: CityModel, query: String) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = MKCoordinateRegion(
            center: city.coordinate,
            latitudinalMeters: 10_000,
            longitudinalMeters: 10_000
        )
        // Without this, Apple Maps favours places near the person over the
        // city searched, so a city within about 100 km of them got their own
        // neighbourhood's restaurants, which the distance check then dropped,
        // leaving the guide empty.
        request.regionPriority = .required
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant])
        return request
    }

    @MainActor
    static func singleMapKitSearch(
        for city: CityModel,
        query: String
    ) async -> [RestaurantModels.MapKitRestaurantResult] {
        do {
            let request = Self.searchRequest(for: city, query: query)

            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            let cityCenter = CLLocation(
                latitude: city.coordinate.latitude,
                longitude: city.coordinate.longitude
            )

            return response.mapItems.enumerated().compactMap { index, item in
                guard let name = item.name, !name.isEmpty,
                      self.isWithinCity(item.location, center: cityCenter)
                else { return nil }

                let coordinate = item.location.coordinate
                return RestaurantModels.MapKitRestaurantResult(
                    name: name,
                    phoneNumber: item.phoneNumber,
                    websiteURL: item.url,
                    address: MapKitAddressFormatter.displayAddress(
                        item.address?.shortAddress ?? item.address?.fullAddress
                    ),
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    popularityRank: index + 1,
                    mapItemIdentifier: item.identifier?.rawValue
                )
            }
        } catch {
            // A throttled or failed search leaves the guide with less to rank,
            // so it is recorded rather than passed over.
            let nsError = error as NSError
            self.mapKitLogger.error(
                "Apple Maps search '\(query, privacy: .public)' failed for \(city.id, privacy: .public): \(nsError.domain, privacy: .public) \(nsError.code)"
            )
            return []
        }
    }

    static let mapKitLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "CityRestaurantMapKit"
    )

    /// A candidate for a starred restaurant Apple Maps' ranking left out,
    /// with its address, phone and website looked up by name where Apple Maps
    /// knows it, and from Wikidata alone where it doesn't.
    /// How many starred restaurants a guide looks up in Apple Maps. Apple
    /// allows an app 50 searches a minute and a guide already makes seven, so
    /// only the most starred, which lead the list, are looked up; the rest
    /// come from Wikidata alone.
    static let starredLookupLimit = 6

    /// Starred restaurants Apple Maps' ranking left out, the most starred
    /// looked up all at once.
    @MainActor
    static func starredCandidates(
        for missing: [RestaurantModels.WikidataRestaurantMatch]
    ) async -> [CityRestaurantCandidate] {
        let ordered = missing.sorted { ($0.michelinStars ?? 0) > ($1.michelinStars ?? 0) }
        // Map items aren't sendable, so each lookup builds its candidate.
        let lookedUp = await withTaskGroup(of: (Int, CityRestaurantCandidate).self) { group in
            for (index, match) in ordered.prefix(Self.starredLookupLimit).enumerated() {
                group.addTask { await (index, Self.lookedUpCandidate(forStarred: match)) }
            }
            var candidates: [Int: CityRestaurantCandidate] = [:]
            for await (index, candidate) in group {
                candidates[index] = candidate
            }
            return candidates
        }
        return ordered.enumerated().map { index, match in
            lookedUp[index] ?? Self.candidate(forStarred: match, item: nil)
        }
    }

    @MainActor
    private static func lookedUpCandidate(
        forStarred match: RestaurantModels.WikidataRestaurantMatch
    ) async -> CityRestaurantCandidate {
        await self.candidate(forStarred: match, item: self.mapItem(forStarred: match))
    }

    @MainActor
    private static func mapItem(forStarred match: RestaurantModels.WikidataRestaurantMatch) async -> MKMapItem? {
        let location = CLLocation(latitude: match.latitude, longitude: match.longitude)
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = match.name
        request.region = MKCoordinateRegion(
            center: location.coordinate,
            latitudinalMeters: 1_000,
            longitudinalMeters: 1_000
        )
        request.regionPriority = .required
        request.resultTypes = .pointOfInterest
        return try? await MKLocalSearch(request: request).start().mapItems
            .first { $0.location.distance(from: location) < 300 }
    }

    static func candidate(
        forStarred match: RestaurantModels.WikidataRestaurantMatch,
        item: MKMapItem?
    ) -> CityRestaurantCandidate {
        var candidate = CityRestaurantCandidate(
            id: "wikidata-\(self.coordinateKey(latitude: match.latitude, longitude: match.longitude))",
            name: item?.name ?? match.name,
            cuisine: nil,
            address: MapKitAddressFormatter.displayAddress(item?.address?.shortAddress ?? item?.address?.fullAddress),
            hours: nil,
            phoneNumber: item?.phoneNumber,
            websiteURL: item?.url,
            sourceURL: nil,
            sourceName: item == nil ? "Wikidata" : "Apple Maps",
            latitude: match.latitude,
            longitude: match.longitude,
            wheelchairAccessibility: .unknown,
            offersVegetarianOptions: false,
            offersVeganOptions: false,
            hasOutdoorSeating: false,
            acceptsReservations: false,
            isNotable: true,
            brand: nil,
            popularityRank: nil
        )
        candidate.wikidataAwardCount = match.awardCount
        candidate.isMichelinRecognized = match.isMichelinRecognized
        candidate.awardNames = match.awardNames
        candidate.michelinStars = match.michelinStars
        candidate.wikipediaPage = match.wikipediaPage
        candidate.mapItemIdentifier = item?.identifier?.rawValue
        return candidate
    }

    /// MapKit treats the search region as a hint, so a sparse city can get
    /// results from elsewhere. This matches the widest OpenStreetMap search.
    static let maximumMapKitDistanceFromCityCenter: CLLocationDistance = 15_000

    static func isWithinCity(_ location: CLLocation, center: CLLocation) -> Bool {
        location.distance(from: center) <= self.maximumMapKitDistanceFromCityCenter
    }

    static func coordinateKey(latitude: Double, longitude: Double) -> String {
        "\(Int((latitude * 10_000).rounded()))_\(Int((longitude * 10_000).rounded()))"
    }

    static func mergeResults(
        mapKit: [RestaurantModels.MapKitRestaurantResult],
        overpass: [RestaurantModels.OverpassRestaurant],
        cityName: String
    ) -> [CityRestaurantCandidate] {
        let normalizedCityName = cityName.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )

        return mapKit.compactMap { mapItem in
            let normalizedName = mapItem.name.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            guard normalizedName != normalizedCityName,
                  !self.excludedKeywords.contains(where: {
                      normalizedName.localizedStandardContains($0)
                  })
            else {
                return nil
            }

            let overpassMatch = self.findOverpassMatch(for: mapItem, in: overpass)

            let coordinateKey = self.coordinateKey(
                latitude: mapItem.latitude,
                longitude: mapItem.longitude
            )

            let metadataScore = overpassMatch.map { self.metadataScore(for: $0) } ?? 0

            let cuisine = overpassMatch?.cuisine
                ?? self.nearbyCuisine(for: mapItem, in: overpass)
                ?? RestaurantCuisineVocabulary.label(for: CuisineInferrer.infer(from: mapItem.name))

            return CityRestaurantCandidate(
                id: "mapkit-\(coordinateKey)",
                name: mapItem.name,
                cuisine: cuisine,
                address: mapItem.address ?? overpassMatch?.address,
                hours: overpassMatch?.openingHours,
                phoneNumber: mapItem.phoneNumber ?? overpassMatch?.phoneNumber,
                websiteURL: mapItem.websiteURL ?? overpassMatch?.website,
                sourceURL: self.sourceURL(
                    elementType: overpassMatch?.elementType,
                    elementIdentifier: overpassMatch?.elementIdentifier
                ),
                sourceName: overpassMatch != nil ? "Apple Maps + OpenStreetMap" : "Apple Maps",
                latitude: mapItem.latitude,
                longitude: mapItem.longitude,
                wheelchairAccessibility: overpassMatch?.wheelchairAccessibility ?? .unknown,
                offersVegetarianOptions: overpassMatch?.offersVegetarianOptions ?? false,
                offersVeganOptions: overpassMatch?.offersVeganOptions ?? false,
                hasOutdoorSeating: overpassMatch?.hasOutdoorSeating ?? false,
                acceptsReservations: overpassMatch?.acceptsReservations ?? false,
                isNotable: overpassMatch?.isNotable ?? false,
                brand: overpassMatch?.brand,
                popularityRank: mapItem.popularityRank,
                crossQueryAppearanceCount: mapItem.crossQueryAppearanceCount,
                foodQueryAppearanceCount: mapItem.foodQueryAppearanceCount,
                appleMapsConsensus: mapItem.appleMapsConsensus,
                metadataRichnessScore: metadataScore,
                hasOSMStarRating: overpassMatch?.hasStarRating ?? false,
                isOrganic: overpassMatch?.isOrganic ?? false,
                dietaryVarietyCount: Self.dietaryVarietyCount(for: overpassMatch),
                hasBrandWikidata: overpassMatch?.hasBrandWikidata ?? false,
                hasOperator: overpassMatch?.hasOperator ?? false,
                mapItemIdentifier: mapItem.mapItemIdentifier
            )
        }
    }

    /// How close an OpenStreetMap place must be to share its cuisine with an
    /// Apple Maps result whose name it doesn't match, such as "Allegria" for
    /// "Ristorante Allegria": close enough to be the same storefront.
    static let sameStorefrontDistance: CLLocationDistance = 25

    /// The cuisine of the nearest tagged OpenStreetMap place at the same
    /// storefront, for results whose names are written differently there.
    static func nearbyCuisine(
        for mapKitResult: RestaurantModels.MapKitRestaurantResult,
        in overpassResults: [RestaurantModels.OverpassRestaurant]
    ) -> String? {
        let location = CLLocation(latitude: mapKitResult.latitude, longitude: mapKitResult.longitude)

        return overpassResults
            .compactMap { overpassItem -> (distance: CLLocationDistance, cuisine: String)? in
                guard let cuisine = overpassItem.cuisine,
                      let latitude = overpassItem.latitude,
                      let longitude = overpassItem.longitude
                else { return nil }

                let distance = location.distance(from: CLLocation(latitude: latitude, longitude: longitude))
                return distance <= self.sameStorefrontDistance ? (distance, cuisine) : nil
            }
            .min { $0.distance < $1.distance }?
            .cuisine
    }

    static func findOverpassMatch(
        for mapKitResult: RestaurantModels.MapKitRestaurantResult,
        in overpassResults: [RestaurantModels.OverpassRestaurant]
    ) -> RestaurantModels.OverpassRestaurant? {
        let normalizedMapName = mapKitResult.name.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )

        return overpassResults.first { overpassItem in
            let normalizedOverpassName = overpassItem.name.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            let nameMatches = normalizedMapName == normalizedOverpassName
                || normalizedMapName.localizedStandardContains(normalizedOverpassName)
                || normalizedOverpassName.localizedStandardContains(normalizedMapName)

            guard nameMatches else { return false }

            if let overpassLat = overpassItem.latitude,
               let overpassLon = overpassItem.longitude
            {
                let distance = CLLocation(
                    latitude: mapKitResult.latitude,
                    longitude: mapKitResult.longitude
                ).distance(from: CLLocation(latitude: overpassLat, longitude: overpassLon))
                return distance < 200
            }

            return true
        }
    }
}
