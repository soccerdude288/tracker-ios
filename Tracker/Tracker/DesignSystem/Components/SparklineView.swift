// SparklineView.swift — 64×26 polyline of the last 22 non-nil
// normalized points, 2 pt round stroke + 2.6 pt dot on the last point; an
// empty fixed-size spacer when fewer than 2 points. All geometry comes from
// SparklineModel (TrackerKit).

import SwiftUI
import TrackerViewState

struct Sparkline: View {
    /// Series already mapped through `normVal` (0…1); nil = unlogged day.
    let normalizedValues: [Double?]
    var color: Color = DS.ink3
    var width: Double = SparklineModel.defaultWidth
    var height: Double = SparklineModel.defaultHeight
    var axid: String?

    var body: some View {
        let pts = SparklineModel.points(normalizedValues: normalizedValues,
                                        width: width, height: height)
        Canvas { context, _ in
            guard let last = pts.last else { return }   // Empty spacer
            var path = Path()
            path.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
            for p in pts.dropFirst() {
                path.addLine(to: CGPoint(x: p.x, y: p.y))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(
                lineWidth: DesignTokens.Metrics.sparklineStrokeWidth,
                lineCap: .round, lineJoin: .round))
            let r = DesignTokens.Metrics.sparklineDotRadius
            context.fill(
                Path(ellipseIn: CGRect(x: last.x - r, y: last.y - r,
                                       width: 2 * r, height: 2 * r)),
                with: .color(color))
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
        .axid(axid)
    }
}
