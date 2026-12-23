// FakeNotificationScheduler.swift — deterministic NotificationScheduling
// fake. Mirrors the live conformance's behavior exactly — authorization
// requested on the first non-empty add, denied ⇒ requests are dropped
// silently — while recording every intent so the fake-driven reconciliation
// suite (the SOLE gate) can assert the reconciler's plan regardless of
// permission state. Selected by AppDependencies whenever any --uitest-*
// launch argument is present.

#if DEBUG

import TrackerDomain

actor FakeNotificationScheduler: NotificationScheduling {
    enum Authorization: Sendable, Equatable {
        case notDetermined, granted, denied
    }

    private(set) var authorization: Authorization
    /// The canned answer to the first-enable authorization request.
    private let grantsAuthorization: Bool
    private(set) var authorizationRequestCount = 0

    /// Currently "scheduled" requests, in schedule order (the live center's
    /// pending set). Empty while denied — like the real center.
    private(set) var pending: [PlannedReminder] = []
    /// Every add INTENT, recorded even when denied — the reconciler's
    /// computed plan stays observable under permission degradation.
    private(set) var addLog: [PlannedReminder] = []
    private(set) var removalLog: [String] = []
    private(set) var badgeLog: [Int] = []

    init(authorization: Authorization = .notDetermined,
         grantsAuthorization: Bool = true) {
        self.authorization = authorization
        self.grantsAuthorization = grantsAuthorization
    }

    func setAuthorization(_ state: Authorization) {
        authorization = state
    }

    // MARK: - NotificationScheduling

    func pendingReminders() async -> [PlannedReminder] { pending }

    func add(_ reminders: [PlannedReminder]) async {
        guard !reminders.isEmpty else { return }
        addLog.append(contentsOf: reminders)
        if authorization == .notDetermined {
            authorizationRequestCount += 1
            authorization = grantsAuthorization ? .granted : .denied
        }
        guard authorization == .granted else { return }      // silent no-op
        for reminder in reminders {
            pending.removeAll { $0.id == reminder.id }       // replace-by-id
            pending.append(reminder)
        }
    }

    func removeReminders(withIDs ids: [String]) async {
        guard !ids.isEmpty else { return }
        removalLog.append(contentsOf: ids)
        pending.removeAll { ids.contains($0.id) }
    }

    func setBadgeCount(_ count: Int) async {
        badgeLog.append(count)
    }
}

#endif
