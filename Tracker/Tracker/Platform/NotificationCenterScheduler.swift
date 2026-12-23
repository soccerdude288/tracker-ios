// NotificationCenterScheduler.swift — the LIVE NotificationScheduling
// conformance over UNUserNotificationCenter. Deliberately
// thin: no policy — ReminderPlanner decides what exists; this type only
// maps PlannedReminder ⇄ UNNotificationRequest, asks for permission on
// first enable, and degrades silently when denied.
//
// Weekday convention: PlannedReminder.weekday is 0=Sun…6=Sat (the project's
// JS convention); DateComponents.weekday is 1=Sun…7=Sat.

import Foundation
import TrackerDomain
import UserNotifications

final class NotificationCenterScheduler: NotificationScheduling {
    private var center: UNUserNotificationCenter { .current() }

    func pendingReminders() async -> [PlannedReminder] {
        let requests = await center.pendingNotificationRequests()
        return requests.compactMap { request in
            guard request.identifier.hasPrefix(ReminderPlanner.idPrefix),
                  let trigger = request.trigger as? UNCalendarNotificationTrigger
            else { return nil }
            let components = trigger.dateComponents
            return PlannedReminder(
                trackerID: String(request.identifier
                    .dropFirst(ReminderPlanner.idPrefix.count)),
                title: request.content.title,
                body: request.content.body,
                hour: components.hour ?? 0,
                minute: components.minute ?? 0,
                weekday: components.weekday.map { $0 - 1 }   // 1=Sun → 0=Sun
            )
        }
    }

    func add(_ reminders: [PlannedReminder]) async {
        guard !reminders.isEmpty else { return }
        // requestAuthorization on first enable; denied ⇒ silent no-op.
        guard await ensureAuthorization() else { return }
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            var match = DateComponents()
            match.hour = reminder.hour
            match.minute = reminder.minute
            if let weekday = reminder.weekday {
                match.weekday = weekday + 1                  // 0=Sun → 1=Sun
            }
            let request = UNNotificationRequest(
                identifier: reminder.id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: match,
                                                       repeats: true)
            )
            try? await center.add(request)                   // degrade silently
        }
    }

    func removeReminders(withIDs ids: [String]) async {
        guard !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func setBadgeCount(_ count: Int) async {
        try? await center.setBadgeCount(count)               // throws when denied
    }

    /// True when notifications may be posted. notDetermined triggers the
    /// system prompt exactly once (the first time a reminder is enabled).
    private func ensureAuthorization() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(
                options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        default:
            return true
        }
    }
}
