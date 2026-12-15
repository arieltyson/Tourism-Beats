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
    /// before showing without them; any that arrive later are saved for the
    /// next visit.
    private static let cuisineLabellingGrace: Duration = .seconds(6)

    private var memoryCache: [String: RestaurantModels.CachedPayload] = [:]
    /// Network fetches already underway, so a prefetch and the screen that
    /// needs the result share one fetch instead of running the pipeline twice.
    private var inFlightFetches: [String: Task<[CityRestaurant], Never>] = [:]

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
            let (rankedRestaurants, isPartial) = try await self.fetchRestaurants(for: city)
            let restaurants = await self.labelOnDevice(rankedRestaurants, in: city, key: key, diskURL: diskURL)
            let payload = RestaurantModels.CachedPayload(
                fetchedAt: .now,
                restaurants: restaurants,
                isPartial: isPartial
            )
            try? self.writeToDisk(payload, at: diskURL)
            self.memoryCache[key] = payload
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
    /// Fills in missing cuisines and the dishes guides single out, waiting
    /// briefly for the on-device model. When it needs longer, the guide is
    /// returned as it is and the labels are saved to the cache once they
    /// arrive.
    private func labelOnDevice(
        _ restaurants: [CityRestaurant],
        in city: CityModel,
        key: String,
        diskURL: URL
    ) async -> [CityRestaurant] {
        guard RestaurantCuisineLabeler.hasUnlabelled(restaurants) || RestaurantDishLabeler.hasUnlabelled(restaurants)
        else { return restaurants }

        let classifier = self.cuisineClassifier
        let suggester = self.dishSuggester
        let labelling = Task {
            let withCuisines = await RestaurantCuisineLabeler.label(restaurants, in: city, using: classifier)
            return await RestaurantDishLabeler.label(withCuisines, using: suggester)
        }
        // Waiting through a second task lets the deadline give up on the wait
        // without cancelling the labelling itself.
        let wait = Task { await labelling.value }

        if let labelled = await wait.value(within: Self.cuisineLabellingGrace) {
            return labelled
        }

        Task {
            let labelled = await labelling.value
            self.storeLateLabels(labelled, key: key, diskURL: diskURL)
        }
        return restaurants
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

        let mapKitResults = await Self.multiQueryMapKitSearch(for: city)
        let wait = mapKitResults.isEmpty ? Self.primarySourceWait : Self.enrichmentGrace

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
            for missing in CityRestaurantWikidataService.starredRestaurantsMissing(
                from: wikidataMatches,
                in: candidates
            ) {
                await candidates.append(Self.candidate(forStarred: missing))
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

        candidates = await self.withArticles(for: candidates, in: city)
        let restaurants = CityRestaurantRanking.topRestaurants(
            from: candidates,
            for: city,
            limit: Self.rankedRestaurantLimit
        )
        return (restaurants, isPartial)
    }

    /// The candidates with Wikipedia articles read for the restaurants that
    /// will be shown, in their order, and without any an article says has
    /// closed. Articles don't change a restaurant's score, so a first ranking
    /// says which to read.
    private func withArticles(
        for candidates: [CityRestaurantCandidate],
        in city: CityModel
    ) async -> [CityRestaurantCandidate] {
        let shownFirst = CityRestaurantRanking.topRestaurants(
            from: candidates,
            for: city,
            limit: Self.rankedRestaurantLimit
        )
        .compactMap { restaurant in candidates.first { $0.id == restaurant.id } }
        guard shownFirst.contains(where: { $0.wikipediaPage != nil }) else { return candidates }

        let session = self.session
        let reading = Task { await RestaurantWikipediaService.enrich(shownFirst, session: session) }
        guard let read = await reading.value(within: Self.enrichmentGrace) else { return candidates }

        let readByID = Dictionary(read.map { ($0.id, $0) }) { first, _ in first }
        return candidates
            .map { readByID[$0.id] ?? $0 }
            .filter { !$0.isClosed }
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
