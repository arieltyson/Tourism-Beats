import MapKit
import Testing
@testable import Tourism_Beats

// MARK: - MapCameraTests

/// The map moves gently, and only when that tells the person something.
struct MapCameraTests {
    private static let tokyo = CLLocationCoordinate2D(latitude: 35.68, longitude: 139.69)

    private static func region(span: Double) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: .init(latitude: 20, longitude: 0),
            span: .init(latitudeDelta: span, longitudeDelta: span)
        )
    }

    @Test(arguments: [
        (140.0, 35.0), // The whole world eases in to the city's region.
        (40.0, 10.0), // A continent eases in to the city's surroundings.
        (6.0, 2.0), // Close already: no nearer than a metropolitan area.
        (1.0, 1.0), // Closer still: the map only centres the pin.
    ])
    func aTappedPinZoomsInAtMostTwoLevels(from current: Double, to expected: Double) {
        let camera = MapCamera.tappingPin(at: Self.tokyo, from: Self.region(span: current), reduceMotion: false)

        #expect(abs(camera.region.span.latitudeDelta - expected) < 0.000_1)
        #expect(camera.region.span.latitudeDelta >= current / 4)
        #expect(camera.region.span.latitudeDelta <= current)
        #expect(camera.region.center.latitude == Self.tokyo.latitude)
        #expect(camera.animated)
    }

    @Test func reduceMotionMovesTheMapWithoutAnimation() {
        #expect(!MapCamera.tappingPin(at: Self.tokyo, from: Self.region(span: 40), reduceMotion: true).animated)
        #expect(!MapCamera.returning(to: Self.region(span: 40), reduceMotion: true).animated)
        #expect(MapCamera.returning(to: Self.region(span: 40), reduceMotion: false).animated)
    }
}
