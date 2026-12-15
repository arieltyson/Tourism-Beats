import Foundation
import MapKit

// MARK: - Apple Maps Discovery

extension CityActivityService {
    /// Apple Maps does not expose public star ratings through the free SDK, so
    /// the strongest free market signal we can use is repeated placement across
    /// high-intent discovery queries such as "top rated" and "best things to do."
    @MainActor
    static func multiQueryMapKitSearch(
        for city: CityModel
    ) async -> [Models.MapKitActivityResult] {
        let popularityQueries = [
            "tourist attractions",
            "popular attractions",
            "top attractions",
            "things to do"
        ]

        let reviewIntentQueries = [
            "best things to do",
            "top rated attractions",
            "must see attractions"
        ]

        var appearanceCounts: [String: Int] = [:]
        var reviewQueryCounts: [String: Int] = [:]
        var bestResultByKey: [String: Models.MapKitActivityResult] = [:]

        let queries = popularityQueries + reviewIntentQueries
        let resultsByQuery = await self.concurrentMapKitSearches(for: city, queries: queries)

        // Fold in query order so ties resolve the same way on every load.
        for (index, results) in resultsByQuery.enumerated() {
            self.accumulateMapKitResults(
                from: results,
                into: &bestResultByKey,
                appearanceCounts: &appearanceCounts,
                reviewQueryCounts: &reviewQueryCounts,
                countAsReviewIntent: index >= popularityQueries.count
            )
        }

        return bestResultByKey.values.map { result in
            let key = self.coordinateKey(
                latitude: result.latitude,
                longitude: result.longitude
            )

            return Models.MapKitActivityResult(
                name: result.name,
                websiteURL: result.websiteURL,
                address: result.address,
                latitude: result.latitude,
                longitude: result.longitude,
                regionName: result.regionName,
                popularityRank: result.popularityRank,
                crossQueryAppearanceCount: appearanceCounts[key, default: 1],
                reviewQueryAppearanceCount: reviewQueryCounts[key, default: 0]
            )
        }
        .sorted { lhs, rhs in
            if lhs.popularityRank != rhs.popularityRank {
                return lhs.popularityRank < rhs.popularityRank
            }

            return lhs.name < rhs.name
        }
    }

    /// Runs every query at once and returns each query's results at its index,
    /// so the slowest search sets the pace instead of the sum of all of them.
    @MainActor
    static func concurrentMapKitSearches(
        for city: CityModel,
        queries: [String]
    ) async -> [[Models.MapKitActivityResult]] {
        await withTaskGroup(of: (Int, [Models.MapKitActivityResult]).self) { group in
            for (index, query) in queries.enumerated() {
                group.addTask {
                    await (index, self.singleMapKitSearch(for: city, query: query))
                }
            }

            var resultsByQuery = Array(repeating: [Models.MapKitActivityResult](), count: queries.count)
            for await (index, results) in group {
                resultsByQuery[index] = results
            }
            return resultsByQuery
        }
    }

    @MainActor
    static func accumulateMapKitResults(
        from results: [Models.MapKitActivityResult],
        into bestResultByKey: inout [String: Models.MapKitActivityResult],
        appearanceCounts: inout [String: Int],
        reviewQueryCounts: inout [String: Int],
        countAsReviewIntent: Bool
    ) {
        for result in results {
            let key = self.coordinateKey(
                latitude: result.latitude,
                longitude: result.longitude
            )

            appearanceCounts[key, default: 0] += 1
            if countAsReviewIntent {
                reviewQueryCounts[key, default: 0] += 1
            }

            if let existing = bestResultByKey[key] {
                if result.popularityRank < existing.popularityRank {
                    bestResultByKey[key] = result
                }
            } else {
                bestResultByKey[key] = result
            }
        }
    }

