// StoreInvariantTests.swift — Tier-0 store suite (in-memory ModelContainer on
// the macOS host). Covers the store invariants + kind immutability +
// persistence semantics + duplicate repair + the per-subscriber change feed.
// Mirrored (thin) on the iOS simulator by
// TrackerTests/StoreInvariantSmokeTests.

import Foundation
import Testing
import TrackerDomain
@testable import TrackerStore

// MARK: - Fixtures

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)
private let yesterday = DayKey(year: 2026, month: 6, day: 8)
private let tomorrow = DayKey(year: 2026, month: 6, day: 10)

private func makeStore(
    today: DayKey = fixedToday,
    now: @escaping @Sendable () -> Date = { Date() }
) throws -> TrackerStore {
    TrackerStore(
        container: try TrackerStoreFactory.inMemoryContainer(),
        today: { today },
        now: now
    )
}

private func scaleDraft(name: String = "Impatience") -> TrackerSpec {
    TrackerSpec(id: "draft", name: name, emoji: "😠", kind: .scale, cadence: .daily, min: 0, max: 5)
}

private func optionsDraft(options: [String] = ["Low", "Mid", "High"]) -> TrackerSpec {
    TrackerSpec(id: "draft", name: "Energy", emoji: "⚡️", kind: .options, cadence: .daily, options: options)
}

private func noteDraft() -> TrackerSpec {
    TrackerSpec(id: "draft", name: "Journal", emoji: "📓", kind: .note, cadence: .evening)
}

private func upsert(
    _ trackerID: UUID,
    day: DayKey = fixedToday,
    value: EntryValue,
    note: FieldUpdate<String?> = .keep,
    tags: FieldUpdate<[String]> = .keep
) -> EntryUpsert {
    EntryUpsert(trackerID: trackerID, day: day, value: value, note: note, tags: tags)
}

// MARK: - one entry per (tracker, day); relog overwrites

@Suite struct StoreInvariantUpsertTests {
    @Test func relogOverwritesInPlace_entryCountUnchanged() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())

        // Value 4 + note + accepted tag `work` persists one entry…
        try await store.upsertEntry(upsert(
            id, value: .number(4),
            note: .set("rough day at work"), tags: .set(["work"])
        ))
        var snap = try await store.snapshot()
        #expect(snap.entries[id]?.count == 1)
        #expect(snap.entries[id]?.first?.value == .number(4))
        #expect(snap.entries[id]?.first?.note == "rough day at work")
        #expect(snap.entries[id]?.first?.tags == ["work"])

        // …and saving again with value 2 leaves exactly ONE entry, value 2.
        try await store.upsertEntry(upsert(id, value: .number(2)))
        snap = try await store.snapshot()
        #expect(snap.entries[id]?.count == 1)
        #expect(snap.entries[id]?.first?.value == .number(2))
    }

    @Test func entriesOnDifferentDaysCoexist_sortedAscending() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, day: fixedToday, value: .number(3)))
        try await store.upsertEntry(upsert(id, day: yesterday, value: .number(1)))
        let snap = try await store.snapshot()
        #expect(snap.entries[id]?.count == 2)
        #expect(snap.entries[id]?.map(\.day) == [yesterday, fixedToday])
    }

    @Test func upsertUnknownTracker_throws() async throws {
        let store = try makeStore()
        let ghost = UUID()
        await #expect(throws: StoreError.trackerNotFound(ghost)) {
            try await store.upsertEntry(upsert(ghost, value: .number(1)))
        }
    }
}

// MARK: - omitted-vs-empty note/tags semantics

@Suite struct StoreInvariantNoteTagSemanticsTests {
    @Test func omittedNoteAndTags_leaveStoredValuesUntouched() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(
            id, value: .number(4), note: .set("kept"), tags: .set(["work", "tired"])
        ))
        try await store.upsertEntry(upsert(id, value: .number(1)))   // note/tags .keep
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.value == .number(1))
        #expect(entry?.note == "kept")
        #expect(entry?.tags == ["work", "tired"])
    }

    @Test func emptyNoteAndTags_clearStoredValues() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(
            id, value: .number(4), note: .set("to clear"), tags: .set(["work"])
        ))
        try await store.upsertEntry(upsert(
            id, value: .number(4), note: .set(""), tags: .set([])
        ))
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.note == nil)
        #expect(entry?.tags == [])
    }

    @Test func setNilNote_alsoClears() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(2), note: .set("x")))
        try await store.upsertEntry(upsert(id, value: .number(2), note: .set(nil)))
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.note == nil)
    }

    @Test func suppliedValues_replace() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(4), note: .set("old"), tags: .set(["work"])))
        try await store.upsertEntry(upsert(id, value: .number(5), note: .set("new"), tags: .set(["home", "calm"])))
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.note == "new")
        #expect(entry?.tags == ["home", "calm"])
    }
}

