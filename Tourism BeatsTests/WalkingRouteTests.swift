import CoreLocation
import Foundation
import Testing
@testable import Tourism_Beats

// MARK: - WalkingRouteDataTests

/// The bundled routes: one for every Walker's Paradise city, each walkable in
/// half an hour, with its stops on the route in order.
struct WalkingRouteDataTests {
    private static let records: [WalkingRoute.Record] = {
        guard let url = Bundle.main.url(forResource: "walking_routes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([WalkingRoute.Record].self, from: data)
        else { return [] }
        return records
    }()

    @Test func everyCityWithAWalkScoreOf90OrMoreHasARoute() async throws {
        let url = try #require(Bundle.main.url(forResource: "walkability_data", withExtension: "json"))
        let scores = try JSONDecoder().decode([WalkabilityModel].self, from: Data(contentsOf: url))
        let paradise = scores.filter { $0.walkScore >= WalkingRouteDirectory.minimumWalkScore }
        #expect(!paradise.isEmpty)

        for city in paradise {
            let route = await WalkingRouteDirectory.bundled.route(
                city: city.city,
                administrativeArea: city.administrativeArea,
                countryCode: city.countryCode
            )
            #expect(route != nil, "\(city.city) has no walking route")
        }
    }

    @Test func everyRouteTakesThirtyMinutesOrLess() throws {
        #expect(!Self.records.isEmpty)
        for record in Self.records {
            let route = try WalkingRoute(record: record)
            // 30 minutes at 1.25 m/s, the low end of normal adult walking speed.
            #expect(route.distanceMeters <= 2_250, "\(record.city) is \(route.distanceMeters) m")
            #expect(route.minutes <= 30)
            #expect(route.path.length <= 2_250, "\(record.city)'s drawn route is \(route.path.length) m")
        }
    }

    @Test func stopsSitOnTheRouteInWalkingOrder() throws {
        for record in Self.records {
            let route = try WalkingRoute(record: record)
            #expect(route.stops.count >= 2)
            #expect(
                route.stops.first?.point.distance(to: route.path[0]) ?? .infinity < 5,
                "\(record.city) starts away from stop 1"
            )
            #expect(
                route.stops.last?.point.distance(to: route.path[route.path.count - 1]) ?? .infinity < 5,
                "\(record.city) ends away from its last stop"
            )

            var reachedSoFar = 0.0
            for stop in route.stops {
                let along = try #require(
                    route.path.distanceAlong(to: stop.point, from: reachedSoFar),
                    "\(record.city): \(stop.name) is off the route"
                )
                #expect(along >= reachedSoFar)
                reachedSoFar = along
            }
        }
    }

    @Test func everyRouteNamesTheStreetsItFollows() throws {
        for record in Self.records {
            let route = try WalkingRoute(record: record)
            #expect(!route.streetNames.isEmpty, "\(record.city) names no streets")
            #expect(!route.streets.isEmpty)
        }
    }
}

// MARK: - WalkingRouteDecodingTests

struct WalkingRouteDecodingTests {
    /// Google's own worked example of the format.
    @Test func decodesTheEncodedPolylineFormat() throws {
        let points = try #require(Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@"))

        #expect(points == [
            GeoPoint(latitude: 38.5, longitude: -120.2),
            GeoPoint(latitude: 40.7, longitude: -120.95),
            GeoPoint(latitude: 43.252, longitude: -126.453)
        ])
    }

    @Test func aLineCutShortIsRejected() {
        #expect(Polyline.decode("_p~iF~ps|U_ulL") == nil)
        #expect(Polyline.decode("_p~iF~ps|") == nil)
    }

    @Test func aDamagedRouteShowsNoRoute() async {
        let damaged = Self.record(path: "_p~iF~ps|")
        #expect(throws: WalkingRoute.DecodingFailure.malformedLine) { try WalkingRoute(record: damaged) }

        let directory = WalkingRouteDirectory(records: [damaged])
        #expect(await directory.route(city: "Testville", administrativeArea: nil, countryCode: "TT") == nil)
    }

    @Test func aRouteIsFoundWhateverTheAccents() async {
        let directory = WalkingRouteDirectory(records: [Self.record(path: "_p~iF~ps|U_ulLnnqC")])

        #expect(await directory.route(city: "testville", administrativeArea: nil, countryCode: "tt") != nil)
        #expect(await directory.route(city: "Téstville", administrativeArea: "Somewhere", countryCode: "TT") != nil)
        #expect(await directory.route(city: "Elsewhere", administrativeArea: nil, countryCode: "TT") == nil)
    }

    static func record(path: String) -> WalkingRoute.Record {
        let json = """
        {"city":"Testville","countryCode":"TT","area":"Old Town","distanceMeters":900,"minutes":10,
         "stops":[{"name":"A","point":[38.5,-120.2]},{"name":"B","point":[40.7,-120.95]}],
         "path":"\(path)","streetNames":[],"streets":[],"water":[]}
        """
        // swiftlint:disable:next force_try
        return try! JSONDecoder().decode(WalkingRoute.Record.self, from: Data(json.utf8))
    }
}

