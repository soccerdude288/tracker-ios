// ReminderPlannerTests.swift — pure-planner truth table, reconciler diff
// minimality, and the badge formula. The executor side (protocol fake,
// store wiring) lives in the app-target ReminderReconciliationTests;
// everything HERE is Tier-0 `swift test`.

import Testing
import TrackerDomain

// MARK: - Fixtures

private func spec(
    id: String = "t1",
    name: String = "Impatience",
    emoji: String = "😤",
    cadence: Cadence = .daily,
    reminder: Reminder? = Reminder(on: true, time: "21:00"),
    health: Bool = false,
    weeklyWeekday: Int = 0
) -> TrackerSpec {
    TrackerSpec(id: id, name: name, emoji: emoji, kind: .scale,
                cadence: cadence, min: 0, max: 5, reminder: reminder,
                health: health, weeklyWeekday: weeklyWeekday)
}

private func planOne(_ input: ReminderPlanInput,
                     enabled: Bool = true) -> [PlannedReminder] {
    ReminderPlanner.plan(trackers: [input], remindersEnabled: enabled)
}

// MARK: - Truth table: cadence × reminder on/off × archived × health

@Suite struct ReminderPlannerTruthTableTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let cadence: Cadence
        let on: Bool
        let archived: Bool
        let health: Bool
        var testDescription: String {
            "\(cadence.rawValue) on=\(on) archived=\(archived) health=\(health)"
        }
    }

    /// Every cadence × reminder on/off × archived × health — 48 cases.
    static let cases: [Case] = Cadence.allCases.flatMap { cadence in
        [true, false].flatMap { on in
            [true, false].flatMap { archived in
                [true, false].map { health in
                    Case(cadence: cadence, on: on, archived: archived,
                         health: health)
                }
            }
        }
    }

    @Test(arguments: cases)
    func truthTable(_ c: Case) {
        let input = ReminderPlanInput(
            spec: spec(cadence: c.cadence,
                       reminder: Reminder(on: c.on, time: "10:30"),
                       health: c.health, weeklyWeekday: 3),
            archived: c.archived)
        let plan = planOne(input)

        // Scheduled iff: reminder on, not archived, not health-bound, and
        // cadence is not anytime (anytime never nags).
        let expectScheduled = c.on && !c.archived && !c.health
            && c.cadence != .anytime
        #expect(plan.count == (expectScheduled ? 1 : 0))

        guard let planned = plan.first else { return }
        #expect(planned.id == "reminder.t1")                 // stable id
        #expect(planned.trackerID == "t1")
        #expect(planned.hour == 10)
        #expect(planned.minute == 30)
        // Weekly fires on the tracker weekday (0=Sun…6=Sat convention);
        // every daily-ish cadence repeats daily (weekday nil).
        #expect(planned.weekday == (c.cadence == .weekly ? 3 : nil))
    }

    /// Absent reminder struct ⇒ nothing (absent ⇒ none).
    @Test(arguments: Cadence.allCases)
    func nilReminder_neverScheduled(cadence: Cadence) {
        let plan = planOne(ReminderPlanInput(
            spec: spec(cadence: cadence, reminder: nil)))
        #expect(plan.isEmpty)
    }

    /// Master Reminders toggle off ⇒ empty plan regardless of trackers.
    @Test func masterToggleOff_plansNothing() {
        let inputs = [
            ReminderPlanInput(spec: spec(id: "a")),
            ReminderPlanInput(spec: spec(id: "b", cadence: .weekly,
                                         reminder: Reminder(on: true, time: "18:00"))),
        ]
        #expect(ReminderPlanner.plan(trackers: inputs,
                                     remindersEnabled: false).isEmpty)
        #expect(ReminderPlanner.plan(trackers: inputs,
                                     remindersEnabled: true).count == 2)
    }

    /// Unparseable stored time falls back to the cadence default (morning
    /// 08:00 · weekly 18:00 · others 21:00).
    @Test(arguments: [
        (Cadence.morning, 8), (Cadence.weekly, 18), (Cadence.daily, 21),
        (Cadence.afternoon, 21), (Cadence.evening, 21),
    ] as [(Cadence, Int)])
    func badTime_fallsBackToCadenceDefault(cadence: Cadence, hour: Int) {
        let plan = planOne(ReminderPlanInput(
            spec: spec(cadence: cadence,
                       reminder: Reminder(on: true, time: "not-a-time"))))
        #expect(plan.first?.hour == hour)
        #expect(plan.first?.minute == 0)
    }

    /// Demo-shaped sanity: impat daily 21:00 ⇒ daily trigger; prod weekly
    /// Sunday 18:00 ⇒ weekday 0 trigger (the exit-criteria shapes).
    @Test func demoShapes() {
        let plan = ReminderPlanner.plan(trackers: [
            ReminderPlanInput(spec: spec(id: "impat")),
            ReminderPlanInput(spec: spec(id: "prod", cadence: .weekly,
                                         reminder: Reminder(on: true, time: "18:00"))),
        ], remindersEnabled: true)
        #expect(plan.map(\.id) == ["reminder.impat", "reminder.prod"])
        #expect(plan[0].hour == 21 && plan[0].minute == 0 && plan[0].weekday == nil)
        #expect(plan[1].hour == 18 && plan[1].minute == 0 && plan[1].weekday == 0)
    }

    /// "HH:mm" parser bounds.
    @Test func parseTime() {
        #expect(ReminderPlanner.parseTime("08:00")! == (8, 0))
        #expect(ReminderPlanner.parseTime("23:59")! == (23, 59))
        #expect(ReminderPlanner.parseTime("00:00")! == (0, 0))
        #expect(ReminderPlanner.parseTime("24:00") == nil)
        #expect(ReminderPlanner.parseTime("12:60") == nil)
        #expect(ReminderPlanner.parseTime("noon") == nil)
        #expect(ReminderPlanner.parseTime("12") == nil)
    }
}

