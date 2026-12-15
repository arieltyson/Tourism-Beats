import Foundation
import OSLog

// MARK: - CityRestaurantService

typealias RestaurantModels = CityRestaurantAPIModels

// MARK: - CityRestaurantService

actor CityRestaurantService: CityRestaurantProviding {
    static let shared = CityRestaurantService()
    private static let cacheVersion = "v13"
    /// The City tab shows the top six, but trip planning needs enough distinct
    /// restaurants to suggest a different meal for each day of a longer trip.
    private static let rankedRestaurantLimit = 18

    let session: URLSession
    let overpassClient: OverpassClient
    let cuisineClassifier: any RestaurantCuisineClassifying
    let dishSuggester: any SignatureDishSuggesting
    let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "CityRestaurantService"
    )
    private let cacheLifetime: TimeInterval = 60 * 60 * 24 * 3
    /// A guide built without some enrichment is refetched soon, so the full
    /// ranking replaces it once the slow sources recover.
    private let partialCacheLifetime: TimeInterval = 60 * 30
    /// How long enrichment may hold a guide once Apple Maps has answered.
    private static let enrichmentGrace: Duration = .seconds(3)
    /// Longer than Overpass's own time budget, so a primary source is never cut short.
    private static let primarySourceWait: Duration = .seconds(20)
    /// How long a guide waits for on-device cuisine labels and best dishes
    /// for someone who asks for them, after which the guide is given as it
    /// is. The labels took 3 to 5.4 seconds on an iPhone 15 Pro Max.
    private static let labellingLimit: Duration = .seconds(12)

    private var memoryCache: [String: RestaurantModels.CachedPayload] = [:]
    /// Network fetches already underway, so a prefetch and the screen that
    /// needs the result share one fetch instead of running the pipeline twice.
    private var inFlightFetches: [String: Task<[CityRestaurant], Never>] = [:]
    /// On-device labelling underway, which a page waits on to fill in the
    /// cuisines and dishes after showing the list.
    private var labelling: [String: Task<[CityRestaurant], Never>] = [:]

    let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    init(
        session: URLSession = .shared,
        cuisineClassifier: any RestaurantCuisineClassifying = OnDeviceRestaurantCuisineClassifier(),
        dishSuggester: any SignatureDishSuggesting = OnDeviceSignatureDishSuggester()
    ) {
        self.session = session
        self.overpassClient = OverpassClient(session: session)
        self.cuisineClassifier = cuisineClassifier
        self.dishSuggester = dishSuggester
    }

    func restaurants(for city: CityModel) async -> [CityRestaurant] {
        let key = Self.cacheKey(for: city)

        let diskURL = self.diskCacheURL(for: city)
        let saved = self.memoryCache[key] ?? self.loadFromDisk(at: diskURL)
        let freshness = saved.map(self.freshness(of:)) ?? .expired
        if let saved { self.memoryCache[key] = saved }

        switch freshness {
        case .fresh:
            return saved?.restaurants ?? []
        case .stale:
            // Shown at once, while a fresh guide is built for the next visit.
            _ = self.fetch(for: city, key: key, diskURL: diskURL)
            return saved?.restaurants ?? []
        case .expired:
            return await self.fetch(for: city, key: key, diskURL: diskURL).value
        }
    }

    /// The fetch for this city, joining one already underway so a prefetch,
    /// a background refresh and the screen share a single build.
    private func fetch(for city: CityModel, key: String, diskURL: URL) -> Task<[CityRestaurant], Never> {
        if let inFlightFetch = self.inFlightFetches[key] { return inFlightFetch }
        let fetch = Task {
            let restaurants = await self.fetchAndCacheRestaurants(for: city, key: key, diskURL: diskURL)
            self.inFlightFetches[key] = nil
            return restaurants
        }
        self.inFlightFetches[key] = fetch
        return fetch
    }

    private func fetchAndCacheRestaurants(
        for city: CityModel,
        key: String,
        diskURL: URL
    ) async -> [CityRestaurant] {
        do {
            let (restaurants, isPartial) = try await self.fetchRestaurants(for: city)
            let payload = RestaurantModels.CachedPayload(
                fetchedAt: .now,
                restaurants: restaurants,
                isPartial: isPartial
            )
            try? self.writeToDisk(payload, at: diskURL)
            self.memoryCache[key] = payload
            self.labelOnDevice(restaurants, in: city, key: key, diskURL: diskURL)
            return restaurants
        } catch {
            self.logger.error(
                "Restaurant fetch failed for \(city.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )

            if let stale = self.loadFromDisk(at: diskURL) {
                self.memoryCache[key] = stale
                return stale.restaurants
            }

            return []
        }
    }
}

// MARK: - On-Device Labels

extension CityRestaurantService {
    func labelledRestaurants(for city: CityModel) async -> [CityRestaurant] {
        let restaurants = await self.restaurants(for: city)
        guard let labelling = self.labelling[Self.cacheKey(for: city)] else { return restaurants }
        return await labelling.value(within: Self.labellingLimit) ?? restaurants
    }