// MARK: - entry delete is a hard delete; day-tag union shrinks

@Suite struct StoreInvariantDayTagTests {
    @Test func dayTags_unionAcrossAllTrackersEntries() async throws {
        let store = try makeStore()
        let a = try await store.createTracker(scaleDraft(name: "A"))
        let b = try await store.createTracker(scaleDraft(name: "B"))
        try await store.upsertEntry(upsert(a, value: .number(3), tags: .set(["work", "tired"])))
        try await store.upsertEntry(upsert(b, value: .number(1), tags: .set(["work", "calm"])))
        let tags = try await store.dayTags(on: fixedToday)
        #expect(tags == ["work", "tired", "calm"])
    }

    @Test func editRemovingTag_shrinksDayUnion_notPrototypeUnionMerge() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3), tags: .set(["work", "stressed"])))
        // The prototype's DAY_TAGS cache would keep "stressed" forever (bug).
        try await store.upsertEntry(upsert(id, value: .number(3), tags: .set(["work"])))
        let tags = try await store.dayTags(on: fixedToday)
        #expect(tags == ["work"])
    }

    @Test func deleteEntry_removesRowAndShrinksDayUnion() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3), tags: .set(["work"])))
        try await store.deleteEntry(trackerID: id, day: fixedToday)
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry == nil)                               // no tombstone row
        let tags = try await store.dayTags(on: fixedToday)
        #expect(tags.isEmpty)
        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 0)
    }

    @Test func deleteMissingEntry_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        await #expect(throws: StoreError.entryNotFound(trackerID: id, day: fixedToday)) {
            try await store.deleteEntry(trackerID: id, day: fixedToday)
        }
    }

    @Test func tagCounts_countDaysNotEntries() async throws {
        let store = try makeStore()
        let a = try await store.createTracker(scaleDraft(name: "A"))
        let b = try await store.createTracker(scaleDraft(name: "B"))
        // Same day, same tag on two trackers ⇒ ONE tagged day.
        try await store.upsertEntry(upsert(a, value: .number(1), tags: .set(["work"])))
        try await store.upsertEntry(upsert(b, value: .number(2), tags: .set(["work"])))
        try await store.upsertEntry(upsert(a, day: yesterday, value: .number(1), tags: .set(["work"])))
        let counts = try await store.tagCounts()
        #expect(counts["work"] == 2)
    }
}

// MARK: - (cascade) + archive/restore/hard delete

@Suite struct StoreInvariantLifecycleTests {
    @Test func hardDeleteTracker_cascadesEntries() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, day: yesterday, value: .number(1)))
        try await store.upsertEntry(upsert(id, day: fixedToday, value: .number(2), tags: .set(["work"])))

        try await store.delete(.tracker(id))

        let snap = try await store.snapshot()
        #expect(snap.trackers.isEmpty)
        #expect(snap.entries[id] == nil)
        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 0)                                  // cascade reached rows
        let tags = try await store.dayTags(on: fixedToday)
        #expect(tags.isEmpty)                                // derived aggregate followed
    }

    @Test func archiveTracker_hidesFromActiveButRetainsHistory() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3)))

        try await store.archive(.tracker(id))
        var snap = try await store.snapshot()
        #expect(snap.activeTrackers.isEmpty)
        #expect(snap.trackers.count == 1)
        #expect(snap.trackers.first?.isArchived == true)
        #expect(snap.entries[id]?.count == 1)                // history retained

        try await store.restore(.tracker(id))
        snap = try await store.snapshot()
        #expect(snap.activeTrackers.count == 1)
        #expect(snap.trackers.first?.isArchived == false)
        #expect(snap.entries[id]?.count == 1)
    }

    @Test func archiveAndRestoreEvent() async throws {
        let store = try makeStore()
        let event = StoredEvent(title: "Started morning jog", emoji: "🏃", day: yesterday)
        try await store.saveEvent(event)

        try await store.archive(.event(event.id))
        var snap = try await store.snapshot()
        #expect(snap.activeEvents.isEmpty)
        #expect(snap.events.count == 1)

        try await store.restore(.event(event.id))
        snap = try await store.snapshot()
        #expect(snap.activeEvents.count == 1)
    }

    @Test func deleteAllData_wipesEverything() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(1), tags: .set(["work"])))
        try await store.saveEvent(StoredEvent(title: "E", emoji: "💊", day: yesterday))
        try await store.saveProfile(StoredProfile(name: "Jordan Avery", email: "j@a.com", since: Date()))

        try await store.deleteAllData()

        let snap = try await store.snapshot()
        #expect(snap.trackers.isEmpty)
        #expect(snap.entries.isEmpty)
        #expect(snap.events.isEmpty)
        #expect(snap.tags.isEmpty)
        let profile = try await store.profile()
        #expect(profile == nil)
    }
}

