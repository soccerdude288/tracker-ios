// StatsFactorsPatternsUnitTests.swift — named tests for the engine's
// load-bearing subtleties (golden vectors also cover these; the named tests
// make each quirk self-documenting): weekdayPattern's FIRST-index tie-break
// (the JS reduce uses strict >/<), trendPattern's if/else-if window split
// (totalDays−30 is PRIOR, totalDays−60 is in NEITHER window), and the
// placement of the tagCount<10 gate in the rankers rather than tagFactor.

import Testing
import TrackerStats

// ── tiny builders ───────────────────────────────────────────────────────────

private func numberTracker(_ id: String, cadence: String = "daily") -> StatsTracker {
    StatsTracker(id: id, type: .number, cadence: cadence, min: 0, max: 1)
}

private func snapshot(totalDays: Int = 100, trackers: [StatsTracker],
                      series: [String: [StatsSeriesPoint]],
                      dayTags: [Int: [String]] = [:], tags: [String] = []) -> StatsSnapshot {
    StatsSnapshot(totalDays: totalDays, trackers: trackers, events: [],
                  series: series, dayTags: dayTags, tags: tags)
}

// ── A. weekdayPattern first-index tie-break ─────────────────────────────────

@Suite struct WeekdayTieBreakTests {
    /// Build a series where every weekday bucket has exactly 4 samples of a
    /// chosen constant value (constants are float-exact, so ties are EXACT).
    private func series(bucketValues: [Double?]) -> [StatsSeriesPoint] {
        var pts: [StatsSeriesPoint] = []
        for week in 0..<4 {
            for dow in 0..<7 {
                if let v = bucketValues[dow] {
                    pts.append(StatsSeriesPoint(d: week * 7 + dow, dow: dow, v: v))
                }
            }
        }
        return pts
    }

    /// hi: strict `>` in the JS reduce means a later bucket EQUAL to the
    /// running max never replaces it — the LOWEST weekday index wins the tie.
    @Test func test_weekdayPattern_hiTie_firstIndexWins() throws {
        let t = numberTracker("t")
        // Buckets Sun…Sat: max 0.75 shared by Mon(1) and Wed(3); min 0.25 at Fri(5).
        let snap = snapshot(trackers: [t], series:
            ["t": series(bucketValues: [0.5, 0.75, 0.5, 0.75, 0.5, 0.25, nil])])
        let r = try #require(weekdayPattern(snap, t))
        #expect(r.hi == 1, "tied max must keep the FIRST (lowest) weekday index")
        #expect(r.lo == 5)
        #expect(r.spread == 0.5)
    }

    /// lo: same rule with strict `<` — tied minima keep the earlier index.
    @Test func test_weekdayPattern_loTie_firstIndexWins() throws {
        let t = numberTracker("t")
        // min 0.25 shared by Tue(2) and Sat(6); max 0.75 at Sun(0).
        let snap = snapshot(trackers: [t], series:
            ["t": series(bucketValues: [0.75, 0.5, 0.25, 0.5, nil, 0.5, 0.25])])
        let r = try #require(weekdayPattern(snap, t))
        #expect(r.lo == 2, "tied min must keep the FIRST (lowest) weekday index")
        #expect(r.hi == 0)
    }

    /// Degenerate tie: hi and lo may be the SAME bucket when all valid
    /// averages are equal — spread 0 then fails the 0.13 gate (sanity check
    /// that the reduce seeds from the first valid element, like JS).
    @Test func test_weekdayPattern_allEqual_spreadZero_gated() {
        let t = numberTracker("t")
        let snap = snapshot(trackers: [t], series:
            ["t": series(bucketValues: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5])])
        #expect(weekdayPattern(snap, t) == nil)
    }
}

// ── B. trendPattern if/else-if window split ─────────────────────────────────

@Suite struct TrendWindowSplitTests {
    private let t = numberTracker("t")