    /// Fills in missing cuisines and the dishes guides single out in the
    /// background, so the guide shows as soon as it's ranked, and saves the
    /// labels once they arrive.
    private func labelOnDevice(
        _ restaurants: [CityRestaurant],
        in city: CityModel,
        key: String,
        diskURL: URL
    ) {
        guard RestaurantCuisineLabeler.hasUnlabelled(restaurants) || RestaurantDishLabeler.hasUnlabelled(restaurants)
        else { return }

        let classifier = self.cuisineClassifier
        let suggester = self.dishSuggester
        let labelled = Task {
            let withCuisines = await RestaurantCuisineLabeler.label(restaurants, in: city, using: classifier)
            return await RestaurantDishLabeler.label(withCuisines, using: suggester)
        }
        // A page that stops waiting cancels its wait, not the labelling.
        self.labelling[key] = Task { await labelled.value }
        Task {
            let restaurants = await labelled.value
            self.storeLateLabels(restaurants, key: key, diskURL: diskURL)
            self.labelling[key] = nil
        }
    }

    private func storeLateLabels(_ restaurants: [CityRestaurant], key: String, diskURL: URL) {
        guard let cached = self.memoryCache[key] else { return }

        let payload = RestaurantModels.CachedPayload(
            fetchedAt: cached.fetchedAt,
            restaurants: restaurants,
            isPartial: cached.isPartial
        )
        try? self.writeToDisk(payload, at: diskURL)
        self.memoryCache[key] = payload
    }
}

// MARK: - Fetch Pipeline

extension CityRestaurantService {
    private func fetchRestaurants(
        for city: CityModel
    ) async throws -> (restaurants: [CityRestaurant], isPartial: Bool) {
        // Every source starts at once. Apple Maps is the primary source and the
        // rest only enrich it, so once it answers they share a short grace
        // period instead of their full time budgets. Without Apple Maps,
        // Overpass becomes the primary source and is waited for in full.
        let overpassSearch = Task { await self.overpassCandidatesIfAvailable(for: city) }
        let awardSearch = Task { [session = self.session] in
            await CityRestaurantWikidataService.awards(for: city, session: session)
        }
        let guideSearch = Task { await CityRestaurantWikivoyageService.fetchEatListings(for: city) }
        let chainScan = Task { await self.detectChainsFromWiderScan(for: city) }

        // The awards name the best-known restaurants and their articles, so
        // those are read while the other sources load.
        let articleReading = Task { [session = self.session] in
            await RestaurantWikipediaService.articles(
                for: Self.pagesWorthReading(in: awardSearch.value ?? []),
                session: session
            )
        }

        let mapKitResults = await Self.multiQueryMapKitSearch(for: city)
        let wait = mapKitResults.isEmpty ? Self.primarySourceWait : Self.enrichmentGrace
        // Starred restaurants Apple Maps' ranking left out are looked up while
        // the slower sources finish.
        let starredLookup = Task { @MainActor in
            let missing = await CityRestaurantWikidataService.starredRestaurantsMissing(
                from: awardSearch.value ?? [],
                in: Self.mergeResults(mapKit: mapKitResults, overpass: [], cityName: city.name)
            )
            return await Self.starredCandidates(for: missing)
        }

        async let overpassResult = overpassSearch.value(within: wait)
        async let awardResult = awardSearch.value(within: wait)
        async let chainResult = chainScan.value(within: wait)
        async let guideResult = guideSearch.value(within: wait)
        let (overpass, awards, chains, guideListings) = await (overpassResult, awardResult, chainResult, guideResult)
        let isPartial = overpass == nil || awards == nil || awards == .some(nil) || chains == nil || guideListings ==
            nil

        let overpassCandidates = overpass ?? []
        var candidates: [CityRestaurantCandidate]

        if !mapKitResults.isEmpty {
            candidates = Self.mergeResults(
                mapKit: mapKitResults,
                overpass: overpassCandidates,
                cityName: city.name
            )
        } else if !overpassCandidates.isEmpty {
            self.logger.info(
                "MapKit unavailable, falling back to Overpass for \(city.name, privacy: .public)"
            )
            candidates = overpassCandidates.map { Self.candidate(from: $0) }
        } else {
            throw RestaurantModels.ServiceError.invalidResponse
        }

        let wikidataMatches = (awards ?? nil) ?? []
        if !wikidataMatches.isEmpty {
            candidates = CityRestaurantWikidataService.enrichCandidates(
                candidates,
                with: wikidataMatches
            )
            let lookedUp = await starredLookup.value(within: Self.enrichmentGrace) ?? []
            for missing in CityRestaurantWikidataService.starredRestaurantsMissing(
                from: wikidataMatches,
                in: candidates
            ) {
                let fromWikidata = Self.candidate(forStarred: missing, item: nil)
                candidates.append(lookedUp.first { $0.id == fromWikidata.id } ?? fromWikidata)
            }
        }

        candidates = CityRestaurantWikivoyageService.markRecommendations(
            in: candidates,
            from: guideListings ?? []
        )

        candidates = Self.tagDuplicateLocationCounts(candidates)

        let chainSignatures = chains ?? []
        if !chainSignatures.isEmpty {
            candidates = Self.applyChainSignatures(chainSignatures, to: candidates)
        }

        candidates = await self.withArticles(
            for: candidates,
            in: city,
            reading: articleReading,
            requested: Set(Self.pagesWorthReading(in: wikidataMatches))
        )
        let restaurants = CityRestaurantRanking.topRestaurants(
            from: candidates,
            for: city,
            limit: Self.rankedRestaurantLimit
        )
        return (restaurants, isPartial)
    }

