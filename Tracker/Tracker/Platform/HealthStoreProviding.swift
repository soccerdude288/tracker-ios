// HealthStoreProviding.swift — the HealthKit executor seam. Everything
// HEALTH-shaped the app consumes goes through this protocol: per-metric read
// authorization, daily aggregates (the rules applied in
// TrackerDomain.HealthAggregator so fake and live share one application),
// and an observation feed abstracting
// HKAnchoredObjectQuery/background-delivery semantics as an AsyncStream of
// "this metric changed" events. Live conformance: LiveHealthStore (real
// HKHealthStore code, compiled but entitlement-gated — not set up yet).
// Deterministic fake: FakeHealthStore — selected by AppDependencies whenever
// any --uitest-* launch argument is present (the live store is never touched
// under the UI-test contract; CI has no HealthKit entitlement).

import Foundation
import TrackerDomain

/// Per-metric read-authorization state, as the app models it.
/// NOTE (live): HealthKit deliberately hides READ denial — a denied read
/// just returns no samples. LiveHealthStore therefore reports `.denied`
/// only for the unconfigured/unavailable cases; the fake scripts all three.
enum HealthAuthorization: String, Sendable, Equatable {
    case notDetermined, authorized, denied
}

/// One observed change: "metric X has new/changed samples". `days` narrows
/// the affected local days when the source knows them (the fake's injection
/// does); nil means "resync the recent window" (anchored-query semantics —
/// the live store doesn't pre-bucket its anchor deltas).
struct HealthChange: Sendable, Equatable {
    let metricID: String
    var days: [DayKey]?
}

protocol HealthStoreProviding: Sendable {
    /// Current read-authorization state for a catalog metric id.
    func authorization(for metricID: String) async -> HealthAuthorization

    /// Request READ authorization for the given catalog metric ids
    /// (Settings → Apple Health connect flow; "request read authorization
    /// per metric"). Returns the resulting per-metric states.
    @discardableResult
    func requestRead(metricIDs: [String]) async -> [String: HealthAuthorization]

    /// Daily aggregates for one metric over an inclusive local-day range,
    /// with the metric's rule applied (values in the catalog unit).
    /// Unauthorized/unavailable ⇒ empty — never throws, never prompts.
    func dailyValues(metricID: String, from: DayKey, to: DayKey) async -> [DayKey: Double]

    /// Fresh stream per subscriber (TrackerStore.changes() contract): every
    /// observed sample change is broadcast to all registered subscribers.
    func changes() -> AsyncStream<HealthChange>
}

// MARK: - Change broadcaster (ChangeBroadcaster pattern, TrackerStoring.swift)

/// Continuation registry backing `changes()` for both conformances. A tiny
/// lock-guarded class so stream registration is synchronous — no
/// subscribe/broadcast race. Safe under Swift 6: all mutable state is
/// lock-protected.
final class HealthChangeBroadcaster: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<HealthChange>.Continuation] = [:]

    func makeStream() -> AsyncStream<HealthChange> {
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

    func broadcast(_ change: HealthChange) {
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
