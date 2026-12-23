// StoreProbeTests.swift — SwiftData GO/NO-GO probes (checks that the
// SwiftData features this app relies on work as expected):
//   (a) ModelConfiguration(groupContainer: + cloudKitDatabase:) against the
//       iOS 17 API surface — compile-time availability IS the probe.
//   (b) a second ModelContainer can read the same store file.
//   (c) the schema is CloudKit-legal (every attribute optional-or-defaulted,
//       no unique constraints, relationships optional with inverses). Plus
//       the placement tests (Application Support default; graceful fallback
//       when the group-container URL is nil).

import Foundation
import SwiftData
import Testing
import TrackerDomain
@testable import TrackerStore

// MARK: - Probe (a): groupContainer + cloudKitDatabase configuration

@Suite struct StoreProbeCloudKitConfigTests {
    /// This function COMPILING against the SwiftData iOS-17/macOS-14 surface
    /// is the probe; constructing the value (no container is opened, so no
    /// entitlement is touched) is the cherry on top.
    @Test func probeA_groupContainerPlusCloudKitConfiguration_compilesAndConstructs() {
        let config = TrackerStoreFactory.groupCloudKitConfiguration()
        #expect(config.isStoredInMemoryOnly == false)
        #expect(config.allowsSave == true)
        // Direct construction too, so the probe doesn't depend on the factory:
        let direct = ModelConfiguration(
            "Probe",
            schema: TrackerStoreFactory.schema(),
            isStoredInMemoryOnly: false,
            allowsSave: true,
            groupContainer: .identifier("group.com.example.tracker"),
            cloudKitDatabase: .private("iCloud.com.example.tracker")
        )
        #expect(direct.allowsSave == true)
    }
}

// MARK: - Probe (b): second container reads the same store file

@Suite struct StoreProbeSecondContainerTests {
    @Test func probeB_secondContainerReadsWhatTheFirstWrote() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m07-probe-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storeURL = dir.appendingPathComponent("Probe.store")

        let today = DayKey(year: 2026, month: 6, day: 9)

        // Container 1: write a tracker + entry through the real store actor.
        let containerA = try TrackerStoreFactory.persistentContainer(url: storeURL)
        let storeA = TrackerStore(container: containerA, today: { today })
        let trackerID = try await storeA.createTracker(
            TrackerSpec(id: "d", name: "Probe", emoji: "🧪", kind: .scale,
                        cadence: .daily, min: 0, max: 5)
        )
        try await storeA.upsertEntry(
            EntryUpsert(trackerID: trackerID, day: today, value: .number(4),
                        note: .set("cross-container"), tags: .set(["work"]))
        )

        // Container 2: a SECOND ModelContainer over the SAME file.
        let containerB = try TrackerStoreFactory.persistentContainer(url: storeURL)
        let storeB = TrackerStore(container: containerB, today: { today })
        let snapshot = try await storeB.snapshot()
        #expect(snapshot.trackers.count == 1)
        #expect(snapshot.trackers.first?.spec.name == "Probe")
        #expect(snapshot.entries[trackerID]?.count == 1)
        #expect(snapshot.entries[trackerID]?.first?.value == .number(4))
        #expect(snapshot.entries[trackerID]?.first?.note == "cross-container")
    }
}

// MARK: - Probe (c): CloudKit schema legality (pulled forward)

@Suite struct SchemaLegalityTests {
    @Test func probeC_everyAttributeOptionalOrDefaulted_noUniques() {
        let schema = TrackerStoreFactory.schema()
        #expect(schema.entities.count == 6)
        for entity in schema.entities {
            for attribute in entity.attributes {
                #expect(
                    attribute.isOptional || attribute.defaultValue != nil,
                    "\(entity.name).\(attribute.name) is required without a default — CloudKit-illegal"
                )
                #expect(
                    !attribute.isUnique,
                    "\(entity.name).\(attribute.name) has a unique constraint — CloudKit-illegal"
                )
            }
        }
    }

    @Test func probeC_everyRelationshipOptionalWithInverse() {
        let schema = TrackerStoreFactory.schema()
        var seenRelationships = 0
        for entity in schema.entities {
            for relationship in entity.relationships {
                seenRelationships += 1
                #expect(
                    relationship.isOptional,
                    "\(entity.name).\(relationship.name) is a required relationship — CloudKit-illegal"
                )
                #expect(
                    relationship.inverseName != nil,
                    "\(entity.name).\(relationship.name) has no inverse — CloudKit-illegal"
                )
            }
        }
        // Tracker.entries + Entry.tracker.
        #expect(seenRelationships == 2)
    }

    @Test func cascadeRuleIsDeclaredOnTrackerEntries() {
        let schema = TrackerStoreFactory.schema()
        let tracker = schema.entities.first { $0.name == "TrackerModel" }
        let entries = tracker?.relationships.first { $0.name == "entries" }
        #expect(entries?.deleteRule == .cascade)
    }

    /// Pin the CURRENT
    /// entity roster by name so the legality walks above are provably
    /// running over today's schema, and any future entity must consciously
    /// join the audit.
    @Test func currentEntityRoster_isExactlyTheAuditedSix() {
        let names = Set(TrackerStoreFactory.schema().entities.map(\.name))
        #expect(names == ["TrackerModel", "EntryModel", "EventModel",
                          "TagModel", "ProfileModel", "PinnedLinkModel"])
    }
}

