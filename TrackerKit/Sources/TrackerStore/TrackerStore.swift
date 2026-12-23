// TrackerStore.swift — the ONLY write API over the SwiftData container.
//
// Swift 6 concurrency pattern (the rest of the store reuses it): @Model
// classes and ModelContext are not Sendable, so both live strictly INSIDE
// this actor. The ModelContext is created lazily in an isolated accessor
// (creating it in a nonisolated init and storing it across the isolation
// boundary trips strict-concurrency checking; lazy isolated creation
// sidesteps the whole question). Only pure TrackerDomain / StoreValues value
// types cross the boundary.
//
// (trackerId, day) uniqueness is enforced ONLY here: actor-guarded
// fetch-then-insert inside one save (no #Unique — iOS 18+, and CloudKit
// forbids unique constraints). The duplicate-repair audit handles rows a
// future CloudKit merge could re-introduce.

import Foundation
import SwiftData
import TrackerDomain

public actor TrackerStore: TrackerStoring {
    private let container: ModelContainer
    /// Injected "today" — the no-future-day boundary. Nothing in the store
    /// calls Date()/Calendar.current for day logic.
    private let today: @Sendable () -> DayKey
    /// Injected wall clock for modifiedAt/archivedAt stamps (test-controllable).
    private let now: @Sendable () -> Date
    private let broadcaster = ChangeBroadcaster()

    private var _context: ModelContext?
    /// Lazily created, actor-confined context (see header note).
    private var context: ModelContext {
        if let _context { return _context }
        let fresh = ModelContext(container)
        fresh.autosaveEnabled = false
        _context = fresh
        return fresh
    }

    public init(
        container: ModelContainer,
        today: @escaping @Sendable () -> DayKey,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.container = container
        self.today = today
        self.now = now
    }

    // MARK: - Change feed

    /// Fresh stream per subscriber; registration is synchronous so a change
    /// saved immediately after subscribing can never be missed.
    public nonisolated func changes() -> AsyncStream<StoreChange> {
        broadcaster.makeStream()
    }

    private func save(_ change: StoreChange) throws {
        try context.save()
        broadcaster.broadcast(change)
    }

    // MARK: - Trackers

    @discardableResult
    public func createTracker(_ draft: TrackerSpec) async throws -> UUID {
        try await createTracker(draft, id: UUID())
    }

    /// Deterministic-id variant (scenario seeding): UI-test fixtures need
    /// tracker UUIDs that are stable across launches (deep links, AXIDs,
    /// golden-app replay). Production call sites use the random-id overload.
    @discardableResult
    public func createTracker(_ draft: TrackerSpec, id: UUID) async throws -> UUID {
        try Self.validate(spec: draft)
        let model = TrackerModel(id: id, createdAt: now())
        try Self.apply(spec: draft, to: model)
        context.insert(model)
        try save(.trackersChanged)
        return id
    }

    public func updateTracker(id: UUID, spec: TrackerSpec) async throws {
        try Self.validate(spec: spec)
        let model = try fetchTracker(id)
        if model.kindRaw != spec.kind.rawValue {
            // Default: kind is immutable once entries exist — changing it
            // would orphan stored values.
            if try entryCount(trackerID: id) > 0 {
                throw StoreError.kindChangeWithEntries
            }
        }
        try Self.apply(spec: spec, to: model)
        try save(.trackersChanged)
    }

    // MARK: - Entry upsert (the cardinal invariant)

    public func upsertEntry(_ upsert: EntryUpsert) async throws {
        let tracker = try fetchTracker(upsert.trackerID)
        guard upsert.day <= today() else { throw StoreError.futureDay(upsert.day) }
        try Self.validate(value: upsert.value, for: tracker)

        // Fetch-then-insert inside one transaction. If duplicates exist
        // (post-sync), repair inline: keep latest-modified, UUID tie-break.
        let existing = try fetchEntries(trackerID: upsert.trackerID, day: upsert.day)
        let target: EntryModel
        if let survivor = Self.survivor(of: existing) {
            for dup in existing where dup !== survivor {
                context.delete(dup)
            }
            target = survivor
        } else {
            let fresh = EntryModel(
                trackerID: upsert.trackerID,
                dayKey: upsert.day.storageKey,
                valueKindRaw: "number"
            )
            fresh.tracker = tracker
            context.insert(fresh)
            target = fresh
        }

        // Value is always overwritten on relog.
        switch upsert.value {
        case .number(let d):
            target.valueKindRaw = "number"
            target.valueNumeric = d
            target.valueText = nil
        case .text(let s):
            target.valueKindRaw = "text"
            target.valueText = s
            target.valueNumeric = nil
        }

        // Omitted-vs-empty: .keep ⇒ untouched; .set("")/.set(nil)/.set([])
        // ⇒ cleared; .set(x) ⇒ replaced.
        switch upsert.note {
        case .keep:
            break
        case .set(let note):
            target.note = (note?.isEmpty ?? true) ? nil : note
        }
        switch upsert.tags {
        case .keep:
            break
        case .set(let tags):
            target.tagsJSON = tags.isEmpty ? nil : Self.encodeStrings(tags)
            try ensureTagRows(slugs: tags)
        }

        target.sourceRaw = upsert.source.rawValue
        target.modifiedAt = now()
        // Day-tags need no cache maintenance: the aggregate is derived —
        // recomputed from live entries on every read.
        try save(.entriesChanged(trackerID: upsert.trackerID))
    }

    public func deleteEntry(trackerID: UUID, day: DayKey) async throws {
        let existing = try fetchEntries(trackerID: trackerID, day: day)
        guard !existing.isEmpty else {
            throw StoreError.entryNotFound(trackerID: trackerID, day: day)
        }
        // Hard delete — the row disappears and the day-tag union shrinks
        // (the prototype's tombstone is NOT replicated).
        for entry in existing {
            context.delete(entry)
        }
        try save(.entriesChanged(trackerID: trackerID))
    }

    // MARK: - Duplicate-repair audit

    /// Repairs (trackerID, day) duplicates that an external merge (such as
    /// CloudKit) could introduce: keeps the latest-modified row per key,
    /// deterministic UUID tie-break. Returns the number of rows removed.
    @discardableResult
    public func repairDuplicateEntries() async throws -> Int {
        let all = try context.fetch(FetchDescriptor<EntryModel>())
        var byKey: [String: [EntryModel]] = [:]
        for entry in all {
            byKey["\(entry.trackerID.uuidString)#\(entry.dayKey)", default: []].append(entry)
        }
        var removed = 0
        for (_, group) in byKey where group.count > 1 {
            guard let survivor = Self.survivor(of: group) else { continue }
            for dup in group where dup !== survivor {
                context.delete(dup)
                removed += 1
            }
        }
        if removed > 0 {
            try save(.duplicatesRepaired)
        }
        return removed
    }

    /// Repair rule: latest `modifiedAt` wins; exact ties broken by the
    /// lexicographically greatest UUID string (deterministic on every device).
    private static func survivor(of group: [EntryModel]) -> EntryModel? {
        group.max { a, b in
            if a.modifiedAt != b.modifiedAt { return a.modifiedAt < b.modifiedAt }
            return a.id.uuidString < b.id.uuidString
        }
    }

    // MARK: - Archive / restore / delete

    public func archive(_ ref: ItemRef) async throws {
        switch ref {
        case .tracker(let id):
            try fetchTracker(id).archivedAt = now()
            try save(.trackersChanged)
        case .event(let id):
            try fetchEvent(id).archivedAt = now()
            try save(.eventsChanged)
        }
    }

    public func restore(_ ref: ItemRef) async throws {
        switch ref {
        case .tracker(let id):
            try fetchTracker(id).archivedAt = nil
            try save(.trackersChanged)
        case .event(let id):
            try fetchEvent(id).archivedAt = nil
            try save(.eventsChanged)
        }
    }

    public func delete(_ ref: ItemRef) async throws {
        switch ref {
        case .tracker(let id):
            // Cascade rule on TrackerModel.entries removes the entry rows.
            context.delete(try fetchTracker(id))
            try save(.trackersChanged)
        case .event(let id):
            context.delete(try fetchEvent(id))
            try save(.eventsChanged)
        }
    }

    // MARK: - Events

    public func saveEvent(_ event: StoredEvent) async throws {
        guard !event.title.isEmpty else { throw StoreError.emptyTitle }
        guard event.day <= today() else { throw StoreError.futureDay(event.day) }
        let model: EventModel
        if let existing = try? fetchEvent(event.id) {
            model = existing
        } else {
            model = EventModel(id: event.id, createdAt: now())
            context.insert(model)
        }
        model.title = event.title
        model.emoji = event.emoji
        model.dayKey = event.day.storageKey
        model.note = (event.note?.isEmpty ?? true) ? nil : event.note
        model.archivedAt = event.archivedAt
        try save(.eventsChanged)
    }

    // MARK: - Profile (singleton row)

    public func profile() async throws -> StoredProfile? {
        guard let model = try context.fetch(FetchDescriptor<ProfileModel>()).first else {
            return nil
        }
        return StoredProfile(name: model.name, email: model.email, since: model.since)
    }

    public func saveProfile(_ profile: StoredProfile) async throws {
        let model: ProfileModel
        if let existing = try context.fetch(FetchDescriptor<ProfileModel>()).first {
            model = existing
        } else {
            model = ProfileModel()
            context.insert(model)
        }
        model.name = profile.name
        model.email = profile.email
        model.since = profile.since
        try save(.profileChanged)
    }

    // MARK: - Pins (schema, UI)

    public func savePin(_ pin: PinnedLink) async throws {
        switch pin.mode {
        case .event:
            guard pin.eventID != nil else { throw StoreError.invalidPin }
        case .connection:
            guard pin.trackerBID != nil else { throw StoreError.invalidPin }
        }
        let id = pin.id
        let descriptor = FetchDescriptor<PinnedLinkModel>(predicate: #Predicate { $0.id == id })
        let model: PinnedLinkModel
        if let existing = try context.fetch(descriptor).first {
            model = existing
        } else {
            model = PinnedLinkModel(id: pin.id, createdAt: pin.createdAt)
            context.insert(model)
        }
        model.modeRaw = pin.mode.rawValue
        model.eventID = pin.eventID
        model.trackerAID = pin.trackerAID
        model.trackerBID = pin.trackerBID
        model.windowDays = pin.windowDays
        model.lagDays = pin.lagDays
        try save(.pinsChanged)
    }

    public func removePin(id: UUID) async throws {
        let descriptor = FetchDescriptor<PinnedLinkModel>(predicate: #Predicate { $0.id == id })
        guard let model = try context.fetch(descriptor).first else {
            throw StoreError.pinNotFound(id)
        }
        context.delete(model)
        try save(.pinsChanged)
    }

    // MARK: - Tags

    /// Seeds the built-in 19-tag vocabulary as real rows (idempotent).
    public func seedBuiltinTagsIfNeeded() async throws {
        let existing = Set(try context.fetch(FetchDescriptor<TagModel>()).map(\.slug))
        var inserted = false
        for tag in Tag.builtins where !existing.contains(tag.id) {
            context.insert(
                TagModel(slug: tag.id, label: tag.label, emoji: tag.emoji,
                         groupRaw: tag.group, isBuiltin: true)
            )
            inserted = true
        }
        if inserted {
            try save(.tagsChanged)
        }
    }

    /// Custom tags become real rows on first use — labels via the `tagMeta`
    /// fallback. Upsert-by-slug (no unique constraint).
    private func ensureTagRows(slugs: [String]) throws {
        guard !slugs.isEmpty else { return }
        let wanted = Set(slugs)
        let existing = Set(
            try context.fetch(FetchDescriptor<TagModel>()).map(\.slug)
        ).intersection(wanted)
        for slug in slugs where !existing.contains(slug) && !slug.isEmpty {
            let meta = tagMeta(slug)
            let isBuiltin = Tag.builtins.contains { $0.id == slug }
            context.insert(
                TagModel(slug: meta.id, label: meta.label, emoji: meta.emoji,
                         groupRaw: meta.group, isBuiltin: isBuiltin)
            )
        }
    }

    // MARK: - Reads

    public func snapshot() async throws -> DomainSnapshot {
        let trackerModels = try context.fetch(FetchDescriptor<TrackerModel>())
        let trackers = trackerModels
            .map(Self.storedTracker(from:))
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }

        var entries: [UUID: [StoredEntry]] = [:]
        for model in try context.fetch(FetchDescriptor<EntryModel>()) {
            entries[model.trackerID, default: []].append(Self.storedEntry(from: model))
        }
        for key in entries.keys {
            entries[key]?.sort { $0.day < $1.day }
        }

        let events = try context.fetch(FetchDescriptor<EventModel>())
            .map(Self.storedEvent(from:))
            .sorted { ($0.day, $0.id.uuidString) < ($1.day, $1.id.uuidString) }

        let tags = try context.fetch(FetchDescriptor<TagModel>())
            .map { Tag(id: $0.slug, label: $0.label, emoji: $0.emoji, group: $0.groupRaw) }
            .sorted { $0.id < $1.id }

        let pins = try context.fetch(FetchDescriptor<PinnedLinkModel>())
            .compactMap(Self.pinnedLink(from:))
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }

        return DomainSnapshot(
            trackers: trackers, entries: entries, events: events, tags: tags, pins: pins
        )
    }

    public func entry(trackerID: UUID, on day: DayKey) async throws -> StoredEntry? {
        try fetchEntries(trackerID: trackerID, day: day)
            .map(Self.storedEntry(from:))
            .first
    }

    public func latestEntry(trackerID: UUID) async throws -> StoredEntry? {
        var descriptor = FetchDescriptor<EntryModel>(
            predicate: #Predicate { $0.trackerID == trackerID },
            sortBy: [SortDescriptor(\.dayKey, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).map(Self.storedEntry(from:)).first
    }

    public func recentEntries(trackerID: UUID, limit: Int) async throws -> [StoredEntry] {
        var descriptor = FetchDescriptor<EntryModel>(
            predicate: #Predicate { $0.trackerID == trackerID },
            sortBy: [SortDescriptor(\.dayKey, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).map(Self.storedEntry(from:))
    }

    public func loggedCount(trackerID: UUID) async throws -> Int {
        try context.fetchCount(
            FetchDescriptor<EntryModel>(predicate: #Predicate { $0.trackerID == trackerID })
        )
    }

    /// dayTags(d) = ⋃ { entry.tags : entry.day == d } over ALL trackers —
    /// pure recompute from live entries.
    public func dayTags(on day: DayKey) async throws -> Set<String> {
        let key = day.storageKey
        let models = try context.fetch(
            FetchDescriptor<EntryModel>(predicate: #Predicate { $0.dayKey == key })
        )
        var union: Set<String> = []
        for model in models {
            union.formUnion(Self.decodeStrings(model.tagsJSON))
        }
        return union
    }

    public func tagCounts() async throws -> [String: Int] {
        let all = try context.fetch(FetchDescriptor<EntryModel>())
        var tagsByDay: [Int: Set<String>] = [:]
        for model in all {
            tagsByDay[model.dayKey, default: []].formUnion(Self.decodeStrings(model.tagsJSON))
        }
        var counts: [String: Int] = [:]
        for (_, tags) in tagsByDay {
            for tag in tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts
    }

    // MARK: - Wipe

    public func deleteAllData() async throws {
        // Fetch-and-delete (not batch-delete) so the in-memory test store
        // behaves identically to the SQLite one.
        for model in try context.fetch(FetchDescriptor<EntryModel>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<TrackerModel>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<EventModel>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<TagModel>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<ProfileModel>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<PinnedLinkModel>()) { context.delete(model) }
        try save(.dataWiped)
    }

    // MARK: - Test seam (internal — @testable only)

    /// Inserts a raw entry row BYPASSING the upsert guard, to seed the
    /// duplicate state a CloudKit merge could produce. Never public.
    func _seedRawEntry(
        id: UUID = UUID(),
        trackerID: UUID,
        day: DayKey,
        value: EntryValue,
        tags: [String] = [],
        modifiedAt: Date
    ) throws {
        let model = EntryModel(
            id: id,
            trackerID: trackerID,
            dayKey: day.storageKey,
            valueKindRaw: value.textValue != nil ? "text" : "number",
            valueNumeric: value.numberValue,
            valueText: value.textValue,
            tagsJSON: tags.isEmpty ? nil : Self.encodeStrings(tags),
            modifiedAt: modifiedAt
        )
        model.tracker = try? fetchTracker(trackerID)
        context.insert(model)
        try context.save()
    }

    // MARK: - Private fetch helpers (raw-column predicates only)

    private func fetchTracker(_ id: UUID) throws -> TrackerModel {
        let descriptor = FetchDescriptor<TrackerModel>(predicate: #Predicate { $0.id == id })
        guard let model = try context.fetch(descriptor).first else {
            throw StoreError.trackerNotFound(id)
        }
        return model
    }

    private func fetchEvent(_ id: UUID) throws -> EventModel {
        let descriptor = FetchDescriptor<EventModel>(predicate: #Predicate { $0.id == id })
        guard let model = try context.fetch(descriptor).first else {
            throw StoreError.eventNotFound(id)
        }
        return model
    }

    private func fetchEntries(trackerID: UUID, day: DayKey) throws -> [EntryModel] {
        let key = day.storageKey
        return try context.fetch(
            FetchDescriptor<EntryModel>(
                predicate: #Predicate { $0.trackerID == trackerID && $0.dayKey == key }
            )
        )
    }

    private func entryCount(trackerID: UUID) throws -> Int {
        try context.fetchCount(
            FetchDescriptor<EntryModel>(predicate: #Predicate { $0.trackerID == trackerID })
        )
    }

    // MARK: - Validation (write boundary)

    static func validate(spec: TrackerSpec) throws {
        guard !spec.name.isEmpty else { throw StoreError.emptyName }
        switch spec.kind {
        case .scale, .number:
            guard let min = spec.min, let max = spec.max, min < max else {
                throw StoreError.invalidBounds
            }
        case .options:
            guard let options = spec.options, (2...6).contains(options.count) else {
                throw StoreError.invalidOptions
            }
        case .yesno, .note:
            break
        }
        if let reminder = spec.reminder {
            _ = try Self.parseHHmm(reminder.time)
        }
        guard (0...6).contains(spec.weeklyWeekday) else { throw StoreError.invalidBounds }
    }

    static func validate(value: EntryValue, for tracker: TrackerModel) throws {
        let kind = TrackerKind(rawValue: tracker.kindRaw) ?? .scale
        switch kind {
        case .scale, .number:
            guard case .number(let d) = value else { throw StoreError.valueTypeMismatch }
            guard let min = tracker.minBound, let max = tracker.maxBound,
                  d >= Double(min), d <= Double(max) else {
                throw StoreError.valueOutOfRange
            }
        case .options:
            guard case .number(let d) = value, let index = Int(exactly: d) else {
                throw StoreError.valueTypeMismatch
            }
            let count = Self.decodeStrings(tracker.optionsJSON).count
            guard index >= 0, index < count else { throw StoreError.valueOutOfRange }
        case .yesno:
            guard case .number(let d) = value else { throw StoreError.valueTypeMismatch }
            guard d == 0 || d == 1 else { throw StoreError.valueOutOfRange }
        case .note:
            guard case .text(let s) = value else { throw StoreError.valueTypeMismatch }
            guard !s.isEmpty else { throw StoreError.emptyNoteValue }
        }
    }

    // MARK: - Model ↔ value mapping

    static func apply(spec: TrackerSpec, to model: TrackerModel) throws {
        model.name = spec.name
        model.emoji = spec.emoji
        model.colorToken = spec.color
        model.hue = spec.hue
        model.kindRaw = spec.kind.rawValue
        model.cadenceRaw = spec.cadence.rawValue
        model.weeklyWeekday = spec.weeklyWeekday
        model.minBound = spec.min
        model.maxBound = spec.max
        model.unit = spec.unit
        model.optionsJSON = spec.options.flatMap { $0.isEmpty ? nil : encodeStrings($0) }
        if let reminder = spec.reminder {
            let (hour, minute) = try parseHHmm(reminder.time)
            model.reminderOn = reminder.on
            model.reminderHour = hour
            model.reminderMinute = minute
        } else {
            model.reminderOn = nil
            model.reminderHour = nil
            model.reminderMinute = nil
        }
        model.isHealth = spec.health
        model.healthMetric = spec.healthMetric
        model.desc = spec.desc
    }

    static func storedTracker(from model: TrackerModel) -> StoredTracker {
        var reminder: Reminder?
        if let on = model.reminderOn, let hour = model.reminderHour,
           let minute = model.reminderMinute {
            reminder = Reminder(on: on, time: String(format: "%02d:%02d", hour, minute))
        }
        let spec = TrackerSpec(
            id: model.id.uuidString,
            name: model.name,
            emoji: model.emoji,
            color: model.colorToken,
            hue: model.hue,
            kind: TrackerKind(rawValue: model.kindRaw) ?? .scale,
            cadence: Cadence(rawValue: model.cadenceRaw) ?? .daily,
            min: model.minBound,
            max: model.maxBound,
            unit: model.unit,
            options: model.optionsJSON.map(decodeStrings),
            reminder: reminder,
            health: model.isHealth,
            healthMetric: model.healthMetric,
            desc: model.desc,
            weeklyWeekday: model.weeklyWeekday
        )
        return StoredTracker(
            id: model.id, spec: spec,
            archivedAt: model.archivedAt, createdAt: model.createdAt
        )
    }

    static func storedEntry(from model: EntryModel) -> StoredEntry {
        let value: EntryValue =
            model.valueKindRaw == "text"
            ? .text(model.valueText ?? "")
            : .number(model.valueNumeric ?? 0)
        return StoredEntry(
            id: model.id,
            trackerID: model.trackerID,
            day: DayKey(storageKey: model.dayKey),
            value: value,
            note: model.note,
            tags: decodeStrings(model.tagsJSON),
            source: EntrySource(rawValue: model.sourceRaw) ?? .manual,
            modifiedAt: model.modifiedAt
        )
    }

    static func storedEvent(from model: EventModel) -> StoredEvent {
        StoredEvent(
            id: model.id,
            title: model.title,
            emoji: model.emoji,
            day: DayKey(storageKey: model.dayKey),
            note: model.note,
            archivedAt: model.archivedAt
        )
    }

    static func pinnedLink(from model: PinnedLinkModel) -> PinnedLink? {
        guard let mode = PinnedLink.Mode(rawValue: model.modeRaw),
              let trackerAID = model.trackerAID else { return nil }
        return PinnedLink(
            id: model.id,
            mode: mode,
            eventID: model.eventID,
            trackerAID: trackerAID,
            trackerBID: model.trackerBID,
            windowDays: model.windowDays,
            lagDays: model.lagDays,
            createdAt: model.createdAt
        )
    }

    // MARK: - Small codecs

    static func encodeStrings(_ values: [String]) -> String? {
        guard let data = try? JSONEncoder().encode(values) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decodeStrings(_ json: String?) -> [String] {
        guard let json, let data = json.data(using: .utf8),
              let values = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return values
    }

    static func parseHHmm(_ time: String) throws -> (hour: Int, minute: Int) {
        let parts = time.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else {
            throw StoreError.invalidReminderTime
        }
        return (hour, minute)
    }
}
