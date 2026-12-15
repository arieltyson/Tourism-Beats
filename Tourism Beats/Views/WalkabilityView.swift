import SwiftUI

// MARK: - WalkabilityView

struct WalkabilityView: View {
    /// Owned and loaded by the page, so each of its layouts shows the same scores.
    let viewModel: WalkabilityViewModel

    var body: some View {
        if let error = self.viewModel.errorMessage {
            WalkabilityErrorContent(message: error)
        } else if let data = self.viewModel.walkability {
            WalkabilityLoadedContent(
                data: data,
                walkingRoute: self.viewModel.walkingRoute,
                walkColor: self.viewModel.walkScoreColor(data.walkScore),
                transitColor: self.viewModel.transitScoreColor(data.transitScore)
            )
        } else {
            WalkabilityPlaceholder()
        }
    }
}

// MARK: - WalkabilityPlaceholder

/// The tiles, redacted, while the scores load, so the card already has the
/// size it will keep.
private struct WalkabilityPlaceholder: View {
    var body: some View {
        WalkabilityLoadedContent(
            data: .placeholder,
            walkingRoute: nil,
            walkColor: .secondary,
            transitColor: .secondary
        )
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading walkability scores")
    }
}

// MARK: - WalkabilityLoadedContent

private struct WalkabilityLoadedContent: View {
    let data: WalkabilityModel
    let walkingRoute: WalkingRoute?
    let walkColor: Color
    let transitColor: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingRoute = false

    var body: some View {
        // Side by side normally; stacked at accessibility text sizes so each
        // rating keeps a readable line length.
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: SpacingTokens.small))
            : AnyLayout(HStackLayout(spacing: SpacingTokens.small))

        VStack(alignment: .leading, spacing: SpacingTokens.small) {
            layout {
                self.walkingTile

                ScoreTile(
                    icon: "bus.fill",
                    label: "Transit",
                    score: self.data.transitScore,
                    description: self.data.transitDescription,
                    detail: self.data.transitDetail,
                    color: self.transitColor
                )
            }
        }
        .sheet(isPresented: self.$isShowingRoute) {
            if let route = self.walkingRoute {
                WalkingRouteSheet(route: route, routeColor: self.walkColor)
            }
        }
    }

    /// The Walking score, which opens the city's walking route where it has
    /// one, so the score leads straight to a way to use it.
    @ViewBuilder
    private var walkingTile: some View {
        let tile = ScoreTile(
            icon: "figure.walk",
            label: "Walking",
            score: self.data.walkScore,
            description: self.data.walkDescription,
            detail: self.data.walkDetail,
            color: self.walkColor,
            opensMore: self.walkingRoute != nil
        )
        if let route = self.walkingRoute {
            Button {
                self.isShowingRoute = true
            } label: {
                tile
            }
            .buttonStyle(.cardPress)
            .accessibilityHint("Shows a \(route.minutes)-minute walking route")
        } else {
            tile
        }
    }
}

// MARK: - ScoreTile

private struct ScoreTile: View {
    let icon: String
    let label: String
    let score: Int
    let description: String
    let detail: String
    let color: Color
    /// Shows a chevron, for a tile that opens more.
    var opensMore = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.showsWalkabilityDetail) private var showsDetail

    var body: some View {
        VStack(alignment: .leading, spacing: SpacingTokens.xSmall) {
            // Header row
            HStack(spacing: SpacingTokens.xxSmall) {
                Image(systemName: self.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(self.color)

                Text(self.label)
                    .font(TypographyTokens.cardLabel.weight(.semibold))
                    .foregroundStyle(self.color)

                if self.opensMore {
                    Spacer(minLength: SpacingTokens.xxSmall)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }

            // Large score number
            Text(self.score, format: .number)
                .font(.system(.title, design: .rounded))
                .bold()
                .foregroundStyle(.primary)
                .contentTransition(.numericText())

            // Description
            Text(self.description)
                .font(TypographyTokens.cardLabel.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if self.showsDetail {
                Text(self.detail)
                    .font(TypographyTokens.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(SpacingTokens.small)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            self.tileBackground,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    AppColors.glassBorder(for: self.scheme),
                    lineWidth: 0.5
                )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(self.label) score: \(self.score). \(self.description). \(self.detail)"
        )
    }

    private var tileBackground: some ShapeStyle {
        self.reduceTransparency
            ? AnyShapeStyle(AppColors.surfaceSecondary)
            : AnyShapeStyle(.ultraThinMaterial)
    }
}

// MARK: - WalkabilityErrorContent

private struct WalkabilityErrorContent: View {
    let message: String

    var body: some View {
        Label {
            Text(self.message)
                .font(TypographyTokens.caption)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        .foregroundStyle(.secondary)
    }
}
