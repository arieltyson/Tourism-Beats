import CoreGraphics
import Foundation

// MARK: - WalkingRouteLayout

/// Where everything on a walking route map goes for a given size: the route
/// fitted to the space, an arrow every so often to show the direction, and
/// street names laid beside the route wherever they fit without covering a
/// stop, the route or another name.
///
/// It knows nothing of SwiftUI, so the drawing can stay simple and the
/// placement can be tested.
struct WalkingRouteLayout: Sendable {
    struct Metrics: Sendable {
        /// Space kept clear around the route inside the map's edges.
        var padding: CGFloat
        var stopDiameter: CGFloat
        var routeWidth: CGFloat
        /// Distance between arrows along the route.
        var arrowSpacing: CGFloat
        /// Space between the route's edge and a street name.
        var labelGap: CGFloat
    }

    struct Arrow: Sendable, Equatable {
        let position: CGPoint
        /// How far along the route the arrow sits.
        let distance: CGFloat
        /// The walking direction, in radians, with 0 pointing right and y down.
        let angle: CGFloat
    }

    struct Label: Sendable, Equatable {
        let text: String
        let center: CGPoint
        /// Kept between -90 and 90 degrees, in radians, so names read upright.
        let angle: CGFloat
        let size: CGSize
    }

    struct Street: Sendable {
        let kind: WalkingRoute.Street.Kind
        let points: [CGPoint]
    }

    let path: [CGPoint]
    let pathLength: CGFloat
    let stops: [CGPoint]
    /// How far along the route each stop is reached.
    let stopDistances: [CGFloat]
    let streets: [Street]
    /// Each body of water's rings, to fill even-odd so islands stay land.
    let water: [[[CGPoint]]]
    let arrows: [Arrow]
    let labels: [Label]

    /// - Parameters:
    ///   - reserved: Areas labels must leave clear, such as the map's
    ///     compass and credit.
    ///   - measure: The size a street name takes when drawn.
    init(
        route: WalkingRoute,
        in rect: CGRect,
        metrics: Metrics,
        reserved: [CGRect] = [],
        measure: (String) -> CGSize
    ) {
        let projection = Projection(
            fitting: route.path + route.stops.map(\.point),
            in: rect.insetBy(dx: metrics.padding, dy: metrics.padding)
        )
        self.path = route.path.map(projection.point)
        self.pathLength = self.path.polylineLength
        self.stops = route.stops.map { projection.point($0.point) }
        self.stopDistances = Self.distances(of: self.stops, along: self.path)
        self.streets = route.streets.map { Street(kind: $0.kind, points: $0.line.map(projection.point)) }
        self.water = route.water.map { $0.map { $0.map(projection.point) } }
        self.arrows = Self.arrows(along: self.path, avoiding: self.stops, metrics: metrics)

        var space = LabelSpace(rect: rect, metrics: metrics, taken: [])
        space.taken += self.stops.map {
            Outline.box(center: $0, size: CGSize(width: metrics.stopDiameter, height: metrics.stopDiameter), angle: 0)
        }
        space.taken += reserved.map { Outline.box(center: CGPoint(x: $0.midX, y: $0.midY), size: $0.size, angle: 0) }
        space.taken += zip(self.path, self.path.dropFirst()).map { Outline.segment($0, $1) }
        self.labels = route.streetNames.compactMap { street in
            space.place(street.name, size: measure(street.name), along: street.line.map(projection.point))
        }
    }

    // MARK: - Arrows

    private static func arrows(along path: [CGPoint], avoiding stops: [CGPoint], metrics: Metrics) -> [Arrow] {
        var arrows: [Arrow] = []
        var nextAt = metrics.arrowSpacing / 2
        var travelled: CGFloat = 0
        let clearance = metrics.stopDiameter
        for (start, end) in zip(path, path.dropFirst()) {
            let length = start.distance(to: end)
            guard length > 0 else { continue }
            while nextAt <= travelled + length {
                let fraction = (nextAt - travelled) / length
                let position = start.point(towards: end, by: fraction)
                if stops.allSatisfy({ $0.distance(to: position) > clearance }) {
                    arrows.append(Arrow(
                        position: position,
                        distance: nextAt,
                        angle: atan2(end.y - start.y, end.x - start.x)
                    ))
                    nextAt += metrics.arrowSpacing
                } else {
                    // Try again just past the stop, so a stop never hides the
                    // arrow that leaves it.
                    nextAt += clearance / 2
                }
            }
            travelled += length
        }
        return arrows
    }

