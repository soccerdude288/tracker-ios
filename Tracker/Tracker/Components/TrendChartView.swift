// TrendChartView.swift — the reusable trend chart (the prototype TrendChart).
// The prototype is a hand-drawn SVG, so this is a faithful custom-Path port
// (decision NOT Swift Charts — its mark abstractions can't reproduce the exact
// pad/marker/ area geometry the prototype pins). ALL geometry comes from
// ChartModel (TrackerSnapshot, engine-backed and golden-tested); this view
// only strokes, fills, and places badges.
//
// Layers bottom→top : gridlines, event markers (coral dashed line + emoji
// badge), gradient area fill, faint raw line, dashed compare line, bold
// smoothed line, end dots.
//
// Standalone-usable: TrackerDetail and Insights pass their own
// series/events/range; `axid` defaults nil (passes AXID.detailChart).

import SwiftUI
import TrackerDomain
import TrackerSnapshot
import TrackerStats

struct TrendChartView: View {
    let tracker: TrackerSpec
    let series: [StatsSeriesPoint]
    let events: [ChartEvent]
    let totalDays: Int
    let rangeDays: Int
    var compare: ChartCompare?
    var height: Double = ChartModel.defaultHeight
    var axid: String?

    private var color: Color { DS.trackerColor(css: tracker.color) }
    private var compareColor: Color {
        DS.trackerColor(css: compare?.tracker.color ?? "")
    }

    var body: some View {
        GeometryReader { geo in
            chart(ChartModel(tracker: tracker, series: series, events: events,
                             totalDays: totalDays, rangeDays: rangeDays,
                             compare: compare,
                             width: geo.size.width, height: height))
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .axid(axid)
    }

    @ViewBuilder
    private func chart(_ model: ChartModel) -> some View {
        ZStack(alignment: .topLeading) {
            // gridlines at normalized 0 / 0.5 / 1
            Path { p in
                for y in model.gridlineYs {
                    p.move(to: CGPoint(x: ChartModel.padLeft, y: y))
                    p.addLine(to: CGPoint(x: model.width - ChartModel.padRight, y: y))
                }
            }
            .stroke(DS.hairline2, lineWidth: 1)

            // event markers: coral dashed line + emoji badge
            ForEach(model.markers) { marker in
                markerLayer(marker, model: model)
            }

            // gradient area under the smoothed line
            if let area = polyline(model.areaPoints, closed: true) {
                area.fill(areaGradient(model))
            }

            // faint raw line
            if let raw = polyline(model.rawPoints) {
                raw.stroke(color.opacity(0.22), style: StrokeStyle(
                    lineWidth: 1, lineCap: .round, lineJoin: .round))
            }

            // dashed compare smoothed line
            if let cmp = polyline(model.compareSmoothedPoints) {
                cmp.stroke(compareColor.opacity(0.9), style: StrokeStyle(
                    lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: [5, 4]))
            }

            // bold smoothed line
            if let sm = polyline(model.smoothedPoints) {
                sm.stroke(color, style: StrokeStyle(
                    lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }

            // end dots
            if let dot = model.endDot {
                endDot(dot, radius: 3.5, fill: color)
            }
            if let dot = model.compareEndDot {
                endDot(dot, radius: 3, fill: compareColor)
            }
        }
        .frame(width: model.width, height: model.height, alignment: .topLeading)
    }

    // ── pieces ─────────────────────────────────────────────────

    private func polyline(_ pts: [ChartModel.Point], closed: Bool = false) -> Path? {
        guard let first = pts.first else { return nil }
        var path = Path()
        path.move(to: CGPoint(x: first.x, y: first.y))
        for p in pts.dropFirst() {
            path.addLine(to: CGPoint(x: p.x, y: p.y))
        }
        if closed { path.closeSubpath() }
        return path
    }

    /// Vertical gradient, tracker color 18% → 0%, spanning the area path's
    /// own bounds (SVG objectBoundingBox semantics).
    private func areaGradient(_ model: ChartModel) -> LinearGradient {
        let top = model.areaPoints.map(\.y).min() ?? ChartModel.padTop
        let h = max(model.height, 1)
        return LinearGradient(
            colors: [color.opacity(0.18), color.opacity(0)],
            startPoint: UnitPoint(x: 0.5, y: top / h),
            endPoint: UnitPoint(x: 0.5, y: model.baselineY / h))
    }

    @ViewBuilder
    private func markerLayer(_ marker: ChartModel.Marker, model: ChartModel) -> some View {
        // dashed line from badge center down to the baseline
        Path { p in
            p.move(to: CGPoint(x: marker.x, y: model.markerBadgeCenterY))
            p.addLine(to: CGPoint(x: marker.x, y: model.baselineY))
        }
        .stroke(DS.coral.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))

        // emoji badge: surface circle, coral ring
        ZStack {
            Circle().fill(DS.surface)
            Circle().strokeBorder(DS.coral, lineWidth: 1.5)
            Text(marker.emoji).font(.system(size: 10))
        }
        .frame(width: ChartModel.markerBadgeRadius * 2,
               height: ChartModel.markerBadgeRadius * 2)
        .position(x: marker.x, y: model.markerBadgeCenterY)
    }

    private func endDot(_ dot: ChartModel.Point, radius: Double, fill: Color) -> some View {
        Circle()
            .fill(fill)
            .frame(width: radius * 2, height: radius * 2)
            .overlay(Circle().stroke(DS.surface, lineWidth: 2))
            .position(x: dot.x, y: dot.y)
    }
}
