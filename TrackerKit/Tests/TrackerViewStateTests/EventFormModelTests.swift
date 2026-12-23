// EventFormModelTests.swift — hand-built coverage for the add/edit event
// form: save gating, forward-step block at today, quick chips, mode switch
// preserving the date, edit seeding, and the DayArithmetic civil-day math
// the steppers/offset depend on (cross-checked against MonthGridModel's
// weekday/month tables).

import Foundation
import Testing
import TrackerDomain
@testable import TrackerViewState

/// The frozen UI-test today.
private let today = DayKey(year: 2026, month: 6, day: 9)

@Suite("EventFormModel")
struct EventFormModelTests {

    @Test("blank defaults: 💊, today, quick mode (prototype EventEditor)")
    func blankDefaults() {
        let form = EventFormModel(today: today)
        #expect(!form.isEdit)
        #expect(form.title.isEmpty)
        #expect(form.emoji == "💊")
        #expect(form.note.isEmpty)
        #expect(form.date == today)
        #expect(form.mode == .quick)
        #expect(form.sheetTitle == "Add event")
        #expect(form.saveButtonTitle == "Add event")
        #expect(EventFormModel.emojis.count == 14)
    }

    @Test("Save disabled for blank/whitespace titles, enabled otherwise")
    func saveGating() {
        var form = EventFormModel(today: today)
        #expect(!form.canSave)
        form.title = "   \n"
        #expect(!form.canSave)
        form.title = "  Started journaling  "
        #expect(form.canSave)
        #expect(form.trimmedTitle == "Started journaling")
    }

    @Test("Forward chevron inert at today; back-then-forward returns exactly to today")
    func forwardStepBlock() {
        var form = EventFormModel(today: today)
        #expect(form.isAtToday)
        form.stepForward()                       // no-op
        #expect(form.date == today)
        form.stepBack()
        #expect(form.date == DayKey(year: 2026, month: 6, day: 8))
        #expect(!form.isAtToday)
        #expect(form.relativeCaption == "Yesterday")
        form.stepForward()
        #expect(form.date == today)
        #expect(form.relativeCaption == "Today")
    }

    @Test("'1 wk ago' chip → today−7, chip highlighted, caption '7 days ago'")
    func quickChips() {
        var form = EventFormModel(today: today)
        #expect(form.isQuickChipSelected(offset: 0))
        form.pickQuickChip(offset: 7)
        #expect(form.date == DayKey(year: 2026, month: 6, day: 2))
        #expect(form.offset == 7)
        #expect(form.isQuickChipSelected(offset: 7))
        #expect(!form.isQuickChipSelected(offset: 0))
        #expect(form.relativeCaption == "7 days ago")
        // "1 mo ago" crosses the month boundary: Jun 9 − 30 = May 10
        form.pickQuickChip(offset: 30)
        #expect(form.date == DayKey(year: 2026, month: 5, day: 10))
        #expect(form.dateLabel == "May 10")
        #expect(EventFormModel.quickChipOffsets == [0, 1, 7, 30])
        #expect(EventFormModel.quickChipLabels ==
                ["Today", "Yesterday", "1 wk ago", "1 mo ago"])
    }

    @Test("Switching to Calendar preserves the date; grid mirrors it")
    func modeSwitch() {
        var form = EventFormModel(today: today)
        form.pickQuickChip(offset: 7)
        form.setMode(.calendar)
        #expect(form.mode == .calendar)
        #expect(form.date == DayKey(year: 2026, month: 6, day: 2))
        #expect(form.calendar.selection == form.date)
        #expect(form.calendar.today == today)    // Gate via the grid
        form.setMode(.quick)
        #expect(form.date == DayKey(year: 2026, month: 6, day: 2))
    }

    @Test("calendar pick flows back into the form's date (grid didSet)")
    func calendarPick() {
        var form = EventFormModel(today: today)
        form.setMode(.calendar)
        var grid = form.calendar
        grid.select(DayKey(year: 2026, month: 6, day: 5))
        form.calendar = grid                     // the view's binding setter
        #expect(form.date == DayKey(year: 2026, month: 6, day: 5))
        #expect(form.offset == 4)
    }

    @Test("edit mode seeds title/emoji/note/date; mode resets to quick")
    func editSeeding() {
        let form = EventFormModel(editingTitle: "Cut caffeine", emoji: "☕️",
                                  note: "No coffee after noon.",
                                  date: DayKey(year: 2026, month: 5, day: 18),
                                  today: today)
        #expect(form.isEdit)
        #expect(form.title == "Cut caffeine")
        #expect(form.emoji == "☕️")
        #expect(form.note == "No coffee after noon.")
        #expect(form.date == DayKey(year: 2026, month: 5, day: 18))
        #expect(form.mode == .quick)
        #expect(form.sheetTitle == "Edit event")
        #expect(form.saveButtonTitle == "Save changes")
        #expect(form.dateLabel == "May 18")
        #expect(form.offset == 22)
        #expect(form.relativeCaption == "22 days ago")
    }

    @Test("trimmedNote: empty/whitespace → nil (store normalization parity)")
    func trimmedNote() {
        var form = EventFormModel(today: today)
        #expect(form.trimmedNote == nil)
        form.note = "  \n "
        #expect(form.trimmedNote == nil)
        form.note = " after lunch "
        #expect(form.trimmedNote == "after lunch")
    }

    // ── promote-a-tag prefill (prototype onPromoteEvent) ──

    @Test("promotion prefill: title/emoji set, add-mode defaults otherwise")
    func promotionPrefill() {
        let form = EventFormModel(today: today, prefillTitle: "Caffeine",
                                  prefillEmoji: "☕️")
        #expect(!form.isEdit)                       // ADD mode
        #expect(form.sheetTitle == "Add event")
        #expect(form.saveButtonTitle == "Add event")
        #expect(form.title == "Caffeine")
        #expect(form.emoji == "☕️")
        #expect(form.note == "")
        #expect(form.date == today)                 // defaults to today
        #expect(form.mode == .quick)
        #expect(form.canSave)                       // title prefilled
    }
}

