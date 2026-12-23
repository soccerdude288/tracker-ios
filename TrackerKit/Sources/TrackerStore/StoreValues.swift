// StoreValues.swift — pure Sendable value types crossing the TrackerStore
// actor boundary. @Model objects NEVER escape the actor; screens and the
// stats adapter see only these snapshots.

import Foundation
import TrackerDomain

// MARK: - DayKey ↔ storage column

public extension DayKey {
    /// The persisted yyyymmdd Int form (day column).
    var storageKey: Int { year * 10_000 + month * 100 + day }

    init(storageKey: Int) {
        self.init(
            year: storageKey / 10_000,
            month: (storageKey / 100) % 100,
            day: storageKey % 100
        )
    }
}

// MARK: - EntrySource

/// How an entry was captured.
public enum EntrySource: String, Sendable, Hashable, Codable, CaseIterable {
    case manual, health, widget, siri
}

// MARK: - Field-update semantics

/// Omitted-vs-set-vs-clear: `.keep` leaves the stored field untouched;
/// `.set` overwrites (empty string / empty array normalize to "cleared").
public enum FieldUpdate<T: Sendable>: Sendable {
    case keep
    case set(T)
}

/// The canonical upsert payload (prototype `setEntry`).
public struct EntryUpsert: Sendable {
    public var trackerID: UUID
    public var day: DayKey
    public var value: EntryValue
    /// `.set(nil)` and `.set("")` both clear; `.keep` leaves untouched.
    public var note: FieldUpdate<String?>
    /// `.set([])` clears; `.keep` leaves untouched.
    public var tags: FieldUpdate<[String]>
    public var source: EntrySource

    public init(
        trackerID: UUID,
        day: DayKey,
        value: EntryValue,
        note: FieldUpdate<String?> = .keep,
        tags: FieldUpdate<[String]> = .keep,
        source: EntrySource = .manual
    ) {
        self.trackerID = trackerID
        self.day = day
        self.value = value
        self.note = note
        self.tags = tags
        self.source = source
    }
}

// MARK: - Stored value snapshots

/// A persisted tracker: storage identity (UUID) + the pure domain spec.
/// `spec.id` mirrors `id.uuidString`.
public struct StoredTracker: Sendable, Hashable, Identifiable {
    public let id: UUID
    public var spec: TrackerSpec
    public var archivedAt: Date?
    public var createdAt: Date

    public var isArchived: Bool { archivedAt != nil }

    public init(id: UUID, spec: TrackerSpec, archivedAt: Date? = nil, createdAt: Date) {
        self.id = id
        self.spec = spec
        self.archivedAt = archivedAt
        self.createdAt = createdAt
    }
}

public struct StoredEntry: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let trackerID: UUID
    public var day: DayKey
    public var value: EntryValue
    public var note: String?
    public var tags: [String]
    public var source: EntrySource
    public var modifiedAt: Date

    public init(
        id: UUID,
        trackerID: UUID,
        day: DayKey,
        value: EntryValue,
        note: String? = nil,
        tags: [String] = [],
        source: EntrySource = .manual,
        modifiedAt: Date
    ) {
        self.id = id
        self.trackerID = trackerID
        self.day = day
        self.value = value
        self.note = note
        self.tags = tags
        self.source = source
        self.modifiedAt = modifiedAt
    }
}

public struct StoredEvent: Sendable, Hashable, Identifiable {
    public let id: UUID
    public var title: String
    public var emoji: String
    public var day: DayKey
    public var note: String?
    public var archivedAt: Date?

    public var isArchived: Bool { archivedAt != nil }

    public init(
        id: UUID = UUID(),
        title: String,
        emoji: String,
        day: DayKey,
        note: String? = nil,
        archivedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.day = day
        self.note = note
        self.archivedAt = archivedAt
    }
}

public struct StoredProfile: Sendable, Hashable {
    public var name: String
    public var email: String
    public var since: Date

    public init(name: String, email: String, since: Date) {
        self.name = name
        self.email = email
        self.since = since
    }
}

/// Pinned insight parameters (parameters, never computed results).
public struct PinnedLink: Sendable, Hashable, Identifiable {
    public enum Mode: String, Sendable, Hashable, Codable {
        case event, connection
    }

    public let id: UUID
    public var mode: Mode
    public var eventID: UUID?
    public var trackerAID: UUID
    public var trackerBID: UUID?
    public var windowDays: Int?
    public var lagDays: Int?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        mode: Mode,
        eventID: UUID? = nil,
        trackerAID: UUID,
        trackerBID: UUID? = nil,
        windowDays: Int? = nil,
        lagDays: Int? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.mode = mode
        self.eventID = eventID
        self.trackerAID = trackerAID
        self.trackerBID = trackerBID
        self.windowDays = windowDays
        self.lagDays = lagDays
        self.createdAt = createdAt
    }
}

// MARK: - Snapshot, refs, changes, errors

/// Everything a screen or the stats adapter needs, in one immutable value.
/// Trackers include archived (filter helpers provided).
public struct DomainSnapshot: Sendable {
    public var trackers: [StoredTracker]
    /// Entries per tracker, ascending by day.
    public var entries: [UUID: [StoredEntry]]
    public var events: [StoredEvent]
    public var tags: [Tag]
    public var pins: [PinnedLink]

    public var activeTrackers: [StoredTracker] { trackers.filter { !$0.isArchived } }
    public var activeEvents: [StoredEvent] { events.filter { !$0.isArchived } }

    public init(
        trackers: [StoredTracker] = [],
        entries: [UUID: [StoredEntry]] = [:],
        events: [StoredEvent] = [],
        tags: [Tag] = [],
        pins: [PinnedLink] = []
    ) {
        self.trackers = trackers
        self.entries = entries
        self.events = events
        self.tags = tags
        self.pins = pins
    }
}

/// Archive/restore/delete target.
public enum ItemRef: Sendable, Hashable {
    case tracker(UUID)
    case event(UUID)
}

/// Broadcast on every successful save (change feed).
public enum StoreChange: Sendable, Hashable {
    case trackersChanged
    case entriesChanged(trackerID: UUID)
    case eventsChanged
    case tagsChanged
    case profileChanged
    case pinsChanged
    case dataWiped
    /// Emitted by the duplicate-repair audit when it removed rows.
    case duplicatesRepaired
}

/// Write-path validation failures (defaults).
public enum StoreError: Error, Sendable, Hashable {
    case trackerNotFound(UUID)
    case eventNotFound(UUID)
    case entryNotFound(trackerID: UUID, day: DayKey)
    case pinNotFound(UUID)
    /// Logging/backfill/events may never target a day after the injected today.
    case futureDay(DayKey)
    /// Kind is immutable once entries exist (default: disallow).
    case kindChangeWithEntries
    /// scale/number require min & max with min < max.
    case invalidBounds
    /// options kind requires 2…6 ordered labels.
    case invalidOptions
    /// Reminder time must be "HH:mm" (0…23 / 0…59).
    case invalidReminderTime
    case emptyName
    case emptyTitle
    /// Value's shape doesn't match the tracker kind (.text vs .number).
    case valueTypeMismatch
    /// Out of range for the kind (bounds / option index / 0-1).
    case valueOutOfRange
    /// note-kind entries must carry non-empty text.
    case emptyNoteValue
    /// Pin missing a required parameter for its mode.
    case invalidPin
}