// MARK: - Reconciler diff (minimality)

@Suite struct ReminderDiffTests {
    private let impat = planOne(ReminderPlanInput(spec: spec(id: "impat")))[0]
    private let prod = planOne(ReminderPlanInput(
        spec: spec(id: "prod", cadence: .weekly,
                   reminder: Reminder(on: true, time: "18:00"))))[0]

    @Test func identicalSets_diffIsEmpty() {
        let diff = ReminderPlanner.diff(current: [impat, prod],
                                        desired: [impat, prod])
        #expect(diff.isEmpty)
    }

    @Test func newTracker_addOnly() {
        let diff = ReminderPlanner.diff(current: [impat], desired: [impat, prod])
        #expect(diff.adds == [prod])
        #expect(diff.removalIDs.isEmpty)
    }

    @Test func removedTracker_removalOnly() {
        let diff = ReminderPlanner.diff(current: [impat, prod], desired: [prod])
        #expect(diff.adds.isEmpty)
        #expect(diff.removalIDs == ["reminder.impat"])
    }

    /// Time change = remove + add of the SAME id; the untouched request
    /// appears in neither list (minimal diff).
    @Test func timeChange_isRemovePlusAdd_minimal() {
        let moved = planOne(ReminderPlanInput(
            spec: spec(id: "impat", reminder: Reminder(on: true, time: "20:30"))))[0]
        let diff = ReminderPlanner.diff(current: [impat, prod],
                                        desired: [moved, prod])
        #expect(diff.removalIDs == ["reminder.impat"])
        #expect(diff.adds == [moved])
    }

    /// Weekly weekday change is also remove + add (payload identity).
    @Test func weekdayChange_isRemovePlusAdd() {
        let moved = planOne(ReminderPlanInput(
            spec: spec(id: "prod", cadence: .weekly,
                       reminder: Reminder(on: true, time: "18:00"),
                       weeklyWeekday: 3)))[0]
        let diff = ReminderPlanner.diff(current: [prod], desired: [moved])
        #expect(diff.removalIDs == ["reminder.prod"])
        #expect(diff.adds == [moved])
        #expect(diff.adds.first?.weekday == 3)
    }

    @Test func emptyToEmpty_andFullTeardown() {
        #expect(ReminderPlanner.diff(current: [], desired: []).isEmpty)
        let teardown = ReminderPlanner.diff(current: [impat, prod], desired: [])
        #expect(teardown.adds.isEmpty)
        #expect(teardown.removalIDs == ["reminder.impat", "reminder.prod"])
    }
}

// MARK: - Badge = pending + overdue

@Suite struct ReminderBadgeTests {
    private func item(_ s: TrackerSpec, archived: Bool = false,
                      logged: Bool = false) -> ReminderPlanner.BadgeItem {
        ReminderPlanner.BadgeItem(spec: s, archived: archived, logged: logged)
    }

    /// Mock-shaped set on the demo Tuesday (weekday 2): 4 unlogged dailies
    /// pending + 1 weekly (Sunday) overdue = 5; the health tracker never
    /// contributes.
    @Test func mockShape_isFive() {
        let items = [
            item(spec(id: "impat")),
            item(spec(id: "thirst", cadence: .afternoon, reminder: nil)),
            item(spec(id: "prod", cadence: .weekly, reminder: nil)),
            item(spec(id: "sleep", health: true)),
            item(spec(id: "head", reminder: nil)),
            item(spec(id: "mood", reminder: nil)),
        ]
        #expect(ReminderPlanner.badgeCount(items, todayWeekday: 2) == 5)
    }

    @Test func loggedDaily_doesNotCount() {
        #expect(ReminderPlanner.badgeCount([item(spec(), logged: true)],
                                           todayWeekday: 2) == 0)
        #expect(ReminderPlanner.badgeCount([item(spec(), logged: false)],
                                           todayWeekday: 2) == 1)
    }

    /// Weekly counts only when OVERDUE — on its due weekday (unlogged) it is
    /// due-not-overdue and contributes nothing (TodayDerivation rule); once
    /// logged this week it never counts.
    @Test func weekly_overdueOnly() {
        let weekly = item(spec(cadence: .weekly))                  // due Sunday
        #expect(ReminderPlanner.badgeCount([weekly], todayWeekday: 0) == 0)
        #expect(ReminderPlanner.badgeCount([weekly], todayWeekday: 1) == 1)
        let loggedWeekly = item(spec(cadence: .weekly), logged: true)
        #expect(ReminderPlanner.badgeCount([loggedWeekly], todayWeekday: 1) == 0)
    }

    @Test func anytimeHealthArchived_neverCount() {
        #expect(ReminderPlanner.badgeCount([
            item(spec(cadence: .anytime)),
            item(spec(health: true)),
            item(spec(), archived: true),
        ], todayWeekday: 2) == 0)
    }
}
