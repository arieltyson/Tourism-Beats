import CoreLocation
import Foundation
import Synchronization
import Testing
@testable import Tourism_Beats

// MARK: - RestaurantExpertRecognitionTests

/// A city's list of top restaurants includes its Michelin-starred ones, most
/// stars first, even when Apple Maps' popularity ranking leaves them out.
struct RestaurantExpertRecognitionTests {
    private static let napa = CityModel(
        id: "napa-us",
        name: "Napa",
        country: CountryModel(name: "United States", code: "US", flag: "🇺🇸"),
        imageURL: URL(string: "https://example.com/napa.jpg")!,
        coordinate: CLLocationCoordinate2D(latitude: 38.2975, longitude: -122.2869),
        timeZoneIdentifier: "America/Los_Angeles"
    )

    private static func candidate(_ name: String, consensus: Double, stars: Int? = nil) -> CityRestaurantCandidate {
        var candidate = CityRestaurantCandidate(
            id: name, name: name, cuisine: nil, address: nil, hours: nil, phoneNumber: nil, websiteURL: nil,
            sourceURL: nil, sourceName: "Apple Maps", latitude: 38.30, longitude: -122.29,
            wheelchairAccessibility: .unknown, offersVegetarianOptions: false, offersVeganOptions: false,
            hasOutdoorSeating: false, acceptsReservations: false, isNotable: false, brand: nil, popularityRank: 1
        )
        candidate.appleMapsConsensus = consensus
        candidate.michelinStars = stars
        candidate.isMichelinRecognized = stars != nil
        return candidate
    }

    @Test func michelinStarsOutrankPopularityAndEachOther() {
        let ranked = CityRestaurantRanking.topRestaurants(
            from: [
                Self.candidate("Gott's Roadside", consensus: 1.0),
                Self.candidate("La Toque", consensus: 0.1, stars: 1),
                Self.candidate("The French Laundry", consensus: 0, stars: 3)
            ],
            for: Self.napa,
            limit: 3
        )

        #expect(ranked.map(\.name) == ["The French Laundry", "La Toque", "Gott's Roadside"])
    }

    @Test func starsTakeAtMostHalfTheFirstPage() {
        let candidates = (1 ... 5).map { Self.candidate("Starred \($0)", consensus: 0.1, stars: 3) }
            + (1 ... 5).map { Self.candidate("Popular \($0)", consensus: 1.0 - Double($0) / 10) }

        let ranked = CityRestaurantRanking.topRestaurants(from: candidates, for: Self.napa, limit: 10).map(\.name)

        #expect(ranked.prefix(6).count(where: { $0.hasPrefix("Starred") }) == 3)
        #expect(ranked.prefix(3).allSatisfy { $0.hasPrefix("Starred") })
        #expect(ranked.count == 10)
    }

    @Test func aStarredRestaurantApppleMapsMissedIsAdded() {
        let frenchLaundry = CityRestaurantAPIModels.WikidataRestaurantMatch(
            name: "The French Laundry", latitude: 38.4044, longitude: -122.3650, awardCount: 1,
            isMichelinRecognized: true, awardNames: ["Michelin star"], michelinStars: 3,
            wikipediaPage: WikipediaPage(title: "The French Laundry")
        )
        let bistro = CityRestaurantAPIModels.WikidataRestaurantMatch(
            name: "Gott's Roadside", latitude: 38.30, longitude: -122.29, awardCount: 0, isMichelinRecognized: false
        )

        let missing = CityRestaurantWikidataService.starredRestaurantsMissing(
            from: [frenchLaundry, bistro],
            in: [Self.candidate("Gott's Roadside", consensus: 1.0)]
        )

        #expect(missing.map(\.name) == ["The French Laundry"])
    }

