// StatsEngineGoldenTests.swift — replay of every block in golden-mock.json
// against the TrackerStats engine: all 120 eventImpact enumerations,
// computeEventImpacts default + ungated, all 15 pearsonPair combinations,
// connectionFor, and computeConnections default + uncapped. The vectors
// were produced by executing the real stats.js under Node; equality here
// proves JS parity.

import Testing
import TrackerStats

// ── GoldenJSON conveniences (shared with SyntheticGoldenTests) ──────────────

extension GoldenJSON {
    var intValue: Int? {
        if case .int(let i) = self { return i }
        return doubleValue.map { Int($0) }
    }

    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
}

// ── engine result → GoldenJSON (fixture key spelling: ev/t/a/b are ids) ─────

func goldenJSON(_ v: Double?) -> GoldenJSON {
    v.map(GoldenJSON.number) ?? .null
}

func goldenJSON(_ r: EventImpact?) -> GoldenJSON {
    guard let r else { return .null }
    return .object([
        "ev": .string(r.evId), "t": .string(r.tId),
        "delta": .number(r.delta), "tStat": .number(r.tStat), "d": .number(r.d),
        "p": .number(r.p), "conf": .int(r.conf),
        "sig": .string(r.sig.rawValue), "effect": .string(r.effect.rawValue),
        "W": .int(r.W), "lag": .int(r.lag), "nB": .int(r.nB), "nA": .int(r.nA),
        "rawBefore": goldenJSON(r.rawBefore), "rawAfter": goldenJSON(r.rawAfter),
    ])
}

func goldenJSON(_ r: PearsonResult?) -> GoldenJSON {
    guard let r else { return .null }
    return .object([
        "r": .number(r.r), "n": .int(r.n), "p": .number(r.p),
        "conf": .int(r.conf), "sig": .string(r.sig.rawValue),
    ])
}

func goldenJSON(_ c: Connection?) -> GoldenJSON {
    guard let c else { return .null }
    return .object([
        "a": .string(c.aId), "b": .string(c.bId),
        "r": .number(c.r), "n": .int(c.n), "p": .number(c.p),
        "conf": .int(c.conf), "sig": .string(c.sig.rawValue),
    ])
}

// ── golden-mock.json block shapes ───────────────────────────────────────

struct GoldenMockEngine: Decodable, Sendable {
    let eventImpact: [EventImpactCase]
    let computeEventImpacts: TwoVariants
    let pearsonPair: [PairCase]
    let connectionFor: [PairCase]
    let computeConnections: TwoVariants

    struct EventImpactCase: Decodable, Sendable, CustomTestStringConvertible {
        let ev: String
        let t: String
        let W: Int
        let lag: Int
        let result: GoldenJSON
        var testDescription: String { "\(ev)×\(t) W=\(W) lag=\(lag)" }
    }

    struct PairCase: Decodable, Sendable, CustomTestStringConvertible {
        let a: String
        let b: String
        let result: GoldenJSON
        var testDescription: String { "\(a)×\(b)" }
    }

    /// default + (ungated | uncapped) ranked lists.
    struct TwoVariants: Decodable, Sendable {
        let `default`: GoldenJSON
        let ungated: GoldenJSON?
        let uncapped: GoldenJSON?
    }
}

extension StatsFixtures {
    static let mockEngine: GoldenMockEngine = decode("golden-mock")
}

// ── ranked-list comparison: ids in order first, then per-card fields ────────

func assertRankedGoldenEqual(_ actual: [GoldenJSON], _ expected: GoldenJSON,
                             idKeys: (String, String),
                             sourceLocation: SourceLocation = #_sourceLocation) throws {
    let expectedCards = try #require(expected.arrayValue, sourceLocation: sourceLocation)
    func ids(_ cards: [GoldenJSON]) -> [String] {
        cards.map { "\($0[idKeys.0]?.stringValue ?? "?")→\($0[idKeys.1]?.stringValue ?? "?")" }
    }
    // Ids in rank order pin the sort + tie-breaks (rule 5)…
    #expect(ids(actual) == ids(expectedCards), sourceLocation: sourceLocation)
    // …then every per-card field by rules 1–3.
    assertGoldenEqual(.array(actual), expected, sourceLocation: sourceLocation)
}

// ── the replays ─────────────────────────────────────────────────────────────

@Suite("golden-mock engine replay")
struct StatsEngineMockGoldenTests {
    let snap = StatsFixtures.snapshot

    private func tracker(_ id: String) throws -> StatsTracker {
        try #require(snap.trackers.first { $0.id == id })
    }

    /// Item 1 — all 4 events × 6 trackers × five (W, lag) pairs (120 calls,
    /// nulls included: n-gates near series edges, weekly sparsity, and the
    /// note tracker's null-coercion degenerate results).
    @Test(arguments: StatsFixtures.mockEngine.eventImpact)
    func eventImpact_goldenReplay(_ c: GoldenMockEngine.EventImpactCase) throws {
        let event = try #require(snap.events.first { $0.id == c.ev })
        let result = eventImpact(snap, event: event, tracker: try tracker(c.t),
                                 W: c.W, lag: c.lag)
        assertGoldenEqual(goldenJSON(result), c.result)
    }

    /// Item 2 — ranked auto-surfacing, defaults (minConf 80, cap 6).
    @Test func computeEventImpacts_default() throws {
        let ranked = computeEventImpacts(snap, events: snap.events, trackers: snap.trackers)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) },
                                    StatsFixtures.mockEngine.computeEventImpacts.default,
                                    idKeys: ("ev", "t"))
    }

    /// Item 2 — ungated {minConf: 0, cap: 100} pins the FULL ranking (18
    /// cards), including every tie-break below the conf floor.
    @Test func computeEventImpacts_ungated() throws {
        let ranked = computeEventImpacts(snap, events: snap.events, trackers: snap.trackers,
                                         minConf: 0, cap: 100)
        let expected = try #require(StatsFixtures.mockEngine.computeEventImpacts.ungated)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) }, expected,
                                    idKeys: ("ev", "t"))
    }

    /// Item 3 — all 15 unordered tracker pairs (nulls included: weekly
    /// `prod` under the n < 20 gate; note `mood` r = 0 via null coercion).
    @Test(arguments: StatsFixtures.mockEngine.pearsonPair)
    func pearsonPair_goldenReplay(_ c: GoldenMockEngine.PairCase) {
        assertGoldenEqual(goldenJSON(pearsonPair(snap, c.a, c.b)), c.result)
    }

    /// Item 3 — manual-pin connection cards (no thresholds).
    @Test(arguments: StatsFixtures.mockEngine.connectionFor)
    func connectionFor_goldenReplay(_ c: GoldenMockEngine.PairCase) {
        assertGoldenEqual(goldenJSON(connectionFor(snap, c.a, c.b)), c.result)
    }

    /// Item 4 — connection ranking, default cap 4.
    @Test func computeConnections_default() throws {
        let ranked = computeConnections(snap, trackers: snap.trackers)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) },
                                    StatsFixtures.mockEngine.computeConnections.default,
                                    idKeys: ("a", "b"))
    }

    /// Item 4 — uncapped {cap: 100} pins the full surfaced list.
    @Test func computeConnections_uncapped() throws {
        let ranked = computeConnections(snap, trackers: snap.trackers, cap: 100)
        let expected = try #require(StatsFixtures.mockEngine.computeConnections.uncapped)
        try assertRankedGoldenEqual(ranked.map { goldenJSON($0) }, expected,
                                    idKeys: ("a", "b"))
    }
}
