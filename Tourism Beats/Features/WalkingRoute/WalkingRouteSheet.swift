import SwiftUI

// MARK: - WalkingRouteSheet

/// The walking route for a city, opened from its Walking score.
///
/// Opens at half height, where the whole route already fits, and can be
/// pulled up for a larger map.
struct WalkingRouteSheet: View {
    let route: WalkingRoute
    let routeColor: Color

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let size = Self.mapSize(fitting: proxy.size)
                WalkingRouteMap(route: self.route, routeColor: self.routeColor)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: WalkingRouteTokens.mapCornerRadius, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding([.horizontal, .bottom], SpacingTokens.medium)
            .navigationTitle(self.route.area)
            .navigationSubtitle(Self.summary(for: self.route))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        self.dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        // City pages are always dark and pass that down to this sheet, but an
        // expanded sheet otherwise draws its background in the system
        // appearance.
        .preferredColorScheme(.dark)
    }

    /// The largest map that fits, kept between 4:5 and 5:4, which the
    /// streets bundled around each route are sized to fill.
    static func mapSize(fitting space: CGSize) -> CGSize {
        let ratio = min(
            max(space.width / max(space.height, 1), WalkingRouteTokens.narrowestMapRatio),
            WalkingRouteTokens.widestMapRatio
        )
        let width = min(space.width, space.height * ratio)
        return CGSize(width: width, height: width / ratio)
    }

    /// "1.9 km · 25 min", in miles where the person's region uses them.
    static func summary(for route: WalkingRoute, locale: Locale = .autoupdatingCurrent) -> String {
        let distance = Measurement(value: Double(route.distanceMeters), unit: UnitLength.meters)
            .formatted(
                .measurement(
                    width: .abbreviated,
                    usage: .road,
                    numberFormatStyle: .number.precision(.fractionLength(0 ... 1))
                )
                .locale(locale)
            )
        let duration = Duration.seconds(route.minutes * 60)
            .formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
        return "\(distance) · \(duration)"
    }
}
