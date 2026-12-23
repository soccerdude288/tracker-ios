// ChartModelTests.swift — TrendChart geometry math + GOLDEN PARITY. The
// contract (exit criteria) is "ChartModel matches StatsEngine smoothed
// output exactly for seeded data": the seeded mock store's sleep series at
// days=90, driven through ChartModel, must reproduce golden-mock.json's
// smoothing.sleepSmoothed90 block (d exact, n tolerant) — the
// same vectors SmoothingGoldenTests pins on the raw engine. Fixture loading
// + tolerant comparator come from SnapshotTestSupport (TrackerStatsTests'
// helpers aren't sharable across test targets; this target's mirror is the
// precedent).

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerViewState

@Suite("ChartModel geometry + golden parity")
struct ChartModelTests {

    // ── helpers ─────────────────────────────────────────────────────────────

    private func spec(_ kind: TrackerKind = .scale,
                      min: Int? = 0, max: Int? = 5,
                      unit: String? = nil, options: [String]? = nil) -> TrackerSpec {
        TrackerSpec(id: "t", name: "T", emoji: "📈", color: "var(--teal)",
                    kind: kind, cadence: .daily,
                    min: min, max: max, unit: unit, options: options)
    }

    private func pt(_ d: Int, _ v: Double?) -> StatsSeriesPoint {
        StatsSeriesPoint(d: d, dow: d % 7, v: v)
    }

    /// The seeded-mock sleep tracker (spec + engine series + totalDays).
    private func mockSleep() async throws
        -> (spec: TrackerSpec, series: [StatsSeriesPoint], totalDays: Int) {
        let mock = try await SharedMock.get()
        let sleepUUID = try #require(StoreSeeder.mockTrackerIDs["sleep"])
        let stored = try #require(mock.domain.activeTrackers.first { $0.id == sleepUUID })
        let series = try #require(mock.snap.series[sleepUUID.uuidString])
        return (stored.spec, series, mock.snap.totalDays)
    }

    // ── geometry: pad constants + x/y corner mapping ────────────────────────

    @Test func padConstants_matchPrototype() {
        // Prototype: pad = { l:6, r:6, t:18, b:8 }
        #expect(ChartModel.padLeft == 6)
        #expect(ChartModel.padRight == 6)
        #expect(ChartModel.padTop == 18)
        #expect(ChartModel.padBottom == 8)
        #expect(ChartModel.defaultWidth == 338)
        #expect(ChartModel.defaultHeight == 158)
    }

    @Test func xyMapping_corners() {
        // totalDays 100, range 50 → domain [50, 100]
        let m = ChartModel(tracker: spec(), series: [pt(75, 2.5)], events: [],
                           totalDays: 100, rangeDays: 50)
        let xMid: Double = 6 + 0.5 * 326                    // pad.l + iw/2
        let yMid: Double = 18 + 0.5 * 132                   // pad.t + ih/2
        #expect(m.x(forDay: 50) == 6.0)                     // pad.l
        #expect(m.x(forDay: 100) == 332.0)                  // W − pad.r
        #expect(m.x(forDay: 75) == xMid)                    // midpoint
        #expect(m.y(forNorm: 1) == 18.0)                    // pad.t
        #expect(m.y(forNorm: 0) == 150.0)                   // H − pad.b (baseline)
        #expect(m.y(forNorm: 0.5) == yMid)
        #expect(m.baselineY == 150)
        #expect(m.innerWidth == 326)
        #expect(m.innerHeight == 132)
    }

    @Test func xyMapping_degenerateDomain_usesGuardDenominator() {
        // `(endD-startD||1)` — totalDays 0 ⇒ startD == endD == 0.
        let m = ChartModel(tracker: spec(), series: [pt(0, 3)], events: [],
                           totalDays: 0, rangeDays: 31)
        #expect(m.x(forDay: 0) == 6)             // no division by zero
        #expect(m.x(forDay: 0).isFinite)
        #expect(m.rawPoints.count == 1)
    }

    @Test func rawAndSmoothedPoints_areEngineSeriesThroughXY() {
        let series = [pt(40, 0), pt(60, 1), pt(70, 5), pt(80, nil), pt(90, 2.5)]
        let m = ChartModel(tracker: spec(), series: series, events: [],
                           totalDays: 100, rangeDays: 50)
        // in-range logged points: d 60, 70, 90 (40 out of range, 80 unlogged)
        #expect(m.series.raw.map(\.d) == [60, 70, 90])
        #expect(m.rawPoints.count == 3)
        #expect(m.smoothedPoints.count == 3)
        for (geo, norm) in zip(m.rawPoints, m.series.raw) {
            #expect(geo.x == m.x(forDay: norm.d))
            #expect(geo.y == m.y(forNorm: norm.n))
        }
        for (geo, norm) in zip(m.smoothedPoints, m.series.sm) {
            #expect(geo.x == m.x(forDay: norm.d))
            #expect(geo.y == m.y(forNorm: norm.n))
        }
    }

