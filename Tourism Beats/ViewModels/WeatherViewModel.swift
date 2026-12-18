import Foundation
import OSLog

@MainActor
@Observable
final class WeatherViewModel {
    enum State: Equatable {
        case loading
        case loaded(WeatherDisplayInfo)
        case failed(WeatherLoadError)
    }

    private(set) var state: State

    @ObservationIgnored private let cityID: String
    @ObservationIgnored private let latitude: Double
    @ObservationIgnored private let longitude: Double
    @ObservationIgnored private let store: CityWeatherStore
    /// When the card was made, so the log can say how long the weather took
    /// to reach it, which is the wait a person sees.
    @ObservationIgnored private let createdAt = ContinuousClock.now
    @ObservationIgnored private var reportedReadyAtOnce = false
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "Weather"
    )

    /// A city seen in the last few minutes starts with its weather, so its
    /// card is filled on its first frame. Creating the model starts no
    /// request; the view loads it when it appears.
    init(city: CityModel, store: CityWeatherStore = .shared) {
        self.cityID = city.id
        self.latitude = city.coordinate.latitude
        self.longitude = city.coordinate.longitude
        self.store = store
        self.state = store.current(for: city.id).map(State.loaded) ?? .loading
    }

    /// Loads the weather unless it's already shown.
    func load() async {
        guard case .loading = self.state else {
            if !self.reportedReadyAtOnce, case .loaded = self.state {
                self.reportedReadyAtOnce = true
                self.logger.notice("Weather shown city=\(self.cityID, privacy: .public) since_card_ms=0 request_ms=0")
                WeatherTimingRecord.append("Weather shown city=\(self.cityID) since_card_ms=0 request_ms=0")
            }
            return
        }
        let requested = ContinuousClock.now
        do {
            let info = try await self.store.load(cityID: self.cityID, latitude: self.latitude, longitude: self.longitude)
            self.state = .loaded(info)
            let timing = "city=\(self.cityID) since_card_ms=\(Self.milliseconds(since: self.createdAt)) request_ms=\(Self.milliseconds(since: requested))"
            // Notice rather than info, so the system keeps it for measurement.
            self.logger.notice("Weather shown \(timing, privacy: .public)")
            WeatherTimingRecord.append("Weather shown \(timing)")
        } catch {
            self.state = .failed(error)
            self.logger.error("Weather failed city=\(self.cityID, privacy: .public) reason=\(String(describing: error), privacy: .public)")
        }
    }

    /// Asks again after a failure, from the card's Try Again button.
    func retry() async {
        guard case .failed = self.state else { return }
        self.state = .loading
        await self.load()
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = ContinuousClock.now - start
        return Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
    }
}