@Suite("DayArithmetic (civil-day math)")
struct DayArithmeticTests {

    @Test("demo frame: START 2026-01-06 → TODAY 2026-06-09 is 154 days")
    func demoFrame() {
        let start = DayKey(year: 2026, month: 1, day: 6)
        #expect(DayArithmetic.dayNumber(today) - DayArithmetic.dayNumber(start) == 154)
        #expect(DayArithmetic.addDays(start, 154) == today)
        // demo event offsets 12/56/95/132 land on the dates
        #expect(DayArithmetic.addDays(start, 12) == DayKey(year: 2026, month: 1, day: 18))
        #expect(DayArithmetic.addDays(start, 56) == DayKey(year: 2026, month: 3, day: 3))
        #expect(DayArithmetic.addDays(start, 95) == DayKey(year: 2026, month: 4, day: 11))
        #expect(DayArithmetic.addDays(start, 132) == DayKey(year: 2026, month: 5, day: 18))
    }

    @Test("round-trip + boundary crossings (month/year/leap)")
    func roundTrips() {
        let cases = [
            DayKey(year: 2026, month: 1, day: 1),
            DayKey(year: 2025, month: 12, day: 31),
            DayKey(year: 2024, month: 2, day: 29),   // leap day
            DayKey(year: 2026, month: 3, day: 1),
            DayKey(year: 1970, month: 1, day: 1),
        ]
        for day in cases {
            #expect(DayArithmetic.dayKey(forDayNumber: DayArithmetic.dayNumber(day)) == day)
        }
        #expect(DayArithmetic.dayNumber(DayKey(year: 1970, month: 1, day: 1)) == 0)
        #expect(DayArithmetic.addDays(DayKey(year: 2026, month: 1, day: 1), -1)
                == DayKey(year: 2025, month: 12, day: 31))
        #expect(DayArithmetic.addDays(DayKey(year: 2024, month: 2, day: 28), 1)
                == DayKey(year: 2024, month: 2, day: 29))
        #expect(DayArithmetic.addDays(DayKey(year: 2025, month: 2, day: 28), 1)
                == DayKey(year: 2025, month: 3, day: 1))
    }

    @Test("weekday consistency with MonthGridModel (1970-01-01 was Thursday)")
    func weekdayConsistency() {
        for offset in stride(from: 0, through: 154, by: 11) {
            let day = DayArithmetic.addDays(DayKey(year: 2026, month: 1, day: 6), offset)
            let viaNumber = ((DayArithmetic.dayNumber(day) + 4) % 7 + 7) % 7
            let viaSakamoto = MonthGridModel.weekday0(year: day.year,
                                                      month: day.month, day: day.day)
            #expect(viaNumber == viaSakamoto, "\(day)")
        }
    }
}
