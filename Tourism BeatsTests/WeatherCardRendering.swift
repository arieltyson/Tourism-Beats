import CoreLocation
import SwiftUI
import Testing
@testable import Tourism_Beats

/// Draws the weather card in its loading and failed states, which a real
/// visit rarely shows now that the weather usually arrives first, so they can
/// be looked at. It runs only when asked, and prints where each image is.
@MainActor
struct WeatherCardRendering {
    private nonisolated static let isRequested = ProcessInfo.processInfo.environment["RENDER_WEATHER_CARD"] == "1"

    @Test(.enabled(if: Self.isRequested), arguments: [ColorScheme.light, .dark], [DynamicTypeSize.large, .accessibility3])
    func render(scheme: ColorScheme, size: DynamicTypeSize) async throws {
        let city = CityModel(
            id: "Medellin-CO",
            name: "Medellin",
            country: CountryModel(name: "Colombia", code: "CO", flag: "🇨🇴"),
            imageURL: URL(string: "https://example.com/medellin.jpg")!,
            coordinate: CLLocationCoordinate2D(latitude: 6.24, longitude: -75.58),
            timeZoneIdentifier: "America/Bogota"
        )
        let states: [(String, CurrentWeatherFetching)] = [
            ("loading", Unanswered()),
            ("failed", Offline())
        ]
        for (name, fetcher) in states {
            let card = WeatherView(city: city, store: CityWeatherStore(fetcher: fetcher))
                .frame(width: size.isAccessibilitySize ? 350 : 170, height: size.isAccessibilitySize ? 300 : 200)
                .padding()
                .background(Color.indigo)
                .environment(\.colorScheme, scheme)
                .dynamicTypeSize(size)
            let host = UIHostingController(rootView: card)
            host.view.frame = CGRect(x: 0, y: 0, width: size.isAccessibilitySize ? 390 : 210, height: size.isAccessibilitySize ? 340 : 240)
            let window = UIWindow(frame: host.view.frame)
            window.rootViewController = host
            window.makeKeyAndVisible()
            // Long enough for a failure to show and for the loading card's
            // progress to appear after its one second wait.
            try await Task.sleep(for: .milliseconds(1400))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let file = FileManager.default.temporaryDirectory.appending(path: "weather-\(name)-\(scheme == .dark ? "dark" : "light")-\(size.isAccessibilitySize ? "large" : "default").png")
            try #require(image.pngData()).write(to: file)
            print("WEATHER_CARD_IMAGE \(file.path(percentEncoded: false))")
        }
    }
}

private struct Unanswered: CurrentWeatherFetching {
    func currentWeather(latitude _: Double, longitude _: Double) async throws -> WeatherReading {
        try await Task.sleep(for: .seconds(60))
        throw CancellationError()
    }
}

private struct Offline: CurrentWeatherFetching {
    func currentWeather(latitude _: Double, longitude _: Double) async throws -> WeatherReading {
        throw URLError(.notConnectedToInternet)
    }
}