// MARK: - Store placement (as amended)

@Suite struct StorePlacementTests {
    @Test func defaultStoreURL_isInApplicationSupport_notGroupContainer() throws {
        let url = try TrackerStoreFactory.defaultStoreURL()
        #expect(url.lastPathComponent == "Tracker.store")
        #expect(url.path.contains("Application Support"))
        #expect(!url.path.contains("Group Containers"))
    }

    @Test func relocateToGroupContainer_nilURL_fallsBackGracefully() {
        // Unentitled device posture: no App Group ⇒ nil URL ⇒ skipped,
        // nothing moved, flag untouched.
        let defaults = UserDefaults(suiteName: "m29-relocate-\(UUID().uuidString)")!
        let outcome = TrackerStoreFactory.relocateToGroupContainer(
            resolveGroupURL: { _ in nil },
            defaults: defaults
        )
        #expect(outcome == .skippedNoGroupContainer)
        #expect(!defaults.bool(forKey: TrackerStoreFactory.relocatedFlagKey))
    }

    /// Migration body: fake group URL (temp dir) ⇒ the store file set is
    /// copied and the one-time flag set; a second call is a no-op
    /// (.alreadyRelocated); resolvedStoreURL then points at the group copy.
    @Test func relocateToGroupContainer_tempGroupURL_copiesFilesAndSetsFlag() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory
            .appendingPathComponent("m29-relocate-\(UUID().uuidString)")
        let sourceDir = base.appendingPathComponent("source")
        let groupDir = base.appendingPathComponent("group")
        try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // A fake store file set (main + WAL; no SHM — partial sets are normal).
        let source = sourceDir.appendingPathComponent("Tracker.store")
        try Data("store".utf8).write(to: source)
        try Data("wal".utf8).write(to: URL(fileURLWithPath: source.path + "-wal"))

        let defaults = UserDefaults(suiteName: "m29-relocate-\(UUID().uuidString)")!
        let outcome = TrackerStoreFactory.relocateToGroupContainer(
            resolveGroupURL: { _ in groupDir },
            sourceStoreURL: source,
            defaults: defaults
        )

        let destination = TrackerStoreFactory.groupStoreURL(in: groupDir)
        #expect(outcome == .relocated(storeURL: destination,
                                      copiedFiles: ["Tracker.store",
                                                    "Tracker.store-wal"]))
        #expect(fm.fileExists(atPath: destination.path))
        #expect(fm.fileExists(atPath: destination.path + "-wal"))
        #expect(!fm.fileExists(atPath: destination.path + "-shm"))
        #expect(try Data(contentsOf: destination) == Data("store".utf8))
        #expect(defaults.bool(forKey: TrackerStoreFactory.relocatedFlagKey))

        // One-time: the second boot never copies again.
        let second = TrackerStoreFactory.relocateToGroupContainer(
            resolveGroupURL: { _ in groupDir },
            sourceStoreURL: source,
            defaults: defaults
        )
        #expect(second == .alreadyRelocated(storeURL: destination))

        // The factory's default open now resolves the group copy…
        let resolved = try TrackerStoreFactory.resolvedStoreURL(
            defaults: defaults, resolveGroupURL: { _ in groupDir })
        #expect(resolved == destination)
        // …and degrades to Application Support if the container vanishes.
        let degraded = try TrackerStoreFactory.resolvedStoreURL(
            defaults: defaults, resolveGroupURL: { _ in nil })
        #expect(degraded.path.contains("Application Support"))
    }

    /// Fresh-install shape: nothing to copy, but the flag still flips so
    /// the store is created group-side on the next open.
    @Test func relocateToGroupContainer_noSourceFiles_stillSetsFlag() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory
            .appendingPathComponent("m29-relocate-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        let groupDir = base.appendingPathComponent("group")
        let missing = base.appendingPathComponent("nowhere/Tracker.store")

        let defaults = UserDefaults(suiteName: "m29-relocate-\(UUID().uuidString)")!
        let outcome = TrackerStoreFactory.relocateToGroupContainer(
            resolveGroupURL: { _ in groupDir },
            sourceStoreURL: missing,
            defaults: defaults
        )
        #expect(outcome == .relocated(
            storeURL: TrackerStoreFactory.groupStoreURL(in: groupDir),
            copiedFiles: []))
        #expect(defaults.bool(forKey: TrackerStoreFactory.relocatedFlagKey))
    }

    /// The build gate is OFF until the App Group capability is added — the
    /// boot path must not relocate in CI (the simulator resolves group
    /// containers permissively, so the gate is the load-bearing guard).
    @Test func appGroupBuildGate_defaultsOff() {
        #expect(TrackerStoreFactory.appGroupBuildGate == false)
        #expect(TrackerStoreFactory.appGroupID == "group.com.example.tracker")
    }
}
