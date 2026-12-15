import SwiftUI

/// Colours and sizes for the walking route map, a dark minimap where the
/// route, its stops and its arrows stand out and every other street recedes.
enum WalkingRouteTokens {
    static let mapBackground = Color(red: 0.07, green: 0.08, blue: 0.09)
    static let minorStreet = Color.white.opacity(0.13)
    static let majorStreet = Color.white.opacity(0.24)
    static let water = Color(red: 0.11, green: 0.21, blue: 0.31)
    /// Street names, at better than 7:1 against the background.
    static let label = Color.white.opacity(0.66)
    static let stopFill = AppColors.gold
    static let stopNumber = Color.black

    static let minorStreetWidth: CGFloat = 1
    static let majorStreetWidth: CGFloat = 2.5
    static let routeWidth: CGFloat = 4
    /// A dark edge around the route and its arrows, so they read over streets.
    static let routeCasingWidth: CGFloat = 8
    static let stopDiameter: CGFloat = 24
    static let arrowLength: CGFloat = 10
    static let arrowWidth: CGFloat = 11
    static let arrowSpacing: CGFloat = 64
    static let labelGap: CGFloat = 4
    /// Room around the route inside the map, so the first and last stops
    /// never touch an edge.
    static let mapPadding: CGFloat = 36
    static let mapCornerRadius: CGFloat = 20
    /// Width to height. `Scripts/generate_walking_routes.py` bundles enough
    /// streets around each route to fill a map of any shape in this range.
    static let narrowestMapRatio: CGFloat = 0.8
    static let widestMapRatio: CGFloat = 1.25
    /// How long the route takes to draw itself when the map opens.
    static let drawDuration: Double = 0.9

    /// Street names and stop numbers stop growing here, so names still fit
    /// along their streets at the largest text sizes.
    static let largestTextSize = DynamicTypeSize.xxxLarge
}
