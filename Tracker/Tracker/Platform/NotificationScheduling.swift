// NotificationScheduling.swift — the notification executor seam. The
// PLANNING is pure and lives in TrackerDomain (ReminderPlanner: trackers →
// desired PlannedReminder set, reconcile diff, badge formula); this protocol
// only executes a plan. Live conformance: NotificationCenterScheduler
// (UNUserNotificationCenter). Deterministic fake: FakeNotificationScheduler
// — selected by AppDependencies whenever any --uitest-* launch argument is
// present (the live center is NEVER touched under the UI-test contract;
// simctl privacy has no notifications service to pre-grant).

import TrackerDomain

protocol NotificationScheduling: Sendable {
    /// Currently-scheduled reminder requests (the "reminder." namespace
    /// only — other pending notifications are never reported or touched).
    func pendingReminders() async -> [PlannedReminder]

    /// Schedule requests. The live implementation requests authorization on
    /// first use (status notDetermined — i.e. the first time a reminder is
    /// enabled) and silently no-ops when permission is denied.
    func add(_ reminders: [PlannedReminder]) async

    func removeReminders(withIDs ids: [String]) async

    /// Badge = pending + overdue; silent no-op when unauthorized.
    func setBadgeCount(_ count: Int) async
}
