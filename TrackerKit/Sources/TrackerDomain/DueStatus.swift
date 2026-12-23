// DueStatus.swift — due/overdue truth table. `today`'s weekday is always
// injected (Sunday = 0), never read from a clock.

/// Result of `dueStatus`.
public struct DueState: Sendable, Hashable, Codable {
    public var due: Bool
    public var overdue: Bool
    /// "this week" for weekly trackers; nil otherwise (prototype shape).
    public var period: String?

    public init(due: Bool, overdue: Bool, period: String? = nil) {
        self.due = due
        self.overdue = overdue
        self.period = period
    }
}

/// Is a tracker "due" to log today, and is it overdue (past due, unlogged)?
///
/// Truth table:
/// 1. health-bound → never due, never overdue.
/// 2. weekly → always `due: true` with `period: "this week"`; `overdue` iff
///    unlogged AND today is at least one day past the due weekday
///    (`daysSince = (todayWeekday − weeklyWeekday + 7) mod 7 ≥ 1`).
///    On the due weekday itself: due, not overdue.
/// 3. anytime → never due, never overdue ("anytime never nags"; the prototype
///    lacks this branch — implemented here).
/// 4. daily/morning/afternoon/evening → `due: !logged`, never overdue.
///
/// - Parameters:
///   - logged: whether the tracker has an entry in the current period
///     (today for daily-ish; since the weekly weekday for weekly).
///   - todayWeekday: today's weekday, Sunday = 0 … Saturday = 6 (injected).
public func dueStatus(_ t: TrackerSpec, logged: Bool, todayWeekday: Int) -> DueState {
    if t.health { return DueState(due: false, overdue: false) }
    switch t.cadence {
    case .weekly:
        let daysSinceDueWeekday = (todayWeekday - t.weeklyWeekday + 7) % 7
        let overdue = !logged && daysSinceDueWeekday >= 1
        return DueState(due: true, overdue: overdue, period: "this week")
    case .anytime:
        return DueState(due: false, overdue: false)
    default:
        return DueState(due: !logged, overdue: false)
    }
}
