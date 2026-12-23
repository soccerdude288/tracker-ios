// EventFormModel.swift — the pure add/edit-event form state machine. The
// SwiftUI sheet in the app target binds to this state; every transition
// (day step, quick chip, mode switch, calendar pick) is a mutating func
// testable without rendering. The view model constructs the StoredEvent
// payload from `trimmedTitle` / `emoji` / `date` / `trimmedNote`.
//
// Prototype counterpart: `EventEditor`. Defaults `{title:'',
// emoji:'💊', note:'', date:today}`; mode resets to Quick on each open
// (presentation code constructs a fresh model per open). The forward
// day-step never passes today and the calendar enforces the same rule via
// MonthGridModel (→).
//
// Day arithmetic is pure proleptic-Gregorian (DayArithmetic below — Howard
// Hinnant's civil-days algorithm), no Foundation Calendar: deterministic,
// and consistent with MonthGridModel's month tables by construction
// (round-trip pinned in tests).

import Foundation
import TrackerDomain

public struct EventFormModel: Sendable, Equatable {

    // ── catalogs (prototype constants) ───────────────────

    /// The 14 event emoji swatches (the prototype EV_EMOJIS, order
    /// preserved).
    public static let emojis = [
        "💊", "🗂️", "⚽️", "☕️", "✈️", "🏠", "💼", "🎓",
        "💔", "🩺", "🏋️", "🌡️", "🥗", "🛌",
    ]
    /// Quick chips: label + days-back offset.
    public static let quickChipLabels = ["Today", "Yesterday", "1 wk ago", "1 mo ago"]
    public static let quickChipOffsets = [0, 1, 7, 30]

    public static let titlePlaceholder = "Started morning jog, New job, Vacation…"
    public static let notePlaceholder = "Dosage, context, anything useful later…"

    /// "Quick | Calendar" date-picker mode.
    public enum DateMode: String, Sendable, Equatable {
        case quick, calendar
    }

    // ── mode ───────────────────────────────────────────────────

    /// Edit mode iff seeded from an existing event (header).
    public let isEdit: Bool
    public let today: DayKey

    // ── fields ─────────────────────────────────────────────────

    public var title: String
    public var emoji: String
    public var note: String
    public private(set) var date: DayKey
    /// Resets to .quick on each open (fresh model per presentation).
    public private(set) var mode: DateMode
    /// Calendar-mode grid; selection mirrors `date`.
    public var calendar: MonthGridModel {
        didSet {
            // MonthCalendarView mutates the bound grid directly on a day
            // tap — pull the (never-future) selection back into the form's
            // date.
            if let picked = calendar.selection, picked != date {
                date = picked
            }
        }
    }

    /// Add mode — prototype blank defaults (💊, today). The promote-a-tag
    /// "Log as event" flow prefills `title = tag label, emoji = tag emoji`
    /// via the optional parameters (the prototype onPromoteEvent);
    /// everything else keeps the add-mode defaults.
    public init(today: DayKey, prefillTitle: String = "",
                prefillEmoji: String? = nil) {
        self.isEdit = false
        self.today = today
        self.title = prefillTitle
        self.emoji = prefillEmoji ?? Self.emojis[0]
        self.note = ""
        self.date = today
        self.mode = .quick
        self.calendar = MonthGridModel(selection: today, today: today)
    }

    /// Edit mode — seeded from the event's fields; mode still opens on
    /// Quick.
    public init(editingTitle: String, emoji: String, note: String?,
                date: DayKey, today: DayKey) {
        self.isEdit = true
        self.today = today
        self.title = editingTitle
        self.emoji = emoji
        self.note = note ?? ""
        self.date = date
        self.mode = .quick
        self.calendar = MonthGridModel(selection: date, today: today)
    }

    // ── derived labels ─────────────────────────────────────────

    public var sheetTitle: String { isEdit ? "Edit event" : "Add event" }
    public var saveButtonTitle: String { isEdit ? "Save changes" : "Add event" }

    /// Save gating: trimmed title non-empty.
    public var canSave: Bool { !trimmedTitle.isEmpty }

    public var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// nil when the trimmed note is empty (store normalizes the same way).
    public var trimmedNote: String? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Days back from today (0 = today, 1 = yesterday, …).
    public var offset: Int {
        DayArithmetic.dayNumber(today) - DayArithmetic.dayNumber(date)
    }

    /// Forward chevron inert + dimmed at today.
    public var isAtToday: Bool { date == today }

    /// "June 9" — quick-mode date display (fmtDate month:'long').
    public var dateLabel: String {
        "\(DetailDerivation.monthLong[date.month - 1]) \(date.day)"
    }

    /// "Today" / "Yesterday" / "7 days ago" (caption).
    public var relativeCaption: String {
        switch offset {
        case 0: "Today"
        case 1: "Yesterday"
        default: "\(offset) days ago"
        }
    }

    /// The coral-highlighted quick chip, when the current offset matches.
    public func isQuickChipSelected(offset chipOffset: Int) -> Bool {
        offset == chipOffset
    }

    // ── transitions ────────────────────────────────────────────

    /// ← chevron: one day back (never gated).
    public mutating func stepBack() {
        setDate(DayArithmetic.addDays(date, -1))
    }

    /// → chevron: one day forward, NO-OP at today (the prototype
    /// `addDays(date,1)>TODAY ? date : addDays(date,1)`).
    public mutating func stepForward() {
        guard !isAtToday else { return }
        setDate(DayArithmetic.addDays(date, 1))
    }

    /// Quick chip: today − offset.
    public mutating func pickQuickChip(offset chipOffset: Int) {
        setDate(DayArithmetic.addDays(today, -chipOffset))
    }

    /// Quick ↔ Calendar; the chosen date is preserved and the calendar
    /// opens on its month.
    public mutating func setMode(_ newMode: DateMode) {
        guard mode != newMode else { return }
        mode = newMode
        if newMode == .calendar {
            calendar = MonthGridModel(selection: date, today: today)
        }
    }

    private mutating func setDate(_ newDate: DayKey) {
        date = newDate
        calendar = MonthGridModel(selection: newDate, today: today)
    }
}

// MARK: - Pure civil-day arithmetic

/// Proleptic-Gregorian day math over DayKey (Howard Hinnant's
/// days_from_civil / civil_from_days) — no Foundation Calendar, fully
/// deterministic. Consistent with MonthGridModel.daysInMonth/weekday0
/// (round-trip + weekday cross-checks pinned in tests).
public enum DayArithmetic {
    /// Days since 1970-01-01 (negative before).
    public static func dayNumber(_ day: DayKey) -> Int {
        let y = day.month <= 2 ? day.year - 1 : day.year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (day.month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day.day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// Inverse of `dayNumber`.
    public static func dayKey(forDayNumber z: Int) -> DayKey {
        let shifted = z + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let doe = shifted - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return DayKey(year: m <= 2 ? y + 1 : y, month: m, day: d)
    }

    public static func addDays(_ day: DayKey, _ n: Int) -> DayKey {
        dayKey(forDayNumber: dayNumber(day) + n)
    }
}
