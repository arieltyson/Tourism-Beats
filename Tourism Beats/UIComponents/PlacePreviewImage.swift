import SwiftUI

// MARK: - PlacePreviewImage

/// A street-level Look Around view of a place where Apple has imagery, and a
/// tilted satellite view centred on it everywhere else, for a restaurant or
/// activity with no photo.
///
/// Both are requested together so places without Look Around coverage don't
/// wait for that answer before their map starts loading. Both views draw
/// Apple's Maps logo in their bottom corner, which credits Apple and tells the
/// person this is a view of where the place is rather than a photo of it, so
/// cards keep their text clear of it (see `GuideCardTokens.nameBottomInset`).
struct PlacePreviewImage: View {
    let place: MapPlace

    @State private var image: UIImage?
    /// The size the view is shown at, so the snapshot is drawn for it. A
    /// snapshot stretched to fit, as when large text puts the cards in one
    /// column, is blurry, and Apple's logo grows until text covers it.
    @State private var size: CGSize = .zero
    @Environment(\.displayScale) private var displayScale

    private struct Request: Equatable {
        let place: MapPlace
        let size: CGSize
    }

    var body: some View {
        ZStack {
            AppColors.surfaceSecondary.opacity(0.6)

            if let image {
                FilledImage(image: Image(uiImage: image))
            }
        }
        .animation(.smooth(duration: 0.4), value: self.image != nil)
        .onGeometryChange(for: CGSize.self) { proxy in
            // Whole points, so a layout pass that moves a fraction of a point
            // doesn't draw the snapshot again.
            CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
        } action: { size in
            self.size = size
        }
        .task(id: Request(place: self.place, size: self.size)) {
            guard self.size.width > 0, self.size.height > 0 else { return }
            self.image = await Self.preview(of: self.place, size: self.size, scale: self.displayScale)
        }
    }

    private static func preview(of place: MapPlace, size: CGSize, scale: CGFloat) async -> UIImage? {
        // Unstructured so a Look Around answer is shown without waiting for the
        // map to finish; the map still completes into its cache.
        let map = Task {
            await MapSnapshotService.shared.snapshot(
                latitude: place.latitude,
                longitude: place.longitude,
                size: size,
                scale: scale
            )
        }

        if let streetLevel = await LookAroundSnapshotService.shared.snapshot(of: place, size: size, scale: scale) {
            return streetLevel
        }
        return await map.value
    }
}

extension CityRestaurant {
    /// Where the restaurant is, for its preview, or nil without a location.
    var previewPlace: MapPlace? {
        guard let latitude, let longitude else { return nil }
        return MapPlace(
            id: self.id,
            latitude: latitude,
            longitude: longitude,
            mapItemIdentifier: self.mapItemIdentifier
        )
    }
}
