import MapKit

// MARK: - MapCamera

/// Where the Explore map should look, and whether getting there is animated.
///
/// The map moves only when the person moves it or taps a pin. A tapped pin
/// eases in at most two zoom levels, enough to show which city was chosen,
/// because each extra level is another set of map tiles to fetch and draw
/// mid-flight, and those still-loading tiles are the grey squares. Coming
/// back from a city, however it was opened, finds the map where it was left,
/// already drawn, so there is nothing to load. With Reduce Motion on, the map
/// never animates. `docs/engineering/map-camera-2026-12.md` has
/// the measurements behind these choices.
struct MapCamera: Equatable {
    var region: MKCoordinateRegion
    var animated: Bool

    /// The whole world, where Explore opens.
    static let world = MapCamera(
        region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 20, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 140, longitudeDelta: 180)
        ),
        animated: false
    )

    /// The farthest a tapped pin zooms in: four times closer, which is two
    /// zoom levels.
    static let pinZoomFactor = 4.0
    /// The closest a tapped pin zooms, about the size of a metropolitan area.
    static let closestPinSpan = 2.0

    /// The camera for a tapped pin, seen from `current`.
    static func tappingPin(
        at coordinate: CLLocationCoordinate2D,
        from current: MKCoordinateRegion,
        reduceMotion: Bool
    ) -> MapCamera {
        let currentSpan = max(current.span.latitudeDelta, current.span.longitudeDelta)
        let span = min(currentSpan, max(currentSpan / Self.pinZoomFactor, Self.closestPinSpan))
        return MapCamera(
            region: MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
            ),
            animated: !reduceMotion
        )
    }

    /// Back to where the person was, after they cancel a tapped pin.
    static func returning(to region: MKCoordinateRegion, reduceMotion: Bool) -> MapCamera {
        MapCamera(region: region, animated: !reduceMotion)
    }

    static func == (lhs: MapCamera, rhs: MapCamera) -> Bool {
        lhs.animated == rhs.animated && lhs.region.isApproximatelyEqual(to: rhs.region)
    }
}
