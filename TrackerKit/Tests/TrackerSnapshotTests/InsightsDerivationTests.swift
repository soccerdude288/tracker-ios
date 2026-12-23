// InsightsDerivationTests.swift — Insights chart-surface input + derivation
// against the seeded mock store and the engine goldens. Pins: selector
// excludes note trackers, default selection = first chartable tracker, the
// r-badge display string for the golden pearson(sleep, impat) r =
// −0.560789578494126 → "r −0.56" (ALL overlapping days), compare-clearing
// guard, legend == marker filter, and that the compare overlay flows
// through the SAME engine path the smoothing goldens pin (sleepSmoothed90
// through ChartModel's compare layer).

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats

@Suite("Insights input builder + chart derivation")
struct InsightsDerivationTests {

    private func mockInput() async throws -> InsightsInputBuilder.InsightsInput {
        let mock = try await SharedMock.get()
        return InsightsInputBuilder.build(from: mock.domain,
                                          today: DomainConstants.demoToday,
                                          calendar: testCalendar)
    }

    private func trackerID(_ demoID: String) throws -> UUID {
        try #require(StoreSeeder.mockTrackerIDs[demoID])
    }

    // ── input builder ───────────────────────────────────────────────────────

    @Test("selector excludes note trackers, keeps store order")
    func selectorExcludesNotes() async throws {
        let input = try await mockInput()
        // demo declaration order minus the note tracker `mood`
        #expect(input.options.map(\.axKey) == ["impat", "thirst", "prod", "sleep", "head"])
        #expect(input.options.allSatisfy { $0.spec.kind != .note })
        #expect(input.totalDays == 154)
        #expect(input.chartEvents.map(\.id) == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
        #expect(input.chartEvents.map(\.day) == [12, 56, 95, 132])
    }

    @Test("options carry the engine series + latest entry value")
    func optionSeriesAndLatest() async throws {
        let input = try await mockInput()
        let mock = try await SharedMock.get()
        for option in input.options {
            #expect(option.series == mock.snap.series[option.id.uuidString])
        }
        let sleep = try #require(input.options.first { $0.axKey == "sleep" })
        // Store truth at d=154 is 6.8 (NOT the prototype's stale 7.5)
        #expect(sleep.latestValue?.numberValue == 6.8)
    }

    // ── selection defaults ───────────────────────────────────────

