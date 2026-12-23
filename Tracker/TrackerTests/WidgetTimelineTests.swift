// WidgetTimelineTests.swift — the named gate: timeline-entry derivation
// through the iOS runtime, over the seeded snapshot JSON. The pipeline under
// test is exactly what ships: seeded store → WidgetSnapshotBuilder →
// AppGroupWidgetDataStore JSON file (temp-dir container injected — the App
// Group entitlement is not set up) → WidgetDataProviding.load() →
// WidgetTimelineDerivation.content (TodayDerivation reuse). The host-side
// twin (package WidgetSnapshotDerivationTests) pins the pure pieces; this
// suite proves the same numbers come out of the app bundle's runtime.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState
@testable import Tracker

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)   // demo TODAY

@Suite struct WidgetTimelineTests {
    private func makeSeededStore() async throws -> TrackerStore {
        let store = TrackerStore(
            container: try TrackerStoreFactory.inMemoryContainer(),
            today: { fixedToday })
        try await StoreSeeder.seed(.mock, into: store, today: fixedToday,
                                   calendar: .current)
        return store
    }

    /// Writes through the real file store into an injected temp container
    /// and reads it back — the full app→extension data path.
    private func roundTrip(_ store: TrackerStore) async throws -> WidgetContent {
        let domain = try await store.snapshot()
        let snapshot = WidgetSnapshotBuilder.snapshot(from: domain,
                                                      today: fixedToday)
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m29-widget-app-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileStore = AppGroupWidgetDataStore(containerURL: dir)
        #expect(fileStore.write(snapshot))
        let loaded = try #require(fileStore.load())
        #expect(loaded == snapshot)
        return WidgetTimelineDerivation.content(from: loaded,
                                                today: fixedToday, hour: 14)
    }

    /// Untouched mock ⇒ the pinned Today exit state through the widget path:
    /// ring 0/4 (fraction 0 for the Lock circular), "4 left to log" inline,
    /// rows = overdue weekly + first To-log cards, all deep-linkable.
    @Test func seededSnapshotJSON_derivesTheTodayCounts() async throws {
        let content = try await roundTrip(try await makeSeededStore())

        #expect(content.ring == RingModel(done: 0, total: 4))
        #expect(content.ring.fraction == 0)
        #expect(content.remaining == 4)
        #expect(content.inlineText == "4 left to log")
        #expect(!content.isPlaceholder)
        #expect(content.rows.map(\.key) == ["prod", "impat", "thirst"])
        #expect(content.rows.allSatisfy { !$0.logged })
        // Every unlogged row resolves a tracker://log/<key> deep link.
        for row in content.rows {
            let url = try #require(WidgetDeepLink.logURL(forKey: row.key))
            #expect(WidgetDeepLink.logKey(from: url) == row.key)
        }
    }

    /// A manual log moves the ring/inline text — the post-reload timeline.
    @Test func manualLog_updatesRingFraction_andInline() async throws {
        let store = try await makeSeededStore()
        try await store.upsertEntry(EntryUpsert(
            trackerID: StoreSeeder.mockTrackerIDs["impat"]!,
            day: fixedToday, value: .number(3), source: .manual))

        let content = try await roundTrip(store)
        #expect(content.ring == RingModel(done: 1, total: 4))
        #expect(content.ring.fraction == 0.25)
        #expect(content.inlineText == "3 left to log")
        // impat left the loggable rows; it returns as a logged filler only
        // after the unlogged ones (prod, thirst, head remain ahead).
        #expect(content.rows.map(\.key) == ["prod", "thirst", "head"])
    }

    /// No container (unentitled device) ⇒ the extension's degraded path:
    /// load nil, placeholder content, no links.
    @Test func noGroupContainer_givesPlaceholderContent() {
        let fileStore = AppGroupWidgetDataStore(containerURL: nil)
        #expect(fileStore.load() == nil)
        let content = WidgetTimelineDerivation.content(from: fileStore.load(),
                                                       today: fixedToday,
                                                       hour: 14)
        #expect(content.isPlaceholder)
        #expect(!content.rows.isEmpty)   // sample shapes, not an empty card
    }
}