    // ── area path ───────────────────────────────────────────────────────────

    @Test func areaPath_closesToBaseline() {
        let series = [pt(60, 1), pt(70, 5), pt(90, 2.5)]
        let m = ChartModel(tracker: spec(), series: series, events: [],
                           totalDays: 100, rangeDays: 50)
        // sm points, then (x_last, baseline), (x_first, baseline), Z
        #expect(m.areaPoints.count == m.smoothedPoints.count + 2)
        #expect(m.areaPoints.prefix(m.smoothedPoints.count).elementsEqual(m.smoothedPoints))
        let closure = m.areaPoints.suffix(2)
        #expect(closure.first?.x == m.smoothedPoints.last?.x)
        #expect(closure.first?.y == m.baselineY)
        #expect(closure.last?.x == m.smoothedPoints.first?.x)
        #expect(closure.last?.y == m.baselineY)
        #expect(m.endDot == m.smoothedPoints.last)
    }

    @Test func emptySeries_yieldsEmptyGeometry() {
        let m = ChartModel(tracker: spec(), series: [], events: [],
                           totalDays: 100, rangeDays: 50)
        #expect(m.rawPoints.isEmpty)
        #expect(m.smoothedPoints.isEmpty)
        #expect(m.areaPoints.isEmpty)
        #expect(m.endDot == nil)

        // note tracker: normVal nil ⇒ engine drops every point
        let note = ChartModel(tracker: spec(.note, min: nil, max: nil),
                              series: [pt(90, nil)], events: [],
                              totalDays: 100, rangeDays: 50)
        #expect(note.rawPoints.isEmpty && note.areaPoints.isEmpty)
    }

    // ── event markers ────────────────────────────────────────────

    @Test func eventMarkers_filterToVisibleRange() {
        let events = [
            ChartEvent(id: "before", day: 40, emoji: "💊", title: "Out of range"),
            ChartEvent(id: "edgeLo", day: 50, emoji: "⚽️", title: "At startD"),
            ChartEvent(id: "mid", day: 75, emoji: "☕️", title: "Mid"),
            ChartEvent(id: "edgeHi", day: 100, emoji: "🗂️", title: "At endD"),
            ChartEvent(id: "future", day: 101, emoji: "🚀", title: "Beyond endD"),
        ]
        let m = ChartModel(tracker: spec(), series: [pt(75, 2.5)], events: events,
                           totalDays: 100, rangeDays: 50)
        #expect(m.markers.map(\.id) == ["edgeLo", "mid", "edgeHi"])   // inclusive bounds, input order
        #expect(m.markers[0].x == m.x(forDay: 50))
        #expect(m.markers[1].x == m.x(forDay: 75))
        // legend data source — emoji + title ride on the marker
        #expect(m.markers.map(\.emoji) == ["⚽️", "☕️", "🗂️"])
        #expect(m.markers.map(\.title) == ["At startD", "Mid", "At endD"])
        // badge geometry: center 12 above plot top, line down to baseline
        #expect(m.markerBadgeCenterY == 6)
        #expect(ChartModel.markerBadgeRadius == 9)
    }

    // ── gridlines ────────────────────────────────────────────────

    @Test func gridlines_threeAtNormalizedLevels() {
        let m = ChartModel(tracker: spec(), series: [], events: [],
                           totalDays: 100, rangeDays: 50)
        // pad.t + g·ih for g in [0, 0.5, 1]
        let expected: [Double] = [18, 84, 150]
        #expect(m.gridlineYs == expected)
    }

    // ── scale caption ────────────────────────────────────────────