// MARK: - value validation per kind (store boundary)

@Suite struct StoreInvariantValidationTests {
    @Test func scaleValueOutOfBounds_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())  // 0…5
        await #expect(throws: StoreError.valueOutOfRange) {
            try await store.upsertEntry(upsert(id, value: .number(6)))
        }
        await #expect(throws: StoreError.valueOutOfRange) {
            try await store.upsertEntry(upsert(id, value: .number(-1)))
        }
    }

    @Test func scaleTextValue_typeMismatch() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        await #expect(throws: StoreError.valueTypeMismatch) {
            try await store.upsertEntry(upsert(id, value: .text("four")))
        }
    }

    @Test func optionsIndexOutOfBounds_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(optionsDraft())  // 3 options
        try await store.upsertEntry(upsert(id, value: .number(2)))  // valid
        await #expect(throws: StoreError.valueOutOfRange) {
            try await store.upsertEntry(upsert(id, value: .number(3)))
        }
        await #expect(throws: StoreError.valueTypeMismatch) {
            try await store.upsertEntry(upsert(id, value: .number(1.5)))
        }
    }

    @Test func yesnoOnlyZeroOrOne() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(
            TrackerSpec(id: "d", name: "Meds", emoji: "💊", kind: .yesno, cadence: .daily)
        )
        try await store.upsertEntry(upsert(id, value: .number(1)))
        await #expect(throws: StoreError.valueOutOfRange) {
            try await store.upsertEntry(upsert(id, value: .number(2)))
        }
    }

    @Test func emptyNoteValue_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(noteDraft())
        await #expect(throws: StoreError.emptyNoteValue) {
            try await store.upsertEntry(upsert(id, value: .text("")))
        }
        try await store.upsertEntry(upsert(id, value: .text("slept well")))
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.value == .text("slept well"))
    }

    @Test func createTracker_minMustBeLessThanMax() async throws {
        let store = try makeStore()
        var draft = scaleDraft()
        draft.min = 5
        draft.max = 5
        await #expect(throws: StoreError.invalidBounds) {
            try await store.createTracker(draft)
        }
        draft.max = nil
        await #expect(throws: StoreError.invalidBounds) {
            try await store.createTracker(draft)
        }
    }

    @Test func createTracker_optionsCountMustBe2Through6() async throws {
        let store = try makeStore()
        await #expect(throws: StoreError.invalidOptions) {
            try await store.createTracker(optionsDraft(options: ["Only"]))
        }
        await #expect(throws: StoreError.invalidOptions) {
            try await store.createTracker(
                optionsDraft(options: ["1", "2", "3", "4", "5", "6", "7"])
            )
        }
        _ = try await store.createTracker(optionsDraft(options: ["A", "B"]))
    }

    @Test func createTracker_emptyNameAndBadReminderThrow() async throws {
        let store = try makeStore()
        var draft = scaleDraft(name: "")
        await #expect(throws: StoreError.emptyName) {
            try await store.createTracker(draft)
        }
        draft.name = "Ok"
        draft.reminder = Reminder(on: true, time: "25:99")
        await #expect(throws: StoreError.invalidReminderTime) {
            try await store.createTracker(draft)
        }
    }
}

// MARK: - Kind immutability

@Suite struct StoreInvariantKindImmutabilityTests {
    @Test func kindChangeAfterEntriesExist_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3)))
        var changed = scaleDraft()
        changed.kind = .yesno
        changed.min = nil
        changed.max = nil
        await #expect(throws: StoreError.kindChangeWithEntries) {
            try await store.updateTracker(id: id, spec: changed)
        }
    }

    @Test func kindChangeBeforeEntries_allowed() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        var changed = scaleDraft()
        changed.kind = .yesno
        changed.min = nil
        changed.max = nil
        try await store.updateTracker(id: id, spec: changed)
        let snap = try await store.snapshot()
        #expect(snap.trackers.first?.spec.kind == .yesno)
    }

    @Test func nonKindEdit_withEntries_allowed() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3)))
        var renamed = scaleDraft(name: "Renamed")
        renamed.max = 10
        try await store.updateTracker(id: id, spec: renamed)
        let snap = try await store.snapshot()
        #expect(snap.trackers.first?.spec.name == "Renamed")
        #expect(snap.trackers.first?.spec.max == 10)
    }
}

