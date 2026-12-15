import Foundation
import OSLog

// MARK: - RestaurantAwardSnapshot

/// Every city's awarded and notable restaurants from Wikidata, shipped with
/// the app so a first visit doesn't wait for a query that takes Wikidata
/// anywhere from half a second to 16 seconds. `Scripts/generate_restaurant_awards.sh`
/// rebuilds it with the app's own Wikidata code.
struct RestaurantAwardSnapshot: Codable, Sendable {
    typealias Match = CityRestaurantAPIModels.WikidataRestaurantMatch

    let generatedAt: Date
    /// Keyed by `CityModel.id`.
    let cities: [String: [Match]]

    static let bundled = RestaurantAwardSnapshot(resource: "restaurant_awards", in: .main)

    init(generatedAt: Date, cities: [String: [Match]]) {
        self.generatedAt = generatedAt
        self.cities = cities
    }

    init(resource: String, in bundle: Bundle) {
        let logger = Logger(subsystem: bundle.bundleIdentifier ?? "TourismBeats", category: "RestaurantAwards")
        do {
            guard let url = bundle.url(forResource: resource, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            self = try Self.decoder.decode(Self.self, from: Data(contentsOf: url))
        } catch {
            logger.error("Couldn't load the bundled awards: \(error.localizedDescription, privacy: .public)")
            self.init(generatedAt: .distantPast, cities: [:])
        }
    }

    /// The city's matches, or nil when the snapshot doesn't cover it.
    func matches(for city: CityModel) -> [Match]? {
        self.cities[city.id]
    }

    /// Only matches that can change a guide are kept: an award to rank by or
    /// an article to quote.
    static func worthKeeping(_ match: Match) -> Bool {
        match.awardCount > 0 || match.wikipediaPage != nil
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}
