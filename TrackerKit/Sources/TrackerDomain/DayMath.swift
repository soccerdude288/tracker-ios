// DayMath.swift — Calendar-based day-bucket math + DayKey. Production rule:
// NEVER use millisecond arithmetic across DST boundaries — all math goes
// through an injected Calendar. No Date()/Calendar.current here.

import Foundation

/// A local calendar day (Y/M/D), the unit of logging. Comparison is by
/// (year, month, day) — never by timestamp.
public struct DayKey: Sendable, Hashable, Comparable, Codable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Bucket a Date into its local day in the given calendar.
    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    /// The start-of-day Date for this key in the given calendar.
    public func date(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public static func < (a: DayKey, b: DayKey) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// Calendar-based day-index math. The Int day-index abstraction (whole local
/// days since an epoch) is preserved because the stats engine and all golden
/// vectors operate on day indices.
public enum DayMath {
    /// Whole local days from `epoch` to `date` (DST-safe; replaces the
    /// prototype's `dayOffset` ms arithmetic).
    public static func dayIndex(of date: Date, since epoch: Date, calendar: Calendar) -> Int {
        calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: epoch),
            to: calendar.startOfDay(for: date)
        ).day!
    }

    /// The start-of-day Date for day index `index` relative to `epoch`
    /// (DST-safe; replaces the prototype's `addDays`).
    public static func date(forDayIndex index: Int, since epoch: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: index, to: calendar.startOfDay(for: epoch))!
    }

    /// Weekday with JS `Date.getDay()` semantics: Sunday = 0 … Saturday = 6.
    /// (Swift's `.weekday` component is 1…7 with Sunday = 1; golden vectors
    /// use the 0-based convention.)
    public static func weekday0(of date: Date, calendar: Calendar) -> Int {
        calendar.component(.weekday, from: date) - 1
    }
}
