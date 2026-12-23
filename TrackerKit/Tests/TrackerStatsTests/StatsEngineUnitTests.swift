// StatsEngineUnitTests.swift — named tests for the engine's load-bearing
// subtleties (the goldens also cover these; the named tests make each quirk
// self-documenting and survivable through refactors): the W vs W+1 window
// asymmetry, the Pearson +1e-9 ADDITIVE epsilon vs the || guardDenom, and
// note-tracker handling (excluded from ranking, null-coerced in direct calls).

import Testing
import TrackerStats

// ── tiny snapshot builders ──────────────────────────────────────────────────

private func numberTracker(_ id: String, cadence: String = "daily") -> StatsTracker {
    StatsTracker(id: id, type: .number, cadence: cadence, min: 0, max: 1)
}

private func points(_ days: [Int], value: (Int) -> Double?) -> [StatsSeriesPoint] {
    days.map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: value($0)) }
}

private func snapshot(trackers: [StatsTracker],
                      series: [String: [StatsSeriesPoint]]) -> StatsSnapshot {
    StatsSnapshot(totalDays: 200, trackers: trackers, events: [],
                  series: series, dayTags: [:], tags: [])
}

// ── A. event window asymmetry boundaries (⚠️) ────────────────────────────

@Suite struct EventWindowAsymmetryTests {
    /// before = [d−W, d−1] (W days), after = [d+lag, d+lag+W] (W+1 days).
    /// With d=50, W=10, lag=0: 39 nowhere, 40 first BEFORE day, 49 last
    /// BEFORE day, 50 (event day) first AFTER day, 60 last AFTER day,
    /// 61 nowhere.
    @Test func test_A_eventWindow_asymmetry() throws {
        let t = numberTracker("t1")
        // 5 in-window points per side incl. each boundary + 1 beyond each edge.
        let days = [39, 40, 41, 42, 43, 49] + [50, 51, 52, 53, 60, 61]
        let snap = snapshot(trackers: [t], series: ["t1": points(days) { Double($0) / 100 }])
        let r = try #require(eventImpact(snap, event: StatsEvent(id: "e", day: 50),
                                         tracker: t, W: 10, lag: 0))
        #expect(r.nB == 5)   // 40,41,42,43,49 — NOT 39 (d−W−1), NOT 50
        #expect(r.nA == 5)   // 50,51,52,53,60 — event day INCLUDED, NOT 61
        // rawBefore/rawAfter use the same inclusive bounds via avgRaw.
        assertGoldenEqual(try #require(r.rawBefore), (0.40 + 0.41 + 0.42 + 0.43 + 0.49) / 5)
        assertGoldenEqual(try #require(r.rawAfter), (0.50 + 0.51 + 0.52 + 0.53 + 0.60) / 5)
    }

    /// lag > 0 shifts the after window AND opens an excluded gap (d−1, d+lag):
    /// points in [d, d+lag) belong to NEITHER window.
    @Test func test_A_lagGap_excludesBothWindows() throws {
        let t = numberTracker("t1")
        let days = [40, 41, 42, 43, 49]        // before
            + [51, 52, 53]                     // lag gap (d=50, lag=5): excluded
            + [55, 56, 57, 58, 65]             // after [55, 65]
            + [66]                             // beyond after window
        let snap = snapshot(trackers: [t], series: ["t1": points(days) { Double($0) / 100 }])
        let r = try #require(eventImpact(snap, event: StatsEvent(id: "e", day: 50),
                                         tracker: t, W: 10, lag: 5))
        #expect(r.nB == 5)
        #expect(r.nA == 5)   // 55,56,57,58,65 — gap days 51–53 and 66 excluded
    }
}

// ── B. +1e-9 additive epsilon (Pearson t) vs guardDenom (se/pooledSd) ───────

@Suite struct EpsilonVsGuardTests {
    /// Pearson: tStat = r·√((n−2)/(1 − r² + 1e-9)). The epsilon is ADDED
    /// unconditionally — for ANY r it changes the denominator double, so the
    /// falsy-guard variant `guardDenom(1 − r²)` (which would pass 0.75
    /// through untouched) produces a bitwise-different t.
    @Test func test_B_pearsonEpsilon_isAdditive_notGuardDenom() throws {
        let a = numberTracker("a")
        let b = numberTracker("b")
        let days = Array(0..<25)
        let snap = snapshot(trackers: [a, b], series: [
            "a": points(days) { Double($0) / 25 },
            "b": points(days) { $0 % 2 == 0 ? Double($0) / 25 : Double(24 - $0) / 30 },
        ])
        let r = try #require(pearsonPair(snap, "a", "b"))
        #expect(abs(r.r) < 1, "imperfect correlation expected")
        let additive = r.r * ((Double(r.n) - 2) / (1 - r.r * r.r + 1e-9)).squareRoot()
        let guarded = r.r * ((Double(r.n) - 2) / guardDenom(1 - r.r * r.r)).squareRoot()
        // Recover tStat through p is lossy; instead pin it via conf/p of the
        // exact additive value and bitwise-distinguish the two formulas.
        #expect(additive != guarded, "the two guard styles must be distinguishable here")
        #expect(r.p == twoTailP(additive))
        #expect(r.p != twoTailP(guarded))
    }

