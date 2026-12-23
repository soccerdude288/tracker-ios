// StatsUnitTests.swift — explicit boundary/semantics tests for the
// primitives (the goldens also cover most of these; the named tests make
// the load-bearing JS quirks self-documenting), plus snapshot-decoding,
// normVal and avgRaw unit coverage.

import Testing
import TrackerStats

// ── guardDenom: JS `x || 1e-9` ──────────────────────────────────────────────

@Suite struct GuardDenomTests {
    @Test func test_guardDenom_firesOnZeroNegativeZeroNaN() {
        #expect(guardDenom(0) == 1e-9)
        #expect(guardDenom(-0.0) == 1e-9)          // -0 is falsy in JS
        #expect(guardDenom(.nan) == 1e-9)          // NaN is falsy in JS
    }

    @Test func test_guardDenom_passesThroughEverythingElse() {
        #expect(guardDenom(2.5) == 2.5)
        #expect(guardDenom(-3) == -3)              // negative non-zero is truthy
        #expect(guardDenom(1e-300) == 1e-300)      // tiny but non-zero
        #expect(guardDenom(.infinity) == .infinity)
    }
}

// ── mean / variance JS edge semantics ───────────────────────────────────────

@Suite struct MeanVarianceTests {
    @Test func test_mean_empty_isNaN_likeJSZeroOverZero() {
        #expect(mean([]).isNaN)
    }

    @Test func test_variance_belowTwo_isZero_notNaN() {
        #expect(variance([]) == 0)
        #expect(variance([42]) == 0)
        // n<2 guard runs BEFORE the mean default — even a NaN precomputed
        // mean can't leak through (JS evaluates the length check first).
        #expect(variance([42], mean: .nan) == 0)
    }

    @Test func test_variance_precomputedMean_matchesSelfComputed() {
        let a = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7]
        #expect(variance(a, mean: mean(a)) == variance(a))
    }
}

// ── label + conf boundaries ─────────────────────────────────────────────────

@Suite struct LabelBoundaryTests {
    /// p exactly on 0.01/0.05/0.1 falls into the WEAKER bucket (strict `<`).
    @Test func test_sigLabel_boundary_strict() {
        #expect(sigLabel(0.01) == .likely)
        #expect(sigLabel(0.05) == .possible)
        #expect(sigLabel(0.1) == .weak)
        #expect(sigLabel(0.01.nextDown) == .strong)
        #expect(sigLabel(0.05.nextDown) == .likely)
        #expect(sigLabel(0.1.nextDown) == .possible)
        #expect(sigLabel(.nan) == .weak)           // all comparisons false
    }

    /// |d| exactly on 0.2/0.5/0.8 takes the STRONGER bucket (inclusive `≥`),
    /// and the function buckets on |d|.
    @Test func test_effectLabel_boundary_inclusive() {
        #expect(effectLabel(0.2) == .small)
        #expect(effectLabel(0.5) == .medium)
        #expect(effectLabel(0.8) == .large)
        #expect(effectLabel(0.2.nextDown) == .tiny)
        #expect(effectLabel(0.5.nextDown) == .small)
        #expect(effectLabel(0.8.nextDown) == .medium)
        #expect(effectLabel(-0.85) == .large)      // abs
        #expect(effectLabel(.nan) == .tiny)        // all comparisons false
    }

    /// Half-up rounding + the 99 clamp. At p = 0.005 the float product
    /// (1−0.005)·100 = 99.49999999999999 < 99.5, so half-up gives 99 — and
    /// even a true 99.5 would round to 100 and clamp to 99 (golden: 99).
    @Test func test_conf_halfUp_and_99Clamp() {
        #expect(conf(0.005) == 99)
        #expect(conf(0) == 99)                     // round(100) clamped
        #expect(conf(1) == 0)
        #expect(conf(0.5) == 50)
        #expect(conf(0.105) == 90)                 // (1−0.105)·100 ≥ 89.5 → half-up 90
    }

    @Test func test_twoTailP_clamped() {
        #expect(twoTailP(0) <= 1)
        #expect(twoTailP(1000) == 0)               // erf saturates → 2(1−1) = 0
        #expect(twoTailP(-1000) == 0)              // |t| symmetry
        #expect(twoTailP(1) == twoTailP(-1))
    }

    /// erf is the A&S approximation, NOT libm: erf(0) ≈ 1e-9, not 0.
    @Test func test_erfAS_isTheApproximation_notLibm() {
        #expect(erfAS(0) != 0)
        #expect(abs(erfAS(0) - 9.999999717180685e-10) <= 1e-21)
        #expect(erfAS(-1) == -erfAS(1))            // odd symmetry via sign branch
    }
}