    /// One logged point per day over [d0, d1], value v.
    private func days(_ range: ClosedRange<Int>, _ v: Double) -> [StatsSeriesPoint] {
        range.map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: v) }
    }

    /// recent ⟺ d > 70, prior ⟺ ELSE d > 40 (totalDays = 100). A point at
    /// EXACTLY d = 70 (totalDays−30) falls into PRIOR — give prior only 7
    /// other points so the case passes the ≥8 gate solely because of it.
    @Test func test_trendPattern_boundaryDay70_isPrior() throws {
        // prior: 64…70 = 7 days + boundary day 70 included ⇒ counts 64…70 (7)?
        // Build prior as 64…70 (7 points) — only 7 unless d=70 counts as prior.
        let series = days(64...70, 0.25) + days(71...80, 0.75)
        let snap = snapshot(trackers: [t], series: ["t": series])
        // recent: 71…80 = 10 ≥ 8 ✓; prior: 64…70 = 7 points — passes ONLY if
        // d = 70 is classified prior (else 6 → nil).
        #expect(trendPattern(snap, t) == nil, "6 vs 7: need one more prior day")

        let series2 = days(63...70, 0.25) + days(71...80, 0.75)
        let snap2 = snapshot(trackers: [t], series: ["t": series2])
        let r = try #require(trendPattern(snap2, t),
                             "63…70 is 8 prior days only when d=70 lands in PRIOR")
        #expect(r.delta == 0.5)
        // avgRaw windows mirror the split: rawPrior covers [41, 70],
        // rawRecent [71, 100].
        #expect(r.rawPrior == 0.25)
        #expect(r.rawRecent == 0.75)
    }

    /// A point at EXACTLY d = 40 (totalDays−60) is in NEITHER window (strict
    /// > on the else-if): with prior holding 7 in-window points plus one at
    /// d = 40, the gate must still fail.
    @Test func test_trendPattern_boundaryDay40_isExcluded() {
        let series = days(40...40, 0.25) + days(64...70, 0.25) + days(71...80, 0.75)
        let snap = snapshot(trackers: [t], series: ["t": series])
        #expect(trendPattern(snap, t) == nil,
                "d=40 must not count toward the prior window (strict >)")

        // …but d = 41 does count (first prior day).
        let series2 = days(41...41, 0.25) + days(64...70, 0.25) + days(71...80, 0.75)
        let snap2 = snapshot(trackers: [t], series: ["t": series2])
        #expect(trendPattern(snap2, t) != nil)
    }

    /// A recent point at EXACTLY d = totalDays (the last day) is included —
    /// the recent window has no upper bound in the JS. 93…100 is 8 recent
    /// days ONLY if d = 100 counts, so #require proves inclusion.
    @Test func test_trendPattern_todayIncludedInRecent() throws {
        let s = days(63...70, 0.25) + days(93...100, 0.75)
        let snap = snapshot(trackers: [t], series: ["t": s])
        let r = try #require(trendPattern(snap, t))
        #expect(r.delta == 0.5)
    }
}

// ── C. the tagCount<10 gate lives in the RANKERS, not tagFactor ─────────────

@Suite struct TagGatePlacementTests {
    /// A tag on 9 days with ≥6 logged values per side: tagFactor itself
    /// returns a full result, but computeTagFactors (even ungated) and
    /// tagFactorsForTracker skip the tag entirely.
    @Test func test_tagCountGate_inRankersOnly() throws {
        let t = numberTracker("t")
        let pts = (0..<30).map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: Double($0) / 30) }
        let dayTags = Dictionary(uniqueKeysWithValues: (0..<9).map { ($0, ["g"]) })
        let snap = snapshot(trackers: [t], series: ["t": pts], dayTags: dayTags, tags: ["g"])

        let direct = try #require(tagFactor(snap, tagId: "g", tracker: t),
                                  "9-day tag still yields a direct result (nW=9 ≥ 6)")
        #expect(direct.nW == 9 && direct.nO == 21)

        #expect(computeTagFactors(snap, trackers: snap.trackers, minConf: 0, cap: 100).isEmpty,
                "tagCount<10 skips the tag in the ranker even ungated")
        #expect(tagFactorsForTracker(snap, "t", minConf: 0).isEmpty)
    }

    /// 10 tagged days flips the rankers on (ungated); the default conf ≥ 85
    /// floor still applies separately.
    @Test func test_tagCount10_surfacesInRankers() {
        let t = numberTracker("t")
        let pts = (0..<30).map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: Double($0) / 30) }
        let dayTags = Dictionary(uniqueKeysWithValues: (0..<10).map { ($0, ["g"]) })
        let snap = snapshot(trackers: [t], series: ["t": pts], dayTags: dayTags, tags: ["g"])
        #expect(computeTagFactors(snap, trackers: snap.trackers, minConf: 0, cap: 100).count == 1)
        #expect(tagFactorsForTracker(snap, "t", minConf: 0).count == 1)
    }
}
