import Foundation
import Testing
@testable import Tourism_Beats

/// Rebuilds `Resources/restaurant_awards.json` with the app's own Wikidata
/// code, so the shipped awards match what the app would fetch. It runs only
/// when `Scripts/generate_restaurant_awards.sh` asks for it, and asks
/// Wikidata one city at a time, as its query service asks of clients. The
/// simulator may only write to its own folders, so it writes the file to its
/// temporary folder and prints where, for the script to copy.
@MainActor
struct RestaurantAwardSnapshotGenerator {
    private nonisolated static let isRequested = ProcessInfo.processInfo.environment["GENERATE_AWARD_SNAPSHOT"] == "1"

    @Test(.enabled(if: Self.isRequested))
    func generate() async throws {
        let output = FileManager.default.temporaryDirectory.appending(path: "restaurant_awards.json")
        let cities = try DataService().loadCities()
        var matchesByCity: [String: [RestaurantAwardSnapshot.Match]] = [:]
        var failed: [String] = []

        for city in cities {
            var matches: [RestaurantAwardSnapshot.Match]?
            for attempt in 0 ..< 4 where matches == nil {
                if attempt > 0 { try await Task.sleep(for: .seconds(5 * attempt)) }
                matches = await CityRestaurantWikidataService.fetchAwards(for: city, session: .shared)
            }
            guard let matches else {
                failed.append(city.id)
                continue
            }
            matchesByCity[city.id] = matches.filter(RestaurantAwardSnapshot.worthKeeping)
        }

        #expect(failed.isEmpty, "Wikidata didn't answer for \(failed)")
        let snapshot = RestaurantAwardSnapshot(generatedAt: .now, cities: matchesByCity)
        try RestaurantAwardSnapshot.encoder.encode(snapshot).write(to: output, options: .atomic)
        print("AWARD_SNAPSHOT_FILE \(output.path(percentEncoded: false))")
    }
}
