import Foundation
import OSLog

// MARK: - WalkingRouteProviding

/// Finds the walking route for a city, if it has one.
protocol WalkingRouteProviding: Sendable {
    func route(city: String, administrativeArea: String?, countryCode: String) async -> WalkingRoute?
}

// MARK: - WalkingRouteDirectory

/// The walking routes bundled with the app, one for each city with a Walk
/// Score of 90 or more.
struct WalkingRouteDirectory: WalkingRouteProviding {
    static let bundled = WalkingRouteDirectory(resource: "walking_routes", in: .main)

    /// The Walk Score from which a city gets a route: "Walker's Paradise",
    /// where a visitor can see the core on foot.
    static let minimumWalkScore = 90

    /// Records are decoded into routes only when one is asked for, because a
    /// visitor opens a few at most.
    private let recordsByKey: [String: WalkingRoute.Record]
    private let logger: Logger

    init(records: [WalkingRoute.Record], logger: Logger = Logger(
        subsystem: "TourismBeats",
        category: "WalkingRoutes"
    )) {
        self.recordsByKey = Dictionary(
            records.map { record in
                let key = CityLookupKey.make(
                    city: record.city,
                    administrativeArea: record.administrativeArea,
                    countryCode: record.countryCode
                )
                return (key, record)
            }
        ) { first, _ in first }
        self.logger = logger
    }

    init(resource: String, in bundle: Bundle) {
        let logger = Logger(subsystem: bundle.bundleIdentifier ?? "TourismBeats", category: "WalkingRoutes")
        do {
            guard let url = bundle.url(forResource: resource, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let records = try JSONDecoder().decode([WalkingRoute.Record].self, from: Data(contentsOf: url))
            self.init(records: records, logger: logger)
        } catch {
            logger.error("Couldn't load the walking routes: \(error.localizedDescription, privacy: .public)")
            self.init(records: [], logger: logger)
        }
    }

    @concurrent
    func route(city: String, administrativeArea: String?, countryCode: String) async -> WalkingRoute? {
        let keys = CityLookupKey.candidates(
            city: city,
            administrativeArea: administrativeArea,
            countryCode: countryCode
        )
        guard let record = keys.lazy.compactMap({ self.recordsByKey[$0] }).first else { return nil }
        do {
            return try WalkingRoute(record: record)
        } catch {
            self.logger
                .error(
                    "The walking route for \(record.city, privacy: .public) is damaged: \(String(describing: error), privacy: .public)"
                )
            return nil
        }
    }
}
