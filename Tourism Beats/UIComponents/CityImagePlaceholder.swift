import SwiftUI

/// What a city photo shows until it loads: its bundled thumbnail, softly
/// blurred, so the photo seems to come into focus rather than appear from a
/// spinner. Photos with no thumbnail fall back to a material and a spinner
/// that waits before it shows.
struct CityImagePlaceholder: View {
    let url: URL

    var body: some View {
        if let thumbnail = CityThumbnailStore.shared.thumbnail(for: url) {
            FilledImage(image: Image(decorative: thumbnail, scale: 1))
                .blur(radius: ImageLoadingTokens.thumbnailBlurRadius, opaque: true)
        } else {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay {
                    DelayedProgressView()
                        .tint(.white)
                }
        }
    }
}