    /// Each stop's distance along the route, found in order, so a route
    /// that passes near an earlier stop again still reaches each one once.
    private static func distances(of stops: [CGPoint], along path: [CGPoint]) -> [CGFloat] {
        var result: [CGFloat] = []
        var searchFrom: CGFloat = 0
        for stop in stops {
            var best = (gap: CGFloat.infinity, distance: searchFrom)
            var travelled: CGFloat = 0
            for (start, end) in zip(path, path.dropFirst()) {
                let length = start.distance(to: end)
                defer { travelled += length }
                guard length > 0, travelled + length >= searchFrom else { continue }
                let t = max(
                    0,
                    min(
                        1,
                        ((stop.x - start.x) * (end.x - start.x) + (stop.y - start.y) * (end.y - start.y)) /
                            (length * length)
                    )
                )
                let gap = stop.distance(to: start.point(towards: end, by: t))
                let distance = max(searchFrom, travelled + t * length)
                if gap < best.gap - 0.5 {
                    best = (gap, distance)
                }
            }
            result.append(best.distance)
            searchFrom = best.distance
        }
        return result
    }

    /// The route from its start to `distance`, for drawing it as it is walked.
    func path(upTo distance: CGFloat) -> [CGPoint] {
        guard distance < self.pathLength else { return self.path }
        var points: [CGPoint] = []
        var travelled: CGFloat = 0
        for (start, end) in zip(self.path, self.path.dropFirst()) {
            points.append(start)
            let length = start.distance(to: end)
            if travelled + length >= distance {
                points.append(start.point(towards: end, by: length > 0 ? (distance - travelled) / length : 0))
                return points
            }
            travelled += length
        }
        return points
    }

    // MARK: - Labels

    private static let shortestNamedStretch: CGFloat = 28

    /// The map's free space for street names, which fills as names are
    /// placed, longest street first.
    private struct LabelSpace {
        let rect: CGRect
        let metrics: Metrics
        /// Stops, the route, reserved corners and names already placed.
        var taken: [Outline]

        mutating func place(_ text: String, size: CGSize, along line: [CGPoint]) -> Label? {
            let length = line.polylineLength
            // A name may run past a short stretch of its street, but the
            // stretch has to be long enough to show which way the street goes.
            guard length >= WalkingRouteLayout.shortestNamedStretch else { return nil }
            let offset = self.metrics.routeWidth / 2 + self.metrics.labelGap + size.height / 2
            let padded = CGSize(width: size.width + 4, height: size.height + 2)
            let fitsAlong = length >= size.width + self.metrics.labelGap * 2
            let fractions = fitsAlong ? [0.5, 0.35, 0.65, 0.2, 0.8] : [0.5]
            // A name longer than its stretch may slide either way along the
            // street's line, to clear a stop at one end.
            let slides: [CGFloat] = fitsAlong ? [0] : [0, -0.25, 0.25, -0.5, 0.5].map { $0 * size.width }

            for fraction in fractions {
                let middle = length * fraction
                let half = min(size.width / 2, middle, length - middle)
                let from = line.point(atDistance: middle - half)
                let to = line.point(atDistance: middle + half)
                var angle = atan2(to.y - from.y, to.x - from.x)
                if angle > .pi / 2 { angle -= .pi } else if angle < -.pi / 2 { angle += .pi }
                let middlePoint = line.point(atDistance: middle)
                let normal = CGPoint(x: -sin(angle), y: cos(angle))

                for slide in slides {
                    let anchor = CGPoint(x: middlePoint.x + cos(angle) * slide, y: middlePoint.y + sin(angle) * slide)
                    for side: CGFloat in [-1, 1] {
                        let center = CGPoint(
                            x: anchor.x + normal.x * offset * side,
                            y: anchor.y + normal.y * offset * side
                        )
                        let box = Outline.box(center: center, size: padded, angle: angle)
                        guard box.corners.allSatisfy(self.rect.contains),
                              !self.taken.contains(where: box.intersects)
                        else { continue }
                        self.taken.append(box)
                        return Label(text: text, center: center, angle: angle, size: size)
                    }
                }
            }
            return nil
        }
    }
}

// MARK: WalkingRouteLayout.Projection

