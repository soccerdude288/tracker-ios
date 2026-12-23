// FixtureSupport.swift — loads the golden fixtures for domain-vector replay.
//
// FIXTURE ACCESS STRATEGY (deliberate, recorded): the golden JSON files live in
// the TrackerStatsTests target's resources (the canonical path,
// TrackerKit/Tests/TrackerStatsTests/Fixtures/). SPM cannot share one resource
// directory across test targets, and a symlinked Resources dir risks flaky
// builds — so this target loads the fixtures by #filePath-relative URL (tests
// always run from the repo checkout, so this is CI-safe and keeps a single
// source of truth that tools/golden/gen-stats-vectors.mjs writes).

import Foundation
import Testing
@testable import TrackerDomain

/// `Tag` collides with `Testing.Tag` inside test files — alias the domain type.
typealias DomainTag = TrackerDomain.Tag

enum Fixtures {
    static let dir: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()                       // …/Tests/TrackerDomainTests
        .deletingLastPathComponent()                       // …/Tests
        .appendingPathComponent("TrackerStatsTests/Fixtures", isDirectory: true)

    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
        let url = dir.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else {
            fatalError("missing fixture \(url.path) — run: TZ=UTC node tools/golden/gen-stats-vectors.mjs")
        }
        return try! JSONDecoder().decode(T.self, from: data)
    }

    static let golden: GoldenDomain = load("golden-domain.json", as: GoldenDomain.self)
    static let snapshot: SnapshotMock = load("snapshot-mock.json", as: SnapshotMock.self)

    /// Demo trackers keyed by id, decoded from snapshot-mock.json.
    static let trackersByID: [String: TrackerSpec] = Dictionary(
        uniqueKeysWithValues: snapshot.trackers.map { ($0.id, $0.spec) }
    )

    static func tracker(_ id: String) -> TrackerSpec { trackersByID[id]! }

    /// DAY_TAGS as an ordered per-day array (day 0…totalDays ascending) —
    /// the order JS Object.keys gives for integer-like keys.
    static let dayTagsOrdered: [[String]] = {
        let raw = snapshot.dayTags
        return (0...snapshot.totalDays).map { raw[String($0)] ?? [] }
    }()
}

// ── golden-domain.json shapes ───────────────────────────────────────────────

struct GoldenDomain: Decodable, Sendable {
    var eventDays: [String: Int]
    var todayDow: Int
    var detectTags: [DetectTagsCase]
    var detectTagsNull: [String]
    var dueStatus: [DueStatusCase]
    var cueFor: [CueForCase]
    var normVal: [NormValCase]
    var valLabel: [ValLabelCase]
    var tagMeta: [TagMetaCase]
    var tagCount: [TagCountCase]
    var topTags: [TopTagsCase]

    struct DetectTagsCase: Decodable, Sendable, CustomTestStringConvertible {
        var text: String
        var tags: [String]
        var testDescription: String { "\"\(text)\" → \(tags)" }
    }

    struct DueStatusCase: Decodable, Sendable, CustomTestStringConvertible {
        var t: String
        var logged: Bool
        var result: DueResult
        var testDescription: String { "\(t) logged=\(logged)" }
    }

    struct DueResult: Decodable, Sendable {
        var due: Bool
        var overdue: Bool
        var period: String?
    }

    struct CueForCase: Decodable, Sendable, CustomTestStringConvertible {
        var cadence: String
        var cue: String
        var testDescription: String { "\(cadence) → \(cue)" }
    }

    struct NormValCase: Decodable, Sendable, CustomTestStringConvertible {
        var t: String
        var v: EntryValue?
        var result: Double?

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            t = try c.decode(String.self, forKey: .t)
            v = try c.decodeIfPresent(EntryValue.self, forKey: .v)
            result = try c.decodeIfPresent(Double.self, forKey: .result)
        }

        enum CodingKeys: String, CodingKey { case t, v, result }
        var testDescription: String { "\(t) v=\(String(describing: v))" }
    }

    struct ValLabelCase: Decodable, Sendable, CustomTestStringConvertible {
        var t: String
        var v: EntryValue?
        var result: String

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            t = try c.decode(String.self, forKey: .t)
            v = try c.decodeIfPresent(EntryValue.self, forKey: .v)
            result = try c.decode(String.self, forKey: .result)
        }

        enum CodingKeys: String, CodingKey { case t, v, result }
        var testDescription: String { "\(t) v=\(String(describing: v)) → \(result)" }
    }

    struct TagMetaCase: Decodable, Sendable, CustomTestStringConvertible {
        var id: String
        var result: DomainTag
        var testDescription: String { id }
    }

    struct TagCountCase: Decodable, Sendable, CustomTestStringConvertible {
        var tag: String
        var count: Int
        var testDescription: String { "\(tag) → \(count)" }
    }

    struct TopTagsCase: Decodable, Sendable, CustomTestStringConvertible {
        var existingNames: [String]
        var dismissed: [String]
        var result: [TagSuggestion]
        var testDescription: String { "names=\(existingNames) dismissed=\(dismissed)" }
    }
}

// ── snapshot-mock.json shapes (subset needed by domain tests) ───────────────

struct SnapshotMock: Decodable, Sendable {
    var totalDays: Int
    var trackers: [SnapshotTracker]
    var events: [SnapshotEvent]
    var dayTags: [String: [String]]
    var tags: [DomainTag]
    var profile: SnapshotProfile
    var healthMetrics: [SnapshotHealthMetric]
    var templates: [SnapshotTemplate]
}

struct SnapshotTracker: Decodable, Sendable {
    var id: String
    var name: String
    var emoji: String
    var color: String
    var hue: Int?
    var type: String
    var cadence: String
    var cue: String
    var desc: String?
    var min: Int?
    var max: Int?
    var unit: String?
    var options: [String]?
    var reminder: Reminder?
    var health: Bool?
    var healthMetric: String?

    var spec: TrackerSpec {
        TrackerSpec(
            id: id, name: name, emoji: emoji, color: color, hue: hue,
            kind: TrackerKind(rawValue: type)!,
            cadence: Cadence(prototypeString: cadence)!,
            min: min, max: max, unit: unit, options: options,
            reminder: reminder, health: health ?? false,
            healthMetric: healthMetric, desc: desc
        )
    }
}

struct SnapshotEvent: Decodable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var note: String?
    var day: Int
}

struct SnapshotProfile: Decodable, Sendable {
    var name: String
    var email: String
    var initials: String
    var since: String
}

struct SnapshotHealthMetric: Decodable, Sendable {
    var id: String
    var name: String
    var emoji: String
    var connected: Bool
    var unit: String
}

struct SnapshotTemplate: Decodable, Sendable {
    var name: String
    var emoji: String
    var color: String
    var type: String
    var cadence: String
    var min: Int?
    var max: Int?
    var unit: String?
    var options: [String]?
    var group: String
    var desc: String
}

// ── comparison helpers ──────────────────────────────────────────────────────

/// Tolerance: integers/labels/nil exact; doubles |a−b| ≤ max(1e-12,
/// 1e-9·max(|a|,|b|)).
func approxEqual(_ a: Double?, _ b: Double?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case (let a?, let b?):
        return abs(a - b) <= max(1e-12, 1e-9 * max(abs(a), abs(b)))
    default: return false
    }
}

/// Build a calendar with an explicit time zone (tests never use Calendar.current).
func calendar(_ tzID: String) -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: tzID)!
    return cal
}
