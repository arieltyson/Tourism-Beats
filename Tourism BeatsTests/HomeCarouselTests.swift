import CoreLocation
import Foundation
import Testing
@testable import Tourism_Beats

// MARK: - HomeCarouselTests

@MainActor
struct HomeCarouselTests {
    @Test func theDeckShowsEveryCityOnceBeforeAnyRepeat() {
        let cities = Self.cities(count: 40)
        var deck = HomeCityDeck(cities: cities)
        var generator = SeededGenerator(seed: 7)

        let firstRound = deck.deal(cities.count, using: &generator)

        #expect(Set(firstRound.map(\.id)) == Set(cities.map(\.id)))
    }

    @Test func aNewShuffleNeverRepeatsTheCityJustShown() {
        let cities = Self.cities(count: 3)

        for seed in 0 ..< 200 {
            var deck = HomeCityDeck(cities: cities)
            var generator = SeededGenerator(seed: UInt64(seed))
            let run = deck.deal(30, using: &generator)

            for (previous, next) in zip(run, run.dropFirst()) {
                #expect(previous.id != next.id)
            }
        }
    }

    @Test func anEmptyDeckDealsNothing() {
        var deck = HomeCityDeck(cities: [])

        #expect(deck.deal(5).isEmpty)
    }

    @Test func theCarouselOpensWithCitiesDealtOnBothSides() {
        let viewModel = HomeViewModel()
        viewModel.load(cities: Self.cities(count: 50))

        let positions = viewModel.citiesByPosition.keys
        #expect(positions.min() == -HomeViewModel.dealtRadius)
        #expect(positions.max() == HomeViewModel.dealtRadius)
        #expect(viewModel.featuredCityCount == 50)
    }

    @Test func swipingEitherWayKeepsDealingNewCities() {
        let viewModel = HomeViewModel()
        viewModel.load(cities: Self.cities(count: 100))

        viewModel.dealCities(around: -20)
        viewModel.dealCities(around: 20)

        let positions = viewModel.citiesByPosition.keys
        #expect(positions.min() == -20 - HomeViewModel.dealtRadius)
        #expect(positions.max() == 20 + HomeViewModel.dealtRadius)
        #expect(Set(positions).count == viewModel.citiesByPosition.count)

        let cities = viewModel.citiesByPosition.values.map(\.id)
        #expect(Set(cities).count == cities.count, "No city repeats before the deck runs out")
    }

    @Test func theCityThatComesToRestHasItsWeatherFetched() {
        let viewModel = HomeViewModel()
        var fetched: [String] = []
        viewModel.prefetchWeather = { fetched.append($0.id) }
        viewModel.load(cities: Self.cities(count: 50))

        viewModel.cityCameToRest(at: 3)

        #expect(fetched == [viewModel.citiesByPosition[3]?.id].compactMap(\.self))
        #expect(fetched.count == 1, "Only the resting city, not its neighbours")
    }

    @Test func visibleCardsSpanTheCentreAndItsNeighbours() {
        let viewModel = HomeViewModel()
        viewModel.load(cities: Self.cities(count: 50))

        let resting = viewModel.visibleItems(around: 0).map(\.id)
        let moving = viewModel.visibleItems(around: 0.5).map(\.id)

        #expect(resting == Array(-HomeViewModel.visibleRadius ... HomeViewModel.visibleRadius))
        // Between two cards, the one leaving and the one arriving are both drawn.
        #expect(moving == Array(-HomeViewModel.visibleRadius ... HomeViewModel.visibleRadius + 1))
    }

    @Test func citiesThatOptOutAreNotFeatured() {
        let viewModel = HomeViewModel()
        let hidden = Self.city(index: 0, featured: false)
        viewModel.load(cities: [hidden] + Self.cities(count: 3, startingAt: 1))

        #expect(!viewModel.citiesByPosition.values.contains { $0.id == hidden.id })
    }

    // MARK: Fixtures

    @Test func aCardsClockShowsTheTimeInItsCity() {
        let viewModel = HomeViewModel()
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let tokyo = Self.city(index: 0, timeZoneIdentifier: "Asia/Tokyo")
        let expected = date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, timeZone: tokyo.timeZone)
        )

        #expect(viewModel.localTime(for: tokyo, at: date) == expected)
    }

    @Test func aCardsClockMovesOnWithTheMinute() {
        let viewModel = HomeViewModel()
        let city = Self.city(index: 0)
        let start = Date(timeIntervalSinceReferenceDate: 0)

        let first = viewModel.localTime(for: city, at: start)
        let laterThatMinute = viewModel.localTime(for: city, at: start.addingTimeInterval(59))
        let nextMinute = viewModel.localTime(for: city, at: start.addingTimeInterval(60))

        #expect(first == laterThatMinute)
        #expect(first != nextMinute)
    }

    private static func cities(count: Int, startingAt start: Int = 0) -> [CityModel] {
        (start ..< start + count).map { self.city(index: $0) }
    }

    private static func city(
        index: Int,
        featured: Bool? = nil,
        timeZoneIdentifier: String = "UTC"
    ) -> CityModel {
        CityModel(
            id: "city-\(index)",
            name: "City \(index)",
            country: CountryModel(name: "Country", code: "CC", flag: "🏳️"),
            imageURL: URL(string: "https://example.com/\(index).jpg")!,
            coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            timeZoneIdentifier: timeZoneIdentifier,
            featuredHeroEligibleOverride: featured
        )
    }
}

// MARK: - SeededGenerator

/// A small deterministic generator (SplitMix64) so shuffles repeat in tests.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        self.state &+= 0x9E37_79B9_7F4A_7C15
        var value = self.state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
