// SnapshotTestSupport.swift — shared helpers for the suite: fixture paths
// (#filePath-relative, precedent — no SPM resource duplication),
// a-tolerance JSON comparator (compact mirror of TrackerStatsTests'
// GoldenSupport, which test targets cannot share sources with), the shared
// seeded mock store, and the golden-app payload encoding.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore

// ── fixture paths ───────────────────────────────────────────────────────────

enum FixturePaths {
    static var testsDir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    }
    /// This suite's own fixture dir (golden-app.json — NOT the stats Fixtures
    /// dir, which must remain bit-identical to generator output).
    static var goldenApp: URL {
        testsDir.appendingPathComponent("Fixtures/golden-app.json")
    }
    /// Read-only reach into the stats goldens for divergence comparison.
    static var statsFixtures: URL {
        testsDir.deletingLastPathComponent()
            .appendingPathComponent("TrackerStatsTests/Fixtures")
    }
    static func statsFixture(_ name: String) throws -> Data {
        try Data(contentsOf: statsFixtures.appendingPathComponent("\(name).json"))
    }
}

// ──-tolerance JSON value + diff (mirror of GoldenSupport) ──────────────

indirect enum JSONValue: Decodable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .number(d)
        } else if let s = try? c.decode(String.self) {
            // JS specials serialize as strings.
            switch s {
            case "NaN": self = .number(.nan)
            case "Infinity": self = .number(.infinity)
            case "-Infinity": self = .number(-.infinity)
            default: self = .string(s)
            }
        } else if let a = try? c.decode([JSONValue].self) {
            self = .array(a)
        } else {
            self = .object(try c.decode([String: JSONValue].self))
        }
    }

    subscript(_ key: String) -> JSONValue? {
        if case .object(let o) = self { o[key] } else { nil }
    }

    var arrayValue: [JSONValue]? { if case .array(let a) = self { a } else { nil } }

    var doubleValue: Double? {
        switch self {
        case .int(let i): Double(i)
        case .number(let d): d
        default: nil
        }
    }
}

/// Doubles pass iff |a−b| ≤ max(1e-12, 1e-9·max(|a|,|b|)); NaN == NaN;
/// infinities equal only via a == b. Everything else exact.
func tolerantEqual(_ a: Double, _ b: Double) -> Bool {
    if a == b { return true }
    if a.isNaN && b.isNaN { return true }
    if a.isInfinite || b.isInfinite { return false }
    return abs(a - b) <= max(1e-12, 1e-9 * max(abs(a), abs(b)))
}

func jsonDiff(actual: JSONValue, expected: JSONValue, path: String = "$") -> [String] {
    switch (actual, expected) {
    case (.null, .null):
        return []
    case (.bool(let a), .bool(let b)):
        return a == b ? [] : ["\(path): bool \(a) ≠ \(b)"]
    case (.int(let a), .int(let b)):
        return a == b ? [] : ["\(path): int \(a) ≠ \(b)"]
    case (.string(let a), .string(let b)):
        return a == b ? [] : ["\(path): \"\(a)\" ≠ \"\(b)\""]
    case (.array(let a), .array(let b)):
        var diffs: [String] = []
        if a.count != b.count { diffs.append("\(path): count \(a.count) ≠ \(b.count)") }
        for i in 0..<min(a.count, b.count) {
            diffs += jsonDiff(actual: a[i], expected: b[i], path: "\(path)[\(i)]")
        }
        return diffs
    case (.object(let a), .object(let b)):
        var diffs: [String] = []
        for key in Set(a.keys).union(b.keys).sorted() {
            switch (a[key], b[key]) {
            case (nil, .some): diffs.append("\(path).\(key): missing in actual")
            case (.some, nil): diffs.append("\(path).\(key): unexpected in actual")
            case (.some(let av), .some(let bv)):
                diffs += jsonDiff(actual: av, expected: bv, path: "\(path).\(key)")
            default: break
            }
        }
        return diffs
    default:
        if let a = actual.doubleValue, let b = expected.doubleValue {
            return tolerantEqual(a, b) ? [] : ["\(path): \(a) ≉ \(b) (Δ=\(abs(a - b)))"]
        }
        return ["\(path): type mismatch \(actual) vs \(expected)"]
    }
}

