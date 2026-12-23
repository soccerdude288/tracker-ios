// MonthGridModelTests.swift — on the pure MonthGridModel. Frozen "today" =
// 2026-06-09 (the project's canonical frozen clock).

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("MonthGridModel")
struct MonthGridModelTests {

    private let today = DayKey(year: 2026, month: 6, day: 9)

    @Test("Future day cells are flagged future and tapping them does not change the selection")
    func aCal1_noFutureDates() {
        var m = MonthGridModel(selection: DayKey(year: 2026, month: 6, day: 5), today: today)

        for cell in m.cells.compactMap(\.self) {
            #expect(cell.isFuture == (cell.day > today))
        }
        // tomorrow and beyond are future; today and before are not
        let days = m.cells.compactMap(\.self)
        #expect(days.first { $0.day.day == 10 }?.isFuture == true)
        #expect(days.first { $0.day.day == 30 }?.isFuture == true)
        #expect(days.first { $0.day.day == 9 }?.isFuture == false)

        m.select(DayKey(year: 2026, month: 6, day: 10))    // rejected
        #expect(m.selection == DayKey(year: 2026, month: 6, day: 5))

        m.select(today)                                    // today is selectable
        #expect(m.selection == today)
        m.select(DayKey(year: 2026, month: 6, day: 1))     // past is selectable
        #expect(m.selection == DayKey(year: 2026, month: 6, day: 1))
    }

    @Test("Next chevron disabled when first of next month is after today; goNext is a no-op; prev never gated")
    func aCal2_nextChevronRule() {
        var m = MonthGridModel(today: today)               // viewing June 2026
        #expect(!m.canGoNext)                              // 2026-07-01 > 2026-06-09
        m.goNext()
        #expect((m.year, m.month) == (2026, 6))            // no-op

        m.goPrev()                                         // May 2026
        #expect((m.year, m.month) == (2026, 5))
        #expect(m.canGoNext)                               // 2026-06-01 ≤ today
        m.goNext()
        #expect((m.year, m.month) == (2026, 6))

        // prev is never disabled, across the year boundary too
        var back = MonthGridModel(today: today)
        #expect(back.canGoPrev)
        for _ in 0..<6 { back.goPrev() }
        #expect((back.year, back.month) == (2025, 12))

        // december → january wrap going forward
        var dec = MonthGridModel(selection: DayKey(year: 2025, month: 12, day: 15), today: today)
        #expect(dec.canGoNext)
        dec.goNext()
        #expect((dec.year, dec.month) == (2026, 1))
    }

    @Test("Cell flags drive selected (coral fill) vs today (coral-ink text) vs plain past styling")
    func aCal3_cellFlags() {
        let m = MonthGridModel(selection: DayKey(year: 2026, month: 6, day: 5), today: today)
        let days = m.cells.compactMap(\.self)

        let selected = days.first { $0.day.day == 5 }!
        #expect(selected.isSelected && !selected.isToday)

        let todayCell = days.first { $0.day.day == 9 }!
        #expect(todayCell.isToday && !todayCell.isSelected)

        let plain = days.first { $0.day.day == 3 }!
        #expect(!plain.isSelected && !plain.isToday && !plain.isFuture)

        // exactly one selected, one today
        #expect(days.filter(\.isSelected).count == 1)
        #expect(days.filter(\.isToday).count == 1)
    }

    @Test("Selection comparison is by calendar day (Y/M/D), not timestamp")
    func aCal4_dayEquality() {
        // DayKey carries no time-of-day at all; equal Y/M/D keys are equal.
        var m = MonthGridModel(today: today)
        m.select(DayKey(year: 2026, month: 6, day: 9))
        let days = m.cells.compactMap(\.self)
        #expect(days.first { $0.day.day == 9 }?.isSelected == true)
        // a different day with same day-of-month in another month is not selected
        m.goPrev()
        let mayDays = m.cells.compactMap(\.self)
        #expect(mayDays.first { $0.day.day == 9 }?.isSelected == false)
    }

    @Test("Initial month follows the bound selection (or today when nil); title is long-month + year")
    func aCal5_initialMonthAndTitle() {
        let fromSelection = MonthGridModel(
            selection: DayKey(year: 2026, month: 3, day: 14), today: today)
        #expect((fromSelection.year, fromSelection.month) == (2026, 3))
        #expect(fromSelection.title == "March 2026")

        let fromToday = MonthGridModel(selection: nil, today: today)
        #expect((fromToday.year, fromToday.month) == (2026, 6))
        #expect(fromToday.title == "June 2026")
    }

    @Test("June 2026 (starts Monday) has exactly 1 leading blank and 30 day cells")
    func aCal6_june2026Grid() {
        let m = MonthGridModel(today: today)
        #expect(m.leadingBlanks == 1)
        #expect(m.cells.count == 31)                       // 1 blank + 30 days
        #expect(m.cells[0] == nil)
        #expect(m.cells.compactMap(\.self).count == 30)
        #expect(m.cells.compactMap(\.self).map(\.day.day) == Array(1...30))
        #expect(MonthGridModel.weekdayHeaders == ["S", "M", "T", "W", "T", "F", "S"])
    }

    @Test("gregorian helpers: leap years and month lengths")
    func gregorianHelpers() {
        #expect(MonthGridModel.daysInMonth(year: 2024, month: 2) == 29)
        #expect(MonthGridModel.daysInMonth(year: 2026, month: 2) == 28)
        #expect(MonthGridModel.daysInMonth(year: 2000, month: 2) == 29)  // %400
        #expect(MonthGridModel.daysInMonth(year: 1900, month: 2) == 28)  // %100
        #expect(MonthGridModel.weekday0(year: 2026, month: 6, day: 1) == 1)  // Monday
        #expect(MonthGridModel.weekday0(year: 2026, month: 6, day: 9) == 2)  // Tuesday
        #expect(MonthGridModel.weekday0(year: 2026, month: 11, day: 1) == 0) // Sunday
    }

    @Test("logged days decorate their cells with the entry dot")
    func loggedDots() {
        let logged: Set<DayKey> = [
            DayKey(year: 2026, month: 6, day: 2),
            DayKey(year: 2026, month: 6, day: 8),
        ]
        let m = MonthGridModel(today: today, loggedDays: logged)
        let days = m.cells.compactMap(\.self)
        #expect(days.filter(\.isLogged).map(\.day.day) == [2, 8])
    }
}
