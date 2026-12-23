// StoreInvariantSmokeTests.swift — the thin iOS-simulator mirror of the
// Tier-0 store suite: re-runs the CORE upsert/cascade invariants so a
// SwiftData behavior difference between the macOS host and the iOS runtime
// cannot hide. Deliberately 4 tests — the full matrix lives in
// TrackerKit/Tests/TrackerStoreTests (fast loop, `swift test`). Public
// TrackerStore API only (no @testable across the package boundary).

import Foundation
import Testing
import TrackerDomain
import TrackerStore

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)

private func makeStore() throws -> TrackerStore {
    TrackerStore(
        container: try TrackerStoreFactory.inMemoryContainer(),
        today: { fixedToday }
    )
}

private func scaleDraft(name: String = "Impatience") -> TrackerSpec {
    TrackerSpec(id: "draft", name: name, emoji: "😠", kind: .scale, cadence: .daily, min: 0, max: 5)
}

@Suite struct StoreInvariantSmokeTests {
    /// One entry per (tracker, day); relog overwrites in place.
    @Test func upsertIsUniquePerTrackerDay_relogOverwrites() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: fixedToday, value: .number(4),
            note: .set("rough day at work"), tags: .set(["work"])
        ))
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: fixedToday, value: .number(2)
        ))
        let snap = try await store.snapshot()
        #expect(snap.entries[id]?.count == 1)
        #expect(snap.entries[id]?.first?.value == .number(2))
        #expect(snap.entries[id]?.first?.note == "rough day at work")  // .keep
        #expect(snap.entries[id]?.first?.tags == ["work"])             // .keep
    }

    /// Hard-deleting a tracker cascades its entries.
    @Test func deleteTracker_cascadesEntries() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: fixedToday, value: .number(3), tags: .set(["work"])
        ))
        try await store.delete(.tracker(id))
        let snap = try await store.snapshot()
        #expect(snap.trackers.isEmpty)
        #expect(snap.entries[id] == nil)
        let count = try await store.loggedCount(trackerID: id)
        #expect(count == 0)
    }

    /// Archive hides from active lists but retains history.
    @Test func archiveHidesButRetainsHistory() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        try await store.upsertEntry(EntryUpsert(trackerID: id, day: fixedToday, value: .number(3)))
        try await store.archive(.tracker(id))
        var snap = try await store.snapshot()
        #expect(snap.activeTrackers.isEmpty)
        #expect(snap.entries[id]?.count == 1)
        try await store.restore(.tracker(id))
        snap = try await store.snapshot()
        #expect(snap.activeTrackers.count == 1)
    }

    /// + day-tag recompute: future days rejected; delete shrinks the union.
    @Test func futureDayRejected_andDayTagsRecompute() async throws {
        let store = try makeStore()
        let id = try await store.createTracker(scaleDraft())
        let tomorrow = DayKey(year: 2026, month: 6, day: 10)
        await #expect(throws: StoreError.futureDay(tomorrow)) {
            try await store.upsertEntry(EntryUpsert(trackerID: id, day: tomorrow, value: .number(1)))
        }
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: fixedToday, value: .number(1), tags: .set(["work", "tired"])
        ))
        var tags = try await store.dayTags(on: fixedToday)
        #expect(tags == ["work", "tired"])
        try await store.deleteEntry(trackerID: id, day: fixedToday)
        tags = try await store.dayTags(on: fixedToday)
        #expect(tags.isEmpty)
    }
}