// MARK: - WalkingRouteLayoutTests

/// The map fits the route to the space, points the arrows the way to walk,
/// and never lets a street name cover a stop, the route or another name.
struct WalkingRouteLayoutTests {
    private static let metrics = WalkingRouteLayout.Metrics(
        padding: 36, stopDiameter: 24, routeWidth: 8, arrowSpacing: 64, labelGap: 4
    )
    private static let rect = CGRect(x: 0, y: 0, width: 360, height: 420)

    private static func routes() throws -> [WalkingRoute] {
        let url = try #require(Bundle.main.url(forResource: "walking_routes", withExtension: "json"))
        return try JSONDecoder().decode([WalkingRoute.Record].self, from: Data(contentsOf: url)).map {
            try WalkingRoute(record: $0)
        }
    }

    /// About the size of 11-point semibold text.
    private static func measure(_ text: String) -> CGSize {
        CGSize(width: CGFloat(text.count) * 6.2, height: 13)
    }

    @Test func theRouteFillsTheMapInsideItsPadding() throws {
        for route in try Self.routes() {
            let layout = WalkingRouteLayout(route: route, in: Self.rect, metrics: Self.metrics, measure: Self.measure)
            let inner = Self.rect.insetBy(dx: Self.metrics.padding - 0.5, dy: Self.metrics.padding - 0.5)

            #expect(layout.path.allSatisfy(inner.contains), "\(route.area) spills past the padding")
            let xs = layout.path.map(\.x)
            let ys = layout.path.map(\.y)
            let usesWidth = (xs.max()! - xs.min()!) >= inner.width - 2
            let usesHeight = (ys.max()! - ys.min()!) >= inner.height - 2
            #expect(usesWidth || usesHeight, "\(route.area) doesn't fill the map")
        }
    }

    @Test func arrowsPointTheWayToWalkAndStayClearOfStops() throws {
        for route in try Self.routes() {
            let layout = WalkingRouteLayout(route: route, in: Self.rect, metrics: Self.metrics, measure: Self.measure)
            #expect(!layout.arrows.isEmpty)

            for arrow in layout.arrows {
                for stop in layout.stops {
                    #expect(hypot(stop.x - arrow.position.x, stop.y - arrow.position.y) > Self.metrics
                        .stopDiameter - 0.01
                    )
                }
            }
            let distances = layout.arrows.map(\.distance)
            #expect(distances == distances.sorted(), "\(route.area)'s arrows are out of order")
        }
    }

    @Test func streetNamesNeverOverlapAndReadUpright() throws {
        for route in try Self.routes() {
            let layout = WalkingRouteLayout(route: route, in: Self.rect, metrics: Self.metrics, measure: Self.measure)
            let boxes = layout.labels.map { WalkingRouteLayout.Outline.box(
                center: $0.center,
                size: $0.size,
                angle: $0.angle
            ) }

            for (index, box) in boxes.enumerated() {
                let label = layout.labels[index]
                #expect(abs(label.angle) <= .pi / 2 + 0.001, "\(label.text) reads upside down")
                #expect(box.corners.allSatisfy(Self.rect.contains), "\(label.text) runs off the map")
                for other in boxes[(index + 1)...] {
                    #expect(!box.intersects(other), "\(label.text) overlaps another name")
                }
                for stop in layout.stops {
                    let marker = WalkingRouteLayout.Outline.box(
                        center: stop,
                        size: CGSize(width: 24, height: 24),
                        angle: 0
                    )
                    #expect(!box.intersects(marker), "\(label.text) covers a stop")
                }
                for (start, end) in zip(layout.path, layout.path.dropFirst()) {
                    #expect(!box.intersects(.segment(start, end)), "\(label.text) covers the route")
                }
            }
        }
    }

    @Test func everyRouteNamesAStreetOnAPhoneSizedMap() throws {
        let routes = try Self.routes()
        let named = routes.filter {
            !WalkingRouteLayout(route: $0, in: Self.rect, metrics: Self.metrics, measure: Self.measure).labels.isEmpty
        }
        #expect(
            named.count == routes.count,
            "Unnamed: \(Set(routes.map(\.area)).subtracting(named.map(\.area)).sorted())"
        )
    }

    @Test func theRouteIsDrawnUpToHowFarItHasBeenWalked() throws {
        let route = try #require(Self.routes().first)
        let layout = WalkingRouteLayout(route: route, in: Self.rect, metrics: Self.metrics, measure: Self.measure)

        #expect(layout.path(upTo: layout.pathLength) == layout.path)
        let half = layout.path(upTo: layout.pathLength / 2)
        let halfLength = zip(half, half.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        #expect(abs(halfLength - layout.pathLength / 2) < 0.5)
        #expect(layout.stopDistances == layout.stopDistances.sorted())
        #expect(layout.stopDistances.first ?? 1 < 1)
        #expect(abs((layout.stopDistances.last ?? 0) - layout.pathLength) < 1)
    }
}

