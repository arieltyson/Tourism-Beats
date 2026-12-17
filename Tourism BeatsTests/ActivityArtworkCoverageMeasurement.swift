import Foundation
import Testing
@testable import Tourism_Beats

/// Measures how many activity cards show a photo, with the app's own activity
/// pipeline, so a change to where photos come from can be judged by numbers.
/// It runs only when `Scripts/measure_activity_artwork.sh` asks for it,
/// because it fetches live guides for a sample of cities. Saved guides are
/// removed first, so every city is built from the sources as a first visit
/// would build it. The sources answer differently from one run to the next,
/// so each line says whether the guide was complete, and runs are compared
/// on the cities that were complete in both.
@MainActor
struct ActivityArtworkCoverageMeasurement {
    private nonisolated static let isRequested = ProcessInfo.processInfo.environment["MEASURE_ACTIVITY_ARTWORK"] == "1"
    /// The grid fills the screen, which fits ten cards on an iPhone 17 Pro.
    private static let visibleCardCount = 10
    private static let sampleSize = 30

    @Test(.enabled(if: Self.isRequested))
    func measure() async throws {
        var cards = 0
        var photos = 0
        var placed = 0

        for city in try Self.sample() {
            let (guide, complete) = await Self.firstVisitGuide(for: city)
            let visible = guide.prefix(Self.visibleCardCount)
            let cityPhotos = visible.count { $0.imageURL != nil }
            let cityPlaced = visible.count { $0.latitude != nil && $0.longitude != nil }
            cards += visible.count
            photos += cityPhotos
            placed += cityPlaced
            print("ARTWORK_CITY \(city.id) complete=\(complete) cards=\(visible.count) photos=\(cityPhotos) placed=\(cityPlaced)")
            // Overpass allows each client a couple of queries at a time and
            // asks clients to space them out, so cities are measured apart.
            try await Task.sleep(for: .seconds(5))
        }

        #expect(cards > 0, "No city returned any activities, so the sources may be unreachable")
        print("ARTWORK_TOTAL cards=\(cards) photos=\(photos) placed=\(placed)")
    }

    /// The guide a first visit builds, tried again when Overpass was too slow
    /// and the guide came back partial, because which places make the list
    /// depends on it, and a comparison between runs needs the same places.
    private static func firstVisitGuide(for city: CityModel) async -> (guide: [CityActivity], complete: Bool) {
        let folder = URL.cachesDirectory.appending(path: "CityActivities", directoryHint: .isDirectory)
        var guide: [CityActivity] = []
        for attempt in 0 ..< 3 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(15)) }
            try? FileManager.default.removeItem(at: folder)
            guide = await CityActivityService().activities(for: city)
            let saved = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.first
            let payload = saved.flatMap { try? Data(contentsOf: $0) }.flatMap {
                try? Self.decoder.decode(Models.CachedPayload.self, from: $0)
            }
            if let payload, payload.isPartial != true, !guide.isEmpty { return (guide, true) }
        }
        return (guide, false)
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// Thirty cities spread evenly through the catalogue by identifier, plus
    /// Zermatt, whose blank cards started this work, so the sample stays the
    /// same from one run to the next.
    private static func sample() throws -> [CityModel] {
        let cities = try DataService().loadCities().sorted { $0.id < $1.id }
        let step = max(cities.count / Self.sampleSize, 1)
        var sample = Array(stride(from: 0, to: cities.count, by: step).prefix(Self.sampleSize).map { cities[$0] })
        if let zermatt = cities.first(where: { $0.name == "Zermatt" }), !sample.contains(zermatt) {
            sample[sample.count - 1] = zermatt
        }
        return sample
    }
}
