// SmoothingGoldenTests.swift — replay of golden-mock.json's "smoothing"
// block: the window table for all seven day counts and the full
// raw+smoothed sleep series at days=90, computed from the decoded
// snapshot-mock.json input exactly like the JS TrendChart `seriesFor`.

import Testing
import TrackerStats

@Suite("golden-mock smoothing replay")
struct SmoothingGoldenTests {

    @Test(arguments: StatsFixtures.mockSmoothing.winEntries)
    func smoothingWindow_winTable(_ entry: GoldenMockSmoothing.WinEntry) {
        #expect(smoothingWindow(rangeDays: entry.days) == entry.win)
    }

    @Test func sleepSmoothed90_goldenReplay() throws {
        let snap = StatsFixtures.snapshot
        let tracker = try #require(snap.trackers.first { $0.id == "sleep" })
        let series = try #require(snap.series["sleep"])
        let golden = StatsFixtures.mockSmoothing.smoothing.sleepSmoothed90

        let result = trendSeries(tracker: tracker, series: series,
                                 totalDays: snap.totalDays, days: 90)

        // Scalars: exact (integer rule)
        #expect(result.window == golden.win)
        #expect(result.startD == golden.startD)   // max(0, 154 − 90) = 64
        #expect(result.endD == golden.endD)
        #expect(result.raw.count == golden.raw.count)
        #expect(result.sm.count == golden.sm.count)

        // Element-wise raw AND sm: d exact, n within the golden tolerance —
        // driven through the generic GoldenJSON comparator (the reuse path).
        let expected = try #require(
            StatsFixtures.decode("golden-mock", as: GoldenJSON.self)["smoothing"]?["sleepSmoothed90"])
        let actual = GoldenJSON.object([
            "win": .int(result.window),
            "startD": .int(result.startD),
            "endD": .int(result.endD),
            "raw": .array(result.raw.map { .object(["d": .int($0.d), "n": .number($0.n)]) }),
            "sm": .array(result.sm.map { .object(["d": .int($0.d), "n": .number($0.n)]) }),
        ])
        assertGoldenEqual(actual, expected)
    }

    /// Same series, but driven through the standalone `smoothed` primitive on
    /// the golden RAW points — pins `smoothed` itself (not just trendSeries).
    @Test func sleepSmoothed90_smoothedPrimitive() {
        let golden = StatsFixtures.mockSmoothing.smoothing.sleepSmoothed90
        let raw = golden.raw.map { NormPoint(d: $0.d, n: $0.n) }
        let sm = smoothed(raw, window: golden.win)
        #expect(sm.count == golden.sm.count)
        for (a, e) in zip(sm, golden.sm) {
            #expect(a.d == e.d)
            assertGoldenEqual(a.n, e.n)
        }
    }
}