    @Test func scaleCaption_allKinds() {
        #expect(ChartModel(tracker: spec(.scale, min: 0, max: 5), series: [],
                           events: [], totalDays: 10, rangeDays: 31).scaleCaption == "0–5")
        #expect(ChartModel(tracker: spec(.number, min: 3, max: 10, unit: "h"), series: [],
                           events: [], totalDays: 10, rangeDays: 31).scaleCaption == "3–10h")
        #expect(ChartModel(tracker: spec(.number, min: 0, max: 12), series: [],
                           events: [], totalDays: 10, rangeDays: 31).scaleCaption == "0–12")
        #expect(ChartModel(tracker: spec(.options, min: nil, max: nil,
                                         options: ["Not productive", "Mixed", "Productive"]),
                           series: [], events: [], totalDays: 10, rangeDays: 31)
            .scaleCaption == "Not productive → Productive")
        #expect(ChartModel(tracker: spec(.yesno, min: nil, max: nil), series: [],
                           events: [], totalDays: 10, rangeDays: 31).scaleCaption == "No → Yes")
        #expect(ChartModel(tracker: spec(.note, min: nil, max: nil), series: [],
                           events: [], totalDays: 10, rangeDays: 31).scaleCaption == "")
    }

    // ── range windows ─────────────────────────────────

    @Test func chartRange_prototypeTable() {
        // Prototype: [['1M',31],['3M',92],['6M',183],['All',9999]]
        #expect(ChartRange.allCases.map(\.label) == ["1M", "3M", "6M", "All"])
        #expect(ChartRange.allCases.map(\.days) == [31, 92, 183, 9999])
        #expect(ChartRange.allCases.map(\.axidKey) == ["1m", "3m", "6m", "all"])
        #expect(ChartRange.default == .sixMonths)
    }

    @Test func rangeWindows_smoothingBoundaries() {
        // 31 → 3 (clamped), 92 → 4, 183 → 8, 9999 → 21 (clamped)
        for (range, win) in [(ChartRange.oneMonth, 3), (.threeMonths, 4),
                             (.sixMonths, 8), (.all, 21)] {
            let m = ChartModel(tracker: spec(), series: [pt(5, 2)], events: [],
                               totalDays: 100, rangeDays: range.days)
            #expect(m.series.window == win, "\(range)")
        }
    }

    @Test func allRange_andRangeBeyondHistory_clampStartToZero() async throws {
        let sleep = try await mockSleep()
        let m = ChartModel(tracker: sleep.spec, series: sleep.series, events: [],
                           totalDays: sleep.totalDays, rangeDays: ChartRange.all.days)
        #expect(m.series.startD == 0)                       // max(0, 154 − 9999)
        #expect(m.series.endD == 154)
        #expect(m.series.window == 21)
        #expect(m.series.raw.count == 155)                  // sleep logs every demo day
        #expect(m.x(forDay: 0) == 6)
        #expect(m.x(forDay: 154) == 332)

        // any range > history behaves identically at the domain level
        let m2 = ChartModel(tracker: spec(), series: [pt(3, 1)], events: [],
                            totalDays: 10, rangeDays: 92)
        #expect(m2.series.startD == 0)
        #expect(m2.series.endD == 10)
    }

    // ── compare layer (used) ─────────────────────────────

    @Test func compareLayer_smoothedOnly() throws {
        let cmp = ChartCompare(tracker: spec(.scale, min: 0, max: 5),
                               series: [pt(60, 1), pt(70, 3)])
        let m = ChartModel(tracker: spec(), series: [pt(75, 2.5)], events: [],
                           totalDays: 100, rangeDays: 50, compare: cmp)
        let cs = try #require(m.compareSeries)
        #expect(cs.sm.count == 2)
        #expect(m.compareSmoothedPoints.count == 2)
        #expect(m.compareEndDot == m.compareSmoothedPoints.last)
        for (geo, norm) in zip(m.compareSmoothedPoints, cs.sm) {
            #expect(geo.x == m.x(forDay: norm.d))
            #expect(geo.y == m.y(forNorm: norm.n))
        }

        let plain = ChartModel(tracker: spec(), series: [pt(75, 2.5)], events: [],
                               totalDays: 100, rangeDays: 50)
        #expect(plain.compareSeries == nil)
        #expect(plain.compareSmoothedPoints.isEmpty)
        #expect(plain.compareEndDot == nil)
    }

    // ── GOLDEN PARITY (exit criterion) ──────────────────────

    /// Seeded mock store → ChartModel(sleep, days: 90) must reproduce
    /// golden-mock.json smoothing.sleepSmoothed90 (the engine goldens):
    /// win/startD/endD exact, raw+sm element-wise d exact / n-tolerant.
    @Test func goldenParity_sleepSmoothed90() async throws {
        struct File: Decodable {
            let smoothing: Block
            struct Block: Decodable { let sleepSmoothed90: Series }
            struct Series: Decodable {
                let win: Int, startD: Int, endD: Int
                let raw: [Pt], sm: [Pt]
            }
            struct Pt: Decodable { let d: Int; let n: Double }
        }
        let golden = try JSONDecoder()
            .decode(File.self, from: FixturePaths.statsFixture("golden-mock"))
            .smoothing.sleepSmoothed90

        let sleep = try await mockSleep()
        let m = ChartModel(tracker: sleep.spec, series: sleep.series, events: [],
                           totalDays: sleep.totalDays, rangeDays: 90)

        #expect(m.series.window == golden.win)
        #expect(m.series.startD == golden.startD)
        #expect(m.series.endD == golden.endD)
        #expect(m.series.raw.count == golden.raw.count)
        #expect(m.series.sm.count == golden.sm.count)
        for (a, e) in zip(m.series.raw, golden.raw) {
            #expect(a.d == e.d)
            #expect(tolerantEqual(a.n, e.n), "raw d=\(a.d): \(a.n) ≉ \(e.n)")
        }
        for (a, e) in zip(m.series.sm, golden.sm) {
            #expect(a.d == e.d)
            #expect(tolerantEqual(a.n, e.n), "sm d=\(a.d): \(a.n) ≉ \(e.n)")
        }

        // and the plotted geometry is exactly those vectors through x/y
        for (geo, e) in zip(m.smoothedPoints, golden.sm) {
            #expect(geo.x == m.x(forDay: e.d))
            #expect(tolerantEqual(geo.y, m.y(forNorm: e.n)))
        }
    }
}
