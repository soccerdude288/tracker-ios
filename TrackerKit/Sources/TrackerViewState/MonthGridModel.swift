// MonthGridModel.swift — pure month-calendar model behind
// MonthCalendarView. Sunday-first 7-column grid with leading blanks,
// no-future-dates selection, gated next-month chevron. Day comparison is by
// Y/M/D via TrackerDomain.DayKey — never timestamps. All month math is pure
// proleptic-Gregorian arithmetic: no Foundation Calendar, no Date(), fully
// deterministic.
//
// Prototype counterpart: `Calendar`.

import TrackerDomain

public struct MonthGridModel: Sendable, Equatable {
    /// One day cell; `nil` slots in `cells` are the leading blanks.
    public struct Cell: Sendable, Equatable {
        public let day: DayKey
        /// day > today → 28% opacity, not tappable.
        public let isFuture: Bool
        /// coral-filled, white 700 text.
        public let isSelected: Bool
        /// unselected today → coral-ink 700 text.
        public let isToday: Bool
        /// has an entry → dot decoration.
        public let isLogged: Bool
    }

    public static let weekdayHeaders = ["S", "M", "T", "W", "T", "F", "S"]

    private static let monthNames = [
        "January", "February", "March", "April", "May", "June", "July",
        "August", "September", "October", "November", "December",
    ]

    public let today: DayKey
    public private(set) var selection: DayKey?
    /// Days carrying entries (entry-dot decoration).
    public var loggedDays: Set<DayKey>

    /// Visible month (paged by the chevrons).
    public private(set) var year: Int
    public private(set) var month: Int   // 1…12

    /// Initial month = month of the bound selection, or today's month when
    /// nil.
    public init(selection: DayKey? = nil, today: DayKey, loggedDays: Set<DayKey> = []) {
        self.today = today
        self.selection = selection
        self.loggedDays = loggedDays
        let anchor = selection ?? today
        self.year = anchor.year
        self.month = anchor.month
    }

    // ── header ─────────────────────────────────────────────────

    /// Long-month + year, "June 2026".
    public var title: String {
        "\(Self.monthNames[month - 1]) \(year)"
    }

    /// Next chevron disabled whenever the first day of the next month is
    /// after today.
    public var canGoNext: Bool {
        !(firstOfNextMonth > today)
    }

    /// The prototype never disables the previous chevron.
    public var canGoPrev: Bool { true }

    /// Page forward one month; no-op while `canGoNext` is false.
    public mutating func goNext() {
        guard canGoNext else { return }
        (year, month) = month == 12 ? (year + 1, 1) : (year, month + 1)
    }

    /// Page back one month (never gated in the prototype).
    public mutating func goPrev() {
        (year, month) = month == 1 ? (year - 1, 12) : (year, month - 1)
    }

    private var firstOfNextMonth: DayKey {
        month == 12
            ? DayKey(year: year + 1, month: 1, day: 1)
            : DayKey(year: year, month: month + 1, day: 1)
    }

    // ── grid ───────────────────────────────────────────────────

    /// Leading blanks = weekday of the 1st (Sunday-first; June 2026 starts
    /// Monday → exactly 1 blank).
    public var leadingBlanks: Int {
        Self.weekday0(year: year, month: month, day: 1)
    }

    /// 7-column cell list: `leadingBlanks` nils, then one Cell per day of
    /// the visible month.
    public var cells: [Cell?] {
        var out: [Cell?] = Array(repeating: nil, count: leadingBlanks)
        for d in 1...Self.daysInMonth(year: year, month: month) {
            let day = DayKey(year: year, month: month, day: d)
            out.append(Cell(
                day: day,
                isFuture: day > today,
                isSelected: day == selection,   // Y/M/D equality
                isToday: day == today,
                isLogged: loggedDays.contains(day)
            ))
        }
        return out
    }

    /// Select a day; future days are rejected — the selection does not
    /// change.
    public mutating func select(_ day: DayKey) {
        guard !(day > today) else { return }
        selection = day
    }

    // ── pure Gregorian helpers ─────────────────────────────────

    public static func isLeapYear(_ y: Int) -> Bool {
        (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: 31
        case 4, 6, 9, 11: 30
        default: isLeapYear(year) ? 29 : 28
        }
    }

    /// Weekday with JS `Date.getDay()` semantics (0 = Sunday … 6 =
    /// Saturday); Sakamoto's algorithm.
    public static func weekday0(year: Int, month: Int, day: Int) -> Int {
        let t = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
        let y = month < 3 ? year - 1 : year
        return (y + y / 4 - y / 100 + y / 400 + t[month - 1] + day) % 7
    }
}
