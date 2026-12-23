// Models.swift — SwiftData @Model schema, version 1.
//
// CLOUDKIT-LEGALITY RULES (applied verbatim from day one; asserted by
// SchemaLegalityTests — the go/no-go probe (c)):
//   • every attribute is Optional OR has a default value
//   • every relationship is Optional and carries an explicit inverse
//   • NO unique constraints (#Unique is iOS 18+ anyway; CloudKit forbids them)
//   • no ordered relationships
//   • enums are stored as RAW STRINGS (iOS 17 #Predicate cannot filter
//     enum-typed properties — query the raw-string / Int day columns)
//   • EntryValue is FLATTENED into discriminator + scalar columns
//     (valueKindRaw + valueNumeric + valueText) — never a Codable blob.
//
// Uniqueness per (tracker, day) is enforced ONLY by the actor-guarded
// fetch-then-upsert in TrackerStore (one transaction), plus the duplicate-repair
// audit path for post-sync merges.
//
// @Model classes are NOT Sendable: they never escape the TrackerStore actor.
// Everything crossing the actor boundary is a pure value type (StoreValues.swift).

import Foundation
import SwiftData

// MARK: - Schema

/// Versioned schema container (migration policy: `TrackerSchemaV1`,
/// `TrackerSchemaV2`, … with lightweight-migration tests).
public enum TrackerSchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    public static var models: [any PersistentModel.Type] {
        [
            TrackerModel.self,
            EntryModel.self,
            EventModel.self,
            TagModel.self,
            ProfileModel.self,
            PinnedLinkModel.self,
        ]
    }
}

// MARK: - TrackerModel

@Model
public final class TrackerModel {
    public var id: UUID = UUID()
    public var name: String = ""
    public var emoji: String = ""
    /// Palette token / prototype color string ("var(--teal)", "oklch(…)").
    public var colorToken: String = ""
    /// OKLCH hue angle for chart tinting (color discrepancy).
    public var hue: Int?
    /// TrackerKind raw value — queried as a String (never the enum).
    public var kindRaw: String = "scale"
    /// Cadence raw value — queried as a String.
    public var cadenceRaw: String = "daily"
    /// Weekly due weekday, 0=Sun…6=Sat (default Sunday).
    public var weeklyWeekday: Int = 0
    public var minBound: Int?
    public var maxBound: Int?
    public var unit: String?
    /// Ordered option labels as a JSON array string (CloudKit-safe).
    public var optionsJSON: String?
    public var reminderOn: Bool?
    public var reminderHour: Int?
    public var reminderMinute: Int?
    /// True ⇒ auto-filled from HealthKit, read-only, never due.
    public var isHealth: Bool = false
    public var healthMetric: String?
    public var desc: String?
    /// Soft delete: hidden from active lists, history kept.
    public var archivedAt: Date?
    public var createdAt: Date = Date()

    /// Cascade: hard-deleting a tracker deletes its entries. Optional
    /// to-many with explicit inverse — CloudKit-legal.
    @Relationship(deleteRule: .cascade, inverse: \EntryModel.tracker)
    public var entries: [EntryModel]? = []

    public init(
        id: UUID = UUID(),
        name: String = "",
        emoji: String = "",
        colorToken: String = "",
        hue: Int? = nil,
        kindRaw: String = "scale",
        cadenceRaw: String = "daily",
        weeklyWeekday: Int = 0,
        minBound: Int? = nil,
        maxBound: Int? = nil,
        unit: String? = nil,
        optionsJSON: String? = nil,
        reminderOn: Bool? = nil,
        reminderHour: Int? = nil,
        reminderMinute: Int? = nil,
        isHealth: Bool = false,
        healthMetric: String? = nil,
        desc: String? = nil,
        archivedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.colorToken = colorToken
        self.hue = hue
        self.kindRaw = kindRaw
        self.cadenceRaw = cadenceRaw
        self.weeklyWeekday = weeklyWeekday
        self.minBound = minBound
        self.maxBound = maxBound
        self.unit = unit
        self.optionsJSON = optionsJSON
        self.reminderOn = reminderOn
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
        self.isHealth = isHealth
        self.healthMetric = healthMetric
        self.desc = desc
        self.archivedAt = archivedAt
        self.createdAt = createdAt
    }
}

// MARK: - EntryModel

