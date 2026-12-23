// DueStatusTests.swift — full dueStatus truth table. `today` is always
// injected.

import Testing
@testable import TrackerDomain

@Suite("dueStatus truth table")
struct DueStatusTests {
    static let sunday = 0, monday = 1, tuesday = 2, wednesday = 3, thursday = 4

    func make(_ cadence: Cadence, health: Bool = false, weeklyWeekday: Int = 0) -> TrackerSpec {
        TrackerSpec(id: "t", name: "T", emoji: "🧪", kind: .scale, cadence: cadence,
                    min: 0, max: 5, health: health, weeklyWeekday: weeklyWeekday)
    }

    @Test func test_healthNeverDue_regardlessOfEntries() {
        let t = make(.daily, health: true)
        for logged in [true, false] {
            let s = dueStatus(t, logged: logged, todayWeekday: Self.tuesday)
            #expect(s == DueState(due: false, overdue: false))
        }
        // Even a weekly health tracker never nags.
        let w = make(.weekly, health: true)
        #expect(dueStatus(w, logged: false, todayWeekday: Self.tuesday)
                == DueState(due: false, overdue: false))
    }

    @Test func test_dailyDueUntilLogged_neverOverdue() {
        let t = make(.daily)
        #expect(dueStatus(t, logged: false, todayWeekday: Self.tuesday)
                == DueState(due: true, overdue: false))
        #expect(dueStatus(t, logged: true, todayWeekday: Self.tuesday)
                == DueState(due: false, overdue: false))
    }

    @Test func test_weeklyTuesdayUnlogged_dueAndOverdue() {
        let s = dueStatus(make(.weekly), logged: false, todayWeekday: Self.tuesday)
        #expect(s.due == true)
        #expect(s.overdue == true)
        #expect(s.period == "this week")
    }

    @Test func test_weeklyOnDueWeekday_dueNotOverdue() {
        let s = dueStatus(make(.weekly), logged: false, todayWeekday: Self.sunday)
        #expect(s.due == true)
        #expect(s.overdue == false)
        #expect(s.period == "this week")
    }

    @Test func test_weeklyLoggedThisWeek_notOverdue() {
        for dow in 0...6 {
            let s = dueStatus(make(.weekly), logged: true, todayWeekday: dow)
            #expect(s.due == true)      // weekly is always "due this week"
            #expect(s.overdue == false)
        }
    }

    @Test(arguments: [Cadence.morning, .afternoon, .evening])
    func test_timeOfDayCadences_behaveAsDaily(_ cadence: Cadence) {
        let t = make(cadence)
        #expect(dueStatus(t, logged: false, todayWeekday: Self.tuesday)
                == DueState(due: true, overdue: false))
        #expect(dueStatus(t, logged: true, todayWeekday: Self.tuesday)
                == DueState(due: false, overdue: false))
    }

    @Test func test_anytimeNeverDueNeverOverdue() {
        // The prototype lacks this branch; this port adds it.
        let t = make(.anytime)
        for logged in [true, false] {
            for dow in 0...6 {
                #expect(dueStatus(t, logged: logged, todayWeekday: dow)
                        == DueState(due: false, overdue: false))
            }
        }
    }

    @Test func test_weeklyOverdueBoundary_dayAfterWeekday() {
        // On the weekday: not overdue. Weekday+1 unlogged: overdue.
        let t = make(.weekly)
        #expect(dueStatus(t, logged: false, todayWeekday: Self.sunday).overdue == false)
        #expect(dueStatus(t, logged: false, todayWeekday: Self.monday).overdue == true)
    }

    @Test func test_weeklyWeekdayParam_nonSundayDueDay() {
        // weeklyWeekday is per-tracker, defaulting Sunday; here Wednesday.
        let t = make(.weekly, weeklyWeekday: Self.wednesday)
        // On Wednesday itself: due, not overdue.
        #expect(dueStatus(t, logged: false, todayWeekday: Self.wednesday)
                == DueState(due: true, overdue: false, period: "this week"))
        // Thursday unlogged: overdue (1 day past).
        #expect(dueStatus(t, logged: false, todayWeekday: Self.thursday).overdue == true)
        // Tuesday unlogged: (2−3+7)%7 = 6 days past last Wednesday → overdue.
        #expect(dueStatus(t, logged: false, todayWeekday: Self.tuesday).overdue == true)
        // Logged: never overdue.
        #expect(dueStatus(t, logged: true, todayWeekday: Self.thursday).overdue == false)
    }

    @Test func test_weeklyDefaultWeekdayIsSunday() {
        #expect(DomainConstants.weeklyDefaultWeekday == 0)
        #expect(make(.weekly).weeklyWeekday == 0)
    }
}
