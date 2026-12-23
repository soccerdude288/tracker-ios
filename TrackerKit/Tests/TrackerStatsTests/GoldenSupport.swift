// GoldenSupport.swift — reusable golden-vector decode + comparison utilities
// (JSON conventions, tolerance rules).
//
// Designed for reuse beyond compare nested card objects and ranked lists by
// building/decoding `GoldenJSON` values and running them through
// `assertGoldenEqual` (ids in order first, then per-card fields — both fall
// out of ordered array/object comparison).

import Foundation
import Testing
import TrackerStats

// ── JS-special-aware scalar decoding ────────────────────────────────────────

/// A Double that decodes JS `NaN`/`±Infinity` from their string encodings
/// (specials are serialized as "NaN"/"Infinity"/"-Infinity").
struct JSDouble: Decodable, Sendable, CustomStringConvertible {
    let value: Double

    init(_ value: Double) { self.value = value }

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) {
            value = d
            return
        }
        let s = try c.decode(String.self)
        guard let special = Self.special(s) else {
            throw DecodingError.dataCorruptedError(
                in: c, debugDescription: "expected number or NaN/Infinity string, got \"\(s)\"")
        }
        value = special
    }

    static func special(_ s: String) -> Double? {
        switch s {
        case "NaN": .nan
        case "Infinity": .infinity
        case "-Infinity": -.infinity
        default: nil
        }
    }

    var description: String { "\(value)" }
}

// ── numeric tolerance ──────────────────────────────────────────────────

/// Doubles pass iff `|a − b| ≤ max(1e-12, 1e-9 · max(|a|, |b|))`;
/// NaN == NaN counts as equal (primitive vectors only); same-sign infinities
/// are equal via the `a == b` fast path.
func goldenDoubleEqual(_ a: Double, _ b: Double) -> Bool {
    if a == b { return true }
    if a.isNaN && b.isNaN { return true }
    if a.isInfinite || b.isInfinite { return false }   // ±inf: equal only via a == b
    return abs(a - b) <= max(1e-12, 1e-9 * max(abs(a), abs(b)))
}

// ── generic golden JSON value + comparator ──────────────────────────────────

/// Untyped golden JSON. String-encoded JS specials decode straight to
/// `.number(.nan/.infinity/-.infinity)` so numeric comparison "just works".
indirect enum GoldenJSON: Decodable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case number(Double)
    case string(String)
    case array([GoldenJSON])
    case object([String: GoldenJSON])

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
            self = JSDouble.special(s).map(GoldenJSON.number) ?? .string(s)
        } else if let a = try? c.decode([GoldenJSON].self) {
            self = .array(a)
        } else {
            self = .object(try c.decode([String: GoldenJSON].self))
        }
    }

    subscript(_ key: String) -> GoldenJSON? {
        if case .object(let o) = self { o[key] } else { nil }
    }

    subscript(_ index: Int) -> GoldenJSON? {
        if case .array(let a) = self, a.indices.contains(index) { a[index] } else { nil }
    }

    var arrayValue: [GoldenJSON]? { if case .array(let a) = self { a } else { nil } }

    /// Numeric view regardless of int/double JSON typing.
    var doubleValue: Double? {
        switch self {
        case .int(let i): Double(i)
        case .number(let d): d
        default: nil
        }
    }
}

struct GoldenMismatch: CustomStringConvertible, Sendable {
    let path: String
    let message: String
    var description: String { "\(path): \(message)" }
}

/// Recursive comparison:
///   1. integers (.int vs .int), labels/strings, bools, nil-ness: EXACT.
///   2. doubles (either side .number): `goldenDoubleEqual` tolerance,
///      NaN == NaN equal.
///   5. arrays/objects element-wise in order / by key (ranked lists therefore
///      pin sort order + tie-breaks).
func goldenDiff(actual: GoldenJSON, expected: GoldenJSON, path: String = "$") -> [GoldenMismatch] {
    switch (actual, expected) {
    case (.null, .null):
        return []
    case (.bool(let a), .bool(let b)):
        return a == b ? [] : [.init(path: path, message: "bool \(a) ≠ expected \(b)")]
    case (.int(let a), .int(let b)):
        return a == b ? [] : [.init(path: path, message: "integer \(a) ≠ expected \(b) (exact rule)")]
    case (.string(let a), .string(let b)):
        return a == b ? [] : [.init(path: path, message: "\"\(a)\" ≠ expected \"\(b)\" (exact rule)")]
    case (.array(let a), .array(let b)):
        var diffs: [GoldenMismatch] = []
        if a.count != b.count {
            diffs.append(.init(path: path, message: "array count \(a.count) ≠ expected \(b.count)"))
        }
        for i in 0..<min(a.count, b.count) {
            diffs += goldenDiff(actual: a[i], expected: b[i], path: "\(path)[\(i)]")
        }
        return diffs
    case (.object(let a), .object(let b)):
        var diffs: [GoldenMismatch] = []
        for key in Set(a.keys).union(b.keys).sorted() {
            switch (a[key], b[key]) {
            case (nil, .some):
                diffs.append(.init(path: "\(path).\(key)", message: "missing in actual"))
            case (.some, nil):
                diffs.append(.init(path: "\(path).\(key)", message: "unexpected key in actual"))
            case (.some(let av), .some(let bv)):
                diffs += goldenDiff(actual: av, expected: bv, path: "\(path).\(key)")
            case (nil, nil):
                break
            }
        }
        return diffs
    default:
        // Mixed numeric typing (.int vs .number) compares as doubles with
        // tolerance; any other type mix (incl. null vs value) is a mismatch.
        if let a = actual.doubleValue, let b = expected.doubleValue {
            return goldenDoubleEqual(a, b)
                ? []
                : [.init(path: path, message: "\(a) ≉ expected \(b) (Δ=\(abs(a - b)))")]
        }
        return [.init(path: path, message: "type/nil mismatch: \(actual) vs expected \(expected)")]
    }
}

