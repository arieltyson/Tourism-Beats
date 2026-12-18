import CoreGraphics
import Foundation

// MARK: - HomeViewModel

/// Feeds the home carousel an endless run of featured cities in both
/// directions, dealt from a shuffled deck of every eligible city so each
/// swipe, left or right, brings somewhere new.
///
/// Cards are numbered by position, negative to the left of the first one, and
/// dealt only as a swipe nears them, so there is no first or last card.
@MainActor @Observable
final class HomeViewModel {
    /// How many cards either side of the centre are drawn.
    static let visibleRadius = 2
    /// How many cards either side of the centre are kept dealt, a little past
    /// the visible ones so a fast swipe never reaches an empty slot.
    static let dealtRadius = 6

    private(set) var citiesByPosition: [Int: CityModel] = [:]
    private(set) var isLoaded = false

    /// How many cards either side of the centre have their photos loaded
    /// ahead of time, so a swipe reveals a photo rather than a placeholder.
    static let prefetchRadius = visibleRadius + 1

    private var deck = HomeCityDeck(cities: [])
    /// Starts loading photos for cards about to appear.
    @ObservationIgnored var prefetchImages: @Sendable ([URL]) -> Void = { ImagePipeline.shared.prefetch($0) }
    /// Starts the weather for the city a person may be about to open.
    @ObservationIgnored var prefetchWeather: @MainActor (CityModel) -> Void = { CityWeatherStore.shared.prefetch($0) }
    /// How long a card stays centred before its weather is fetched, so a
    /// swipe through the carousel doesn't ask for every city it passes.
    static let weatherPrefetchDelay: Duration = .milliseconds(600)
    private var lowestDealtPosition = 0
    private var highestDealtPosition = -1

    /// Each card's clock text for `localTimesMinute`, so a drag, which draws
    /// every card on every frame, formats each city's time once a minute.
    @ObservationIgnored private var localTimes: [CityModel.ID: String] = [:]
    @ObservationIgnored private var localTimesMinute: Date?

    /// The length of the minute a card's clock shows.
    private static let secondsPerMinute: TimeInterval = 60

    /// How many different cities the carousel can show.
    var featuredCityCount: Int { self.deck.cityCount }

    func loadCities(using dataService: DataService = DataService()) {
        guard !self.isLoaded else { return }
        guard let cities = try? dataService.loadCities() else { return }
        self.load(cities: cities)
    }

    func load(cities: [CityModel]) {
        let featuredPool = cities.filter(\.isEligibleForFeaturedHeroCarousel)
        self.deck = HomeCityDeck(cities: featuredPool.isEmpty ? cities : featuredPool)
        self.citiesByPosition = [:]
        self.lowestDealtPosition = 0
        self.highestDealtPosition = -1
        self.dealCities(around: 0)
        self.isLoaded = !self.citiesByPosition.isEmpty
    }

    /// Deals cities for every position within reach of `position`, on
    /// whichever side the carousel is heading.
    func dealCities(around position: Int) {
        let highest = position + Self.dealtRadius
        if highest > self.highestDealtPosition {
            let cities = self.deck.deal(highest - self.highestDealtPosition)
            for (offset, city) in cities.enumerated() {
                self.citiesByPosition[self.highestDealtPosition + 1 + offset] = city
            }
            self.highestDealtPosition = highest
        }

        let lowest = position - Self.dealtRadius
        if lowest < self.lowestDealtPosition {
            let cities = self.deck.deal(self.lowestDealtPosition - lowest)
            for (offset, city) in cities.enumerated() {
                self.citiesByPosition[self.lowestDealtPosition - 1 - offset] = city
            }
            self.lowestDealtPosition = lowest
        }

        let nearby = (position - Self.prefetchRadius ... position + Self.prefetchRadius)
            .compactMap { self.citiesByPosition[$0]?.imageURL }
        self.prefetchImages(nearby)
    }

    /// Starts the weather for the card resting at `position`, which is the
    /// city a tap opens, and at launch also signs WeatherKit in, the slowest
    /// part of the first city's weather (see
    /// `docs/engineering/weather-latency-research.md`).
    func cityCameToRest(at position: Int) {
        guard let city = self.citiesByPosition[position] else { return }
        self.prefetchWeather(city)
    }

    /// The cards to draw for a carousel resting or moving at `position`,
    /// where a whole number is a card in the centre.
    func visibleItems(around position: CGFloat) -> [HomeCarouselItem] {
        let low = Int((position - CGFloat(Self.visibleRadius)).rounded(.down))
        let high = Int((position + CGFloat(Self.visibleRadius)).rounded(.up))
        return (low ... high).compactMap { index in
            self.citiesByPosition[index].map { HomeCarouselItem(id: index, city: $0) }
        }
    }

    /// The time in `city` at `date`, in the reader's own clock style.
    func localTime(for city: CityModel, at date: Date = .now) -> String {
        let minute = Self.minute(containing: date)
        if minute != self.localTimesMinute {
            self.localTimes.removeAll(keepingCapacity: true)
            self.localTimesMinute = minute
        }
        if let time = self.localTimes[city.id] {
            return time
        }
        let time = date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, timeZone: city.timeZone)
        )
        self.localTimes[city.id] = time
        return time
    }

    /// The start of the minute holding `date`. Every time zone is offset by
    /// whole minutes, so one minute begins at the same instant everywhere.
    private static func minute(containing date: Date) -> Date {
        let seconds = date.timeIntervalSinceReferenceDate
        return Date(
            timeIntervalSinceReferenceDate: (seconds / Self.secondsPerMinute).rounded(.down) * Self.secondsPerMinute
        )
    }
}
