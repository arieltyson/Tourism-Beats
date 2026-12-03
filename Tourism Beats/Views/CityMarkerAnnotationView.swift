import MapKit

// MARK: - CityMarkerAnnotationView

/// The marker for one city on the map, which joins nearby cities' markers
/// into a single counted group as the map zooms out.
final class CityMarkerAnnotationView: MKMarkerAnnotationView {
    /// The group all city markers share, so any two near enough may cluster.
    static let clusteringIdentifier = "city"

    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        self.clusteringIdentifier = Self.clusteringIdentifier
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("CityMarkerAnnotationView is not created from a storyboard")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        self.clusteringIdentifier = Self.clusteringIdentifier
    }
}