    /// The candidates with Wikipedia articles for the restaurants that will
    /// be shown, and without any an article says has closed. Most articles
    /// have been read while the sources loaded, and any others are read now,
    /// both within one more grace period. Articles don't change a
    /// restaurant's score, so a first ranking says which are needed.
    private func withArticles(
        for candidates: [CityRestaurantCandidate],
        in city: CityModel,
        reading: Task<[WikipediaPage: RestaurantWikipediaService.Article], Never>,
        requested: Set<WikipediaPage>
    ) async -> [CityRestaurantCandidate] {
        let unread = CityRestaurantRanking.topRestaurants(
            from: candidates,
            for: city,
            limit: Self.rankedRestaurantLimit
        )
        .compactMap { restaurant in candidates.first { $0.id == restaurant.id }?.wikipediaPage }
        .filter { !requested.contains($0) }

        let session = self.session
        let readingRest = Task {
            unread.isEmpty ? [:] : await RestaurantWikipediaService.articles(for: unread, session: session)
        }
        async let early = reading.value(within: Self.enrichmentGrace)
        async let late = readingRest.value(within: Self.enrichmentGrace)
        let articles = await (early ?? [:]).merging(late ?? [:]) { first, _ in first }
        return RestaurantWikipediaService.applying(articles, to: candidates)
    }

    /// The articles of the city's most awarded restaurants, which are the
    /// ones a guide is most likely to show.
    static func pagesWorthReading(
        in matches: [RestaurantModels.WikidataRestaurantMatch]
    ) -> [WikipediaPage] {
        matches
            .filter { $0.wikipediaPage != nil }
            .sorted { ($0.michelinStars ?? 0, $0.awardCount) > ($1.michelinStars ?? 0, $1.awardCount) }
            .prefix(self.rankedRestaurantLimit)
            .compactMap(\.wikipediaPage)
    }

    private func overpassCandidatesIfAvailable(
        for city: CityModel
    ) async -> [RestaurantModels.OverpassRestaurant] {
        do {
            return try await self.fetchOverpassCandidates(for: city)
        } catch {
            self.logger.info(
                "Overpass enrichment unavailable: \(error.localizedDescription, privacy: .public)"
            )
            return []
        }
    }

    private func fetchOverpassCandidates(
        for city: CityModel
    ) async throws -> [RestaurantModels.OverpassRestaurant] {
        let searchRadii = [8_000, 14_000]
        var candidates: [RestaurantModels.OverpassRestaurant] = []

        for radius in searchRadii {
            candidates = try await self.overpassRestaurants(
                latitude: city.coordinate.latitude,
                longitude: city.coordinate.longitude,
                cityName: city.name,
                radius: radius
            )

            if candidates.count >= 18 {
                break
            }
        }

        return candidates
    }
}

// MARK: - Disk Cache

extension CityRestaurantService {
    private func freshness(of payload: RestaurantModels.CachedPayload) -> GuideFreshness {
        GuideFreshness(
            fetchedAt: payload.fetchedAt,
            lifetime: payload.isPartial == true ? self.partialCacheLifetime : self.cacheLifetime
        )
    }

    private func loadFromDisk(at url: URL) -> RestaurantModels.CachedPayload? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? self.decoder.decode(RestaurantModels.CachedPayload.self, from: data)
    }

    private func writeToDisk(
        _ payload: RestaurantModels.CachedPayload,
        at url: URL
    ) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try self.encoder.encode(payload)
        try data.write(to: url, options: [.atomic])
    }

    private func diskCacheURL(for city: CityModel) -> URL {
        URL.cachesDirectory
            .appending(path: "CityRestaurants", directoryHint: .isDirectory)
            .appending(path: "\(Self.cacheKey(for: city)).json", directoryHint: .notDirectory)
    }

    private static func cacheKey(for city: CityModel) -> String {
        let normalizedCityIdentifier = city.id
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .joined(separator: "_")

        return "\(Self.cacheVersion)_\(normalizedCityIdentifier)"
    }
}
