import CoreLocation
import Foundation
import Synchronization
import Testing
@testable import Tourism_Beats

/// A city's weather is kept until WeatherKit says it expires, shared between
/// everything asking at once, and given a time limit.
@MainActor
struct CityWeatherStoreTests {
    private static let clear = WeatherDisplayInfo(condition: "Clear", iconName: "sun.max.fill", temperatureCelsius: "24 °C", temperatureFahrenheit: "75 °F")
    private static let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func aReadingIsThereAtOnceUntilItExpiresAndNotAfter() async throws {
        let clock = Mutex(Self.start)
        let weather = StubWeather(reading: WeatherReading(info: Self.clear, expiresAt: Self.start.addingTimeInterval(300)))
        let store = CityWeatherStore(fetcher: weather, now: { clock.withLock { $0 } })

        #expect(store.current(for: "medellin") == nil)
        _ = try await store.load(cityID: "medellin", latitude: 6.24, longitude: -75.58)

        clock.withLock { $0 = Self.start.addingTimeInterval(299) }
        #expect(store.current(for: "medellin") == Self.clear)
        clock.withLock { $0 = Self.start.addingTimeInterval(300) }
        #expect(store.current(for: "medellin") == nil, "An expired reading is never shown")
        #expect(await weather.calls == 1)
    }

    @Test func aPrefetchAndTheCardShareOneRequest() async throws {
        let weather = StubWeather(reading: WeatherReading(info: Self.clear, expiresAt: .distantFuture), delay: .milliseconds(100))
        let store = CityWeatherStore(fetcher: weather)

        store.prefetch(cityID: "kyoto", latitude: 35.0, longitude: 135.7)
        async let first = store.load(cityID: "kyoto", latitude: 35.0, longitude: 135.7)
        async let second = store.load(cityID: "kyoto", latitude: 35.0, longitude: 135.7)

        #expect(try await [first, second] == [Self.clear, Self.clear])
        #expect(await weather.calls == 1)
        store.prefetch(cityID: "kyoto", latitude: 35.0, longitude: 135.7)
        #expect(await weather.calls == 1, "A city with a valid reading isn't asked for again")
    }

    @Test func aSlowRequestTimesOut() async {
        let weather = StubWeather(reading: WeatherReading(info: Self.clear, expiresAt: .distantFuture), delay: .seconds(30))
        let store = CityWeatherStore(fetcher: weather, limit: .milliseconds(200))
        let clock = ContinuousClock()

        let started = clock.now
        await #expect(throws: WeatherLoadError.timedOut) {
            try await store.load(cityID: "lima", latitude: -12.0, longitude: -77.0)
        }
        // Far short of the 30 second answer, with room for a busy Mac.
        #expect(clock.now - started < .seconds(10))
    }

    @Test func aFailureIsAskedAgainNextTime() async throws {
        let weather = StubWeather(reading: nil)
        let store = CityWeatherStore(fetcher: weather)

        await #expect(throws: WeatherLoadError.unavailable) {
            try await store.load(cityID: "hanoi", latitude: 21.0, longitude: 105.8)
        }
        await weather.answer(with: WeatherReading(info: Self.clear, expiresAt: .distantFuture))
        #expect(try await store.load(cityID: "hanoi", latitude: 21.0, longitude: 105.8) == Self.clear)
        #expect(await weather.calls == 2)
    }

    @Test func aCitySeenMinutesAgoOpensWithItsWeather() async throws {
        let store = CityWeatherStore(fetcher: StubWeather(reading: WeatherReading(info: Self.clear, expiresAt: .distantFuture)))
        let city = Self.city
        _ = try await store.load(cityID: city.id, latitude: city.coordinate.latitude, longitude: city.coordinate.longitude)

        #expect(WeatherViewModel(city: city, store: store).state == .loaded(Self.clear))
    }

    @Test func theCardCanTryAgainAfterAFailure() async {
        let weather = StubWeather(reading: nil)
        let model = WeatherViewModel(city: Self.city, store: CityWeatherStore(fetcher: weather))
        #expect(model.state == .loading)

        await model.load()
        #expect(model.state == .failed(.unavailable))

        await weather.answer(with: WeatherReading(info: Self.clear, expiresAt: .distantFuture))
        await model.retry()
        #expect(model.state == .loaded(Self.clear))
    }

    private static let city = CityModel(
        id: "Medellin-CO",
        name: "Medellin",
        country: CountryModel(name: "Colombia", code: "CO", flag: "🇨🇴"),
        imageURL: URL(string: "https://example.com/medellin.jpg")!,
        coordinate: CLLocationCoordinate2D(latitude: 6.24, longitude: -75.58),
        timeZoneIdentifier: "America/Bogota"
    )
}

/// Stands in for WeatherKit, counting requests.
private actor StubWeather: CurrentWeatherFetching {
    private var reading: WeatherReading?
    private let delay: Duration
    private(set) var calls = 0

    init(reading: WeatherReading?, delay: Duration = .zero) {
        self.reading = reading
        self.delay = delay
    }

    func answer(with reading: WeatherReading) {
        self.reading = reading
    }

    func currentWeather(latitude _: Double, longitude _: Double) async throws -> WeatherReading {
        self.calls += 1
        if self.delay > .zero { try await Task.sleep(for: self.delay) }
        guard let reading else { throw URLError(.notConnectedToInternet) }
        return reading
    }
}
