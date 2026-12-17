import Foundation
import Synchronization
import Testing
@testable import Tourism_Beats

/// Geotagged Wikimedia Commons photos for places no source sent a photo for.
struct CommonsPhotoTests {
    private static let chapel = CityActivity.stub(id: "chapel", name: "Kapelle Riffelberg")

    private static func geosearch(_ files: [(title: String, dist: Double)]) -> String {
        let results = files.enumerated().map { index, file in
            #"{"pageid":\#(index),"ns":6,"title":"\#(file.title)","lat":45.98,"lon":7.77,"dist":\#(file.dist)}"#
        }
        return #"{"query":{"geosearch":["# + results.joined(separator: ",") + "]}}"
    }

    @Test func findsTheClosestPhotoWhoseNameNamesThePlace() async {
        let session = StubURLProtocol.session { request in
            #expect(request.url?.host() == "commons.wikimedia.org")
            #expect(request.url?.query()?.contains("gsnamespace=6") == true)
            #expect(request.value(forHTTPHeaderField: "User-Agent")?.contains("github.com/arieltyson/Tourism-Beats") == true)
            return .json(Self.geosearch([
                ("File:Zermatt panorama.jpg", 20),
                ("File:Kapelle Riffelberg im Winter.jpg", 90),
                ("File:Kapelle Riffelberg 2019.jpg", 60)
            ]))
        }

        let result = await CityActivityService(session: session).resolveCommonsPhotos(for: [Self.chapel])

        #expect(result.first?.imageURL?.absoluteString
            == "https://commons.wikimedia.org/wiki/Special:FilePath/Kapelle_Riffelberg_2019.jpg?width=1280")
    }

    @Test func leavesThePlaceWithoutAPhotoWhenNothingNearbyNamesIt() async {
        let session = StubURLProtocol.session { _ in
            .json(Self.geosearch([
                ("File:Riffelberg Hotel.jpg", 30),
                ("File:Kapelle Riffelberg Karte.png", 40)
            ]))
        }

        let result = await CityActivityService(session: session).resolveCommonsPhotos(for: [Self.chapel])

        #expect(result.first?.imageURL == nil)
    }

    @Test func givesUpOnASlowServerWithinTheTimeLimit() async {
        let session = StubURLProtocol.session { _ in
            .delayed(.seconds(30), then: Self.geosearch([("File:Kapelle Riffelberg.jpg", 10)]))
        }
        let clock = ContinuousClock()

        let started = clock.now
        let result = await CityActivityService(session: session).resolveCommonsPhotos(for: [Self.chapel])

        #expect(result.first?.imageURL == nil)
        #expect(clock.now - started < CityActivityService.commonsPhotoWait + .seconds(2))
    }

    @Test func keepsTheGuideAsItWasWhenTheSearchFails() async {
        let session = StubURLProtocol.session { _ in .failure(.notConnectedToInternet) }

        let result = await CityActivityService(session: session).resolveCommonsPhotos(for: [Self.chapel])

        #expect(result == [Self.chapel])
    }

    @Test func searchesOnlyForPlacesWithALocationAndNoPhoto() async {
        let requests = Mutex(0)
        let session = StubURLProtocol.session { _ in
            requests.withLock { $0 += 1 }
            return .json(Self.geosearch([]))
        }
        let photographed = CityActivity.stub(id: "photo", name: "Gornergrat", imageURL: URL(string: "https://example.com/g.jpg"))
        let unplaced = CityActivity.stub(id: "nowhere", name: "Night walk", latitude: nil, longitude: nil)

        _ = await CityActivityService(session: session).resolveCommonsPhotos(for: [photographed, unplaced, Self.chapel])

        #expect(requests.withLock { $0 } == 1)
    }

    @Test(arguments: [
        ("File:Riffelbergkapelle.jpg", "Kapelle Riffelberg", true),
        ("File:Église de Zermatt.JPG", "Eglise de Zermatt", true),
        ("File:Matterhorn from Zermatt.jpg", "Matterhorn Museum", false),
        ("File:Matterhorn Museum entrance.jpg", "Matterhorn Museum", true),
        ("File:Bahnhofstrasse Zermatt.jpg", "Bahnhofstrasse", true),
        ("File:Bahnhofstrasse plan.jpg", "Bahnhofstrasse", false),
        ("File:The and von.jpg", "The Von", false)
    ])
    func aFileCountsOnlyWhenItsNameNamesThePlace(title: String, place: String, matches: Bool) {
        #expect(CityActivityService.commonsFile(title, shows: place) == matches)
    }
}

extension CityActivity {
    static func stub(
        id: String,
        name: String,
        imageURL: URL? = nil,
        latitude: Double? = 45.9833,
        longitude: Double? = 7.7744
    ) -> CityActivity {
        CityActivity(
            id: id,
            name: name,
            summary: "A place in Zermatt.",
            category: "Landmark",
            kind: .see,
            imageURL: imageURL,
            officialURL: nil,
            sourceURL: nil,
            sourceName: "Wikivoyage",
            hours: nil,
            price: nil,
            address: nil,
            directions: nil,
            timingTip: nil,
            latitude: latitude,
            longitude: longitude,
            wikidataIdentifier: nil,
            sourcePageTitle: nil,
            sourceAnchor: nil
        )
    }
}