func expectJSONEqual(_ actual: JSONValue, _ expected: JSONValue,
                     sourceLocation: SourceLocation = #_sourceLocation) {
    let diffs = jsonDiff(actual: actual, expected: expected)
    for d in diffs.prefix(20) {
        Issue.record("golden mismatch — \(d)", sourceLocation: sourceLocation)
    }
    if diffs.count > 20 {
        Issue.record("…and \(diffs.count - 20) more mismatches", sourceLocation: sourceLocation)
    }
}

// ── store construction + shared seeded mock ─────────────────────────────────

let testCalendar = Calendar(identifier: .gregorian)
/// Fixed wall clock so createdAt/modifiedAt are identical across seeds
/// (determinism assertions compare full snapshots).
let fixedNow = Date(timeIntervalSince1970: 1_786_000_000)

func makeStore(today: DayKey = DomainConstants.demoToday) throws -> TrackerStore {
    TrackerStore(
        container: try TrackerStoreFactory.inMemoryContainer(),
        today: { today },
        now: { fixedNow }
    )
}

struct SeededMock: Sendable {
    let domain: DomainSnapshot
    let built: StatsSnapshotBuilder.Output
    var snap: StatsSnapshot { built.snapshot }
}

/// Seed once, share across read-only tests (mock seeding is ~800 upserts).
enum SharedMock {
    static let task = Task<SeededMock, Error> {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        let domain = try await store.snapshot()
        let built = StatsSnapshotBuilder.build(from: domain,
                                               today: DomainConstants.demoToday,
                                               calendar: testCalendar)
        return SeededMock(domain: domain, built: built)
    }

    static func get() async throws -> SeededMock { try await task.value }
}

/// UUID-string → demo string id (engine results carry uuidStrings).
func demoID(_ uuidString: String) -> String {
    guard let uuid = UUID(uuidString: uuidString),
          let id = SeedID.demoID(of: uuid) else { return uuidString }
    return id
}

// ── golden-app payload (Codable; field names mirror golden-mock.json) ───────

struct ImpactJSON: Codable {
    var ev: String, t: String
    var delta: Double, tStat: Double, d: Double, p: Double
    var conf: Int, sig: String, effect: String
    var W: Int, lag: Int, nB: Int, nA: Int
    var rawBefore: Double?, rawAfter: Double?

    init(_ i: EventImpact) {
        ev = demoID(i.evId); t = demoID(i.tId)
        delta = i.delta; tStat = i.tStat; d = i.d; p = i.p
        conf = i.conf; sig = i.sig.rawValue; effect = i.effect.rawValue
        W = i.W; lag = i.lag; nB = i.nB; nA = i.nA
        rawBefore = i.rawBefore; rawAfter = i.rawAfter
    }
}

struct ConnectionJSON: Codable {
    var a: String, b: String
    var r: Double, p: Double
    var n: Int, conf: Int
    var sig: String

    init(_ c: Connection) {
        a = demoID(c.aId); b = demoID(c.bId)
        r = c.r; n = c.n; p = c.p; conf = c.conf; sig = c.sig.rawValue
    }

    init(a: String, b: String, _ r: PearsonResult) {
        self.a = a; self.b = b
        self.r = r.r; n = r.n; p = r.p; conf = r.conf; sig = r.sig.rawValue
    }
}

struct PatternJSON: Codable {
    var sub: String
    var t: String
    var hi: Int?, lo: Int?
    var spread: Double?
    var avgs: [Double?]?
    var delta: Double?, rawRecent: Double?, rawPrior: Double?
    var score: Double

