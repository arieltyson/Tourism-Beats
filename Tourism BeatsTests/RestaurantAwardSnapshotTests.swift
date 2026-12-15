import Foundation
import Testing
@testable import Tourism_Beats

// MARK: - RestaurantAwardSnapshotTests

@MainActor
struct RestaurantAwardSnapshotTests {
    private static let arpege = CityRestaurantAPIModels.WikidataRestaurantMatch(
        name: "Arpège", latitude: 48.856, longitude: 2.317, awardCount: 1, isMichelinRecognized: true, michelinStars: 3
    )

    /// A session whose every request fails, so a test sees at once whether
    /// the app would have waited on Wikidata.
    private static let offline: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FailingURLProtocol.self]
        return URLSession(configuration: configuration)
    }()

    private static func emptyFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "awards-\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
    }

    private static func paris() throws -> CityModel {
        try #require(try DataService().loadCities().first { $0.name == "Paris" && $0.country.code == "FR" })
    }

    @Test func theShippedAwardsAreUsedWithoutWaitingForWikidata() async throws {
        let paris = try Self.paris()
        let now = Date()
        let snapshot = RestaurantAwardSnapshot(generatedAt: now, cities: [paris.id: [Self.arpege]])

        let awards = await CityRestaurantWikidataService.awards(
            for: paris, session: Self.offline, directory: Self.emptyFolder(), snapshot: snapshot, now: now
        )

        #expect(awards == [Self.arpege])
    }

    @Test func aCityTheSnapshotMissesAsksWikidata() async throws {
        let paris = try Self.paris()
        let snapshot = RestaurantAwardSnapshot(generatedAt: .now, cities: [:])

        let awards = await CityRestaurantWikidataService.awards(
            for: paris, session: Self.offline, directory: Self.emptyFolder(), snapshot: snapshot
        )

        // Wikidata couldn't answer, which the guide treats as missing awards.
        #expect(awards == nil)
    }

    @Test func theShippedSnapshotCoversEveryCity() throws {
        let snapshot = RestaurantAwardSnapshot.bundled
        let cities = try DataService().loadCities()

        #expect(snapshot.cities.count == cities.count)
        #expect(cities.allSatisfy { snapshot.matches(for: $0) != nil })
        #expect(snapshot.cities.values.joined().allSatisfy(RestaurantAwardSnapshot.worthKeeping))
    }

    @Test func onlyMatchesWithAnAwardOrAnArticleAreKept() {
        let plain = CityRestaurantAPIModels.WikidataRestaurantMatch(
            name: "Chez Nous", latitude: 0, longitude: 0, awardCount: 0, isMichelinRecognized: false
        )
        var described = plain
        described.wikipediaPage = WikipediaPage(title: "Chez Nous")

        #expect(RestaurantAwardSnapshot.worthKeeping(Self.arpege))
        #expect(RestaurantAwardSnapshot.worthKeeping(described))
        #expect(!RestaurantAwardSnapshot.worthKeeping(plain))
    }
}

// MARK: - FailingURLProtocol

private final class FailingURLProtocol: URLProtocol {
    override static func canInit(with _: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        self.client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}
