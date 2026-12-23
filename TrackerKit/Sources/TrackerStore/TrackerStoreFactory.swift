// TrackerStoreFactory.swift — container construction & store placement.
//
// Placement: the store defaults to APPLICATION SUPPORT, not the
// App Group container — the App Group entitlement is not set up yet and
// `containerURL(forSecurity…)` silently degrades on device without it.
// `relocateToGroupContainer()` (migration body implemented) copies the store
// file set into the group container and sets a one-time flag;
// `resolvedStoreURL()` honors that flag on every subsequent open. The boot
// call is doubly gated: the `appGroupBuildGate` build constant (the
// cloudKitBuildGate precedent — the simulator resolves group containers
// PERMISSIVELY even without the entitlement, so availability alone is not a
// trustworthy guard in CI) and the nil-group-URL graceful fallback for
// unentitled devices.
//
// Data protection: the store file gets
// NSFileProtectionCompleteUntilFirstUserAuthentication (at-rest requirement;
// the "extra encrypted store when app-lock is on" idea is an explicitly
// deferred product question). iOS-only — macOS hosts no-op.

import Foundation
import os
import SwiftData

public enum TrackerStoreFactory {
    /// The version-1 schema over all six entities.
    public static func schema() -> Schema {
        Schema(versionedSchema: TrackerSchemaV1.self)
    }

    // MARK: - Containers

