// StatsPropertyTests.swift — the property layer: cheap randomized invariants
// that catch porting typos golden vectors might share with the implementation
// (both come from the same formulas). Deterministic: all randomness flows
// from TrackerFixtures' Mulberry32 (the prototype's own seeded RNG) so
// failures replay bit-identically.
//
//  1. Pearson swap symmetry: pearson(a,b).r == pearson(b,a).r EXACTLY —
//     every term in r is commutative (dx·dy, sxx·syy swap roles), so even
//     the bits must match.
//  2. eventImpact sign flip: inverting values v → 1−v on a number 0–1 tracker
//     negates delta, tStat, and Cohen's d (within tolerance — mean(1−v) is
//     only float-approximately 1−mean(v)).
//  3. conf(p) ∈ 0…99 for any p in [0, 1] (half-up rounding + both clamps).

import Testing
import TrackerStats
import struct TrackerFixtures.Mulberry32

@Suite("Property layer (seeded, 100 iterations each)")
struct StatsPropertyTests {
    static let iterations = 100

    private func numberTracker(_ id: String) -> StatsTracker {
        StatsTracker(id: id, type: .number, cadence: "daily", min: 0, max: 1)
    }

    /// Property 1 — swap symmetry: identical r (bitwise) and identical
    /// n/p/conf/sig, for random series with random gaps and lengths.
    @Test func property_pearsonSwapSymmetry_exact() throws {
        var rnd = Mulberry32(seed: 1306)
        for iteration in 0..<Self.iterations {
            let a = numberTracker("a")
            let b = numberTracker("b")
            let len = 20 + Int(rnd.next() * 60)          // 20…79 candidate days
            var pa: [StatsSeriesPoint] = []
            var pb: [StatsSeriesPoint] = []
            for d in 0..<len {
                // Independent ~85% logging chances; overlap may dip below the
                // n ≥ 20 gate — then BOTH directions must be nil (still symmetric).
                if rnd.next() < 0.85 {
                    pa.append(StatsSeriesPoint(d: d, dow: d % 7, v: rnd.next()))
                }
                if rnd.next() < 0.85 {
                    pb.append(StatsSeriesPoint(d: d, dow: d % 7, v: rnd.next()))
                }
            }
            let snap = StatsSnapshot(totalDays: len, trackers: [a, b], events: [],
                                     series: ["a": pa, "b": pb], dayTags: [:], tags: [])
            let ab = pearsonPair(snap, "a", "b")
            let ba = pearsonPair(snap, "b", "a")
            switch (ab, ba) {
            case (nil, nil):
                continue                                  // below the n gate: symmetric nils
            case (let ab?, let ba?):
                #expect(ab.r == ba.r, "iteration \(iteration): r not bitwise symmetric")
                #expect(ab.n == ba.n && ab.p == ba.p && ab.conf == ba.conf && ab.sig == ba.sig,
                        "iteration \(iteration): derived fields diverge")
            default:
                Issue.record("iteration \(iteration): nil-ness asymmetric (\(String(describing: ab)) vs \(String(describing: ba)))")
            }
        }
    }

    /// Property 2 — sign flip: v → 1−v on a number 0–1 tracker (normVal is
    /// the identity there) negates delta, tStat, and Cohen's d within the
    /// golden tolerance; n/W/lag are untouched.
    @Test func property_eventImpactSignFlip_negates() throws {
        var rnd = Mulberry32(seed: 4207)
        let t = numberTracker("t")
        for iteration in 0..<Self.iterations {
            let W = 10 + Int(rnd.next() * 30)             // 10…39
            let lag = Int(rnd.next() * 5)                 // 0…4
            let evDay = W + 5 + Int(rnd.next() * 20)
            var pts: [StatsSeriesPoint] = []
            var inverted: [StatsSeriesPoint] = []
            for d in 0...(evDay + lag + W + 5) where rnd.next() < 0.8 {
                let v = rnd.next()
                pts.append(StatsSeriesPoint(d: d, dow: d % 7, v: v))
                inverted.append(StatsSeriesPoint(d: d, dow: d % 7, v: 1 - v))
            }
            let ev = StatsEvent(id: "e", day: evDay)
            let snap = StatsSnapshot(totalDays: evDay + lag + W + 5, trackers: [t],
                                     events: [ev], series: ["t": pts], dayTags: [:], tags: [])
            let snapInv = StatsSnapshot(totalDays: snap.totalDays, trackers: [t],
                                        events: [ev], series: ["t": inverted],
                                        dayTags: [:], tags: [])
            let r = eventImpact(snap, event: ev, tracker: t, W: W, lag: lag)
            let ri = eventImpact(snapInv, event: ev, tracker: t, W: W, lag: lag)
            switch (r, ri) {
            case (nil, nil):
                continue                                  // n gate: same logging mask, same nil
            case (let r?, let ri?):
                #expect(r.nB == ri.nB && r.nA == ri.nA, "iteration \(iteration): n changed")
                #expect(goldenDoubleEqual(ri.delta, -r.delta),
                        "iteration \(iteration): delta \(ri.delta) ≉ \(-r.delta)")
                #expect(goldenDoubleEqual(ri.tStat, -r.tStat),
                        "iteration \(iteration): tStat \(ri.tStat) ≉ \(-r.tStat)")
                #expect(goldenDoubleEqual(ri.d, -r.d),
                        "iteration \(iteration): Cohen d \(ri.d) ≉ \(-r.d)")
            default:
                Issue.record("iteration \(iteration): nil-ness diverged under inversion")
            }
        }
    }

    /// Property 3 — conf(p) stays inside 0…99 for random p in [0, 1] plus the
    /// exact boundary inputs.
    @Test func property_confRange() {
        var rnd = Mulberry32(seed: 9942)
        for p in [0.0, 1.0, 0.005, 0.995] {
            let c = conf(p)
            #expect((0...99).contains(c), "conf(\(p)) = \(c) out of range")
        }
        for iteration in 0..<Self.iterations {
            let p = rnd.next()
            let c = conf(p)
            #expect((0...99).contains(c), "iteration \(iteration): conf(\(p)) = \(c) out of range")
        }
    }
}
