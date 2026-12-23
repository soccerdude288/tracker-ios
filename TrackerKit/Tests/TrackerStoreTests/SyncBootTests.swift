// SyncBootTests.swift — CloudKit sync prep: the flag-gated boot path.
//   - sync-capable ModelConfiguration constructs (construction-only — the
//     probe-(a) guarantee extended to the url+cloudKitDatabase shape).
//   - flag OFF ⇒ plain local container, outcome .localOnly — the regression
//     posture every CI/test boot uses.
//   - flag ON in an unentitled build (this host, CI, every build until the
//     capability flips cloudKitBuildGate) ⇒ the build gate stops the open
//     BEFORE CloudKit can object and falls back to a fully usable local
//     store — .localFallback with a note, never a crash, never a throw past
//     the boot factory.
//
// LEARNED (twice over): the open path must NEVER run unentitled. First
// probe: the unentitled macOS host OPENS the CloudKit configuration without
// a thrown error (so do/catch observes nothing). Second probe: the
// "successful" open then raises NSInternalInconsistencyException
// ("bundleIdentifier != nil") on a CloudKit background queue moments later
// and KILLS the whole test process — an uncatchable async crash. That is
// why bootContainer's deterministic build gate exists, why no test here
// injects `cloudKitGate: true`, and why the gate must flip only together
// with the entitlement.

import Foundation
import SwiftData
import Testing
import TrackerDomain
@testable import TrackerStore

@Suite struct SyncBootTests {
    private func makeTempStoreURL() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m26-sync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Tracker.store")
    }

    private func cleanup(_ storeURL: URL) {
        try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent())
    }

    /// Writes + reads back through the real store actor — proves the booted
    /// container is usable whatever path produced it.
    private func assertUsable(_ container: ModelContainer) async throws {
        let today = DayKey(year: 2026, month: 6, day: 10)
        let store = TrackerStore(container: container, today: { today })
        let trackerID = try await store.createTracker(
            TrackerSpec(id: "m26", name: "SyncProbe", emoji: "☁️", kind: .scale,
                        cadence: .daily, min: 0, max: 5)
        )
        try await store.upsertEntry(
            EntryUpsert(trackerID: trackerID, day: today, value: .number(3))
        )
        let snapshot = try await store.snapshot()
        #expect(snapshot.trackers.count == 1)
        #expect(snapshot.entries[trackerID]?.first?.value == .number(3))
    }

    @Test func syncCapableConfiguration_constructsPrivateDatabase_atTheLocalURL() throws {
        let url = try makeTempStoreURL()
        defer { cleanup(url) }
        // Construction-only: no store is opened, no entitlement is touched.
        let config = try TrackerStoreFactory.syncCapableConfiguration(url: url)
        #expect(config.url == url)            // same file as the local path
        #expect(config.allowsSave == true)
        #expect(config.isStoredInMemoryOnly == false)
        // The default container id matches the capability to add in Xcode.
        #expect(TrackerStoreFactory.cloudKitContainerID == "iCloud.com.example.tracker")
    }

    @Test func bootContainer_flagOff_isLocalOnly_andWritable() async throws {
        let url = try makeTempStoreURL()
        defer { cleanup(url) }
        let (container, outcome) = try TrackerStoreFactory.bootContainer(
            syncEnabled: false, url: url)
        #expect(outcome == .localOnly)
        try await assertUsable(container)
    }

    /// The SHIPPING posture: the build gate is OFF until someone flips it
    /// alongside the entitlement, so a user-enabled flag degrades to the
    /// local store deterministically — logged note, no open attempted.
    @Test func bootContainer_flagOn_buildGateOff_fallsBackToUsableLocalStore() async throws {
        #expect(TrackerStoreFactory.cloudKitBuildGate == false,
                "the build gate must stay OFF until the capability lands")
        let url = try makeTempStoreURL()
        defer { cleanup(url) }
        // Never throws, never crashes — the gate degrades before the open.
        let (container, outcome) = try TrackerStoreFactory.bootContainer(
            syncEnabled: true, url: url)
        guard case .localFallback(let note) = outcome else {
            Issue.record("expected .localFallback with the build gate off, got \(outcome)")
            return
        }
        #expect(note.contains("build gate is OFF"))
        try await assertUsable(container)
    }

    /// The whole flag path ends at repairDuplicateEntries() post-open — pin
    /// the call path on a clean store (the duplicate-merge behavior itself
    /// is StoreInvariantTests territory, seeded via _seedRawEntry).
    @Test func postOpenRepair_onACleanBootedStore_repairsZero() async throws {
        let url = try makeTempStoreURL()
        defer { cleanup(url) }
        let (container, _) = try TrackerStoreFactory.bootContainer(
            syncEnabled: true, url: url)
        let today = DayKey(year: 2026, month: 6, day: 10)
        let store = TrackerStore(container: container, today: { today })
        #expect(try await store.repairDuplicateEntries() == 0)
    }
}