// ── normVal (engine-side, unguarded) ────────────────────────────────────────

@Suite struct NormValTests {
    let scale = StatsTracker(id: "s", type: .scale, cadence: "daily", min: 0, max: 5)
    let number = StatsTracker(id: "n", type: .number, cadence: "daily", min: 3, max: 10)
    let yesno = StatsTracker(id: "y", type: .yesno, cadence: "daily")
    let options = StatsTracker(id: "o", type: .options, cadence: "daily", optionCount: 3)
    let note = StatsTracker(id: "m", type: .note, cadence: "daily")

    @Test func test_normVal_perKind() {
        #expect(normVal(scale, 4) == 0.8)
        #expect(normVal(number, 6.7) == (6.7 - 3) / 7)
        #expect(normVal(yesno, 1) == 1)
        #expect(normVal(yesno, 0) == 0)
        #expect(normVal(options, 2) == 1)
        #expect(normVal(options, 1) == 0.5)
        #expect(normVal(note, 1) == nil)
        #expect(normVal(scale, nil) == nil)
    }

    @Test func test_normVal_noClamping_noGuards() {
        #expect(normVal(scale, 7) == 1.4)          // out of range → out of 0…1
        #expect(normVal(scale, -1) == -0.2)
        let degenerate = StatsTracker(id: "d", type: .scale, cadence: "daily", min: 2, max: 2)
        #expect(normVal(degenerate, 3)?.isInfinite == true)   // (3−2)/0 = +inf
        #expect(normVal(degenerate, 2)?.isNaN == true)        // 0/0 = NaN
    }
}

// ── avgRaw ──────────────────────────────────────────────────────────────────

@Suite struct AvgRawTests {
    let pts = [
        StatsSeriesPoint(d: 1, dow: 0, v: 10),
        StatsSeriesPoint(d: 2, dow: 1, v: 20),
        StatsSeriesPoint(d: 3, dow: 2, v: nil),    // unlogged — skipped
        StatsSeriesPoint(d: 4, dow: 3, v: 40),
        StatsSeriesPoint(d: 5, dow: 4, v: 50),
    ]

    @Test func test_avgRaw_inclusiveBothEnds_rawValues() {
        #expect(avgRaw(pts, d0: 2, d1: 4) == 30)   // (20+40)/2 — d0 and d1 included
        #expect(avgRaw(pts, d0: 1, d1: 5) == 30)   // (10+20+40+50)/4
        #expect(avgRaw(pts, d0: 4, d1: 4) == 40)   // single-day window
    }

    @Test func test_avgRaw_nilWhenEmpty() {
        #expect(avgRaw(pts, d0: 6, d1: 9) == nil)  // no points in window
        #expect(avgRaw(pts, d0: 3, d1: 3) == nil)  // only an unlogged point
        #expect(avgRaw([], d0: 0, d1: 100) == nil)
    }
}

// ── smoothed: window in DAYS over logged points ─────────────────────────────

@Suite struct SmoothedUnitTests {
    @Test func test_smoothed_windowIsDaysNotSamples() {
        // Gap between d=0 and d=4: with window 3, d=0 only sees d=3.
        let pts = [NormPoint(d: 0, n: 0), NormPoint(d: 3, n: 0.6), NormPoint(d: 4, n: 1)]
        let sm = smoothed(pts, window: 3)
        #expect(sm.map(\.d) == [0, 3, 4])                     // same length/order
        assertGoldenEqual(sm[0].n, (0 + 0.6) / 2)             // |3−0| ≤ 3, |4−0| > 3
        assertGoldenEqual(sm[1].n, (0 + 0.6 + 1) / 3)         // sees all
        assertGoldenEqual(sm[2].n, (0.6 + 1) / 2)             // |0−4| > 3
    }

    @Test func test_smoothed_singlePointIsItself() {
        let sm = smoothed([NormPoint(d: 7, n: 0.25)], window: 21)
        #expect(sm == [NormPoint(d: 7, n: 0.25)])             // own window, count 1
    }

    @Test func test_smoothed_empty() {
        #expect(smoothed([], window: 3).isEmpty)
    }

    @Test func test_smoothingWindow_clampBounds() {
        #expect(smoothingWindow(rangeDays: 0) == 3)            // round(0) → clamp 3
        #expect(smoothingWindow(rangeDays: 77) == 4)           // round(3.5) half-up → 4
        #expect(smoothingWindow(rangeDays: 10000) == 21)       // clamp 21
    }
}

// ── StatsSnapshot decoding (number/string/null v, options→optionCount) ──────

