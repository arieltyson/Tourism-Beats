import Foundation
import OSLog

// MARK: - Wikivoyage Guide Fallback

extension CityActivityService {
    func wikivoyageActivities(for city: CityModel) async -> [CityActivity] {
        do {
            guard let guidePageTitle = try await self.wikivoyageGuidePageTitle(for: city) else {
                return []
            }

            let tocSections = try await self.wikivoyageTOCSections(for: guidePageTitle)
            let activitySections = Self.wikivoyageActivitySections(from: tocSections)
            guard !activitySections.isEmpty else { return [] }

            // Sections download together; parsing keeps the guide's section order.
            let wikitextBySection = try await withThrowingTaskGroup(of: (Int, String).self) { group in
                for (position, section) in activitySections.enumerated() {
                    group.addTask {
                        let wikitext = try await self.wikivoyageSectionWikitext(
                            for: guidePageTitle,
                            sectionIndex: section.index
                        )
                        return (position, wikitext)
                    }
                }

                var wikitextBySection = Array(repeating: "", count: activitySections.count)
                for try await (position, wikitext) in group {
                    wikitextBySection[position] = wikitext
                }
                return wikitextBySection
            }

            var parsedActivities: [CityActivity] = []

            for (section, wikitext) in zip(activitySections, wikitextBySection) {
                parsedActivities += self.wikivoyageParser.activities(
                    from: wikitext,
                    guidePageTitle: guidePageTitle,
                    topSectionTitle: section.line
                )
            }

            guard !parsedActivities.isEmpty else { return [] }

            let withImages = await self.resolveWikidataImages(for: parsedActivities)
            return Array(withImages.prefix(Self.sourceCandidateCount))
        } catch {
            self.logger.error(
                "Wikivoyage activity fallback failed for \(city.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return []
        }
    }

    func wikivoyageGuidePageTitle(for city: CityModel) async throws -> String? {
        let results = try await self.wikivoyageGeoSearch(
            latitude: city.coordinate.latitude,
            longitude: city.coordinate.longitude
        )

        if let bestTitle = Self.bestWikivoyageGuideTitle(
            from: results,
            cityName: city.name
        ) {
            return bestTitle
        }

        return city.name
    }

    func wikivoyageGeoSearch(
        latitude: Double,
        longitude: Double
    ) async throws -> [Models.GeoSearchResult] {
        var components = URLComponents(string: "https://en.wikivoyage.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "list", value: "geosearch"),
            URLQueryItem(name: "gscoord", value: "\(latitude)|\(longitude)"),
            URLQueryItem(name: "gsradius", value: "20000"),
            URLQueryItem(name: "gslimit", value: "20"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]

        guard let url = components?.url else {
            throw Models.ServiceError.invalidRequest
        }

        let data = try await self.fetchData(from: url)
        let response = try self.decoder.decode(Models.GeoSearchResponse.self, from: data)
        return response.query?.geosearch ?? []
    }

    /// A big city's guide keeps most of its listings on district pages,
    /// such as "Barcelona/Eixample", so they are read too.
    func wikivoyageDistrictPages(of pageTitle: String, limit: Int = 12) async throws -> [String] {
        var components = URLComponents(string: "https://en.wikivoyage.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "list", value: "allpages"),
            URLQueryItem(name: "apprefix", value: pageTitle + "/"),
            URLQueryItem(name: "apnamespace", value: "0"),
            URLQueryItem(name: "apfilterredir", value: "nonredirects"),
            URLQueryItem(name: "aplimit", value: String(limit)),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]

        guard let url = components?.url else {
            throw Models.ServiceError.invalidRequest
        }

        let data = try await self.fetchData(from: url)
        let response = try self.decoder.decode(Models.AllPagesResponse.self, from: data)
        return response.query?.allpages.map(\.title) ?? []
    }

    func wikivoyageTOCSections(
        for pageTitle: String
    ) async throws -> [Models.WikimediaTOCSection] {
        var components = URLComponents(string: "https://en.wikivoyage.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "parse"),
            URLQueryItem(name: "page", value: pageTitle),
            URLQueryItem(name: "prop", value: "tocdata"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]

        guard let url = components?.url else {
            throw Models.ServiceError.invalidRequest
        }

        let data = try await self.fetchData(from: url)
        let response = try self.decoder.decode(Models.WikimediaParseResponse.self, from: data)

        if response.error != nil {
            throw Models.ServiceError.invalidResponse
        }

        return response.parse?.tocdata?.sections ?? []
    }

    func wikivoyageSectionWikitext(
        for pageTitle: String,
        sectionIndex: String
    ) async throws -> String {
        var components = URLComponents(string: "https://en.wikivoyage.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "parse"),
            URLQueryItem(name: "page", value: pageTitle),
            URLQueryItem(name: "prop", value: "wikitext"),
            URLQueryItem(name: "section", value: sectionIndex),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]

        guard let url = components?.url else {
            throw Models.ServiceError.invalidRequest
        }

        let data = try await self.fetchData(from: url)
        let response = try self.decoder.decode(Models.WikimediaParseResponse.self, from: data)

        if response.error != nil {
            throw Models.ServiceError.invalidResponse
        }

        return response.parse?.wikitext ?? ""
    }

    static func bestWikivoyageGuideTitle(
        from results: [Models.GeoSearchResult],
        cityName: String
    ) -> String? {
        let normalizedCityName = Self.normalizedGuideTitle(cityName)

        let rankedResults = results.sorted { lhs, rhs in
            let lhsScore = Self.guideTitleScore(lhs.title, cityName: normalizedCityName)
            let rhsScore = Self.guideTitleScore(rhs.title, cityName: normalizedCityName)

            if lhsScore != rhsScore {
                return lhsScore > rhsScore
            }

            return lhs.dist < rhs.dist
        }

        return rankedResults.first?.title
    }

    static func guideTitleScore(_ title: String, cityName: String) -> Int {
        let normalizedTitle = Self.normalizedGuideTitle(title)
        var score = 0

        if normalizedTitle == cityName { score += 100 }
        if normalizedTitle.hasPrefix("\(cityName) ") { score += 40 }
        if !title.contains("/") { score += 25 }
        if normalizedTitle.localizedStandardContains(cityName) { score += 20 }
        if title.contains("/") { score -= 20 }

        return score
    }

    static func normalizedGuideTitle(_ value: String) -> String {
        value
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .joined(separator: " ")
            .lowercased()
    }

    static func wikivoyageActivitySections(
        from sections: [Models.WikimediaTOCSection]
    ) -> [Models.WikimediaTOCSection] {
        sections.filter {
            $0.tocLevel == 1
                && ($0.line.localizedStandardContains("see")
                    || $0.line.localizedStandardContains("do")
                )
        }
    }
}
