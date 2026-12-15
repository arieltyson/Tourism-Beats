import SwiftUI

// MARK: - WalkingRouteMap

/// A dark minimap of a walking route: the streets around it, the route with
/// arrows showing which way to walk, numbered stops, and the names of the
/// streets it follows. Nothing to read beyond that, so it works at a glance.
///
/// When it appears, the route draws itself from the first stop to the last,
/// which shows the order before a single number is read. With Reduce Motion
/// on, it appears whole.
struct WalkingRouteMap: View {
    let route: WalkingRoute
    let routeColor: Color
    /// False to show the whole route at once, as in a still image.
    var drawsIn = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearedAt: Date?
    /// True only while the route draws itself, so the map redraws every
    /// frame for under a second and then rests.
    @State private var isDrawing = true

    private static let copyrightURL = URL(string: "https://www.openstreetmap.org/copyright")!

    var body: some View {
        TimelineView(.animation(paused: !self.isDrawing)) { timeline in
            Canvas { context, size in
                self.draw(in: &context, size: size, progress: self.progress(at: timeline.date))
            }
        }
        .background(WalkingRouteTokens.mapBackground)
        .overlay(alignment: .topTrailing) {
            NorthIndicator()
                .padding(SpacingTokens.small)
        }
        .overlay(alignment: .bottomTrailing) {
            Link("© OpenStreetMap", destination: Self.copyrightURL)
                .font(TypographyTokens.footnote)
                .foregroundStyle(WalkingRouteTokens.label)
                .padding(SpacingTokens.xSmall)
                .accessibilityLabel("Map data from OpenStreetMap contributors")
        }
        .dynamicTypeSize(...WalkingRouteTokens.largestTextSize)
        .task {
            self.appearedAt = self.reduceMotion ? .distantPast : .now
            if !self.reduceMotion {
                try? await Task.sleep(for: .seconds(WalkingRouteTokens.drawDuration))
            }
            self.isDrawing = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(self.accessibilitySummary)
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let labelFont = TypographyTokens.footnote.weight(.semibold)
        let layout = WalkingRouteLayout(
            route: self.route,
            in: CGRect(origin: .zero, size: size),
            metrics: .init(
                padding: WalkingRouteTokens.mapPadding,
                stopDiameter: WalkingRouteTokens.stopDiameter,
                routeWidth: WalkingRouteTokens.routeCasingWidth,
                arrowSpacing: WalkingRouteTokens.arrowSpacing,
                labelGap: WalkingRouteTokens.labelGap
            ),
            reserved: Self.reservedCorners(in: size),
            measure: { context.resolve(Text($0).font(labelFont)).measure(in: size) }
        )

        Self.drawSurroundings(of: layout, in: &context, labelFont: labelFont)
        let walked = layout.pathLength * progress
        self.drawRoute(of: layout, walkedTo: walked, in: &context)
        Self.drawStops(of: layout, walkedTo: walked, in: &context)
    }

    /// Water, streets and street names, which stay still while the route draws.
    private static func drawSurroundings(
        of layout: WalkingRouteLayout,
        in context: inout GraphicsContext,
        labelFont: Font
    ) {
        for body in layout.water {
            var shape = Path()
            for ring in body {
                shape.addPath(Path.polygon(ring))
            }
            context.fill(shape, with: .color(WalkingRouteTokens.water), style: FillStyle(eoFill: true))
        }
        for street in layout.streets {
            let isMajor = street.kind == .major
            context.stroke(
                Path.polyline(street.points),
                with: .color(isMajor ? WalkingRouteTokens.majorStreet : WalkingRouteTokens.minorStreet),
                style: StrokeStyle(
                    lineWidth: isMajor ? WalkingRouteTokens.majorStreetWidth : WalkingRouteTokens.minorStreetWidth,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
        }
        for label in layout.labels {
            var labelContext = context
            labelContext.translateBy(x: label.center.x, y: label.center.y)
            labelContext.rotate(by: .radians(label.angle))
            labelContext.draw(Text(label.text).font(labelFont).foregroundStyle(WalkingRouteTokens.label), at: .zero)
        }
    }

    /// The route as far as it has been drawn, with its arrows, each edged in
    /// the background colour so it reads over the streets beneath.
    private func drawRoute(of layout: WalkingRouteLayout, walkedTo walked: CGFloat, in context: inout GraphicsContext) {
        let drawn = Path.polyline(layout.path(upTo: walked))
        context.stroke(
            drawn,
            with: .color(WalkingRouteTokens.mapBackground),
            style: StrokeStyle(lineWidth: WalkingRouteTokens.routeCasingWidth, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            drawn,
            with: .color(self.routeColor),
            style: StrokeStyle(lineWidth: WalkingRouteTokens.routeWidth, lineCap: .round, lineJoin: .round)
        )
        for arrow in layout.arrows where arrow.distance <= walked {
            let shape = Path.arrowhead(
                at: arrow.position,
                angle: arrow.angle,
                length: WalkingRouteTokens.arrowLength,
                width: WalkingRouteTokens.arrowWidth
            )
            context.stroke(
                shape,
                with: .color(WalkingRouteTokens.mapBackground),
                style: StrokeStyle(lineWidth: 2, lineJoin: .round)
            )
            context.fill(shape, with: .color(self.routeColor))
        }
    }

    /// The numbered stops the route has reached so far.
    private static func drawStops(
        of layout: WalkingRouteLayout,
        walkedTo walked: CGFloat,
        in context: inout GraphicsContext
    ) {
        let diameter = WalkingRouteTokens.stopDiameter
        for (index, stop) in layout.stops.enumerated() where layout.stopDistances[index] <= walked + 0.5 {
            let circle = Path(ellipseIn: CGRect(
                x: stop.x - diameter / 2,
                y: stop.y - diameter / 2,
                width: diameter,
                height: diameter
            ))
            context.stroke(circle, with: .color(WalkingRouteTokens.mapBackground), lineWidth: 3)
            context.fill(circle, with: .color(WalkingRouteTokens.stopFill))
            context.draw(
                Text("\(index + 1)")
                    .font(.system(.caption, design: .rounded).weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(WalkingRouteTokens.stopNumber),
                at: stop
            )
        }
    }

    /// The corners the compass and the map credit sit in, which street
    /// names leave clear.
    private static func reservedCorners(in size: CGSize) -> [CGRect] {
        [
            CGRect(x: size.width - 56, y: 0, width: 56, height: 64),
            CGRect(x: size.width - 140, y: size.height - 32, width: 140, height: 32)
        ]
    }

    // MARK: - Animation

    private func progress(at date: Date) -> Double {
        guard self.drawsIn, self.isDrawing, !self.reduceMotion else { return 1 }
        guard let appearedAt = self.appearedAt else { return 0 }
        let linear = min(1, max(0, date.timeIntervalSince(appearedAt) / WalkingRouteTokens.drawDuration))
        // Ease in and out, so the line starts and settles gently.
        return linear * linear * (3 - 2 * linear)
    }

    // MARK: - Accessibility

    private var accessibilitySummary: Text {
        let stops = self.route.stops.enumerated()
            .map { "\($0.offset + 1), \($0.element.name)" }
            .formatted(.list(type: .and))
        let streets = self.route.streetNames.prefix(4).map(\.name).formatted(.list(type: .and))
        return Text("Walking route map. Stops in order: \(stops). Along \(streets).")
    }
}

// MARK: - NorthIndicator

private struct NorthIndicator: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "location.north.fill")
                .font(.caption2)
            Text("N")
                .font(TypographyTokens.footnote.weight(.bold))
        }
        .foregroundStyle(WalkingRouteTokens.label)
        .accessibilityHidden(true)
    }
}

// MARK: - Paths

private extension Path {
    static func polyline(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
    }

    static func polygon(_ points: [CGPoint]) -> Path {
        var path = Self.polyline(points)
        path.closeSubpath()
        return path
    }

    static func arrowhead(at center: CGPoint, angle: CGFloat, length: CGFloat, width: CGFloat) -> Path {
        let forward = CGPoint(x: cos(angle), y: sin(angle))
        let side = CGPoint(x: -forward.y, y: forward.x)
        let tip = CGPoint(x: center.x + forward.x * length / 2, y: center.y + forward.y * length / 2)
        let back = CGPoint(x: center.x - forward.x * length / 2, y: center.y - forward.y * length / 2)
        return Path { path in
            path.move(to: tip)
            path.addLine(to: CGPoint(x: back.x + side.x * width / 2, y: back.y + side.y * width / 2))
            path.addLine(to: CGPoint(x: back.x - side.x * width / 2, y: back.y - side.y * width / 2))
            path.closeSubpath()
        }
    }
}
