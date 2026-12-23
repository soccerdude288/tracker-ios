// StatsFactorsPatternsGoldenTests.swift — replay of every block in
// golden-mock.json against the TrackerStats engine: all 95 tagFactor
// enumerations (19 tags × 5 non-note trackers), computeTagFactors default +
// ungated, tagFactorsForTracker for 2 trackers, weekdayPattern +
// trendPattern for all 6 trackers, and computePatterns. With this file the
// entire golden-mock.json fixture is replayed.

import Testing
import TrackerStats

// ── engine result → GoldenJSON (fixture key spelling: tag/t are ids) ────────

func goldenJSON(_ r: TagFactor?) -> GoldenJSON {
    guard let r else { return .null }
    return .object([
        "tag": .string(r.tagId), "t": .string(r.tId),
        "delta": .number(r.delta), "tStat": .number(r.tStat), "d": .number(r.d),
        "p": .number(r.p), "conf": .int(r.conf),
        "sig": .string(r.sig.rawValue), "effect": .string(r.effect.rawValue),
        "nW": .int(r.nW), "nO": .int(r.nO),
        "rawWith": .number(r.rawWith), "rawWithout": .number(r.rawWithout),
    ])
}

func goldenJSON(_ w: WeekdayPattern?) -> GoldenJSON {
    guard let w else { return .null }
    return .object([
        "t": .string(w.tId), "hi": .int(w.hi), "lo": .int(w.lo),
        "spread": .number(w.spread),
        "avgs": .array(w.avgs.map { $0.map(GoldenJSON.number) ?? .null }),
    ])
}

func goldenJSON(_ t: TrendPattern?) -> GoldenJSON {
    guard let t else { return .null }
    return .object([
        "t": .string(t.tId), "delta": .number(t.delta),
        "rawRecent": goldenJSON(t.rawRecent), "rawPrior": goldenJSON(t.rawPrior),
    ])
}

/// Ranked computePatterns cards are FLATTENED in the fixture: the pattern's
/// own fields plus `sub` ("weekday" | "trend") and `score`.
func goldenJSON(_ p: Pattern) -> GoldenJSON {
    let base: GoldenJSON
    let sub: String
    switch p {
    case .weekday(let w):
        base = goldenJSON(w)
        sub = "weekday"
    case .trend(let t):
        base = goldenJSON(t)
        sub = "trend"
    }
    guard case .object(var fields) = base else { return base }
    fields["sub"] = .string(sub)
    fields["score"] = .number(p.score)
    return .object(fields)
}

// ── golden-mock.json block shapes ───────────────────────────────────────

struct GoldenMockFactorsPatterns: Decodable, Sendable {
    let weekdayPattern: [TrackerCase]
    let trendPattern: [TrackerCase]
    let computePatterns: GoldenJSON
    let tagFactor: [TagCase]
    let computeTagFactors: Variants
    let tagFactorsForTracker: [TrackerCase]

    struct TrackerCase: Decodable, Sendable, CustomTestStringConvertible {
        let t: String
        let result: GoldenJSON
        var testDescription: String { t }
    }

    struct TagCase: Decodable, Sendable, CustomTestStringConvertible {
        let tag: String
        let t: String
        let result: GoldenJSON
        var testDescription: String { "\(tag)×\(t)" }
    }

    struct Variants: Decodable, Sendable {
        let `default`: GoldenJSON
        let ungated: GoldenJSON
    }
}

extension StatsFixtures {
    static let mockFactorsPatterns: GoldenMockFactorsPatterns = decode("golden-mock")
}

// ── the replays ─────────────────────────────────────────────────────────────

@Suite("golden-mock factors+patterns replay")
struct StatsFactorsPatternsMockGoldenTests {
    let snap = StatsFixtures.snapshot

    private func tracker(_ id: String) throws -> StatsTracker {
        try #require(snap.trackers.first { $0.id == id })
    }

    /// Item 6 — all 19 tags × 5 non-note trackers (95 calls, 47 nulls from
    /// the ≥6/side gate on sparse tags / the weekly tracker).
    @Test(arguments: StatsFixtures.mockFactorsPatterns.tagFactor)
    func tagFactor_goldenReplay(_ c: GoldenMockFactorsPatterns.TagCase) throws {
        let r = tagFactor(snap, tagId: c.tag, tracker: try tracker(c.t))
        assertGoldenEqual(goldenJSON(r), c.result)
    }

    /// Item 6 — ranked auto-surfacing, defaults (minConf 85, cap 6).
    @Test func computeTagFactors_default() throws {
        let ranked = computeTagFactors(snap, trackers: snap.trackers)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) },
                                    StatsFixtures.mockFactorsPatterns.computeTagFactors.default,
                                    idKeys: ("tag", "t"))
    }

    /// Item 6 — ungated {minConf: 0, cap: 100} pins the FULL ranking (44
    /// cards) including the tagCount≥10 tag skips and every tie-break.
    @Test func computeTagFactors_ungated() throws {
        let ranked = computeTagFactors(snap, trackers: snap.trackers, minConf: 0, cap: 100)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) },
                                    StatsFixtures.mockFactorsPatterns.computeTagFactors.ungated,
                                    idKeys: ("tag", "t"))
    }

    /// Item 6 — per-tracker variant (cap 4) for impat and sleep.
    @Test(arguments: StatsFixtures.mockFactorsPatterns.tagFactorsForTracker)
    func tagFactorsForTracker_goldenReplay(_ c: GoldenMockFactorsPatterns.TrackerCase) throws {
        let ranked = tagFactorsForTracker(snap, c.t)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) }, c.result,
                                    idKeys: ("tag", "t"))
    }

    /// Item 5 — weekdayPattern for all 6 trackers (nulls: weekly `prod`, note
    /// `mood`).
    @Test(arguments: StatsFixtures.mockFactorsPatterns.weekdayPattern)
    func weekdayPattern_goldenReplay(_ c: GoldenMockFactorsPatterns.TrackerCase) throws {
        let r = weekdayPattern(snap, try tracker(c.t))
        assertGoldenEqual(goldenJSON(r), c.result)
    }

    /// Item 5 — trendPattern for all 6 trackers (only `head` passes the |Δ|
    /// ≥ 0.12 gate on the mock data).
    @Test(arguments: StatsFixtures.mockFactorsPatterns.trendPattern)
    func trendPattern_goldenReplay(_ c: GoldenMockFactorsPatterns.TrackerCase) throws {
        let r = trendPattern(snap, try tracker(c.t))
        assertGoldenEqual(goldenJSON(r), c.result)
    }

    /// Item 5 — pattern ranking (cap 4): weekday+trend interleaved by score
    /// with the generation-order tie-break.
    @Test func computePatterns_default() throws {
        let ranked = computePatterns(snap, trackers: snap.trackers)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) },
                                    StatsFixtures.mockFactorsPatterns.computePatterns,
                                    idKeys: ("sub", "t"))
    }
}