// MARK: - WalkingRouteSheetTests

struct WalkingRouteSheetTests {
    @Test func theSummaryGivesDistanceAndTimeInTheRegionsUnits() throws {
        let route = try WalkingRoute(record: WalkingRouteDecodingTests.record(path: "_p~iF~ps|U_ulLnnqC"))
        // Formatters put no-break spaces between a number and its unit.
        func summary(_ locale: String) -> String {
            WalkingRouteSheet.summary(for: route, locale: Locale(identifier: locale))
                .replacing("\u{00A0}", with: " ")
                .replacing("\u{202F}", with: " ")
        }

        #expect(summary("fr_FR") == "0,9 km · 10 min")
        #expect(summary("en_US") == "0.6 mi · 10 min")
    }

    @Test(arguments: [
        (CGSize(width: 370, height: 300), CGSize(width: 370, height: 300)),
        (CGSize(width: 370, height: 700), CGSize(width: 370, height: 462.5)),
        (CGSize(width: 700, height: 300), CGSize(width: 375, height: 300))
    ])
    func theMapKeepsAShapeItsStreetsCanFill(space: CGSize, expected: CGSize) {
        let size = WalkingRouteSheet.mapSize(fitting: space)

        #expect(abs(size.width - expected.width) < 0.01 && abs(size.height - expected.height) < 0.01)
        #expect(size.width <= space.width && size.height <= space.height)
    }
}

// MARK: - WalkingRouteLoadingTests

/// Only a Walker's Paradise gets a route, and it arrives with the scores.
@MainActor
struct WalkingRouteLoadingTests {
    @Test func aCityScoring90OrMoreGetsItsRoute() async {
        let routes = RecordingRoutes()
        let viewModel = WalkabilityViewModel(
            city: TripPlanningFixtures.portOfSpain,
            service: FixedScores(walkScore: 92),
            routes: routes
        )

        await viewModel.load()

        #expect(viewModel.walkingRoute?.area == "Old Town")
        #expect(await routes.requests == ["Port of Spain|TT"])
    }

    @Test func aCityScoringUnder90GetsNoRouteAndIsNeverLookedUp() async {
        let routes = RecordingRoutes()
        let viewModel = WalkabilityViewModel(
            city: TripPlanningFixtures.portOfSpain,
            service: FixedScores(walkScore: 89),
            routes: routes
        )

        await viewModel.load()

        #expect(viewModel.walkability?.walkScore == 89)
        #expect(viewModel.walkingRoute == nil)
        #expect(await routes.requests.isEmpty)
    }
}

// MARK: - FixedScores

private struct FixedScores: WalkabilityProtocol {
    let walkScore: Int

    func fetchWalkability(
        city: String,
        administrativeArea: String?,
        countryCode: String
    ) async throws -> WalkabilityModel {
        WalkabilityModel(
            city: city,
            administrativeArea: administrativeArea,
            countryCode: countryCode,
            walkScore: self.walkScore,
            transitScore: 80
        )
    }
}

// MARK: - RecordingRoutes

private actor RecordingRoutes: WalkingRouteProviding {
    private(set) var requests: [String] = []

    func route(city: String, administrativeArea _: String?, countryCode: String) async -> WalkingRoute? {
        self.requests.append("\(city)|\(countryCode)")
        return try? WalkingRoute(record: WalkingRouteDecodingTests.record(path: "_p~iF~ps|U_ulLnnqC"))
    }
}

// MARK: - Helpers

private extension GeoPoint {
    func distance(to other: GeoPoint) -> Double {
        CLLocation(latitude: self.latitude, longitude: self.longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

private extension [GeoPoint] {
    var length: Double {
        zip(self, self.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    /// How far along the line, after `start` metres, it passes within 25 m
    /// of `point`, or nil if it never does.
    func distanceAlong(to point: GeoPoint, from start: Double) -> Double? {
        var travelled = 0.0
        for (a, b) in zip(self, self.dropFirst()) {
            let length = a.distance(to: b)
            defer { travelled += length }
            guard travelled + length >= start else { continue }
            let steps = Swift.max(1, Int(length / 5))
            for step in 0 ... steps {
                let t = Double(step) / Double(steps)
                let sample = GeoPoint(
                    latitude: a.latitude + (b.latitude - a.latitude) * t,
                    longitude: a.longitude + (b.longitude - a.longitude) * t
                )
                let along = travelled + length * t
                if along >= start - 1, sample.distance(to: point) <= 25 {
                    return along
                }
            }
        }
        return nil
    }
}
