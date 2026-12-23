// TrackerStoring.swift — the repository seam. Swap insurance: every consumer
// programs against this protocol; if SwiftData ever has to be swapped for
// Core Data, only TrackerStore changes.

import Foundation
import TrackerDomain

public protocol TrackerStoring: Sendable {
    // MARK: Reads — always full value snapshots; no live objects, no faulting.

    func snapshot() async throws -> DomainSnapshot

    /// Derived reads.
    func entry(trackerID: UUID, on day: DayKey) async throws -> StoredEntry?
    func latestEntry(trackerID: UUID) async throws -> StoredEntry?
    func recentEntries(trackerID: UUID, limit: Int) async throws -> [StoredEntry]
    func loggedCount(trackerID: UUID) async throws -> Int

    /// Day-tag aggregate — DERIVED, recomputed from live entries on every read
    /// (never the prototype's stale union-merge cache).
    func dayTags(on day: DayKey) async throws -> Set<String>
    /// Number of days whose day-tag union contains each tag.
    func tagCounts() async throws -> [String: Int]

    func profile() async throws -> StoredProfile?

    // MARK: Writes — validated here; throw StoreError on violation.

    @discardableResult
    func createTracker(_ draft: TrackerSpec) async throws -> UUID
    /// Throws `.kindChangeWithEntries` when changing kind after entries exist.
    func updateTracker(id: UUID, spec: TrackerSpec) async throws

    /// The canonical upsert: at most one entry per (tracker, day); relog
    /// overwrites in place; omitted-vs-empty note/tags.
    func upsertEntry(_ upsert: EntryUpsert) async throws
    /// Hard delete + day-tag recompute (no tombstones).
    func deleteEntry(trackerID: UUID, day: DayKey) async throws

    func archive(_ ref: ItemRef) async throws
    func restore(_ ref: ItemRef) async throws
    /// Hard delete; tracker ⇒ cascade-deletes its entries.
    func delete(_ ref: ItemRef) async throws

    /// Create-or-update by id; validates no-future-day and non-empty title.
    func saveEvent(_ event: StoredEvent) async throws

    func saveProfile(_ profile: StoredProfile) async throws

    func savePin(_ pin: PinnedLink) async throws
    func removePin(id: UUID) async throws

    /// "Delete all data".
    func deleteAllData() async throws

    // MARK: Change feed

    /// Mints a FRESH stream per subscriber (AsyncStream is single-consumer; a
    /// shared stream would deliver each element to exactly one arbitrary
    /// subscriber). Backed by a continuation registry; every StoreChange is
    /// broadcast to all registered continuations on save.
    func changes() -> AsyncStream<StoreChange>
}

public extension TrackerStoring {
    /// Recent entries with the spec default limit (last 10).
    func recentEntries(trackerID: UUID) async throws -> [StoredEntry] {
        try await recentEntries(trackerID: trackerID, limit: DomainConstants.recentEntriesShown)
    }
}

// MARK: - Change broadcaster

/// Continuation registry backing `changes()`. A tiny lock-guarded class
/// (NOT actor state) so stream registration is synchronous — no
/// subscribe/broadcast race where a change lands before the continuation
/// is registered. Safe under Swift 6: all mutable state is lock-protected.
final class ChangeBroadcaster: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<StoreChange>.Continuation] = [:]

    func makeStream() -> AsyncStream<StoreChange> {
        let id = UUID()
        return AsyncStream { continuation in
            continuation.onTermination = { [weak self] _ in
                self?.remove(id)
            }
            self.lock.lock()
            self.continuations[id] = continuation
            self.lock.unlock()
        }
    }

    func broadcast(_ change: StoreChange) {
        lock.lock()
        let targets = Array(continuations.values)
        lock.unlock()
        for continuation in targets {
            continuation.yield(change)
        }
    }

    private func remove(_ id: UUID) {
        lock.lock()
        continuations[id] = nil
        lock.unlock()
    }
}
