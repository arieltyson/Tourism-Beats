import SwiftUI

// MARK: - ActivityArtworkView

/// The picture behind an activity's card and at the top of its detail screen,
/// as ``ActivityArtwork`` chooses it. A photo that fails to load, such as
/// offline, gives way to the place's own view rather than an empty card.
///
/// The picture is decoration for assistive technologies, because the card and
/// the screen already say the place's name.
struct ActivityArtworkView: View {
    let activity: CityActivity

    @State private var photoFailed = false

    private var artwork: ActivityArtwork {
        let chosen = ActivityArtwork(activity: self.activity)
        return self.photoFailed
            ? chosen.withoutPhoto(category: self.activity.category, kind: self.activity.kind)
            : chosen
    }

    var body: some View {
        Group {
            switch self.artwork {
            case let .photo(url, _):
                PipelineImage(url: url) { phase in
                    switch phase {
                    case let .success(image):
                        FilledImage(image: image)
                    case .failure:
                        Self.surface.task { self.photoFailed = true }
                    case .empty:
                        Self.loading
                    @unknown default:
                        Self.loading
                    }
                }
            case let .place(place):
                PlacePreviewImage(place: place)
            case let .illustration(systemImage):
                Self.illustration(systemImage: systemImage)
            }
        }
        .accessibilityHidden(true)
    }

    private static var surface: some View {
        AppColors.surfaceSecondary.opacity(0.6)
    }

    /// A quiet surface while the photo loads, with progress only once the
    /// wait is long enough to notice.
    private static var loading: some View {
        self.surface
            .overlay(alignment: .topTrailing) {
                DelayedReveal {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColors.onImagePrimary)
                        .frame(width: SpacingTokens.xLarge, height: SpacingTokens.xLarge)
                        .background(AppColors.imageBadgeFill, in: .circle)
                }
                .padding(SpacingTokens.small)
            }
    }

    /// The kind of place, drawn in the activities guide's own gold, above
    /// where the card puts the name.
    private static func illustration(systemImage: String) -> some View {
        ZStack {
            AppColors.surfaceSecondary
            AppColors.gold.opacity(0.22)
            Image(systemName: systemImage)
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(AppColors.gold)
                .padding(.bottom, SpacingTokens.xLarge)
        }
    }
}
