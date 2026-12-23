// SyncBootstrapTests.swift — boot-path branch + flag round-trip at the app
// tier. The package owns the factory/flag behavior (SyncBootTests,
// SettingsStoreTests); this pins the app's hook point: the post-open
// duplicate-repair audit runs IFF the sync flag is on, and the flag the
// sheet's @AppStorage shares defaults OFF and persists.

import Foundation
import Testing
import TrackerDomain
import TrackerStore
@testable import Tracker

@Suite struct SyncBootstrapTests {

    private func makeStore() throws -> TrackerStore {
        let container = try TrackerStoreFactory.inMemoryContainer()
        let today = DayKey(year: 2026, month: 6, day: 10)
        return TrackerStore(container: container, today: { today })
    }

    /// Flag off (every boot until the capability): the audit is SKIPPED —
    /// nil, not "ran and found nothing" — so local mode stays
    /// byte-identical to earlier boots.
    @Test func postOpenAudit_flagOff_skipsEntirely() async throws {
        let store = try makeStore()
        let result = await SyncBootstrap.postOpenAudit(store: store, syncEnabled: false)
        #expect(result == nil)
    }

    /// Flag on: the audit RUNS through store.repairDuplicateEntries() —
    /// 0 repairs on a clean store (the duplicate-merge semantics themselves
    /// are package-tested via the _seedRawEntry seam in StoreInvariantTests).
    @Test func postOpenAudit_flagOn_runsTheRepair() async throws {
        let store = try makeStore()
        let result = await SyncBootstrap.postOpenAudit(store: store, syncEnabled: true)
        #expect(result == 0)
    }

    /// The settings flag the boot path reads: default OFF, toggle persists
    /// across instances on the same suite (the @AppStorage row binds the
    /// exact same key).
    @Test func syncFlag_defaultsOff_andTogglePersists() {
        let name = "m26-app-sync-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = SettingsStore(defaults: defaults)
        #expect(settings.syncEnabled == false)            // Default

        settings.syncEnabled = true
        #expect(SettingsStore(defaults: defaults).syncEnabled == true)
        #expect(defaults.bool(forKey: SettingsKey.icloudSync) == true)
    }
}
