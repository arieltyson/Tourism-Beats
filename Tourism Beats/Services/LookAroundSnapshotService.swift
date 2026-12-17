import MapKit
import OSLog

// MARK: - LookAroundSnapshotService

/// Street-level Look Around snapshots of a place, such as a restaurant's
/// frontage or the street in front of a sight.
///
/// Look Around only exists where Apple has collected imagery, so a missing
/// scene is a normal answer, remembered so the card goes straight to its map
/// fallback next time. Request failures are not remembered, so a throttled or
/// offline request is retried on a later visit.
actor LookAroundSnapshotService {
    static let shared = LookAroundSnapshotService()

    private enum Lookup {
        case image(UIImage)
        case noCoverage
    }

    private var cache: [String: Lookup] = [:]
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "LookAround"
    )

    func snapshot(
        of place: MapPlace,
        size: CGSize,
        scale: CGFloat
    ) async -> UIImage? {
        let key = "\(place.id)_\(Int(size.width))x\(Int(size.height))@\(scale)"

        switch self.cache[key] {
        case let .image(image):
            return image
        case .noCoverage:
            return nil
        case nil:
            break
        }

        do {
            let image = try await Self.generateSnapshot(
                mapItemIdentifier: place.mapItemIdentifier,
                coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude),
                size: size,
                scale: scale
            )
            self.cache[key] = image.map(Lookup.image) ?? .noCoverage
            return image
        } catch {
            self.logger.debug(
                "Look Around unavailable for \(place.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    /// Aims at the place itself when Apple Maps knows it, which faces the
    /// camera toward the frontage; otherwise uses the nearest imagery to the
    /// coordinate. Returns `nil` when there's no Look Around coverage.
    @MainActor
    private static func generateSnapshot(
        mapItemIdentifier: String?,
        coordinate: CLLocationCoordinate2D,
        size: CGSize,
        scale: CGFloat
    ) async throws -> UIImage? {
        let sceneRequest: MKLookAroundSceneRequest

        if let mapItemIdentifier,
           let identifier = MKMapItem.Identifier(rawValue: mapItemIdentifier),
           let mapItem = try? await MKMapItemRequest(mapItemIdentifier: identifier).mapItem
        {
            sceneRequest = MKLookAroundSceneRequest(mapItem: mapItem)
        } else {
            sceneRequest = MKLookAroundSceneRequest(coordinate: coordinate)
        }

        guard let scene = try await sceneRequest.scene else {
            return nil
        }

        let options = MKLookAroundSnapshotter.Options()
        options.size = size
        options.traitCollection = UITraitCollection(displayScale: scale)

        return try await MKLookAroundSnapshotter(scene: scene, options: options).snapshot.image
    }
}
