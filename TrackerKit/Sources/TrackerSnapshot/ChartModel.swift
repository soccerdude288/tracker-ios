// ChartModel.swift — pure domain→plot-point model for the TrendChart component
// (the prototype TrendChart lines 27-66).
//
// PLACEMENT: this lives in TrackerSnapshot, NOT
// TrackerViewState. The contract is "ChartModel matches engine goldens", which
// is strongest when the model CALLS the engine's `trendSeries` / `smoothed`
// itself — the exact code path SmoothingGoldenTests pins — instead of accepting
// a hand-converted copy of its output that could drift. That requires a
// TrackerStats dependency, which TrackerViewState must not gain (decision:
// TrackerViewState deps TrackerDomain only). TrackerSnapshot is the established
// "sees the whole stack" layer (adapter, TodayInputBuilder) and already deps
// TrackerDomain + TrackerStats + TrackerViewState, so the model slots in with
// zero Package.swift changes.
//
// Everything here is geometry + filtering; the view (app target
// TrendChartView) only strokes/fills these points. Coordinate convention:
// origin top-left, y down — identical to the prototype's SVG.

import TrackerDomain
import TrackerStats

/// An event as the chart sees it: day offset already resolved (callers map
/// DayKey → engine day index via StatsSnapshotBuilder.Output.dayIndex).
/// `title` rides along for the event legend, which lists exactly the
/// in-range markers.
public struct ChartEvent: Sendable, Equatable {
    public let id: String
    public let day: Int
    public let emoji: String
    public let title: String

    public init(id: String, day: Int, emoji: String, title: String) {
        self.id = id
        self.day = day
        self.emoji = emoji
        self.title = title
    }
}

/// Optional compare overlay input (dashed smoothed line only), wired up by
/// Insights).
public struct ChartCompare: Sendable, Equatable {
    public let tracker: TrackerSpec
    public let series: [StatsSeriesPoint]

    public init(tracker: TrackerSpec, series: [StatsSeriesPoint]) {
        self.tracker = tracker
        self.series = series
    }
}

public struct ChartModel: Sendable, Equatable {

    /// A plot point in view coordinates.
    public struct Point: Sendable, Equatable {
        public let x: Double
        public let y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// An in-range event marker: vertical dashed line at `x` from
    /// `markerBadgeCenterY` down to `baselineY`, topped by an emoji badge
    /// (circle r `markerBadgeRadius` centered at (x, markerBadgeCenterY)).
    public struct Marker: Sendable, Equatable, Identifiable {
        public let id: String
        public let day: Int
        public let emoji: String
        public let title: String
        public let x: Double

        public init(id: String, day: Int, emoji: String, title: String, x: Double) {
            self.id = id
            self.day = day
            self.emoji = emoji
            self.title = title
            self.x = x
        }
    }

    // ── locked constants ────────────────────────
    /// `pad = { l:6, r:6, t:18, b:8 }`.
    public static let padLeft: Double = 6
    public static let padRight: Double = 6
    public static let padTop: Double = 18
    public static let padBottom: Double = 8
    /// Prototype defaults `W = 338, H = 158`.
    public static let defaultWidth: Double = 338
    public static let defaultHeight: Double = 158
    /// Badge circle r=9 centered 12 above the plot top.
    public static let markerBadgeRadius: Double = 9
    public static let markerBadgeRise: Double = 12
    /// Normalized gridline levels.
    public static let gridLevels: [Double] = [0, 0.5, 1]

    // ── inputs (echoed) ─────────────────────────────────────────────────────
    public let width: Double
    public let height: Double
    public let rangeDays: Int

    // ── engine outputs (the golden-tested code path) ────────────────────────
    /// `trendSeries(tracker:series:totalDays:days:)` — raw + smoothed
    /// NormPoints, startD/endD, window. Chart data == engine goldens by
    /// construction.
    public let series: TrendSeries
    public let compareSeries: TrendSeries?

    // ── geometry outputs ────────────────────────────────────────────────────
    /// Faint raw polyline, one point per logged in-range day.
    public let rawPoints: [Point]
    /// Bold smoothed polyline.
    public let smoothedPoints: [Point]
    /// Gradient area: smoothed points + two baseline closure points
    /// `(x_last, baseline), (x_first, baseline)` then close. Empty when the
    /// smoothed series is empty.
    public let areaPoints: [Point]
    /// End dot on the last smoothed point; nil when no points.
    public let endDot: Point?
    /// Compare overlay: dashed smoothed polyline + end dot.
    public let compareSmoothedPoints: [Point]
    public let compareEndDot: Point?
    /// In-range event markers, input order.
    public let markers: [Marker]
    /// Three gridline y's at normalized 0 / 0.5 / 1 levels — prototype draws
    /// them top-down as `pad.t + g·ih` for g in [0, 0.5, 1].
    public let gridlineYs: [Double]
    /// Header caption per kind, e.g. "3–10h".
    public let scaleCaption: String