    /// In-memory container — the Tier-0 test configuration.
    public static func inMemoryContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema(), configurations: [config])
    }

    /// Persistent container at `url` (default: the resolved store URL —
    /// Application Support until the one-time group relocation has run).
    /// Applies the data-protection class after the store files exist.
    public static func persistentContainer(url: URL? = nil) throws -> ModelContainer {
        let storeURL = try url ?? resolvedStoreURL()
        try FileManager.default.createDirectory(
            at: storeURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let config = ModelConfiguration(schema: schema(), url: storeURL)
        let container = try ModelContainer(for: schema(), configurations: [config])
        applyFileProtection(storeURL: storeURL)
        return container
    }

    /// Application Support/Tracker.store (as amended — NOT the group
    /// container).
    public static func defaultStoreURL() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appendingPathComponent("Tracker.store")
    }

    /// Sets NSFileProtectionCompleteUntilFirstUserAuthentication on the store
    /// and its WAL/SHM sidecars. iOS only; harmless no-op on the macOS host.
    static func applyFileProtection(storeURL: URL) {
        #if os(iOS)
        let fm = FileManager.default
        let candidates = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
        ]
        for url in candidates where fm.fileExists(atPath: url.path) {
            try? fm.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: url.path
            )
        }
        #endif
    }

    // MARK: - Group-container relocation (body implemented, gated boot)

    /// The App Group id (data sharing). Manual step: the capability must be
    /// enabled on BOTH the app and TrackerWidgets targets with this exact
    /// id.
    public static let appGroupID = "group.com.example.tracker"

    /// The BUILD-level App Group gate (the `cloudKitBuildGate` precedent).
    /// Manual step: flip to `true` in the SAME commit that adds the App Group
    /// capability to both targets. Why a build gate and not just the nil-URL
    /// guard — the simulator resolves
    /// `containerURL(forSecurityApplicationGroupIdentifier:)` PERMISSIVELY
    /// without the entitlement, so an ungated boot call would silently
    /// relocate every CI/simulator store while real devices keep skipping; the
    /// gate keeps CI bit-identical to devices until the entitlement actually
    /// lands.
    public static let appGroupBuildGate = false

    /// One-time relocation flag (UserDefaults; checked by `resolvedStoreURL`).
    public static let relocatedFlagKey = "store.relocatedToGroupContainer"

    public enum RelocationOutcome: Sendable, Hashable {
        /// Group container unavailable (no entitlement / nil URL) — the store
        /// stays in Application Support. The graceful degraded path.
        case skippedNoGroupContainer
        /// The one-time flag is already set — nothing copied again.
        case alreadyRelocated(storeURL: URL)
        /// Store file set copied into the group container + flag set.
        /// `copiedFiles` lists the file names that existed and were copied
        /// (empty on a fresh install — the flag still flips so the store is
        /// CREATED in the group container on the next open).
        case relocated(storeURL: URL, copiedFiles: [String])
        /// Copy failed — flag NOT set, store stays in Application Support;
        /// the next boot retries. Never a throw past the boot path.
        case failed(message: String)
    }

    /// `<group container>/Tracker.store`.
    public static func groupStoreURL(in groupURL: URL) -> URL {
        groupURL.appendingPathComponent("Tracker.store")
    }

    /// The store URL every default open resolves: the group container once
    /// the one-time relocation flag is set AND the container resolves;
    /// Application Support otherwise (including the flag-set-but-container-
    /// gone degradation — never a crash).
    public static func resolvedStoreURL(
        defaults: UserDefaults = .standard,
        resolveGroupURL: (String) -> URL? = { id in
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        }
    ) throws -> URL {
        if defaults.bool(forKey: relocatedFlagKey),
           let groupURL = resolveGroupURL(appGroupID) {
            return groupStoreURL(in: groupURL)
        }
        return try defaultStoreURL()
    }

    /// The migration (copy store, switch path, one-time flag). Runs at BOOT,
    /// before any container is opened this launch, so there are no open
    /// handles to checkpoint. Self-guarding: nil group URL (no entitlement)
    /// ⇒ `.skippedNoGroupContainer`, flag already set ⇒ `.alreadyRelocated`,
    /// copy error ⇒ `.failed` with the flag left unset (retry next boot).
    /// The caller additionally gates on `appGroupBuildGate` (see that
    /// constant for why).
    public static func relocateToGroupContainer(
        groupID: String = appGroupID,
        resolveGroupURL: (String) -> URL? = { id in
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        },
        sourceStoreURL: URL? = nil,
        defaults: UserDefaults = .standard
    ) -> RelocationOutcome {
        guard let groupURL = resolveGroupURL(groupID) else {
            // No entitlement — degrade gracefully, never throw, never move.
            return .skippedNoGroupContainer
        }
        let destination = groupStoreURL(in: groupURL)
        guard !defaults.bool(forKey: relocatedFlagKey) else {
            return .alreadyRelocated(storeURL: destination)
        }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: groupURL, withIntermediateDirectories: true)
            let source = try sourceStoreURL ?? defaultStoreURL()
            var copied: [String] = []
            // The SQLite file set — same trio applyFileProtection covers.
            for suffix in ["", "-wal", "-shm"] {
                let from = URL(fileURLWithPath: source.path + suffix)
                let to = URL(fileURLWithPath: destination.path + suffix)
                guard fm.fileExists(atPath: from.path) else { continue }
                if fm.fileExists(atPath: to.path) {
                    try fm.removeItem(at: to)
                }
                try fm.copyItem(at: from, to: to)
                copied.append(to.lastPathComponent)
            }
            defaults.set(true, forKey: relocatedFlagKey)
            applyFileProtection(storeURL: destination)
            return .relocated(storeURL: destination, copiedFiles: copied)
        } catch {
            let log = Logger(subsystem: "com.example.tracker", category: "store")
            log.error("group-container relocation failed: \(String(describing: error), privacy: .public)")
            return .failed(message: "\(error)")
        }
    }

    // MARK: - CloudKit-backed boot path (flag default OFF)

    /// The private-database CloudKit container id (data lives in the user's
    /// own iCloud, invisible to us). Manual step: the iCloud capability +
    /// this container must be added in Xcode before the CloudKit open can
    /// succeed.
    public static let cloudKitContainerID = "iCloud.com.example.tracker"

    /// The BUILD-level CloudKit gate ("the `icloudSync` setting + a build
    /// flag defaulting OFF"). Manual step: flip to `true` in the SAME commit
    /// that adds the iCloud capability/entitlement. Why a build gate and not
    /// just do/catch around the open — measured, not speculation: the
    /// unentitled macOS host OPENS the CloudKit configuration without a
    /// thrown error, then CloudKit's async setup raises
    /// NSInternalInconsistencyException ("bundleIdentifier != nil") on a
    /// background queue and kills the process — an uncatchable crash do/catch
    /// never sees. Until this constant is true, the user-facing flag can
    /// never reach the risky open.
    public static let cloudKitBuildGate = false

    /// How `bootContainer(syncEnabled:)` resolved the store this launch.
    public enum SyncBootOutcome: Sendable, Hashable {
        /// Flag off — the plain local store; identical to every earlier boot.
        case localOnly
        /// Flag on and the CloudKit-mirrored container opened (requires the
        /// iCloud entitlement — unreachable until it lands).
        case cloudKit
        /// Flag on but the CloudKit open failed (entitlement absent / store
        /// not mirrorable) — degraded to the plain local store with a logged
        /// note. Never a crash, never a throw past the boot factory.
        case localFallback(note: String)
    }

    /// Sync-capable configuration over the SAME store URL as the local path,
    /// so the existing Tracker.store starts mirroring the day the
    /// capability is turned on — no data migration. CONSTRUCTION-ONLY safety:
    /// building this value opens no store and touches no entitlement (the
    /// probe-(a) guarantee); only `ModelContainer(for:configurations:)`
    /// does, which is why `bootContainer` guards that call.
    public static func syncCapableConfiguration(
        url: URL? = nil,
        containerID: String = cloudKitContainerID
    ) throws -> ModelConfiguration {
        let storeURL = try url ?? resolvedStoreURL()
        return ModelConfiguration(
            schema: schema(),
            url: storeURL,
            allowsSave: true,
            cloudKitDatabase: .private(containerID)
        )
    }

    /// The boot-path factory: local container when the sync flag is off
    /// (the default — behavior bit-identical to `persistentContainer`);
    /// with the flag on, a DOUBLY-guarded CloudKit open — first the build
    /// gate (entitlement absent ⇒ the open is never attempted; logged
    /// fallback), then do/catch around the open itself. The fallback is
    /// logged, never fatal — the app must boot on every device regardless
    /// of capability state.
    ///
    /// `cloudKitGate` defaults to the build-level gate; tests inject `true`
    /// to exercise the open path without flipping the shipping constant.
    public static func bootContainer(
        syncEnabled: Bool,
        url: URL? = nil,
        cloudKitGate: Bool = cloudKitBuildGate
    ) throws -> (container: ModelContainer, outcome: SyncBootOutcome) {
        guard syncEnabled else {
            return (try persistentContainer(url: url), .localOnly)
        }
        let log = Logger(subsystem: "com.example.tracker", category: "store")
        guard cloudKitGate else {
            let note = "sync flag is on but the CloudKit build gate is OFF "
                + "(the iCloud capability has not landed) — using "
                + "the local store"
            log.notice("\(note, privacy: .public)")
            return (try persistentContainer(url: url), .localFallback(note: note))
        }
        let storeURL = try url ?? resolvedStoreURL()
        try FileManager.default.createDirectory(
            at: storeURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        do {
            let config = try syncCapableConfiguration(url: storeURL)
            let container = try ModelContainer(for: schema(), configurations: [config])
            applyFileProtection(storeURL: storeURL)
            return (container, .cloudKit)
        } catch {
            let note = "CloudKit-backed open failed — falling back to the "
                + "local store: \(error)"
            log.notice("\(note, privacy: .public)")
            return (try persistentContainer(url: storeURL), .localFallback(note: note))
        }
    }

    // MARK: - Combined App Group + CloudKit configuration

    /// Proves `ModelConfiguration` can combine `groupContainer` AND
    /// `cloudKitDatabase` options against the iOS 17 API surface — the
    /// compile-time availability IS the probe (both options ship with
    /// SwiftData 1.0 / iOS 17.0; no #available guard needed at our floor).
    /// Constructing the value does not open a store, so no entitlement is
    /// touched; use this exact shape for the real CloudKit container.
    public static func groupCloudKitConfiguration(
        name: String = "Tracker",
        groupID: String = "group.com.example.tracker",
        cloudKitContainerID: String = "iCloud.com.example.tracker"
    ) -> ModelConfiguration {
        ModelConfiguration(
            name,
            schema: schema(),
            isStoredInMemoryOnly: false,
            allowsSave: true,
            groupContainer: .identifier(groupID),
            cloudKitDatabase: .private(cloudKitContainerID)
        )
    }
}
