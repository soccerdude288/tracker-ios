// SyncBootstrap.swift — post-sync boot hook.
//
// CloudKit can re-introduce (trackerID, day) duplicate entries when two
// offline devices both log the same tracker+day and later merge (the schema
// cannot carry a unique constraint — CloudKit forbids them). The store's
// `repairDuplicateEntries()` audit is the repair (latest modifiedAt wins,
// deterministic UUID tie-break); this is the BOOT HOOK that runs it right
// after container open whenever the sync flag is on. Flag off (the default
// until the iCloud capability lands) ⇒ skipped entirely — local mode behaves
// exactly as before.

import Foundation
import os
import TrackerStore

enum SyncBootstrap {
    /// Runs the post-sync duplicate-repair audit when `syncEnabled` is on.
    /// Returns nil when skipped (flag off), else the number of duplicate
    /// rows repaired (0 on a clean store). Repair failures are logged,
    /// never fatal — boot must succeed regardless.
    @discardableResult
    static func postOpenAudit(store: TrackerStore, syncEnabled: Bool) async -> Int? {
        guard syncEnabled else { return nil }
        do {
            let repaired = try await store.repairDuplicateEntries()
            if repaired > 0 {
                Logger(subsystem: "com.example.tracker", category: "sync")
                    .notice("post-sync audit repaired \(repaired) duplicate entries")
            }
            return repaired
        } catch {
            Logger(subsystem: "com.example.tracker", category: "sync")
                .error("post-sync duplicate audit failed: \(String(describing: error), privacy: .public)")
            return 0
        }
    }
}
