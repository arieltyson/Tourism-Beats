import CoreLocation
import Foundation

// MARK: - CityRestaurantWikivoyageService

/// Marks restaurants that a city's Wikivoyage guide recommends.
enum CityRestaurantWikivoyageService {
    /// Two places with the same name this far apart are different places.
    static let maximumMatchDistance: CLLocationDistance = 1_000

    /// How much of the longer name a contained name must cover, so a common
    /// word ("Cantinho") doesn't match a fuller name ("Cantinho do Avillez").
    static let minimumContainedNameCoverage = 0.5

    static func fetchEatListings(
        for city: CityModel,
        guideService: CityActivityService = .shared
    ) async -> [WikivoyageEatListing] {
        guard let pageTitle = try? await guideService.wikivoyageGuidePageTitle(for: city) else { return [] }
        let districts = await (try? guideService.wikivoyageDistrictPages(of: pageTitle)) ?? []

        return await withTaskGroup(of: [WikivoyageEatListing].self) { group in
            for page in [pageTitle] + districts {
                group.addTask { await self.eatListings(onPage: page, guideService: guideService) }
            }
            var listings: [WikivoyageEatListing] = []
            for await found in group {
                listings += found
            }
            return listings
        }
    }

    /// The listings in one guide page's Eat section, which includes its
    /// Budget, Mid-range and Splurge parts.
    private static func eatListings(
        onPage pageTitle: String,
        guideService: CityActivityService
    ) async -> [WikivoyageEatListing] {
        do {
            let sections = try await guideService.wikivoyageTOCSections(for: pageTitle)
            guard let eatSection = sections.first(where: {
                $0.tocLevel == 1 && $0.line.localizedCaseInsensitiveCompare("Eat") == .orderedSame
            }) else {
                return []
            }

            let wikitext = try await guideService.wikivoyageSectionWikitext(
                for: pageTitle,
                sectionIndex: eatSection.index
            )
            let guideURL = WikivoyageActivityGuideParser.guideURL(for: pageTitle, anchor: "Eat")
            return WikivoyageEatListingParser.listings(from: wikitext).map { listing in
                var listing = listing
                listing.guideURL = guideURL
                return listing
            }
        } catch {
            return []
        }
    }

    static func markRecommendations(
        in candidates: [CityRestaurantCandidate],
        from listings: [WikivoyageEatListing]
    ) -> [CityRestaurantCandidate] {
        guard !listings.isEmpty else { return candidates }

        return candidates.map { candidate in
            var candidate = candidate
            let match = listings.first { self.listing($0, matches: candidate) }
            candidate.isGuideRecommended = match != nil
            candidate.guideDescription = match?.description
            candidate.guideURL = match?.guideURL
            return candidate
        }
    }

    static func listing(_ listing: WikivoyageEatListing, matches candidate: CityRestaurantCandidate) -> Bool {
        if let listingLatitude = listing.latitude, let listingLongitude = listing.longitude,
           let candidateLatitude = candidate.latitude, let candidateLongitude = candidate.longitude
        {
            let distance = CLLocation(latitude: listingLatitude, longitude: listingLongitude)
                .distance(from: CLLocation(latitude: candidateLatitude, longitude: candidateLongitude))
            guard distance <= self.maximumMatchDistance else { return false }
        }

        let candidateName = self.normalizedName(candidate.name)
        // Guides list alternative names as "Café Piolho / Âncora d'Ouro".
        let listingNames = [listing.name, listing.alternateName]
            .compactMap(\.self)
            .flatMap { $0.components(separatedBy: " / ") }

        return listingNames.contains { self.namesMatch(self.normalizedName($0), candidateName) }
    }

    /// Equal names, or one containing the other as whole words and covering
    /// most of it, as with "Cantinho do Avillez" and "Cantinho do Avillez Porto".
    private static func namesMatch(_ lhs: String, _ rhs: String) -> Bool {
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }
        if lhs == rhs { return true }

        let (shorter, longer) = lhs.count < rhs.count ? (lhs, rhs) : (rhs, lhs)
        let coverage = Double(shorter.count) / Double(longer.count)
        return coverage >= self.minimumContainedNameCoverage && " \(longer) ".contains(" \(shorter) ")
    }

    private static func normalizedName(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }
}
