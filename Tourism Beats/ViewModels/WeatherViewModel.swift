import CoreLocation
import Foundation
import OSLog

@MainActor
@Observable
final class WeatherViewModel {
    private(set) var weatherInfo: WeatherDisplayInfo?
    private(set) var isLoading = true
    private(set) var errorMessage: String?

    @ObservationIgnored private let cityID: String
    @ObservationIgnored private let coordinate: CLLocationCoordinate2D
    @ObservationIgnored private let fetcher = WeatherFetcherService()
    /// When the card was made, so the log can say how long the weather took
    /// to reach it, which is the wait a person sees.
    @ObservationIgnored private let createdAt = ContinuousClock.now
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "Weather"
    )

    /// Creating the model does no work; the view loads it when it appears,
    /// so rebuilding the view never starts another request.
    init(cityID: String, coordinate: CLLocationCoordinate2D) {
        self.cityID = cityID
        self.coordinate = coordinate
    }

    /// Loads the weather once; later calls keep what's already shown.
    func load() async {
        guard self.weatherInfo == nil else { return }
        self.isLoading = true
        self.errorMessage = nil
        let requested = ContinuousClock.now
        do {
            self.weatherInfo = try await self.fetcher.fetchWeather(at: self.coordinate)
            // Notice rather than info, so the system keeps it for measurement.
            self.logger.notice(
                "Weather shown city=\(self.cityID, privacy: .public) since_card_ms=\(Self.milliseconds(since: self.createdAt)) request_ms=\(Self.milliseconds(since: requested))"
            )
        } catch is CancellationError {
            // The page went away mid-load; the next appearance tries again.
        } catch {
            self.errorMessage = "Weather unavailable."
        }
        self.isLoading = false
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = ContinuousClock.now - start
        return Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
    }
}
