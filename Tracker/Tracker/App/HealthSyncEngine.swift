// HealthSyncEngine.swift — health change feed → entry write-through. The
// AppDependencies-level observer, ReminderReconciler's sibling: on boot, on
// app foreground, and per observed HealthChange it pulls each
// connected+authorized metric's daily aggregates over the recent window and
// upserts them onto every ACTIVE tracker bound to that metric as `source:
// .health` entries (read-only end to end: TodayDerivation keeps them out of
// To log/ring, DetailDerivation hides Log-a-day). Values are clamped to the
// tracker's bounds before the upsert so a real-world outlier (a 22 000-step
// day) degrades to the bound instead of tripping the store's range
// validation.
//
// No backfill beyond the window: health trackers auto-fill the recent
// `syncWindowDays` only — days HealthKit has no sample for get NO entry
// (the "—" row state), and nothing is invented further back.
//
// Settings connect flow: `metricConnected` ensures a bound auto-tracker
// exists (the auto-tracker — created only when NO active tracker already
// binds the metric, so the mock's seeded Sleep tracker is reused, never
// duplicated) and then syncs the metric immediately.
//
// Under --uitest-* the engine runs against FakeHealthStore, which boots
// data-empty under seeds — every pass is a no-op upsert-wise and seeded
// `.health` entries survive untouched.

import Foundation
import TrackerDomain
import TrackerStore

struct HealthSyncEngine: Sendable {
    let store: TrackerStore
    let settings: SettingsStore
    let health: any HealthStoreProviding
    let clock: any DateProviding

    /// Recent auto-fill window (today inclusive).
    static let syncWindowDays = 14

    /// Boot pass, then one targeted pass per observed change. Subscribes
    /// BEFORE the first pass so no change can fall in between.
    func run() async {
        let changes = health.changes()
        await syncAll()
        for await change in changes {
            guard !Task.isCancelled else { return }
            await sync(metricIDs: [change.metricID])
        }
    }

    /// All connected metrics (boot + foreground trigger).
    func syncAll() async {
        await sync(metricIDs: HealthMetric.catalog.map(\.id))
    }

    /// Settings just connected `metricID`: make sure something is bound,
    /// then fill it.
    func metricConnected(_ metricID: String) async {
        await ensureAutoTracker(metricID: metricID)
        await sync(metricIDs: [metricID])
    }

    /// Creates the auto-tracker unless an ACTIVE tracker already binds the
    /// metric (archived bindings stay archived — restoring is the user's
    /// call via Settings → Archived).
    func ensureAutoTracker(metricID: String) async {
        guard let metric = HealthMetric.catalog.first(where: { $0.id == metricID }),
              let snapshot = try? await store.snapshot() else { return }
        let alreadyBound = snapshot.trackers.contains {
            !$0.isArchived && metric.binds($0.spec)
        }
        guard !alreadyBound else { return }
        _ = try? await store.createTracker(metric.autoTrackerSpec)
    }

    func sync(metricIDs: [String]) async {
        let connected = settings.connectedHealthMetrics
        let wanted = metricIDs.filter { connected[$0] == true }
        guard !wanted.isEmpty else { return }
        guard let snapshot = try? await store.snapshot() else { return }

        let calendar = clock.calendar
        let today = clock.today()
        let from = DayKey(
            DayMath.date(forDayIndex: -(Self.syncWindowDays - 1),
                         since: today.date(in: calendar), calendar: calendar),
            calendar: calendar
        )

        for metricID in wanted {
            guard let metric = HealthMetric.catalog.first(where: { $0.id == metricID }),
                  await health.authorization(for: metricID) == .authorized else {
                continue                     // denied/undetermined ⇒ silent no-op
            }
            let bound = snapshot.trackers.filter {
                !$0.isArchived && metric.binds($0.spec)
            }
            guard !bound.isEmpty else { continue }
            let values = await health.dailyValues(metricID: metricID,
                                                  from: from, to: today)
            guard !values.isEmpty else { continue }
            for tracker in bound {
                for (day, value) in values.sorted(by: { $0.key < $1.key }) {
                    try? await store.upsertEntry(EntryUpsert(
                        trackerID: tracker.id,
                        day: day,
                        value: .number(Self.clamp(value, to: tracker.spec)),
                        source: .health
                    ))
                }
            }
        }
    }

    /// Clamp into the tracker's numeric bounds (store-validation safety).
    static func clamp(_ value: Double, to spec: TrackerSpec) -> Double {
        var clamped = value
        if let min = spec.min { clamped = Swift.max(clamped, Double(min)) }
        if let max = spec.max { clamped = Swift.min(clamped, Double(max)) }
        return clamped
    }
}
