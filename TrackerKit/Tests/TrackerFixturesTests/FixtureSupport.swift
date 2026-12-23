// FixtureSupport.swift — loads snapshot-mock.json for the golden tests.
//
// FIXTURE ACCESS STRATEGY (same deliberate choice as TrackerDomainTests):
// the golden JSON lives in the TrackerStatsTests target's resources (the
// canonical path). SPM cannot share one resource directory across test
// targets, so this target loads it by #filePath-relative URL — tests always
// run from the repo checkout, keeping a single source of truth that
// tools/golden/gen-stats-vectors.mjs writes.

import Foundation
@testable import TrackerFixtures
import TrackerDomain

enum Fixtures {
    static let dir: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()                       // …/Tests/TrackerFixturesTests
        .deletingLastPathComponent()                       // …/Tests
        .appendingPathComponent("TrackerStatsTests/Fixtures", isDirectory: true)

    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
        let url = dir.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else {
            fatalError("missing fixture \(url.path) — run: TZ=UTC node tools/golden/gen-stats-vectors.mjs")
        }
        return try! JSONDecoder().decode(T.self, from: data)
    }

    static let snapshot: SnapshotMock = load("snapshot-mock.json", as: SnapshotMock.self)

    /// DAY_TAGS as an ordered per-day array (day 0…totalDays ascending) —
    /// the order JS Object.keys gives for integer-like keys.
    static let dayTagsOrdered: [[String]] = {
        let raw = snapshot.dayTags
        return (0...snapshot.totalDays).map { raw[String($0)] ?? [] }
    }()
}

// ── snapshot-mock.json shapes (subset needed by fixture tests) ──────────────

struct SnapshotMock: Decodable, Sendable {
    var totalDays: Int
    var trackers: [SnapshotTracker]
    var events: [SnapshotEvent]
    var series: [String: [SnapshotPoint]]
    var dayTags: [String: [String]]
    var profile: SnapshotProfile
}

/// One serialized series point {d, dow, v}; v is a JSON number, string, or null.
struct SnapshotPoint: Decodable, Sendable {
    var d: Int
    var dow: Int
    var v: EntryValue?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        d = try c.decode(Int.self, forKey: .d)
        dow = try c.decode(Int.self, forKey: .dow)
        v = try c.decodeIfPresent(EntryValue.self, forKey: .v)   // explicit null → nil
    }

    enum CodingKeys: String, CodingKey { case d, dow, v }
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
