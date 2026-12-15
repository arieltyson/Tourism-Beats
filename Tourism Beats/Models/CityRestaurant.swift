import Foundation

struct CityRestaurant: Identifiable, Hashable, Codable, Sendable {
    enum AccessibilityLevel: String, Codable, Sendable {
        case yes
        case limited
        case no
        case unknown

        var label: String {
            switch self {
            case .yes:
                "Wheelchair Accessible"
            case .limited:
                "Limited Accessibility"
            case .no:
                "Accessibility Not Listed"
            case .unknown:
                "Accessibility Unknown"
            }
        }
    }

    let id: String
    let name: String
    /// One concise label from `RestaurantCuisineVocabulary`, filled in after
    /// ranking by `RestaurantCuisineLabeler` when the map data had none.
    var cuisine: String?
    /// What sets the restaurant apart, in up to three sentences, or nil when
    /// nothing specific is known; see `RestaurantRecommendationWriter`.
    let summary: String?
    let address: String?
    let hours: String?
    let phoneNumber: String?
    let websiteURL: URL?
    let sourceURL: URL?
    let sourceName: String
    let latitude: Double?
    let longitude: Double?
    let wheelchairAccessibility: AccessibilityLevel
    let offersVegetarianOptions: Bool
    let offersVeganOptions: Bool
    let hasOutdoorSeating: Bool
    let acceptsReservations: Bool
    let rankingScore: Int
    let rankingHighlights: [String]
    /// Apple Maps' identifier for the place, when it came from Apple Maps.
    /// Optional so guides cached before it existed still decode.
    var mapItemIdentifier: String?
    /// The dish its sources single out; see `SignatureDishFinder`.
    var bestDish: String?
    /// What the travel guide and Wikipedia say that could name a dish, kept
    /// so the best dish can be found after the guide first shows.
    var dishSourceText: String?
    /// The travel guide page the recommendation quotes, credited beneath it.
    var guideURL: URL?
    /// The Wikipedia article the recommendation quotes, credited beneath it.
    var wikipediaURL: URL?

    var displayCuisine: String {
        self.cuisine ?? "Restaurant"
    }

    var dietarySummary: String? {
        switch (self.offersVegetarianOptions, self.offersVeganOptions) {
        case (true, true):
            "Vegetarian and vegan options listed"
        case (true, false):
            "Vegetarian options listed"
        case (false, true):
            "Vegan options listed"
        case (false, false):
            nil
        }
    }

    /// The restaurant in Google Maps, searched within `city` and its country
    /// so a same-named place elsewhere can't be opened instead.
    func mapsURL(in city: CityModel) -> URL? {
        GoogleMapsLink.searchURL(for: [self.name, self.address, city.name, city.country.name])
    }
}
