// ReminderPlanner.swift — pure local-notification planning. One calendar
// trigger per tracker per cadence; daily/morning/afternoon/evening fire
// every day at the reminder's HH:mm, weekly fires on the tracker's
// `weeklyWeekday` at HH:mm; anytime/health/archived trackers and the master
// Reminders toggle (off) produce nothing. This file is PURE — the
// app-target scheduler seam (NotificationScheduling) executes the plan; the
// reconciler diff here is what keeps the executor minimal (unchanged
// requests are never touched).

/// One desired repeating local notification. `weekday` uses the project's
/// JS convention 0=Sun…6=Sat; the live scheduler maps it to Foundation's
/// 1-based `DateComponents.weekday`.
public struct PlannedReminder: Sendable, Hashable, Codable, Identifiable {
    /// Stable notification-request identifier: "reminder.<trackerID>".
    public let id: String
    public let trackerID: String
    public let title: String
    public let body: String
    public let hour: Int
    public let minute: Int
    /// nil ⇒ repeats daily; 0=Sun…6=Sat ⇒ repeats weekly on that weekday.
    public let weekday: Int?

    public init(trackerID: String, title: String, body: String,
                hour: Int, minute: Int, weekday: Int? = nil) {
        self.id = ReminderPlanner.reminderID(trackerID: trackerID)
        self.trackerID = trackerID
        self.title = title
        self.body = body
        self.hour = hour
        self.minute = minute
        self.weekday = weekday
    }
}

/// Planner input: a tracker spec plus its archived flag (StoredTracker
/// erased to pure values — `spec.id` mirrors the store UUID string).
public struct ReminderPlanInput: Sendable, Hashable {
    public var spec: TrackerSpec
    public var archived: Bool

    public init(spec: TrackerSpec, archived: Bool = false) {
        self.spec = spec
        self.archived = archived
    }
}

/// Minimal executor work: requests to add and request ids to remove.
/// A changed request (e.g. new time) appears in BOTH lists (remove + add);
/// unchanged requests appear in neither.
public struct ReminderDiff: Sendable, Hashable {
    public let adds: [PlannedReminder]
    public let removalIDs: [String]
    public var isEmpty: Bool { adds.isEmpty && removalIDs.isEmpty }

    public init(adds: [PlannedReminder], removalIDs: [String]) {
        self.adds = adds
        self.removalIDs = removalIDs
    }
}

public enum ReminderPlanner {
    /// Notification-request id namespace — the reconciler only ever touches
    /// requests under this prefix.
    public static let idPrefix = "reminder."

    public static func reminderID(trackerID: String) -> String {
        idPrefix + trackerID
    }

    // MARK: - Plan (desired set)

    /// Desired notification set for the given trackers.
    ///
    /// Truth table:
    /// - master `remindersEnabled` off → nothing at all
    /// - archived / health-bound / `anytime` cadence → nothing
    /// - reminder absent or `on == false` → nothing
    /// - daily/morning/afternoon/evening → daily trigger at the reminder time
    /// - weekly → weekly trigger on `weeklyWeekday` at the reminder time
    ///
    /// An unparseable stored time falls back to the cadence default (08:00 /
    /// 18:00 / 21:00); the store validates "HH:mm" at write, so this is
    /// defense, not policy.
    public static func plan(trackers: [ReminderPlanInput],
                            remindersEnabled: Bool) -> [PlannedReminder] {
        guard remindersEnabled else { return [] }
        return trackers.compactMap { input in
            let spec = input.spec
            guard !input.archived, !spec.health, spec.cadence != .anytime,
                  let reminder = spec.reminder, reminder.on
            else { return nil }
            let (hour, minute) = parseTime(reminder.time)
                ?? parseTime(spec.cadence.defaultReminderTime)!
            return PlannedReminder(
                trackerID: spec.id,
                title: "\(spec.emoji) \(spec.name)",
                body: "Time to log your entry.",
                hour: hour,
                minute: minute,
                weekday: spec.cadence == .weekly ? spec.weeklyWeekday : nil
            )
        }
    }

    /// "HH:mm" → (hour, minute); nil when unparseable/out of range.
    public static func parseTime(_ time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), let m = Int(parts[1]),
              (0..<24).contains(h), (0..<60).contains(m)
        else { return nil }
        return (h, m)
    }

    // MARK: - Reconcile (minimal diff)

    /// Currently-scheduled vs desired → the minimal executor work.
    /// Identity is the stable request id; equality is the full value, so a
    /// payload change (time, weekday, copy) becomes remove + add.
    /// `adds` keeps the desired order; `removalIDs` keeps the current order.
    public static func diff(current: [PlannedReminder],
                            desired: [PlannedReminder]) -> ReminderDiff {
        let currentByID = Dictionary(current.map { ($0.id, $0) },
                                     uniquingKeysWith: { first, _ in first })
        let desiredByID = Dictionary(desired.map { ($0.id, $0) },
                                     uniquingKeysWith: { first, _ in first })
        var removed = Set<String>()
        var removalIDs: [String] = []
        for request in current where desiredByID[request.id] != request {
            if removed.insert(request.id).inserted {
                removalIDs.append(request.id)
            }
        }
        var added = Set<String>()
        var adds: [PlannedReminder] = []
        for request in desired where currentByID[request.id] != request {
            if added.insert(request.id).inserted {
                adds.append(request)
            }
        }
        return ReminderDiff(adds: adds, removalIDs: removalIDs)
    }

    // MARK: - Badge (badge = pending + overdue)

    /// One tracker's badge inputs: its spec, archive state, and whether the
    /// user logged it in the current period (today for daily-ish; since the
    /// due weekday for weekly — user-logged semantics, source ≠ .health).
    public struct BadgeItem: Sendable, Hashable {
        public var spec: TrackerSpec
        public var archived: Bool
        public var logged: Bool

        public init(spec: TrackerSpec, archived: Bool = false, logged: Bool) {
            self.spec = spec
            self.archived = archived
            self.logged = logged
        }
    }

    /// Badge count = pending + overdue, matching the Today screen exactly:
    /// pending = daily-ish due-and-unlogged (the "To log" rows); overdue =
    /// weekly past its weekday unlogged (the "Needs attention" rows).
    /// Weekly on its due day, anytime, health, and archived contribute 0
    /// (TodayDerivation's rules).
    public static func badgeCount(_ items: [BadgeItem], todayWeekday: Int) -> Int {
        items.reduce(0) { count, item in
            count + (badgeContribution(item, todayWeekday: todayWeekday) ? 1 : 0)
        }
    }

    static func badgeContribution(_ item: BadgeItem, todayWeekday: Int) -> Bool {
        guard !item.archived, !item.spec.health else { return false }
        let state = dueStatus(item.spec, logged: item.logged,
                              todayWeekday: todayWeekday)
        if item.spec.cadence == .weekly { return state.overdue }
        return state.due && !item.logged
    }
}
