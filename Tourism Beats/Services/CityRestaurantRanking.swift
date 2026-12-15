import CoreLocation
import Foundation

// MARK: - CityRestaurantCandidate

struct CityRestaurantCandidate: Sendable, Hashable {
    let id: String
    let name: String
    let cuisine: String?
    let address: String?
    let hours: String?
    let phoneNumber: String?
    let websiteURL: URL?
    let sourceURL: URL?
    let sourceName: String
    let latitude: Double?
    let longitude: Double?
    let wheelchairAccessibility: CityRestaurant.AccessibilityLevel
    let offersVegetarianOptions: Bool
    let offersVeganOptions: Bool
    let hasOutdoorSeating: Bool
    let acceptsReservations: Bool
    let isNotable: Bool
    let brand: String?
    let popularityRank: Int?

    // Pillar 1: How many independent MapKit queries returned this restaurant
    var crossQueryAppearanceCount: Int = 1

    // Food quality: How many food-quality-specific MapKit queries returned this
    var foodQueryAppearanceCount: Int = 0

    /// Where the place sits across every Apple Maps search, fused to 0...1.
    /// The strongest free evidence of high ratings from many reviewers; see
    /// `RestaurantRankFusion`.
    var appleMapsConsensus: Double = 0

    // Pillar 2: Wikidata award/recognition data
    var wikidataAwardCount: Int = 0
    var isMichelinRecognized: Bool = false
    var awardNames: [String] = []
    var michelinStars: Int?
    /// The restaurant's Wikipedia article, in English when there is one and
    /// otherwise in its country's language, and what it says.
    var wikipediaPage: WikipediaPage?
    var wikipediaLead: String?
    var wikipediaDishSentences: String?
    var wikipediaURL: URL?
    /// The restaurant's article says it has closed.
    var isClosed = false

    /// Recommended in the city's Wikivoyage guide by its editors.
    var isGuideRecommended: Bool = false
    /// What the guide's editors wrote about the restaurant.
    var guideDescription: String?
    /// The guide page the description comes from, credited beside it.
    var guideURL: URL?

    // Pillar 3: OSM metadata richness (higher = more community-curated data)
    var metadataRichnessScore: Int = 0

    // OSM food quality indicators
    var hasOSMStarRating: Bool = false
    var isOrganic: Bool = false
    var dietaryVarietyCount: Int = 0

    // Chain/generic detection signals
    var hasBrandWikidata: Bool = false
    var hasOperator: Bool = false
    var duplicateLocationCount: Int = 0

    /// Apple Maps' identifier for the place, when it came from Apple Maps.
    var mapItemIdentifier: String?
}

// MARK: - CityRestaurantRanking

enum CityRestaurantRanking {
    struct ScoredCandidate: Sendable {
        let candidate: CityRestaurantCandidate
        let baseScore: Double
        let topSignals: [Signal]
        let distanceFromCenter: CLLocationDistance?
        let primaryCuisineKey: String?
    }

    enum Signal: Sendable {
        case popularChoice
        case crossQueryPopular
        case foodQualityEndorsed
        case awardWinning
        case guideRecommended
        case notable
        case metadataRich
        case establishedPresence
        case cuisine
        case centralLocation

        var points: Int {
            switch self {
            case .popularChoice:
                15
            case .foodQualityEndorsed:
                13
            case .crossQueryPopular:
                12
            case .awardWinning:
                14
            case .guideRecommended:
                12
            case .notable:
                10
            case .metadataRich:
                5
            case .establishedPresence:
                4
            case .cuisine:
                2
            case .centralLocation:
                1
            }
        }

        var badgeText: String {
            switch self {
            case .popularChoice:
                "Popular"
            case .crossQueryPopular:
                "Highly Rated"
            case .foodQualityEndorsed:
                "Great Food"
            case .awardWinning:
                "Award-Winning"
            case .guideRecommended:
                "Guide Pick"
            case .notable:
                "Notable"
            case .metadataRich:
                "Well-Known"
            case .establishedPresence:
                "Established"
            case .cuisine:
                "Cuisine"
            case .centralLocation:
                "Central"
            }
        }
    }

