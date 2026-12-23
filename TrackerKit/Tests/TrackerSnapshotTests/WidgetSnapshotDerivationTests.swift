// WidgetSnapshotDerivationTests.swift — package layer: the widget snapshot
// pipeline (StoreSeeder(.mock) → WidgetSnapshotBuilder → JSON codec →
// AppGroupWidgetDataStore file round-trip → WidgetTimelineDerivation) plus
// the deep-link scheme. The app-bundle WidgetTimelineTests mirror the seeded
// pipeline through the iOS runtime; this suite
// pins the pure pieces host-side.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@Suite struct WidgetSnapshotDerivationTests {
    // ── builder ────────────────────────────────────────────────────────────

    @Test func builder_trimsEntriesToTheRecentWindow_keepsAxKeys() async throws {
        let mock = try await SharedMock.get()
        let snapshot = WidgetSnapshotBuilder.snapshot(from: mock.domain,
                                                      today: DomainConstants.demoToday)

        #expect(snapshot.version == WidgetSnapshot.currentVersion)
        #expect(snapshot.day == DomainConstants.demoToday)
        // Active trackers only, store order, demo axKeys preserved.
        #expect(snapshot.trackers.map(\.axKey)
                == TodayInputBuilder.trackers(from: mock.domain).map(\.axKey))

        let cutoff = TodayDerivation.addDays(
            DomainConstants.demoToday, -(WidgetSnapshotBuilder.recentDaysKept - 1))
        for tracker in snapshot.trackers {
            #expect(tracker.entries.allSatisfy { $0.day >= cutoff })
            // The window keeps at most 9 days — one entry per day max.
            #expect(tracker.entries.count <= WidgetSnapshotBuilder.recentDaysKept)
        }
        // The mock's dense daily series must still have TODAY's auto-filled
        // rows (userLogged=false) inside the window — the ring depends on it.
        let sleep = try #require(snapshot.trackers.first { $0.axKey == "sleep" })
        #expect(!sleep.entries.isEmpty)
    }

    // ── codec + file store ─────────────────────────────────────────────────

    @Test func codec_roundTrips_andRejectsUnknownVersions() async throws {
        let mock = try await SharedMock.get()
        let snapshot = WidgetSnapshotBuilder.snapshot(from: mock.domain,
                                                      today: DomainConstants.demoToday)
        let data = try #require(WidgetSnapshotCodec.encode(snapshot))
        #expect(WidgetSnapshotCodec.decode(data) == snapshot)
        // Deterministic bytes (sorted keys) — equal content, equal file.
        #expect(WidgetSnapshotCodec.encode(snapshot) == data)

        var future = snapshot
        future.version = 99
        let futureData = try #require(WidgetSnapshotCodec.encode(future))
        #expect(WidgetSnapshotCodec.decode(futureData) == nil)
    }

    @Test func fileStore_writesAndLoads_inAnInjectedContainer() async throws {
        let mock = try await SharedMock.get()
        let snapshot = WidgetSnapshotBuilder.snapshot(from: mock.domain,
                                                      today: DomainConstants.demoToday)
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m29-widget-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = AppGroupWidgetDataStore(containerURL: dir)
        #expect(store.load() == nil)            // nothing written yet
        #expect(store.write(snapshot))
        #expect(store.load() == snapshot)
    }

    @Test func fileStore_noContainer_isAGracefulNoOp() async throws {
        // The unentitled-device posture: nil container ⇒ load nil, write
        // false, no throw anywhere.
        let store = AppGroupWidgetDataStore(containerURL: nil)
        #expect(store.load() == nil)
        let mock = try await SharedMock.get()
        #expect(!store.write(WidgetSnapshotBuilder.snapshot(
            from: mock.domain, today: DomainConstants.demoToday)))
    }

    // ── timeline derivation (TodayDerivation reuse) ────────────────────────

    @Test func untouchedMock_content_matchesTheTodayExitState() async throws {
        let mock = try await SharedMock.get()
        let snapshot = WidgetSnapshotBuilder.snapshot(from: mock.domain,
                                                      today: DomainConstants.demoToday)
        let content = WidgetTimelineDerivation.content(
            from: snapshot, today: DomainConstants.demoToday, hour: 14)

        // Ring == the pinned Today exit state (0/4).
        #expect(content.ring == RingModel(done: 0, total: 4))
        #expect(content.ring.fraction == 0)
        #expect(content.remaining == 4)
        #expect(content.inlineText == "4 left to log")
        #expect(!content.isPlaceholder)
        // Rows: overdue weekly first, then To log, capped at 3 — all
        // unlogged ⇒ deep-linkable.
        #expect(content.rows.map(\.key) == ["prod", "impat", "thirst"])
        #expect(content.rows.allSatisfy { !$0.logged })
    }

    @Test func loggedEntries_moveTheRing_andTheInlineText() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        // Kind-legal values: impat scale 0–5, thirst options 0–2, head yes/no.
        for (key, value) in [("impat", 4.0), ("thirst", 1.0), ("head", 1.0)] {
            try await store.upsertEntry(EntryUpsert(
                trackerID: StoreSeeder.mockTrackerIDs[key]!,
                day: DomainConstants.demoToday,
                value: .number(value), source: .manual))
        }
        let snapshot = WidgetSnapshotBuilder.snapshot(
            from: try await store.snapshot(), today: DomainConstants.demoToday)
        let content = WidgetTimelineDerivation.content(
            from: snapshot, today: DomainConstants.demoToday, hour: 14)

        #expect(content.ring == RingModel(done: 3, total: 4))
        #expect(content.ring.fraction == 0.75)   // the Lock circular value
        #expect(content.remaining == 1)
        #expect(content.inlineText == "1 left to log")
        // prod (overdue weekly) + mood still loggable, then a logged filler.
        #expect(content.rows.map(\.key) == ["prod", "mood", "impat"])
        #expect(content.rows[2].logged)
        #expect(content.rows[2].valueLabel == "4")
    }

    @Test func nilSnapshot_isPlaceholder() {
        let content = WidgetTimelineDerivation.content(
            from: nil, today: DomainConstants.demoToday, hour: 14)
        #expect(content.isPlaceholder)
        #expect(!content.rows.isEmpty)
        let direct = WidgetTimelineDerivation.placeholder()
        #expect(content == direct)
    }

    // ── deep link ──────────────────────────────────────────────────────────

    @Test func deepLink_roundTrips_axKeysAndUUIDs() throws {
        for key in ["prod", "impat", UUID().uuidString.lowercased()] {
            let url = try #require(WidgetDeepLink.logURL(forKey: key))
            #expect(url.absoluteString == "tracker://log/\(key)")
            #expect(WidgetDeepLink.logKey(from: url) == key)
        }
    }

    @Test func deepLink_rejectsForeignURLs() throws {
        let foreign = [
            "https://log/abc", "tracker://settings/abc", "tracker://log",
            "tracker://log/",
        ]
        for raw in foreign {
            let url = try #require(URL(string: raw))
            #expect(WidgetDeepLink.logKey(from: url) == nil, "\(raw)")
        }
    }
}