@Suite struct SnapshotDecodeTests {
    @Test func test_snapshotMock_decodes() {
        let snap = StatsFixtures.snapshot
        #expect(snap.totalDays == 154)
        #expect(snap.trackers.count == 6)
        #expect(snap.events.map(\.day) == [12, 56, 95, 132])
        #expect(snap.tags.count == 19)
        #expect(snap.tags.first == "work")                     // tag objects → ids, in order
        #expect(snap.dayTags[0] == ["work", "tired", "caffeine"])
    }

    @Test func test_seriesPoint_v_numberStringNull() {
        let snap = StatsFixtures.snapshot
        let sleep = snap.series["sleep"]!
        #expect(sleep[0] == StatsSeriesPoint(d: 0, dow: 2, v: 6.7))   // number
        let mood = snap.series["mood"]!
        #expect(mood.count == 155)
        #expect(mood.allSatisfy { $0.v == nil })               // note strings AND nulls → nil
        let impat = snap.series["impat"]!
        #expect(impat.contains { $0.v == nil })                // explicit nulls survive
        #expect(impat.contains { $0.v != nil })
    }

    @Test func test_tracker_optionCountDerivedFromOptions() {
        let snap = StatsFixtures.snapshot
        let thirst = snap.trackers.first { $0.id == "thirst" }!
        #expect(thirst.type == .options && thirst.optionCount == 3)
        let sleep = snap.trackers.first { $0.id == "sleep" }!
        #expect(sleep.type == .number && sleep.min == 3 && sleep.max == 10)
        let mood = snap.trackers.first { $0.id == "mood" }!
        #expect(mood.type == .note && mood.optionCount == nil)
        let prod = snap.trackers.first { $0.id == "prod" }!
        #expect(prod.cadence == "weekly")
    }
}

// ── GoldenJSON comparator self-tests (reused) ────────────────────

@Suite struct GoldenComparatorTests {
    @Test func test_tolerance_rules() {
        #expect(goldenDoubleEqual(.nan, .nan))                          // NaN == NaN
        #expect(goldenDoubleEqual(.infinity, .infinity))
        #expect(!goldenDoubleEqual(.infinity, -.infinity))
        #expect(goldenDoubleEqual(1.0, 1.0 + 1e-13))                    // abs floor
        #expect(!goldenDoubleEqual(1.0, 1.0 + 1e-8))                    // beyond rel 1e-9
        #expect(goldenDoubleEqual(1e9, 1e9 + 0.5))                      // rel term dominates
        #expect(!goldenDoubleEqual(0, 1e-11))                           // above abs floor
    }

    @Test func test_goldenDiff_structuralRules() {
        let expected = GoldenJSON.object([
            "n": .int(133), "r": .number(-0.560789578494126), "sig": .string("Strong"),
            "list": .array([.int(1), .number(2.0)]), "none": .null,
        ])
        let same = GoldenJSON.object([
            "n": .int(133), "r": .number(-0.5607895784941261), "sig": .string("Strong"),
            "list": .array([.number(1.0), .int(2)]), "none": .null,   // mixed int/number OK
        ])
        #expect(goldenDiff(actual: same, expected: expected).isEmpty)

        let wrong = GoldenJSON.object([
            "n": .int(134),                       // integer: exact → mismatch
            "r": .number(-0.5607),                // beyond tolerance
            "sig": .string("Likely"),             // label exact
            "list": .array([.int(1)]),            // count mismatch
            "none": .number(1),                   // nil-ness exact
        ])
        let diffs = goldenDiff(actual: wrong, expected: expected)
        #expect(diffs.count == 5)
    }

    @Test func test_decoder_specialsAndShapes() throws {
        let json = #"{"a": "NaN", "b": "Infinity", "c": "-Infinity", "s": "Strong", "i": 3, "x": 0.5, "z": null}"#
        let v = try JSONDecoderHelper.decode(json)
        #expect(v["a"]?.doubleValue?.isNaN == true)
        #expect(v["b"]?.doubleValue == .infinity)
        #expect(v["c"]?.doubleValue == -.infinity)
        if case .string("Strong") = v["s"]! {} else { Issue.record("label should stay a string") }
        if case .int(3) = v["i"]! {} else { Issue.record("3 should decode as int") }
        if case .null = v["z"]! {} else { Issue.record("null should decode as .null") }
        #expect(v["x"]?.doubleValue == 0.5)
    }
}

import Foundation

enum JSONDecoderHelper {
    static func decode(_ json: String) throws -> GoldenJSON {
        try JSONDecoder().decode(GoldenJSON.self, from: Data(json.utf8))
    }
}