    /// Points each kind of evidence is worth. Apple Maps' consensus (0...1)
    /// is scaled to 100, so a restaurant at the top of every search outranks
    /// any amount of expert recognition alone, while recognition still lifts
    /// a well-reviewed place above an equally reviewed one.
    enum Weight {
        static let appleMapsConsensus: Double = 100
        static let michelin: Double = 40
        static let otherAward: Double = 20
        /// Each Michelin star. One star outranks any popularity alone, and
        /// three outrank two. Once a restaurant holds a star its crowd rating
        /// stops mattering to diners (Anderson and Magruder, 2012), and a
        /// list of a city's top restaurants that leaves out its three-star
        /// one isn't trusted.
        static let michelinStar: Double = 110
        static let notable: Double = 10
        /// Editors' picks are curated but less selective than awards.
        static let guideRecommended: Double = 25
        /// Each sign of a well-documented place; enough only to break ties.
        static let tiebreaker: Double = 1
        /// Chain penalties were sized for the old 60-point scale.
        static let chainPenaltyScale: Double = 2
        /// Nudges toward a varied selection without overriding the evidence.
        static let newCuisine: Double = 4
        static let repeatedCuisine: Double = 3
    }

    enum Threshold {
        static let popularRank = 10
        /// The least Apple Maps consensus that counts as evidence on its own,
        /// about a top placement in one rating-focused search.
        static let minimumConsensus = 0.1
        /// The least consensus, relative to the city's strongest, that counts
        /// as evidence. Small towns get fewer, weaker results, so a fixed bar
        /// alone would empty them.
        static let minimumRelativeConsensus = 0.25
        static let highlyRatedConsensus = 0.4
        static let crossQueryAppearances = 3
        static let foodQueryAppearances = 2
        static let richMetadata = 20
        static let centralDistance: CLLocationDistance = 1_500
        static let nearbyDistance: CLLocationDistance = 4_000
    }

    static func topRestaurants(
        from candidates: [CityRestaurantCandidate],
        for city: CityModel,
        limit: Int = 6
    ) -> [CityRestaurant] {
        let scored = candidates
            .map { self.score($0, cityCoordinate: city.coordinate) }
            .sorted { lhs, rhs in
                if lhs.baseScore != rhs.baseScore {
                    return lhs.baseScore > rhs.baseScore
                }

                let lhsRank = lhs.candidate.popularityRank ?? .max
                let rhsRank = rhs.candidate.popularityRank ?? .max
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }

                return (lhs.distanceFromCenter ?? .greatestFiniteMagnitude)
                    < (rhs.distanceFromCenter ?? .greatestFiniteMagnitude)
            }