    /// One Apple Maps search for things to do in `city`, held to the city's
    /// own area rather than the person's.
    static func searchRequest(for city: CityModel, query: String) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = MKCoordinateRegion(
            center: city.coordinate,
            latitudinalMeters: 14_000,
            longitudinalMeters: 14_000
        )
        request.regionPriority = .required
        request.resultTypes = .pointOfInterest
        return request
    }

    @MainActor
    static func singleMapKitSearch(
        for city: CityModel,
        query: String
    ) async -> [Models.MapKitActivityResult] {
        do {
            let request = Self.searchRequest(for: city, query: query)

            let response = try await MKLocalSearch(request: request).start()
            return response.mapItems.enumerated().compactMap { index, item in
                guard let name = item.name, !name.isEmpty else { return nil }

                let normalizedName = CityActivityRanking.activityKey(for: name)
                let cityName = CityActivityRanking.activityKey(for: city.name)

                guard normalizedName != cityName,
                      !self.activityDemandExcludedKeywords.contains(where: {
                          normalizedName.localizedStandardContains($0)
                      })
                else {
                    return nil
                }

                let coordinate = item.location.coordinate
                let result = Models.MapKitActivityResult(
                    name: name,
                    websiteURL: item.url,
                    address: MapKitAddressFormatter.displayAddress(
                        item.address?.shortAddress ?? item.address?.fullAddress
                    ),
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    regionName: item.addressRepresentations?.regionName,
                    popularityRank: index + 1
                )

                guard self.isEligibleMapKitResult(result, for: city) else {
                    return nil
                }

                return result
            }
        } catch {
            return []
        }
    }

    static func mapKitActivities(
        for city: CityModel,
        results: [Models.MapKitActivityResult],
        existingActivities: [CityActivity]
    ) -> [CityActivity] {
        let existingKeys = Set(existingActivities.map {
            CityActivityRanking.activityKey(for: $0.name)
        })

        return results.compactMap { result in
            guard self.isEligibleMapKitResult(result, for: city) else { return nil }

            let activityKey = CityActivityRanking.activityKey(for: result.name)
            guard !existingKeys.contains(activityKey) else { return nil }

            let categoryResult = Models.categoryFromText(
                title: result.name,
                extract: "Popular attraction in \(city.name)."
            )
            let coordinateKey = self.coordinateKey(
                latitude: result.latitude,
                longitude: result.longitude
            )
            let summary = self.mapKitSummary(
                for: result,
                city: city,
                categoryResult: categoryResult
            )

            return CityActivity(
                id: "apple-maps-\(coordinateKey)",
                name: result.name,
                summary: summary,
                category: categoryResult.category,
                kind: categoryResult.kind,
                imageURL: nil,
                officialURL: result.websiteURL,
                sourceURL: nil,
                sourceName: "Apple Maps",
                hours: nil,
                price: nil,
                address: MapKitAddressFormatter.displayAddress(result.address),
                directions: nil,
                timingTip: nil,
                latitude: result.latitude,
                longitude: result.longitude,
                wikidataIdentifier: nil,
                sourcePageTitle: nil,
                sourceAnchor: nil
            )
        }
    }

    static func mapKitDemandSignals(
        for activities: [CityActivity],
        mapKitResults: [Models.MapKitActivityResult]
    ) -> [String: CityActivityRanking.ActivityDemandSignal] {
        var signals: [String: CityActivityRanking.ActivityDemandSignal] = [:]

        for activity in activities {
            let activityKey = CityActivityRanking.activityKey(for: activity.name)
            let matchingResults = mapKitResults.filter {
                self.mapKitResult($0, matches: activity)
            }
            guard !matchingResults.isEmpty else { continue }

            var signal = signals[activityKey] ?? CityActivityRanking.ActivityDemandSignal()
            signal.popularityRank = min(
                signal.popularityRank ?? .max,
                matchingResults.map(\.popularityRank).min() ?? .max
            )
            signal.crossQueryAppearanceCount = max(
                signal.crossQueryAppearanceCount,
                matchingResults.map(\.crossQueryAppearanceCount).max() ?? 0
            )
            signal.reviewQueryAppearanceCount = max(
                signal.reviewQueryAppearanceCount,
                matchingResults.map(\.reviewQueryAppearanceCount).max() ?? 0
            )
            signals[activityKey] = signal
        }

        return signals
    }

    static func mapKitResult(
        _ result: Models.MapKitActivityResult,
        matches activity: CityActivity
    ) -> Bool {
        let activityKey = CityActivityRanking.activityKey(for: activity.name)
        let resultKey = CityActivityRanking.activityKey(for: result.name)

        let nameMatches = activityKey == resultKey
            || activityKey.localizedStandardContains(resultKey)
            || resultKey.localizedStandardContains(activityKey)
        guard nameMatches else { return false }

        guard let latitude = activity.latitude, let longitude = activity.longitude else {
            return true
        }

        let activityLocation = CLLocation(latitude: latitude, longitude: longitude)
        let resultLocation = CLLocation(
            latitude: result.latitude,
            longitude: result.longitude
        )
        return activityLocation.distance(from: resultLocation) < 1_200
    }

    static func coordinateKey(latitude: Double, longitude: Double) -> String {
        "\(Int((latitude * 10_000).rounded()))_\(Int((longitude * 10_000).rounded()))"
    }

    static func isEligibleMapKitResult(
        _ result: Models.MapKitActivityResult,
        for city: CityModel
    ) -> Bool {
        if let regionName = result.regionName?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !regionName.isEmpty
        {
            let normalizedRegionName = CityActivityRanking.activityKey(for: regionName)
            let normalizedCountryName = CityActivityRanking.activityKey(for: city.country.name)
            let regionMatchesCountry = normalizedRegionName == normalizedCountryName
                || normalizedRegionName.localizedStandardContains(normalizedCountryName)
                || normalizedCountryName.localizedStandardContains(normalizedRegionName)

            if !regionMatchesCountry {
                return false
            }
        }

        guard let distanceFromCenter = CityActivityRanking.distance(
            from: city.coordinate,
            latitude: result.latitude,
            longitude: result.longitude
        ) else {
            return false
        }

        return distanceFromCenter <= self.maximumMapKitDistanceFromCityCenter
    }

    static let wikipediaArticlePathAllowedCharacters: CharacterSet = {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return allowed
    }()

    static let maximumMapKitDistanceFromCityCenter: CLLocationDistance = 35_000

    static let activityDemandExcludedKeywords = excludedKeywords + [
        "airport",
        "bar",
        "cafe",
        "campground",
        "hotel",
        "mall",
        "restaurant",
        "station"
    ]
}
