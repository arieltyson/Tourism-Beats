import CoreLocation
import Foundation
import OSLog
@preconcurrency import WeatherKit

// MARK: - WeatherDisplayInfo

struct WeatherDisplayInfo: Sendable, Hashable {
    let condition: String
    let iconName: String
    let temperatureCelsius: String
    let temperatureFahrenheit: String
}

/// A city's current conditions and when WeatherKit says they stop being valid.
struct WeatherReading: Sendable, Hashable {
    let info: WeatherDisplayInfo
    let expiresAt: Date
}

// MARK: - WeatherLoadError

enum WeatherLoadError: Error, Equatable {
    /// WeatherKit didn't answer within ``CityWeatherStore/requestLimit``.
    case timedOut
    /// WeatherKit answered with an error, such as when the device is offline.
    case unavailable
}

// MARK: - CurrentWeatherFetching

/// Where a city's current conditions come from, so tests can stand in for
/// WeatherKit, which needs the network and counts against a monthly quota.
protocol CurrentWeatherFetching: Sendable {
    func currentWeather(latitude: Double, longitude: Double) async throws -> WeatherReading
}

// MARK: - WeatherKitCurrentWeather

/// Asks WeatherKit for current conditions only. The card shows nothing else,
/// and asking for every forecast, as the app first did, made each request
/// larger and slower (see `docs/engineering/weather-latency-research.md`).
struct WeatherKitCurrentWeather: CurrentWeatherFetching {
    func currentWeather(latitude: Double, longitude: Double) async throws -> WeatherReading {
        let current = try await WeatherService.shared.weather(
            for: CLLocation(latitude: latitude, longitude: longitude),
            including: .current
        )
        return WeatherReading(
            info: Self.displayInfo(for: current),
            expiresAt: current.metadata.expirationDate
        )
    }

    static func displayInfo(for current: CurrentWeather) -> WeatherDisplayInfo {
        WeatherDisplayInfo(
            condition: current.condition.description,
            iconName: self.iconName(for: current.condition),
            temperatureCelsius: self.rounded(current.temperature, in: .celsius),
            temperatureFahrenheit: self.rounded(current.temperature, in: .fahrenheit)
        )
    }

    private static func rounded(_ temperature: Measurement<UnitTemperature>, in unit: UnitTemperature) -> String {
        // Made for each reading, because a formatter isn't safe to share
        // across threads and a reading arrives at most once a minute.
        let formatter = MeasurementFormatter()
        formatter.locale = .current
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        return formatter.string(from: Measurement(value: temperature.converted(to: unit).value.rounded(), unit: unit))
    }

    static func iconName(for condition: WeatherCondition) -> String {
        switch condition {
        case .clear: "sun.max.fill"
        case .mostlyClear, .mostlyCloudy, .partlyCloudy: "cloud.sun.fill"
        case .cloudy: "cloud.fill"
        case .foggy: "cloud.fog.fill"
        case .haze: "sun.haze.fill"
        case .drizzle, .rain: "cloud.rain.fill"
        case .thunderstorms: "cloud.bolt.fill"
        case .freezingRain, .hail, .sleet, .snow: "snow"
        case .blizzard, .blowingSnow: "wind.snow"
        case .blowingDust: "sun.dust.fill"
        case .breezy, .windy: "wind"
        case .hot: "sun.max.fill"
        case .flurries, .sunFlurries: "cloud.snow.fill"
        case .frigid: "thermometer.snowflake"
        case .heavyRain: "cloud.heavyrain.fill"
        case .hurricane, .tropicalStorm: "hurricane"
        case .isolatedThunderstorms, .scatteredThunderstorms:
            "cloud.sun.bolt.fill"
        case .smoky: "smoke.fill"
        default: "cloud"
        }
    }
}

// MARK: - CityWeatherStore