// MARK: - no future days (entries, backfill, events)

@Suite struct StoreInvariantNoFutureTests {
    @Test func upsertFutureDay_throws() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        await #expect(throws: StoreError.futureDay(tomorrow)) {
            try await store.upsertEntry(upsert(id, day: tomorrow, value: .number(1)))
        }
        // Today and backfill are fine.
        try await store.upsertEntry(upsert(id, day: fixedToday, value: .number(1)))
        try await store.upsertEntry(upsert(id, day: yesterday, value: .number(2)))
    }

    @Test func saveEventFutureDay_throws() async throws {
        let store = try makeStore()
        await #expect(throws: StoreError.futureDay(tomorrow)) {
            try await store.saveEvent(StoredEvent(title: "Future", emoji: "🔮", day: tomorrow))
        }
        try await store.saveEvent(StoredEvent(title: "Today", emoji: "✅", day: fixedToday))
    }

    @Test func saveEventEmptyTitle_throws() async throws {
        let store = try makeStore()
        await #expect(throws: StoreError.emptyTitle) {
            try await store.saveEvent(StoredEvent(title: "", emoji: "💊", day: yesterday))
        }
    }
}

// MARK: - Derived reads

@Suite struct StoreDerivedReadTests {
    @Test func latestAndRecentTenOrdering() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        // 12 days of history ending today (June 9 back through May 29 —
        // crosses the month boundary so the day-key ordering is honest).
        for offset in 0..<12 {
            let day: DayKey =
                offset < 9
                ? DayKey(year: 2026, month: 6, day: 9 - offset)
                : DayKey(year: 2026, month: 5, day: 31 - (offset - 9))
            try await store.upsertEntry(
                upsert(id, day: day, value: .number(Double(offset % 6)))
            )
        }
        let latest = try await store.latestEntry(trackerID: id)
        #expect(latest?.day == fixedToday)

        let recent = try await store.recentEntries(trackerID: id, limit: 10)
        #expect(recent.count == 10)
        #expect(recent.first?.day == fixedToday)
        #expect(recent == recent.sorted { $0.day > $1.day })  // newest first

        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 12)
    }

    @Test func entryOnMissingDay_isNil() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let entry = try await store.entry(trackerID: id, on: yesterday)
        #expect(entry == nil)
    }
}

// MARK: - Duplicate repair

@Suite struct StoreDuplicateRepairTests {
    @Test func repairKeepsLatestModified() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let older = Date(timeIntervalSince1970: 1_000)
        let newer = Date(timeIntervalSince1970: 2_000)
        try await store._seedRawEntry(trackerID: id, day: fixedToday, value: .number(1), modifiedAt: older)
        try await store._seedRawEntry(trackerID: id, day: fixedToday, value: .number(4), modifiedAt: newer)

        let removed = try await store.repairDuplicateEntries()
        #expect(removed == 1)
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.value == .number(4))
        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 1)
    }

    @Test func repairTieBreaksByGreatestUUID() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let sameInstant = Date(timeIntervalSince1970: 5_000)
        let low = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let high = UUID(uuidString: "FFFFFFFF-0000-0000-0000-000000000001")!
        try await store._seedRawEntry(id: low, trackerID: id, day: fixedToday, value: .number(1), modifiedAt: sameInstant)
        try await store._seedRawEntry(id: high, trackerID: id, day: fixedToday, value: .number(2), modifiedAt: sameInstant)

        let removed = try await store.repairDuplicateEntries()
        #expect(removed == 1)
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.id == high)
    }

    @Test func upsertRepairsDuplicatesInline() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store._seedRawEntry(trackerID: id, day: fixedToday, value: .number(1), modifiedAt: Date(timeIntervalSince1970: 1))
        try await store._seedRawEntry(trackerID: id, day: fixedToday, value: .number(2), modifiedAt: Date(timeIntervalSince1970: 2))

        try await store.upsertEntry(upsert(id, value: .number(5)))

        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 1)
        let entry = try await store.entry(trackerID: id, on: fixedToday)
        #expect(entry?.value == .number(5))
    }

    @Test func noDuplicates_repairIsNoOp() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3)))
        let removed = try await store.repairDuplicateEntries()
        #expect(removed == 0)
    }
}

