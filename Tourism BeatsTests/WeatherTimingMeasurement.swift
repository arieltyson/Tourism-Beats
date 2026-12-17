import CoreLocation
import Foundation
import Testing
@testable import Tourism_Beats
@preconcurrency import WeatherKit

/// Times how long WeatherKit takes to answer for a city, asking for every
/// forecast as the weather card first did and for current conditions only,
/// so a change to the card can be judged by numbers. It runs only when
/// `Scripts/measure_weather.sh` asks for it, because it calls WeatherKit for
/// real, which counts against the app's monthly quota.
///
/// Which request goes first alternates from city to city, so neither gains
/// from the other having warmed WeatherKit up, and an immediate repeat shows
/// whether WeatherKit keeps anything itself. Each city also reports how long
/// WeatherKit says its current conditions stay valid.
@MainActor
struct WeatherTimingMeasurement {
    private nonisolated static let isRequested = ProcessInfo.processInfo.environment["MEASURE_WEATHER"] == "1"
    private static let sampleSize = 20

    @Test(.enabled(if: Self.isRequested))
    func measure() async throws {
        let service = WeatherService.shared
        let clock = ContinuousClock()

        // The first call of a launch also signs WeatherKit in, which would
        // add to whichever city came first, so it's made and timed apart.
        let signInStart = clock.now
        _ = try await service.weather(for: CLLocation(latitude: 0, longitude: 0), including: .current)
        print("WEATHER_FIRST_CALL_MS \(Self.milliseconds(clock.now - signInStart))")

        for (index, city) in try Self.sample().enumerated() {
            let location = CLLocation(latitude: city.coordinate.latitude, longitude: city.coordinate.longitude)
            var everything: Duration = .zero
            var current: Duration = .zero
            var validFor: TimeInterval = 0

            func timeEverything() async throws {
                let start = clock.now
                _ = try await service.weather(for: location)
                everything = clock.now - start
            }
            func timeCurrent() async throws {
                let start = clock.now
                let reading = try await service.weather(for: location, including: .current)
                current = clock.now - start
                validFor = reading.metadata.expirationDate.timeIntervalSince(reading.metadata.date)
            }

            if index.isMultiple(of: 2) {
                try await timeEverything()
                try await timeCurrent()
            } else {
                try await timeCurrent()
                try await timeEverything()
            }
            let repeatStart = clock.now
            _ = try await service.weather(for: location, including: .current)
            let repeated = clock.now - repeatStart

            print("WEATHER_CITY everything_ms=\(Self.milliseconds(everything)) current_ms=\(Self.milliseconds(current)) repeat_ms=\(Self.milliseconds(repeated)) valid_s=\(Int(validFor)) city=\(city.id)")
        }
    }

    private static func milliseconds(_ duration: Duration) -> Int {
        Int(duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000)
    }

    /// Twenty cities spread evenly through the catalogue by identifier, so the
    /// sample is the same from one run to the next.
    private static func sample() throws -> [CityModel] {
        let cities = try DataService().loadCities().sorted { $0.id < $1.id }
        let step = max(cities.count / Self.sampleSize, 1)
        return Array(stride(from: 0, to: cities.count, by: step).prefix(Self.sampleSize).map { cities[$0] })
    }
}