    /// Welch: se uses the FALSY guard — zero variance both sides gives
    /// se = guardDenom(0) = 1e-9 exactly (not 0 + 1e-9 mixed into a sum),
    /// so tStat = delta / 1e-9 and Cohen's d likewise via pooledSd.
    @Test func test_B_welchSe_usesGuardDenom() throws {
        let t = numberTracker("t1")
        let days = Array(40...49) + Array(50...59)
        // 0.5 / 0.75 are binary-exact, so the windows' means are exact and the
        // variances are EXACTLY zero (0.4/0.9 would leave ~1e-17 float dust
        // and the guard would never fire).
        let snap = snapshot(trackers: [t],
                            series: ["t1": points(days) { $0 < 50 ? 0.5 : 0.75 }])
        let r = try #require(eventImpact(snap, event: StatsEvent(id: "e", day: 50),
                                         tracker: t, W: 10, lag: 0))
        let delta = r.delta
        #expect(r.tStat == delta / 1e-9)   // guard fires: exact, huge, finite
        #expect(r.d == delta / 1e-9)       // pooledSd guard too
        #expect(r.conf == 99 && r.sig == .strong && r.effect == .large)
    }
}

// ── C. note trackers: excluded from ranking, null-coerced in direct calls ──

@Suite struct NoteTrackerTests {
    /// computeEventImpacts skips type == note entirely — even though a DIRECT
    /// eventImpact call on a note tracker with ≥5 logged (text) days per side
    /// returns the JS degenerate result (delta 0, t 0, conf 0, NaN raws).
    @Test func test_C_noteTracker_skippedByRanking_notByDirectCall() throws {
        let note = StatsTracker(id: "m", type: .note, cadence: "daily")
        let num = numberTracker("x")
        let days = Array(42...58)
        let snap = snapshot(trackers: [note, num], series: [
            // logged: true with v: nil ⇔ JS string note text
            "m": days.map { StatsSeriesPoint(d: $0, dow: $0 % 7, v: nil, logged: true) },
            "x": points(days) { Double($0) / 100 },
        ])
        let ev = StatsEvent(id: "e", day: 50)

        let direct = try #require(eventImpact(snap, event: ev, tracker: note, W: 10, lag: 0))
        #expect(direct.nB == 8 && direct.nA == 9)              // text days COUNT
        #expect(direct.delta == 0 && direct.tStat == 0 && direct.conf == 0)
        #expect(direct.rawBefore?.isNaN == true)               // JS string concat → NaN
        #expect(direct.rawAfter?.isNaN == true)

        let ranked = computeEventImpacts(snap, events: [ev], trackers: snap.trackers,
                                         minConf: 0, cap: 100)
        #expect(!ranked.contains { $0.tId == "m" }, "note tracker must never surface")
    }

    /// Connections eligibility is stricter: note AND weekly are excluded from
    /// computeConnections, but connectionFor (manual pin) has no eligibility
    /// or threshold gates — only pearson's n ≥ 20.
    @Test func test_C_connectionEligibility_weeklyExcluded_pinIsNot() throws {
        let weekly = numberTracker("w", cadence: "weekly")
        let daily = numberTracker("d")
        let days = Array(0..<30)
        let snap = snapshot(trackers: [weekly, daily], series: [
            "w": points(days) { Double($0) / 30 },
            "d": points(days) { Double($0) / 30 },   // perfectly correlated
        ])
        #expect(computeConnections(snap, trackers: snap.trackers).isEmpty)
        let pinned = try #require(connectionFor(snap, "w", "d"))
        #expect(pinned.r == 1 && pinned.n == 30)
    }

    /// normMap keeps note days as nil-valued entries in ascending-d order —
    /// they're real map keys in JS (Pearson overlap counts them).
    @Test func test_C_normMap_noteDays_presentWithNilValue_ascending() {
        let note = StatsTracker(id: "m", type: .note, cadence: "daily")
        let snap = snapshot(trackers: [note], series: [
            "m": [
                StatsSeriesPoint(d: 7, dow: 0, v: nil, logged: true),
                StatsSeriesPoint(d: 3, dow: 3, v: nil, logged: true),   // out of order
                StatsSeriesPoint(d: 5, dow: 5, v: nil),                 // unlogged: dropped
            ],
        ])
        let m = normMap(snap, "m")
        #expect(m == [NormMapEntry(d: 3, n: nil), NormMapEntry(d: 7, n: nil)])
        #expect(normMap(snap, "missing").isEmpty)
    }
}
