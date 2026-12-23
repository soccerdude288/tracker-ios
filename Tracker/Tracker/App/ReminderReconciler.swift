// ReminderReconciler.swift — store change feed → notification
// reconciliation. The AppDependencies-level observer: on boot and after
// every StoreChange it re-derives the DESIRED reminder set from a fresh
// snapshot (ReminderPlanner — pure, package-tested), diffs it against what
// the scheduler currently has (minimal diff: unchanged requests untouched, a
// changed time = remove + add), applies the diff, and sets the badge to
// pending + overdue (the Today screen's To log + Needs attention counts,
// derived from the SAME snapshot so the two can never disagree).
//
// Reconciliation therefore covers create/edit/delete/archive/restore,
// cadence and time changes, the master Reminders toggle (read per pass; the
// Settings toggle just writes it and saves), and data wipes. The
// permission-denied path degrades inside the scheduler (silent no-op) — the
// plan is still computed and handed over.

import Foundation
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState

struct ReminderReconciler: Sendable {
    let store: TrackerStore
    let settings: SettingsStore
    let scheduler: any NotificationScheduling
    let clock: any DateProviding

    /// Reconcile once, then once more per store change. Subscribes BEFORE
    /// the first pass so no change can fall in between.
    func run() async {
        let changes = store.changes()
        await reconcile()
        for await _ in changes {
            guard !Task.isCancelled else { return }
            await reconcile()
        }
    }

    func reconcile() async {
        guard let snapshot = try? await store.snapshot() else { return }

        let desired = ReminderPlanner.plan(
            trackers: snapshot.trackers.map {
                ReminderPlanInput(spec: $0.spec, archived: $0.isArchived)
            },
            remindersEnabled: settings.remindersEnabled
        )
        let current = await scheduler.pendingReminders()
        let diff = ReminderPlanner.diff(current: current, desired: desired)
        if !diff.removalIDs.isEmpty {
            await scheduler.removeReminders(withIDs: diff.removalIDs)
        }
        if !diff.adds.isEmpty {
            await scheduler.add(diff.adds)
        }

        // Badge = pending + overdue.
        let today = TodayDerivation.derive(
            trackers: TodayInputBuilder.trackers(from: snapshot),
            today: clock.today(),
            hour: clock.calendar.component(.hour, from: clock.now())
        )
        await scheduler.setBadgeCount(today.toLog.count
                                      + today.needsAttention.count)
    }
}