@Model
public final class EntryModel {
    public var id: UUID = UUID()
    /// Denormalized FK column for #Predicate queries (optional-relationship
    /// keypath traversal in iOS 17 predicates is the risky path — we query
    /// this plain UUID column instead; the relationship exists for cascade).
    public var trackerID: UUID = UUID()
    /// Local calendar day as yyyymmdd Int (e.g. 20260609). NEVER a Date — a
    /// calendar day survives timezone changes.
    public var dayKey: Int = 0
    /// Flattened EntryValue discriminator: "number" | "text".
    public var valueKindRaw: String = "number"
    public var valueNumeric: Double?
    public var valueText: String?
    /// Optional free text; empty string is normalized to nil at write time.
    public var note: String?
    /// Tag-id slugs as a JSON array string; nil ⇔ no tags.
    public var tagsJSON: String?
    /// EntrySource raw value: manual | health | widget | siri.
    public var sourceRaw: String = "manual"
    /// Last-write timestamp — duplicate-repair keeps the latest.
    public var modifiedAt: Date = Date()

    /// Inverse of TrackerModel.entries (declared there); optional — CloudKit-legal.
    public var tracker: TrackerModel?

    public init(
        id: UUID = UUID(),
        trackerID: UUID,
        dayKey: Int,
        valueKindRaw: String,
        valueNumeric: Double? = nil,
        valueText: String? = nil,
        note: String? = nil,
        tagsJSON: String? = nil,
        sourceRaw: String = "manual",
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.trackerID = trackerID
        self.dayKey = dayKey
        self.valueKindRaw = valueKindRaw
        self.valueNumeric = valueNumeric
        self.valueText = valueText
        self.note = note
        self.tagsJSON = tagsJSON
        self.sourceRaw = sourceRaw
        self.modifiedAt = modifiedAt
    }
}

// MARK: - EventModel

@Model
public final class EventModel {
    public var id: UUID = UUID()
    public var title: String = ""
    public var emoji: String = ""
    /// Local calendar day as yyyymmdd Int. Invariant: never in the future.
    public var dayKey: Int = 0
    public var note: String?
    public var archivedAt: Date?
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        title: String = "",
        emoji: String = "",
        dayKey: Int = 0,
        note: String? = nil,
        archivedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.dayKey = dayKey
        self.note = note
        self.archivedAt = archivedAt
        self.createdAt = createdAt
    }
}

// MARK: - TagModel

/// Global tag vocabulary row. Built-ins seeded from the lexicon; custom tags
/// materialized as real rows on first use (no on-read synthesis — but the
/// `tagMeta` fallback still exists for unresolved ids). `slug` uniqueness is
/// upsert-enforced in the actor (no unique constraints).
@Model
public final class TagModel {
    public var slug: String = ""
    public var label: String = ""
    public var emoji: String = "🏷️"
    public var groupRaw: String = "Custom"
    public var isBuiltin: Bool = false

    public init(
        slug: String,
        label: String,
        emoji: String = "🏷️",
        groupRaw: String = "Custom",
        isBuiltin: Bool = false
    ) {
        self.slug = slug
        self.label = label
        self.emoji = emoji
        self.groupRaw = groupRaw
        self.isBuiltin = isBuiltin
    }
}

// MARK: - ProfileModel

/// Singleton row (first-fetched). `initials` is derived, never stored.
/// `appearance` is a per-device Setting, NOT profile data.
@Model
public final class ProfileModel {
    public var id: UUID = UUID()
    public var name: String = ""
    public var email: String = ""
    /// Member-since date (formatted for display, e.g. "Jan 2026").
    public var since: Date = Date()
    public var avatarData: Data?

    public init(
        id: UUID = UUID(),
        name: String = "",
        email: String = "",
        since: Date = Date(),
        avatarData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.email = email
        self.since = since
        self.avatarData = avatarData
    }
}

// MARK: - PinnedLinkModel

/// Pinned insight parameters — NOT computed results. Schema lands; the
/// Insights UI consumes it. trackerAID is semantically required but stored
/// Optional (CloudKit legality) and validated at write.
@Model
public final class PinnedLinkModel {
    public var id: UUID = UUID()
    /// PinnedLink.Mode raw value: "event" | "connection".
    public var modeRaw: String = "event"
    public var eventID: UUID?
    public var trackerAID: UUID?
    public var trackerBID: UUID?
    public var windowDays: Int?
    public var lagDays: Int?
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        modeRaw: String = "event",
        eventID: UUID? = nil,
        trackerAID: UUID? = nil,
        trackerBID: UUID? = nil,
        windowDays: Int? = nil,
        lagDays: Int? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.modeRaw = modeRaw
        self.eventID = eventID
        self.trackerAID = trackerAID
        self.trackerBID = trackerBID
        self.windowDays = windowDays
        self.lagDays = lagDays
        self.createdAt = createdAt
    }
}