    // ── derived frame values ────────────────────────────────────────────────
    public var innerWidth: Double { width - Self.padLeft - Self.padRight }
    public var innerHeight: Double { height - Self.padTop - Self.padBottom }
    /// y of normalized 0 — also the area-fill closure line.
    public var baselineY: Double { Self.padTop + innerHeight }
    /// Marker badge center (and dashed-line top): `pad.t − 12`.
    public var markerBadgeCenterY: Double { Self.padTop - Self.markerBadgeRise }

    private let startD: Int
    private let endD: Int

    /// `x = pad.l + ((d−startD)/(endD−startD||1))·iw`.
    public func x(forDay d: Int) -> Double {
        let span = endD - startD
        return Self.padLeft + Double(d - startD) / Double(span == 0 ? 1 : span) * innerWidth
    }

    /// `yN = pad.t + (1−n)·ih`.
    public func y(forNorm n: Double) -> Double {
        Self.padTop + (1 - n) * innerHeight
    }

    // ── construction ────────────────────────────────────────────────────────
    /// - Parameters:
    ///   - tracker: the tracker's pure spec (provides kind/min/max/options for
    ///     the engine's `normVal` and the scale caption).
    ///   - series: the tracker's engine series points (StatsSnapshot.series).
    ///   - events: chart events with resolved day offsets; filtered to
    ///     `startD ≤ day ≤ endD` for markers + legend.
    ///   - totalDays: today's day offset (StatsSnapshot.totalDays).
    ///   - rangeDays: requested range (ChartRange.days — 31/92/183/9999, or
    ///     any literal like the goldens' 90).
    public init(tracker: TrackerSpec,
                series: [StatsSeriesPoint],
                events: [ChartEvent],
                totalDays: Int,
                rangeDays: Int,
                compare: ChartCompare? = nil,
                width: Double = ChartModel.defaultWidth,
                height: Double = ChartModel.defaultHeight) {
        self.width = width
        self.height = height
        self.rangeDays = rangeDays

        // The engine path the goldens pin (StatsSmoothing.trendSeries — the
        // JS `seriesFor` closure): range window, normVal mapping, centered MA.
        let main = trendSeries(tracker: Self.statsTracker(for: tracker),
                               series: series, totalDays: totalDays, days: rangeDays)
        self.series = main
        startD = main.startD
        endD = main.endD

        let cmp = compare.map {
            trendSeries(tracker: Self.statsTracker(for: $0.tracker),
                        series: $0.series, totalDays: totalDays, days: rangeDays)
        }
        compareSeries = cmp

        // Local mapping mirrors x(forDay:)/y(forNorm:) (self isn't usable yet).
        let iw = width - Self.padLeft - Self.padRight
        let ih = height - Self.padTop - Self.padBottom
        let span = main.endD - main.startD
        let sD = main.startD
        func px(_ d: Int) -> Double {
            Self.padLeft + Double(d - sD) / Double(span == 0 ? 1 : span) * iw
        }
        func py(_ n: Double) -> Double { Self.padTop + (1 - n) * ih }
        func plot(_ pts: [NormPoint]) -> [Point] {
            pts.map { Point(x: px($0.d), y: py($0.n)) }
        }

        rawPoints = plot(main.raw)
        let sm = plot(main.sm)
        smoothedPoints = sm
        if let last = sm.last, let first = sm.first {
            areaPoints = sm + [Point(x: last.x, y: Self.padTop + ih),
                               Point(x: first.x, y: Self.padTop + ih)]
            endDot = last
        } else {
            areaPoints = []
            endDot = nil
        }

        let cmpPts = cmp.map { plot($0.sm) } ?? []
        compareSmoothedPoints = cmpPts
        compareEndDot = cmpPts.last

        markers = events
            .filter { $0.day >= main.startD && $0.day <= main.endD }
            .map { Marker(id: $0.id, day: $0.day, emoji: $0.emoji,
                          title: $0.title, x: px($0.day)) }

        gridlineYs = Self.gridLevels.map { Self.padTop + $0 * ih }
        scaleCaption = TrackerDomain.scaleCaption(tracker)
    }

    /// TrackerSpec → engine tracker, the same mapping StatsSnapshotBuilder
    /// uses (TrackerKind raw values == TrackerType raw values).
    static func statsTracker(for spec: TrackerSpec) -> StatsTracker {
        StatsTracker(
            id: spec.id,
            type: TrackerType(rawValue: spec.kind.rawValue) ?? .scale,
            cadence: spec.cadence.rawValue,
            min: spec.min.map(Double.init),
            max: spec.max.map(Double.init),
            optionCount: spec.options?.count
        )
    }
}