        return self.selectDiverseRestaurants(
            from: self.withQualityEvidence(scored),
            for: city,
            limit: limit
        )
    }

    // MARK: - Quality Floor

    /// Only restaurants with real evidence of quality: expert recognition, an
    /// editors' pick, or a solid place in Apple Maps' searches. A city where
    /// nothing qualifies, as when only map data is available, keeps its best
    /// candidates rather than showing nothing.
    static func withQualityEvidence(_ scored: [ScoredCandidate]) -> [ScoredCandidate] {
        let strongestConsensus = scored.map { self.appleMapsConsensus(for: $0.candidate) }.max() ?? 0
        let evidenced = scored.filter {
            self.hasQualityEvidence($0.candidate, strongestConsensus: strongestConsensus)
        }
        return evidenced.isEmpty ? scored : evidenced
    }

    static func hasQualityEvidence(
        _ candidate: CityRestaurantCandidate,
        strongestConsensus: Double
    ) -> Bool {
        if candidate.isMichelinRecognized || candidate.wikidataAwardCount > 0 || candidate.isGuideRecommended {
            return true
        }

        let consensus = self.appleMapsConsensus(for: candidate)
        return consensus >= Threshold.minimumConsensus
            && consensus >= strongestConsensus * Threshold.minimumRelativeConsensus
    }

    static func score(
        _ candidate: CityRestaurantCandidate,
        cityCoordinate: CLLocationCoordinate2D
    ) -> ScoredCandidate {
        let distanceFromCenter = self.distance(
            from: cityCoordinate,
            latitude: candidate.latitude,
            longitude: candidate.longitude
        )
        let signals = self.signals(for: candidate, distanceFromCenter: distanceFromCenter)

        return ScoredCandidate(
            candidate: candidate,
            baseScore: self.evidenceScore(for: candidate, distanceFromCenter: distanceFromCenter),
            topSignals: signals.sorted { lhs, rhs in
                if lhs.points != rhs.points { return lhs.points > rhs.points }
                return lhs.badgeText < rhs.badgeText
            },
            distanceFromCenter: distanceFromCenter,
            primaryCuisineKey: self.primaryCuisineKey(for: candidate.cuisine)
        )
    }

    // MARK: - Evidence Score

    /// How strongly the evidence says a restaurant is excellent.
    ///
    /// Apple Maps' consensus is the backbone, since its ordering reflects
    /// ratings and review volume. Expert recognition adds to it as
    /// independent evidence. What only shows a place is well documented (a
    /// website, a cuisine tag, rich map data, a central address) merely breaks
    /// ties, so it can never lift a mediocre restaurant past a loved one.
    static func evidenceScore(
        for candidate: CityRestaurantCandidate,
        distanceFromCenter: CLLocationDistance?
    ) -> Double {
        var score = Weight.appleMapsConsensus * self.appleMapsConsensus(for: candidate)

        if let stars = candidate.michelinStars, stars > 0 {
            score += Weight.michelinStar * Double(min(stars, 3))
        } else if candidate.isMichelinRecognized {
            score += Weight.michelin
        } else if candidate.wikidataAwardCount > 0 {
            score += Weight.otherAward
        } else if candidate.isNotable {
            score += Weight.notable
        }

        // Independent of awards: a place can be both a Michelin pick and a guide pick.
        if candidate.isGuideRecommended {
            score += Weight.guideRecommended
        }

        score += self.tiebreakers(for: candidate, distanceFromCenter: distanceFromCenter)
        score += Double(self.chainPenalty(for: candidate)) * Weight.chainPenaltyScale

        return score
    }

    /// The fused Apple Maps consensus, or, for a restaurant known only by its
    /// best position, the consensus of that one appearance.
    static func appleMapsConsensus(for candidate: CityRestaurantCandidate) -> Double {
        if candidate.appleMapsConsensus > 0 {
            return candidate.appleMapsConsensus
        }
        return candidate.popularityRank.map(RestaurantRankFusion.consensus(forSinglePosition:)) ?? 0
    }

    private static func tiebreakers(
        for candidate: CityRestaurantCandidate,
        distanceFromCenter: CLLocationDistance?
    ) -> Double {
        var score: Double = 0

        if candidate.websiteURL != nil { score += Weight.tiebreaker }
        if candidate.cuisine?.isEmpty == false { score += Weight.tiebreaker }
        if candidate.hasOSMStarRating { score += Weight.tiebreaker }
        if candidate.metadataRichnessScore >= Threshold.richMetadata { score += Weight.tiebreaker }
        if let distanceFromCenter, distanceFromCenter < Threshold.centralDistance {
            score += Weight.tiebreaker
        }

        return score
    }

    private static func chainPenalty(for candidate: CityRestaurantCandidate) -> Int {
        CityRestaurantChainDetector.confidence(
            name: candidate.name,
            brand: candidate.brand,
            hasBrandWikidata: candidate.hasBrandWikidata,
            hasOperator: candidate.hasOperator,
            duplicateLocationCount: candidate.duplicateLocationCount
        ).penalty
    }

    // MARK: - Highlights

    /// The reasons shown on a restaurant's page. They explain the ranking but
    /// don't drive it.
    private static func signals(
        for candidate: CityRestaurantCandidate,
        distanceFromCenter: CLLocationDistance?
    ) -> [Signal] {
        var signals: [Signal] = []

        if let rank = candidate.popularityRank, rank <= Threshold.popularRank {
            signals.append(.popularChoice)
        }
        if self.appleMapsConsensus(for: candidate) >= Threshold.highlyRatedConsensus
            || candidate.crossQueryAppearanceCount >= Threshold.crossQueryAppearances
        {
            signals.append(.crossQueryPopular)
        }
        if candidate.foodQueryAppearanceCount >= Threshold.foodQueryAppearances {
            signals.append(.foodQualityEndorsed)
        }
        if candidate.isMichelinRecognized || candidate.wikidataAwardCount > 0 {
            signals.append(.awardWinning)
        } else if candidate.isNotable {
            signals.append(.notable)
        }
        if candidate.isGuideRecommended {
            signals.append(.guideRecommended)
        }
        if candidate.metadataRichnessScore >= Threshold.richMetadata {
            signals.append(.metadataRich)
        }
        if candidate.websiteURL != nil {
            signals.append(.establishedPresence)
        }
        if candidate.cuisine?.isEmpty == false {
            signals.append(.cuisine)
        }
        if let distanceFromCenter, distanceFromCenter < Threshold.nearbyDistance {
            signals.append(.centralLocation)
        }

        return signals
    }

    private static func selectDiverseRestaurants(
        from scored: [ScoredCandidate],
        for city: CityModel,
        limit: Int
    ) -> [CityRestaurant] {
        var remaining = scored
        var selected: [ScoredCandidate] = []
        var seenCuisineKeys: Set<String> = []

        while selected.count < limit, !remaining.isEmpty {
            let bestIndex = remaining.indices.max { lhs, rhs in
                self.selectionScore(
                    for: remaining[lhs],
                    seenCuisineKeys: seenCuisineKeys
                ) < self.selectionScore(
                    for: remaining[rhs],
                    seenCuisineKeys: seenCuisineKeys
                )
            }

            guard let bestIndex else { break }
            let bestCandidate = remaining.remove(at: bestIndex)
            selected.append(bestCandidate)

            if let cuisineKey = bestCandidate.primaryCuisineKey {
                seenCuisineKeys.insert(cuisineKey)
            }
        }

        return self.balancingExpertPicks(selected).map { self.mapToRestaurant($0, in: city) }
    }

    /// How many of the first page of restaurants may be Michelin-starred.
    /// Stars mark the best cooking, but a list of only tasting menus leaves
    /// out where most visitors will eat, so they share the first page with
    /// the places Apple Maps' many reviewers rate highest.
    static let firstPage = 6
    static let maximumStarredOnFirstPage = 3

    /// The selection with at most three starred restaurants among the first
    /// six; any more follow straight after.
    static func balancingExpertPicks(_ selected: [ScoredCandidate]) -> [ScoredCandidate] {
        let isStarred = { (scored: ScoredCandidate) in (scored.candidate.michelinStars ?? 0) > 0 }
        var starred = selected.filter(isStarred)
        var others = selected.filter { !isStarred($0) }
        var firstPage: [ScoredCandidate] = []
        while firstPage.count < Self.firstPage, !starred.isEmpty || !others.isEmpty {
            let starredOnPage = firstPage.filter(isStarred).count
            if starredOnPage < Self.maximumStarredOnFirstPage, !starred.isEmpty {
                firstPage.append(starred.removeFirst())
            } else if !others.isEmpty {
                firstPage.append(others.removeFirst())
            } else {
                firstPage.append(starred.removeFirst())
            }
        }
        return firstPage + starred + others
    }

    private static func selectionScore(
        for candidate: ScoredCandidate,
        seenCuisineKeys: Set<String>
    ) -> Double {
        guard let primaryCuisineKey = candidate.primaryCuisineKey else {
            return candidate.baseScore
        }

        return candidate.baseScore + (seenCuisineKeys.contains(primaryCuisineKey)
            ? -Weight.repeatedCuisine
            : Weight.newCuisine
        )
    }

    private static func mapToRestaurant(_ scoredCandidate: ScoredCandidate, in city: CityModel) -> CityRestaurant {
        let candidate = scoredCandidate.candidate
        let highlights = Array(scoredCandidate.topSignals.prefix(3)).map(\.badgeText)
        let recommendation = RestaurantRecommendationWriter.recommendation(for: .init(
            name: candidate.name,
            city: city.name,
            country: [city.administrativeArea, city.country.name].compactMap(\.self).joined(separator: " "),
            cuisine: candidate.cuisine,
            wikipediaLead: candidate.wikipediaLead,
            guideDescription: candidate.guideDescription,
            michelinStars: candidate.michelinStars,
            awards: candidate.awardNames
        ))
        let dishSources = [candidate.guideDescription, candidate.wikipediaDishSentences].compactMap(\.self)

        return CityRestaurant(
            id: candidate.id,
            name: candidate.name,
            cuisine: candidate.cuisine,
            summary: recommendation?.text,
            address: candidate.address,
            hours: candidate.hours,
            phoneNumber: candidate.phoneNumber,
            websiteURL: candidate.websiteURL,
            sourceURL: candidate.sourceURL,
            sourceName: candidate.sourceName,
            latitude: candidate.latitude,
            longitude: candidate.longitude,
            wheelchairAccessibility: candidate.wheelchairAccessibility,
            offersVegetarianOptions: candidate.offersVegetarianOptions,
            offersVeganOptions: candidate.offersVeganOptions,
            hasOutdoorSeating: candidate.hasOutdoorSeating,
            acceptsReservations: candidate.acceptsReservations,
            rankingScore: Int(scoredCandidate.baseScore.rounded()),
            rankingHighlights: highlights,
            mapItemIdentifier: candidate.mapItemIdentifier,
            dishSourceText: dishSources.isEmpty ? nil : dishSources.joined(separator: " "),
            guideURL: recommendation?.quotesGuide == true ? candidate.guideURL : nil,
            wikipediaURL: recommendation?.quotesWikipedia == true ? candidate.wikipediaURL : nil
        )
    }

    private static func primaryCuisineKey(for cuisine: String?) -> String? {
        guard let cuisine else { return nil }

        let tokens = cuisine
            .components(separatedBy: "\u{2022}")
            .map { token in
                token
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                    .lowercased()
            }
            .filter { !$0.isEmpty }

        return tokens.first
    }

    private static func distance(
        from coordinate: CLLocationCoordinate2D,
        latitude: Double?,
        longitude: Double?
    ) -> CLLocationDistance? {
        guard let latitude, let longitude else { return nil }

        let cityLocation = CLLocation(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        let restaurantLocation = CLLocation(latitude: latitude, longitude: longitude)
        return cityLocation.distance(from: restaurantLocation)
    }
}