/// Each city's current conditions, kept until WeatherKit says they expire and
/// no longer, as Apple's terms allow data to be kept only "on a temporary and
/// limited basis".
///
/// A reading that is still valid is there synchronously, so a card drawn for
/// a city seen in the last few minutes shows its weather on its first frame.
/// Everything that asks for the same city at once, such as a prefetch when the
/// city is chosen and the card itself, shares one request.
@MainActor
final class CityWeatherStore {
    static let shared = CityWeatherStore()
    /// Past this, the card says the weather couldn't load and offers to try
    /// again, well past the few seconds the research gives a spinner.
    static let requestLimit: Duration = .seconds(10)

    private let fetcher: CurrentWeatherFetching
    private let now: @Sendable () -> Date
    private let limit: Duration
    private var readings: [String: WeatherReading] = [:]
    private var requests: [String: Task<Result<WeatherReading, WeatherLoadError>, Never>] = [:]
    private var attributionRequest: Task<WeatherAttribution?, Never>?
    /// The credit once it has loaded, so a card that starts with its weather
    /// starts with its credit too.
    private(set) var knownAttribution: WeatherAttribution?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats", category: "Weather")

    init(
        fetcher: CurrentWeatherFetching = WeatherKitCurrentWeather(),
        now: @escaping @Sendable () -> Date = { .now },
        limit: Duration = CityWeatherStore.requestLimit
    ) {
        self.fetcher = fetcher
        self.now = now
        self.limit = limit
    }

    /// The city's weather if a reading is still valid, without waiting.
    func current(for cityID: String) -> WeatherDisplayInfo? {
        guard let reading = self.readings[cityID] else { return nil }
        guard reading.expiresAt > self.now() else {
            self.readings[cityID] = nil
            return nil
        }
        return reading.info
    }

    /// The city's weather, from a valid reading or a request shared with
    /// anything else asking for it.
    func load(cityID: String, latitude: Double, longitude: Double) async throws(WeatherLoadError) -> WeatherDisplayInfo {
        if let info = self.current(for: cityID) { return info }
        return try await self.request(cityID: cityID, latitude: latitude, longitude: longitude).value.get().info
    }

    /// Starts the city's weather without waiting for it, so it's ready, or
    /// nearly, when the city's card appears.
    func prefetch(_ city: CityModel) {
        self.prefetch(cityID: city.id, latitude: city.coordinate.latitude, longitude: city.coordinate.longitude)
    }

    func prefetch(cityID: String, latitude: Double, longitude: Double) {
        guard self.current(for: cityID) == nil else { return }
        _ = self.request(cityID: cityID, latitude: latitude, longitude: longitude)
    }

    /// The Apple Weather mark and legal link, which every weather card must
    /// show. They're the same for every city, so they're asked for once.
    func attribution() async -> WeatherAttribution? {
        if let attributionRequest { return await attributionRequest.value }
        let request = Task<WeatherAttribution?, Never> { try? await WeatherService.shared.attribution }
        self.attributionRequest = request
        let attribution = await request.value
        // A failure is asked again next time rather than remembered.
        if attribution == nil { self.attributionRequest = nil }
        self.knownAttribution = attribution
        return attribution
    }

    private func request(
        cityID: String,
        latitude: Double,
        longitude: Double
    ) -> Task<Result<WeatherReading, WeatherLoadError>, Never> {
        if let request = self.requests[cityID] { return request }
        let fetcher = self.fetcher
        let limit = self.limit
        let logger = self.logger
        let request = Task<Result<WeatherReading, WeatherLoadError>, Never> {
            // WeatherKit runs in a task of its own, so the time limit holds
            // even if WeatherKit is slow to notice it was cancelled, and a card
            // that goes away doesn't cancel a request the next visit wants.
            let fetch = Task<Result<WeatherReading, WeatherLoadError>, Never> {
                do {
                    return try await .success(fetcher.currentWeather(latitude: latitude, longitude: longitude))
                } catch {
                    logger.error("WeatherKit failed: \(error.localizedDescription, privacy: .public)")
                    return .failure(.unavailable)
                }
            }
            let result = await fetch.value(within: limit) ?? .failure(.timedOut)
            if case let .success(reading) = result {
                self.readings[cityID] = reading
            }
            self.requests[cityID] = nil
            return result
        }
        self.requests[cityID] = request
        return request
    }
}