/// Records one Issue per mismatch (capped) — the golden assertion entry
/// point for whole structures.
func assertGoldenEqual(_ actual: GoldenJSON, _ expected: GoldenJSON,
                       sourceLocation: SourceLocation = #_sourceLocation) {
    let diffs = goldenDiff(actual: actual, expected: expected)
    for d in diffs.prefix(20) {
        Issue.record("golden mismatch — \(d)", sourceLocation: sourceLocation)
    }
    if diffs.count > 20 {
        Issue.record("…and \(diffs.count - 20) more golden mismatches", sourceLocation: sourceLocation)
    }
}

/// Scalar conveniences for direct vector replay.
func assertGoldenEqual(_ actual: Double, _ expected: Double,
                       sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(goldenDoubleEqual(actual, expected),
            "actual \(actual) ≉ expected \(expected) (Δ=\(abs(actual - expected)))",
            sourceLocation: sourceLocation)
}

// ── fixture loading (Bundle.module — Fixtures/ is this target's resource) ───

enum StatsFixtures {
    static func data(_ name: String) -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json",
                                          subdirectory: "Fixtures"),
              let data = try? Data(contentsOf: url) else {
            fatalError("missing fixture \(name).json — run: TZ=UTC node tools/golden/gen-stats-vectors.mjs")
        }
        return data
    }

    static func decode<T: Decodable>(_ name: String, as type: T.Type = T.self) -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data(name))
        } catch {
            fatalError("fixture \(name).json failed to decode as \(T.self): \(error)")
        }
    }

    static let primitives: GoldenPrimitives = decode("golden-primitives")
    static let mockSmoothing: GoldenMockSmoothing = decode("golden-mock")
    static let snapshot: StatsSnapshot = decode("snapshot-mock")
}

// ── golden-primitives.json shapes ───────────────────────────────────────────

struct GoldenPrimitives: Decodable, Sendable {
    let erf: [XYCase]
    let normalCdf: [XYCase]
    let twoTailP: [XYCase]
    let mean: [ArrayCase]
    let variance: [ArrayCase]
    let conf: [ConfCase]
    let sigLabel: [PLabelCase]
    let effectLabel: [DLabelCase]
    let smoothingWindow: [WindowCase]

    struct XYCase: Decodable, Sendable, CustomTestStringConvertible {
        let x: JSDouble
        let y: JSDouble
        var testDescription: String { "x=\(x.value)" }
    }

    struct ArrayCase: Decodable, Sendable, CustomTestStringConvertible {
        let input: [Double]
        let y: JSDouble
        var testDescription: String { "\(input) → \(y.value)" }
    }

    struct ConfCase: Decodable, Sendable, CustomTestStringConvertible {
        let p: Double
        let y: Int
        var testDescription: String { "p=\(p) → \(y)" }
    }

    struct PLabelCase: Decodable, Sendable, CustomTestStringConvertible {
        let p: JSDouble
        let y: String
        var testDescription: String { "p=\(p.value) → \(y)" }
    }

    struct DLabelCase: Decodable, Sendable, CustomTestStringConvertible {
        let d: JSDouble
        let y: String
        var testDescription: String { "d=\(d.value) → \(y)" }
    }

    struct WindowCase: Decodable, Sendable, CustomTestStringConvertible {
        let days: Int
        let y: Int
        var testDescription: String { "days=\(days) → \(y)" }
    }
}

// ── golden-mock.json "smoothing" block shapes ───────────────────────────────

struct GoldenMockSmoothing: Decodable, Sendable {
    let smoothing: Block

    struct Block: Decodable, Sendable {
        let win: [Int: Int]                  // rangeDays → window
        let sleepSmoothed90: SmoothedSeries
    }

    struct SmoothedSeries: Decodable, Sendable {
        let win: Int
        let startD: Int
        let endD: Int
        let raw: [Point]
        let sm: [Point]
    }

    struct Point: Decodable, Sendable {
        let d: Int
        let n: Double
    }

    struct WinEntry: Sendable, CustomTestStringConvertible {
        let days: Int
        let win: Int
        var testDescription: String { "days=\(days) → \(win)" }
    }

    var winEntries: [WinEntry] {
        smoothing.win.sorted { $0.key < $1.key }.map { WinEntry(days: $0.key, win: $0.value) }
    }
}