    @Test("default selection is the first chartable tracker")
    func defaultSelection() async throws {
        let input = try await mockInput()
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: nil, compareID: nil, rangeDays: 183))
        #expect(state.selected.axKey == "impat")
        #expect(state.compare == nil)
        // unknown id also falls back to the first option
        let unknown = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: UUID(), compareID: nil, rangeDays: 183))
        #expect(unknown.selected.axKey == "impat")
        // compare picker excludes the selected tracker
        #expect(state.compareOptions.map(\.axKey) == ["thirst", "prod", "sleep", "head"])
    }

    @Test("no chartable trackers → nil state")
    func emptyOptions() {
        let input = InsightsInputBuilder.InsightsInput(
            options: [], chartEvents: [], totalDays: 0,
            stats: StatsSnapshot(totalDays: 0, trackers: [], events: [],
                                 series: [:], dayTags: [:], tags: []))
        #expect(InsightsChartDerivation.derive(
            input: input, selectedID: nil, compareID: nil, rangeDays: 183) == nil)
    }

    // ── chart-card header ─────────────────────────────────────

    @Test("caption + Now label for the seeded sleep tracker")
    func captionAndNow() async throws {
        let input = try await mockInput()
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: try trackerID("sleep"), compareID: nil,
            rangeDays: 183))
        #expect(state.selected.axKey == "sleep")
        #expect(state.caption == "3–10h · smoothed")
        #expect(state.nowLabel == "Now 6.8h")
    }

    // ── r badge (golden-tested) ───────────────────────────────────

    @Test("r badge: impat vs sleep == engine pearsonPair, display 'r −0.56'")
    func rBadgeGolden() async throws {
        let input = try await mockInput()
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: try trackerID("impat"),
            compareID: try trackerID("sleep"), rangeDays: 183))
        let compare = try #require(state.compare)
        #expect(compare.option.axKey == "sleep")
        let badge = try #require(compare.rBadge)

        // engine truth — checksum r = −0.560789578494126, n = 133
        let pr = try #require(pearsonPair(input.stats,
                                          trackerID("impat").uuidString,
                                          trackerID("sleep").uuidString))
        #expect(tolerantEqual(pr.r, -0.560789578494126))
        #expect(pr.n == 133)

        // pinned display string (exact, U+2212 minus)
        #expect(badge.text == "r −0.56")
        #expect(badge.isPositive == false)
        #expect(badge.n == 133)
        #expect(badge.text == InsightsChartDerivation.rBadgeText(pr.r))
    }

    @Test("r badge text formatting branches")
    func rBadgeTextFormatting() {
        #expect(InsightsChartDerivation.rBadgeText(-0.560789578494126) == "r −0.56")
        #expect(InsightsChartDerivation.rBadgeText(0.5) == "r +0.50")    // explicit +
        #expect(InsightsChartDerivation.rBadgeText(-1) == "r −1.00")
        #expect(InsightsChartDerivation.rBadgeText(1) == "r +1.00")
        #expect(InsightsChartDerivation.rBadgeText(0) == "r 0.00")       // Prototype: no sign at 0
        #expect(InsightsChartDerivation.rBadgeText(0.28) == "r +0.28")
    }

    @Test("r badge absent when overlap < 20 days; chip still present")
    func rBadgeInsufficientOverlap() async throws {
        // hand-built input: two trackers, only 3 overlapping days
        let a = UUID(), b = UUID()
        func spec(_ id: UUID, _ name: String) -> TrackerSpec {
            TrackerSpec(id: id.uuidString, name: name, emoji: "🧪",
                        color: "var(--teal)", kind: .scale, cadence: .daily,
                        min: 0, max: 5, unit: nil, options: nil)
        }
        let pts = (0...2).map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: 2) }
        let stats = StatsSnapshot(
            totalDays: 10,
            trackers: [a, b].map {
                StatsTracker(id: $0.uuidString, type: .scale, cadence: "daily",
                             min: 0, max: 5)
            },
            events: [],
            series: [a.uuidString: pts, b.uuidString: pts],
            dayTags: [:], tags: [])
        let input = InsightsInputBuilder.InsightsInput(
            options: [
                .init(id: a, axKey: a.uuidString, spec: spec(a, "A"),
                      series: pts, latestValue: .number(2)),
                .init(id: b, axKey: b.uuidString, spec: spec(b, "B"),
                      series: pts, latestValue: .number(2)),
            ],
            chartEvents: [], totalDays: 10, stats: stats)
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: a, compareID: b, rangeDays: 183))
        let compare = try #require(state.compare)               // chip shows
        #expect(compare.rBadge == nil)                          // no badge (n < 20)
    }

    // ── compare guard ────────────────────────────────────────────

    @Test("compare equal to the selection is dropped")
    func compareEqualsSelection() async throws {
        let input = try await mockInput()
        let sleep = try trackerID("sleep")
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: sleep, compareID: sleep, rangeDays: 183))
        #expect(state.compare == nil)
    }

    // ── legend == marker filter ──────────────────────────────────

    @Test("legend lists exactly the in-range events, matching the markers")
    func legendMatchesMarkers() async throws {
        let input = try await mockInput()
        let impat = try #require(input.options.first { $0.axKey == "impat" })
        for rangeDays in [31, 92, 183, 9999] {
            let state = try #require(InsightsChartDerivation.derive(
                input: input, selectedID: impat.id, compareID: nil,
                rangeDays: rangeDays))
            let model = ChartModel(tracker: impat.spec, series: impat.series,
                                   events: input.chartEvents,
                                   totalDays: input.totalDays,
                                   rangeDays: rangeDays)
            #expect(state.legend.map(\.id) == model.markers.map(\.id),
                    "range \(rangeDays)")
        }
        // spot values: 1M shows only Cut caffeine (d 132 ≥ 154−31)
        let oneMonth = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: impat.id, compareID: nil, rangeDays: 31))
        #expect(oneMonth.legend.map(\.id) == ["ev_caf"])
        let sixMonths = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: impat.id, compareID: nil, rangeDays: 183))
        #expect(sixMonths.legend.count == 4)
    }

    // ── compare overlay == engine golden path ─────────────

    /// The compare overlay must come from the exact engine path the smoothing
    /// goldens pin: impat main + sleep compare at days=90 through ChartModel
    /// reproduces golden-mock smoothing.sleepSmoothed90 on the COMPARE series
    /// (the golden-parity test ran it as the main series).
    @Test("compare overlay series reproduces the sleepSmoothed90 golden")
    func compareOverlayGoldenParity() async throws {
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

        let input = try await mockInput()
        let impat = try #require(input.options.first { $0.axKey == "impat" })
        let state = try #require(InsightsChartDerivation.derive(
            input: input, selectedID: impat.id,
            compareID: try trackerID("sleep"), rangeDays: 90))
        let compare = try #require(state.compare)

        let model = ChartModel(
            tracker: impat.spec, series: impat.series,
            events: input.chartEvents, totalDays: input.totalDays,
            rangeDays: 90,
            compare: ChartCompare(tracker: compare.option.spec,
                                  series: compare.option.series))
        let cs = try #require(model.compareSeries)
        #expect(cs.window == golden.win)
        #expect(cs.startD == golden.startD)
        #expect(cs.endD == golden.endD)
        #expect(cs.sm.count == golden.sm.count)
        for (a, e) in zip(cs.sm, golden.sm) {
            #expect(a.d == e.d)
            #expect(tolerantEqual(a.n, e.n), "sm d=\(a.d): \(a.n) ≉ \(e.n)")
        }
        // and the dashed polyline is exactly those vectors through x/y
        #expect(model.compareSmoothedPoints.count == golden.sm.count)
        for (geo, e) in zip(model.compareSmoothedPoints, golden.sm) {
            #expect(geo.x == model.x(forDay: e.d))
            #expect(tolerantEqual(geo.y, model.y(forNorm: e.n)))
        }
    }
}
