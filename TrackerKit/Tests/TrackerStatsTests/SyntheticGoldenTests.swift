// SyntheticGoldenTests.swift — replay of golden-synthetic.json: each case
// carries a hand-constructed degenerate snapshot plus calls with
// expectations produced by EXECUTING the real stats.js on that data — so
// even the weird edges (zero variance, null coercion, gate boundaries) come
// from running code, not hand math.
//
// `deferredFns` is EMPTY — every call in every case replays, and
// `syntheticSuite_noDeferredFns` pins that no skip path remains.

import Testing
import TrackerStats

// ── fixture shapes ──────────────────────────────────────────────────────────

struct GoldenSynthetic: Decodable, Sendable {
    let cases: [SyntheticCase]
}

struct SyntheticCase: Decodable, Sendable, CustomTestStringConvertible {
    let name: String
    let snapshot: Snapshot
    let calls: [Call]
    var testDescription: String { name }

    /// Synthetic snapshots omit `events` (events arrive per-call), so this
    /// is decoded leniently and assembled into a StatsSnapshot.
    struct Snapshot: Decodable, Sendable {
        let totalDays: Int
        let trackers: [StatsTracker]
        let series: [String: [StatsSeriesPoint]]
        let dayTags: [Int: [String]]?
        let tags: [String]?

        var stats: StatsSnapshot {
            StatsSnapshot(totalDays: totalDays, trackers: trackers, events: [],
                          series: series, dayTags: dayTags ?? [:], tags: tags ?? [])
        }
    }

    struct Call: Decodable, Sendable {
        let fn: String
        let args: GoldenJSON
        let expected: GoldenJSON
    }
}

extension StatsFixtures {
    static let synthetic: GoldenSynthetic = decode("golden-synthetic")
}

// ── call dispatch ───────────────────────────────────────────────────────────

enum SyntheticRunner {
    /// Fns with no dispatch arm. The engine is complete, so this set must
    /// stay empty — an unknown fn name now always FAILS.
    static let deferredFns: Set<String> = []

    /// Per-fn id keys for ranked-list comparison (sort + tie-break pinning).
    static func rankedIdKeys(_ fn: String) -> (String, String) {
        switch fn {
        case "computeTagFactors", "tagFactorsForTracker": ("tag", "t")
        case "computePatterns": ("sub", "t")
        case "computeConnections": ("a", "b")
        default: ("ev", "t")
        }
    }