    @Test func aClosedRestaurantIsRecognisedFromItsArticle() throws {
        let closed = try #require(RestaurantWikipediaService.article(
            from: "Grace was a restaurant in the West Loop neighborhood in Chicago. It closed in 2017.",
            url: nil
        ))
        let open = try #require(RestaurantWikipediaService.article(
            from: "Alinea is a restaurant in Chicago, owned by chef Grant Achatz.",
            url: nil
        ))

        #expect(closed.isClosed)
        #expect(!open.isClosed)
    }

    @Test func pronunciationGuidesAndDisambiguationsAreLeftOut() {
        #expect(RestaurantWikipediaService.withoutGlosses(
            "La Tour d'Argent (French pronunciation: [la tuʁ daʁʒɑ̃], lit. 'The Silver Tower') is a historic restaurant."
        ) == "La Tour d'Argent is a historic restaurant.")
        #expect(CityRestaurantWikidataService.withoutDisambiguation("AOC (restaurant)") == "AOC")
    }

    @Test func articlesInAnotherLanguageAreTranslatedInOneBatchPerLanguage() async throws {
        let calls = Mutex<[String: Int]>([:])
        let texts: [WikipediaPage: RestaurantWikipediaService.PageText] = [
            WikipediaPage(title: "鮨さいとう", language: "ja"): .init(extract: "鮨さいとうは寿司店。", url: nil),
            WikipediaPage(title: "かんだ", language: "ja"): .init(extract: "かんだは日本料理店。", url: nil),
            WikipediaPage(title: "Central", language: "es"): .init(extract: "Central es un restaurante.", url: nil),
            WikipediaPage(title: "Noma"): .init(extract: "Noma is a restaurant in Copenhagen.", url: nil)
        ]

        let articles = await RestaurantWikipediaService.articles(from: texts) { batch, language in
            calls.withLock { $0[language, default: 0] += 1 }
            return batch.map { "Translated from \(language): \($0.count) characters." }
        }

        #expect(calls.withLock { $0 } == ["ja": 1, "es": 1])
        #expect(articles.count == 4)
        #expect(articles[WikipediaPage(title: "Central", language: "es")]?.lead.hasPrefix("Translated from es") == true)
        #expect(articles[WikipediaPage(title: "Noma")]?.lead == "Noma is a restaurant in Copenhagen.")
    }

    @Test func anArticleInAnotherLanguageIsCutToItsOpeningBeforeTranslation() {
        let text = "すきやばし次郎（すきやばしじろう）は、東京都中央区銀座にある寿司店。店主は小野二郎。三つ星を獲得した。四文目。\n== 歴史 ==\n長い歴史。"

        #expect(RestaurantWikipediaService.opening(of: text)
            == "すきやばし次郎は、東京都中央区銀座にある寿司店。 店主は小野二郎。 三つ星を獲得した。"
        )
    }

    @Test func aClosedRestaurantIsLeftOutAndAnOpenOneQuoted() throws {
        let grace = WikipediaPage(title: "Grace (restaurant)")
        let alinea = WikipediaPage(title: "Alinea (restaurant)")
        var closed = Self.candidate("Grace", consensus: 0.5)
        closed.wikipediaPage = grace
        var open = Self.candidate("Alinea", consensus: 0.5)
        open.wikipediaPage = alinea
        let articles = try [
            grace: #require(RestaurantWikipediaService.article(from: "Grace was a restaurant in Chicago.", url: nil)),
            alinea: #require(RestaurantWikipediaService.article(
                from: "Alinea is a restaurant owned by chef Grant Achatz.",
                url: nil
            ))
        ]

        let applied = RestaurantWikipediaService.applying(articles, to: [closed, open])

        #expect(applied.map(\.name) == ["Alinea"])
        #expect(applied.first?.wikipediaLead == "Alinea is a restaurant owned by chef Grant Achatz.")
    }

    @Test func theMostStarredRestaurantsArticlesAreReadFirst() {
        func match(_ name: String, stars: Int?, awards: Int = 1, page: Bool = true) -> CityRestaurantAPIModels
            .WikidataRestaurantMatch
        {
            var match = CityRestaurantAPIModels.WikidataRestaurantMatch(
                name: name, latitude: 0, longitude: 0, awardCount: awards, isMichelinRecognized: stars != nil,
                michelinStars: stars
            )
            match.wikipediaPage = page ? WikipediaPage(title: name) : nil
            return match
        }
        let matches = [
            match("One", stars: 1),
            match("None", stars: nil, awards: 0),
            match("Three", stars: 3),
            match("Hidden", stars: 3, page: false)
        ]
            + (1 ... 20).map { match("Extra \($0)", stars: nil, awards: 0) }

        let pages = CityRestaurantService.pagesWorthReading(in: matches).map(\.title)

        #expect(pages.prefix(3) == ["Three", "One", "None"])
        #expect(pages.count == 18)
        #expect(!pages.contains("Hidden"))
    }

    @Test func aStarredRestaurantNotLookedUpComesFromWikidata() {
        var match = CityRestaurantAPIModels.WikidataRestaurantMatch(
            name: "Arpège", latitude: 48.856, longitude: 2.317, awardCount: 1, isMichelinRecognized: true,
            michelinStars: 3
        )
        match.wikipediaPage = WikipediaPage(title: "Arpège")

        let candidate = CityRestaurantService.candidate(forStarred: match, item: nil)

        #expect(candidate.name == "Arpège")
        #expect(candidate.sourceName == "Wikidata")
        #expect(candidate.michelinStars == 3)
        #expect(candidate.wikipediaPage == WikipediaPage(title: "Arpège"))
    }

    @Test func savedAwardsAreUsedForTwoWeeks() throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "awards-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "paris.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let saved = Date(timeIntervalSince1970: 1_000_000)
        let starred = CityRestaurantAPIModels.WikidataRestaurantMatch(
            name: "Arpège", latitude: 48.856, longitude: 2.317, awardCount: 1, isMichelinRecognized: true,
            michelinStars: 3
        )

        CityRestaurantWikidataService.save([starred], at: file, now: saved)

        #expect(CityRestaurantWikidataService
            .savedAwards(at: file, now: saved.addingTimeInterval(60 * 60 * 24 * 13)) == [starred]
        )
        #expect(CityRestaurantWikidataService
            .savedAwards(at: file, now: saved.addingTimeInterval(60 * 60 * 24 * 15)) == nil
        )
    }

    @Test func readsTheArticleAndItsLanguageFromItsAddress() {
        #expect(WikipediaPage(url: "https://en.wikipedia.org/wiki/The_French_Laundry")
            == WikipediaPage(title: "The French Laundry")
        )
        #expect(WikipediaPage(url: "https://en.wikipedia.org/wiki/Caf%C3%A9_de_Flore")?.title == "Café de Flore")
        #expect(
            WikipediaPage(
                url: "https://ja.wikipedia.org/wiki/%E3%81%99%E3%81%8D%E3%82%84%E3%81%B0%E3%81%97%E6%AC%A1%E9%83%8E"
            )
                == WikipediaPage(title: "すきやばし次郎", language: "ja")
        )
        #expect(WikipediaPage(url: "https://ja.wikivoyage.org/wiki/Tokyo") == nil)
    }
}