    init(_ p: Pattern) {
        t = demoID(p.tId)
        score = p.score
        switch p {
        case .weekday(let w):
            sub = "weekday"; hi = w.hi; lo = w.lo; spread = w.spread; avgs = w.avgs
        case .trend(let tr):
            sub = "trend"; delta = tr.delta; rawRecent = tr.rawRecent; rawPrior = tr.rawPrior
        }
    }
}

struct TagFactorJSON: Codable {
    var tag: String, t: String
    var delta: Double, tStat: Double, d: Double, p: Double
    var conf: Int, sig: String, effect: String
    var nW: Int, nO: Int
    var rawWith: Double, rawWithout: Double

    init(_ f: TagFactor) {
        tag = f.tagId; t = demoID(f.tId)
        delta = f.delta; tStat = f.tStat; d = f.d; p = f.p
        conf = f.conf; sig = f.sig.rawValue; effect = f.effect.rawValue
        nW = f.nW; nO = f.nO; rawWith = f.rawWith; rawWithout = f.rawWithout
    }
}

struct RankedBlock<T: Codable>: Codable {
    var def: [T]
    var ungated: [T]
    enum CodingKeys: String, CodingKey { case def = "default", ungated }
}

struct ConnectionsBlock: Codable {
    var def: [ConnectionJSON]
    var uncapped: [ConnectionJSON]
    enum CodingKeys: String, CodingKey { case def = "default", uncapped }
}

/// The committed golden-app.json shape — the full engine run through the
/// store→adapter path, ids translated back to demo string ids so the file is
/// directly diffable against golden-mock.json.
struct GoldenAppFixture: Codable {
    var computeEventImpacts: RankedBlock<ImpactJSON>
    var computeConnections: ConnectionsBlock
    var computePatterns: [PatternJSON]
    var computeTagFactors: RankedBlock<TagFactorJSON>
    var pearsonImpatSleep: ConnectionJSON
}

/// Runs the full engine over an adapted snapshot (same calls + parameters as
/// the golden-mock generator blocks: defaults, ungated {minConf 0, cap 100},
/// uncapped {cap 100}).
func runFullEngine(_ snap: StatsSnapshot) throws -> GoldenAppFixture {
    let impactsDefault = computeEventImpacts(snap, events: snap.events, trackers: snap.trackers)
    let impactsUngated = computeEventImpacts(snap, events: snap.events, trackers: snap.trackers,
                                             minConf: 0, cap: 100)
    let connsDefault = computeConnections(snap, trackers: snap.trackers)
    let connsUncapped = computeConnections(snap, trackers: snap.trackers, cap: 100)
    let patterns = computePatterns(snap, trackers: snap.trackers)
    let tagsDefault = computeTagFactors(snap, trackers: snap.trackers)
    let tagsUngated = computeTagFactors(snap, trackers: snap.trackers, minConf: 0, cap: 100)
    let pearson = try #require(pearsonPair(
        snap,
        StoreSeeder.mockTrackerIDs["impat"]!.uuidString,
        StoreSeeder.mockTrackerIDs["sleep"]!.uuidString
    ))
    return GoldenAppFixture(
        computeEventImpacts: RankedBlock(def: impactsDefault.map(ImpactJSON.init),
                                         ungated: impactsUngated.map(ImpactJSON.init)),
        computeConnections: ConnectionsBlock(def: connsDefault.map(ConnectionJSON.init),
                                             uncapped: connsUncapped.map(ConnectionJSON.init)),
        computePatterns: patterns.map(PatternJSON.init),
        computeTagFactors: RankedBlock(def: tagsDefault.map(TagFactorJSON.init),
                                       ungated: tagsUngated.map(TagFactorJSON.init)),
        pearsonImpatSleep: ConnectionJSON(a: "impat", b: "sleep", pearson)
    )
}

func encodeGoldenApp(_ fixture: GoldenAppFixture) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.nonConformingFloatEncodingStrategy = .convertToString(
        positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
    var data = try encoder.encode(fixture)
    data.append(0x0A)   // trailing newline for clean diffs
    return data
}
