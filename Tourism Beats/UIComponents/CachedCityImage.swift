import CoreLocation
import SwiftUI

/// Loads a remote city image with a smooth loading transition, placeholder, and failure state.
///
/// Until the photo arrives, its bundled thumbnail shows blurred in its place
/// (see ``CityImagePlaceholder``), so even a fresh launch never opens on a spinner.
///
/// Loads through ``ImagePipeline``: decoded images stay in memory and the
/// downloads in the shared `URLCache` on disk, so a city seen once appears at once.
/// The view fills whatever bounds its parent establishes, which keeps framing
/// and cropping consistent across cards and hero images.
///
/// When a `fallbackCoordinate` is provided and the remote image fails to load,
/// a satellite map snapshot of the city is shown instead of a blank placeholder.
struct CachedCityImage: View {
    let url: URL
    let contentMode: ContentMode
    let fallbackCoordinate: CLLocationCoordinate2D?

    init(
        url: URL,
        contentMode: ContentMode = .fill,
        fallbackCoordinate: CLLocationCoordinate2D? = nil
    ) {
        self.url = url
        self.contentMode = contentMode
        self.fallbackCoordinate = fallbackCoordinate
    }

    var body: some View {
        PipelineImage(url: self.url) { phase in
            switch phase {
            case .empty:
                CityImagePlaceholder(url: self.url)
            case let .success(image):
                self.scaledImage(image)
            case .failure:
                if let coordinate = self.fallbackCoordinate {
                    RestaurantMapSnapshot(
                        latitude: coordinate.latitude,
                        longitude: coordinate.longitude,
                        snapshotSize: CGSize(width: 400, height: 300)
                    )
                } else {
                    self.placeholder
                        .overlay {
                            Image(systemName: "photo")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.55))
                        }
                }
            @unknown default:
                self.placeholder
            }
        }
        .contentShape(.rect)
    }

    private var placeholder: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
    }

    @ViewBuilder
    private func scaledImage(_ image: Image) -> some View {
        switch self.contentMode {
        case .fill:
            FilledImage(image: image)
        case .fit:
            image
                .resizable()
                .scaledToFit()
        @unknown default:
            FilledImage(image: image)
        }
    }
}