// MARK: - Change feed (as amended — the regression)

@Suite struct StoreChangeFeedTests {
    @Test func twoConcurrentSubscribers_bothReceiveTheSameChange() async throws {
        let store = try makeStore()
        // Two FRESH streams (a single shared AsyncStream would deliver each
        // element to exactly one arbitrary subscriber — the bug under test).
        let streamA = store.changes()
        let streamB = store.changes()

        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(3)))

        async let firstA = firstChange(of: streamA)
        async let firstB = firstChange(of: streamB)
        let (a, b) = await (firstA, firstB)
        #expect(a == .trackersChanged)
        #expect(a == b)
    }

    @Test func entryWrite_broadcastsEntriesChangedWithTrackerID() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let stream = store.changes()
        try await store.upsertEntry(upsert(id, value: .number(2)))
        let change = await firstChange(of: stream)
        #expect(change == .entriesChanged(trackerID: id))
    }

    @Test func eachSubscriberGetsTheFullSequence() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let streamA = store.changes()
        let streamB = store.changes()
        try await store.upsertEntry(upsert(id, value: .number(1)))
        try await store.deleteEntry(trackerID: id, day: fixedToday)

        let expected: [StoreChange] = [
            .entriesChanged(trackerID: id), .entriesChanged(trackerID: id),
        ]
        let a = await collectChanges(of: streamA, count: 2)
        let b = await collectChanges(of: streamB, count: 2)
        #expect(a == expected)
        #expect(b == expected)
    }

    private func firstChange(of stream: AsyncStream<StoreChange>) async -> StoreChange? {
        for await change in stream { return change }
        return nil
    }

    private func collectChanges(
        of stream: AsyncStream<StoreChange>, count: Int
    ) async -> [StoreChange] {
        var collected: [StoreChange] = []
        for await change in stream {
            collected.append(change)
            if collected.count == count { break }
        }
        return collected
    }
}

// MARK: - Tags as rows + profile + pins

@Suite struct StoreVocabularyTests {
    @Test func customTagMaterializesAsRealRow() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(1), tags: .set(["gardening"])))
        let snap = try await store.snapshot()
        let custom = snap.tags.first { $0.id == "gardening" }
        #expect(custom?.label == "Gardening")     // tagMeta fallback shape
        #expect(custom?.emoji == "🏷️")
        #expect(custom?.group == "Custom")
    }

    @Test func builtinTagRowKeepsLexiconMetadata() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(upsert(id, value: .number(1), tags: .set(["poorsleep"])))
        let snap = try await store.snapshot()
        let builtin = snap.tags.first { $0.id == "poorsleep" }
        #expect(builtin?.label == "Poor sleep")
        #expect(builtin?.group == "Body")
    }

    @Test func seedBuiltinTags_isIdempotent() async throws {
        let store = try makeStore()
        try await store.seedBuiltinTagsIfNeeded()
        try await store.seedBuiltinTagsIfNeeded()
        let snap = try await store.snapshot()
        #expect(snap.tags.count == Tag.builtins.count)
    }

    @Test func profileRoundTripsAsSingleton() async throws {
        let store = try makeStore()
        let since = Date(timeIntervalSince1970: 1_767_225_600)
        try await store.saveProfile(StoredProfile(name: "Jordan Avery", email: "j@avery.com", since: since))
        try await store.saveProfile(StoredProfile(name: "Jordan A.", email: "j@avery.com", since: since))
        let profile = try await store.profile()
        #expect(profile?.name == "Jordan A.")
    }

    @Test func pinValidationAndRoundTrip() async throws {
        let store = try makeStore()
        let trackerA = UUID()
        await #expect(throws: StoreError.invalidPin) {
            try await store.savePin(PinnedLink(mode: .event, trackerAID: trackerA))  // no eventID
        }
        await #expect(throws: StoreError.invalidPin) {
            try await store.savePin(PinnedLink(mode: .connection, trackerAID: trackerA))  // no B
        }
        let pin = PinnedLink(mode: .event, eventID: UUID(), trackerAID: trackerA, windowDays: 42, lagDays: 0)
        try await store.savePin(pin)
        var snap = try await store.snapshot()
        #expect(snap.pins.count == 1)
        #expect(snap.pins.first?.windowDays == 42)
        try await store.removePin(id: pin.id)
        snap = try await store.snapshot()
        #expect(snap.pins.isEmpty)
        await #expect(throws: StoreError.pinNotFound(pin.id)) {
            try await store.removePin(id: pin.id)
        }
    }
}