    /// Runs one fixture call; returns nil only for deferred fns (none remain).
    static func run(_ call: SyntheticCase.Call, on snap: StatsSnapshot,
                    sourceLocation: SourceLocation = #_sourceLocation) throws -> GoldenJSON? {
        func tracker(_ id: String) throws -> StatsTracker {
            try #require(snap.trackers.first { $0.id == id },
                         "unknown tracker \(id)", sourceLocation: sourceLocation)
        }
        func events(_ json: GoldenJSON?) throws -> [StatsEvent] {
            try #require(json?.arrayValue, sourceLocation: sourceLocation).map {
                StatsEvent(id: $0["id"]?.stringValue ?? "e1", day: $0["day"]?.intValue ?? 0)
            }
        }

        switch call.fn {
        case "eventImpact":
            let evDay = try #require(call.args["evDay"]?.intValue, sourceLocation: sourceLocation)
            let t = try tracker(#require(call.args["t"]?.stringValue, sourceLocation: sourceLocation))
            let r = eventImpact(snap, event: StatsEvent(id: "e1", day: evDay), tracker: t,
                                W: call.args["W"]?.intValue ?? 42,
                                lag: call.args["lag"]?.intValue ?? 0)
            return goldenJSON(r)

        case "pearsonPair":
            let a = try #require(call.args["a"]?.stringValue, sourceLocation: sourceLocation)
            let b = try #require(call.args["b"]?.stringValue, sourceLocation: sourceLocation)
            return goldenJSON(pearsonPair(snap, a, b))

        case "connectionFor":
            let a = try #require(call.args["a"]?.stringValue, sourceLocation: sourceLocation)
            let b = try #require(call.args["b"]?.stringValue, sourceLocation: sourceLocation)
            return goldenJSON(connectionFor(snap, a, b))

        case "computeEventImpacts":
            let ranked = computeEventImpacts(snap, events: try events(call.args["events"]),
                                             trackers: snap.trackers,
                                             minConf: call.args["minConf"]?.intValue ?? 80,
                                             cap: call.args["cap"]?.intValue ?? 6)
            return .array(ranked.map { goldenJSON($0) })

        case "computeConnections":
            let ranked = computeConnections(snap, trackers: snap.trackers,
                                            cap: call.args["cap"]?.intValue ?? 4)
            return .array(ranked.map { goldenJSON($0) })

        case "tagFactor":
            let tag = try #require(call.args["tag"]?.stringValue, sourceLocation: sourceLocation)
            let t = try tracker(#require(call.args["t"]?.stringValue, sourceLocation: sourceLocation))
            return goldenJSON(tagFactor(snap, tagId: tag, tracker: t))

        case "computeTagFactors":
            let ranked = computeTagFactors(snap, trackers: snap.trackers,
                                           minConf: call.args["minConf"]?.intValue ?? 85,
                                           cap: call.args["cap"]?.intValue ?? 6)
            return .array(ranked.map { goldenJSON($0) })

        case "tagFactorsForTracker":
            let tId = try #require(call.args["t"]?.stringValue, sourceLocation: sourceLocation)
            let ranked = tagFactorsForTracker(snap, tId,
                                              minConf: call.args["minConf"]?.intValue ?? 85,
                                              cap: call.args["cap"]?.intValue ?? 4)
            return .array(ranked.map { goldenJSON($0) })

        case "weekdayPattern":
            let t = try tracker(#require(call.args["t"]?.stringValue, sourceLocation: sourceLocation))
            return goldenJSON(weekdayPattern(snap, t))

        case "trendPattern":
            let t = try tracker(#require(call.args["t"]?.stringValue, sourceLocation: sourceLocation))
            return goldenJSON(trendPattern(snap, t))

        case "computePatterns":
            let ranked = computePatterns(snap, trackers: snap.trackers,
                                         cap: call.args["cap"]?.intValue ?? 4)
            return .array(ranked.map { goldenJSON($0) })

        default:
            #expect(deferredFns.contains(call.fn),
                    "unknown fixture fn \(call.fn)", sourceLocation: sourceLocation)
            return nil
        }
    }
}

// ── the replay ──────────────────────────────────────────────────────────────

@Suite("golden-synthetic replay (all fns)")
struct SyntheticGoldenTests {
    /// The engine is complete, so the dispatcher has
    /// no deferred fns left and NO call in NO case may be skipped.
    @Test func syntheticSuite_noDeferredFns() {
        #expect(SyntheticRunner.deferredFns.isEmpty,
                "Every fixture fn must dispatch")
    }

    @Test(arguments: StatsFixtures.synthetic.cases)
    func syntheticCase_goldenReplay(_ c: SyntheticCase) throws {
        let snap = c.snapshot.stats
        var replayed = 0
        for call in c.calls {
            guard let actual = try SyntheticRunner.run(call, on: snap) else { continue }
            replayed += 1
            // Ranked lists: pin ids-in-order first (sort + tie-breaks).
            if case .array(let cards) = actual, call.expected.arrayValue != nil {
                try assertRankedGoldenEqual(cards, call.expected,
                                            idKeys: SyntheticRunner.rankedIdKeys(call.fn))
            } else {
                assertGoldenEqual(actual, call.expected)
            }
        }
        #expect(replayed == c.calls.count,
                "case \(c.name): replayed \(replayed)/\(c.calls.count) calls — skips are forbidden")
    }
}