extension WalkingRouteLayout {
    /// A flat projection that keeps distances true across the few
    /// kilometres a map shows, fitted to a rectangle with north up.
    struct Projection: Sendable {
        let origin: GeoPoint
        let scale: CGFloat
        let center: CGPoint
        let longitudeFactor: Double

        init(fitting points: [GeoPoint], in rect: CGRect) {
            let latitudes = points.map(\.latitude)
            let longitudes = points.map(\.longitude)
            let origin = GeoPoint(
                latitude: ((latitudes.min() ?? 0) + (latitudes.max() ?? 0)) / 2,
                longitude: ((longitudes.min() ?? 0) + (longitudes.max() ?? 0)) / 2
            )
            let longitudeFactor = cos(origin.latitude * .pi / 180)
            let width = ((longitudes.max() ?? 0) - (longitudes.min() ?? 0)) * longitudeFactor
            let height = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
            let scale = min(
                width > 0 ? rect.width / width : .infinity,
                height > 0 ? rect.height / height : .infinity
            )
            self.origin = origin
            self.longitudeFactor = longitudeFactor
            self.scale = scale.isFinite ? scale : 1
            self.center = CGPoint(x: rect.midX, y: rect.midY)
        }

        func point(_ geo: GeoPoint) -> CGPoint {
            CGPoint(
                x: self.center.x + (geo.longitude - self.origin.longitude) * self.longitudeFactor * self.scale,
                y: self.center.y - (geo.latitude - self.origin.latitude) * self.scale
            )
        }
    }
}

// MARK: WalkingRouteLayout.Outline

extension WalkingRouteLayout {
    /// A convex outline for overlap tests: a rotated box or a line segment.
    struct Outline: Sendable {
        let corners: [CGPoint]

        static func box(center: CGPoint, size: CGSize, angle: CGFloat) -> Outline {
            let along = CGPoint(x: cos(angle) * size.width / 2, y: sin(angle) * size.width / 2)
            let across = CGPoint(x: -sin(angle) * size.height / 2, y: cos(angle) * size.height / 2)
            return Outline(corners: [
                CGPoint(x: center.x - along.x - across.x, y: center.y - along.y - across.y),
                CGPoint(x: center.x + along.x - across.x, y: center.y + along.y - across.y),
                CGPoint(x: center.x + along.x + across.x, y: center.y + along.y + across.y),
                CGPoint(x: center.x - along.x + across.x, y: center.y - along.y + across.y)
            ])
        }

        static func segment(_ start: CGPoint, _ end: CGPoint) -> Outline {
            Outline(corners: [start, end])
        }

        /// The separating axis test: two convex shapes overlap unless some
        /// edge's normal separates their projections.
        func intersects(_ other: Outline) -> Bool {
            for axis in self.normals + other.normals {
                let a = self.corners.map { $0.x * axis.x + $0.y * axis.y }
                let b = other.corners.map { $0.x * axis.x + $0.y * axis.y }
                guard let aMin = a.min(), let aMax = a.max(), let bMin = b.min(), let bMax = b.max() else { continue }
                if aMax < bMin || bMax < aMin { return false }
            }
            return true
        }

        private var normals: [CGPoint] {
            let edges = self.corners.count == 2
                ? [(self.corners[0], self.corners[1])]
                : Array(zip(self.corners, self.corners.dropFirst() + [self.corners[0]]))
            return edges.compactMap { start, end in
                let dx = end.x - start.x
                let dy = end.y - start.y
                let length = (dx * dx + dy * dy).squareRoot()
                return length > 0 ? CGPoint(x: -dy / length, y: dx / length) : nil
            }
        }
    }
}

// MARK: - Geometry helpers

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(other.x - self.x, other.y - self.y)
    }

    func point(towards other: CGPoint, by fraction: CGFloat) -> CGPoint {
        CGPoint(x: self.x + (other.x - self.x) * fraction, y: self.y + (other.y - self.y) * fraction)
    }
}

private extension [CGPoint] {
    var polylineLength: CGFloat {
        zip(self, self.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    func point(atDistance distance: CGFloat) -> CGPoint {
        var remaining = distance
        for (start, end) in zip(self, self.dropFirst()) {
            let length = start.distance(to: end)
            if remaining <= length, length > 0 {
                return start.point(towards: end, by: remaining / length)
            }
            remaining -= length
        }
        return self.last ?? .zero
    }
}
