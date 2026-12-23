// DateProviding.swift — the injected clock. Every screen/store consumer
// reads time through this protocol. The LIVE implementation below is the
// ONLY place in the app target that touches Date()/Calendar.current —
// everything else receives the provider.

import Foundation
import TrackerDomain

/// Injected clock: wall-clock `now()` plus the calendar that buckets it
/// into the local `DayKey` "today".
protocol DateProviding: Sendable {
    func now() -> Date
    var calendar: Calendar { get }
}

extension DateProviding {
    /// The local calendar day for `now()` — the app's single "today".
    func today() -> DayKey { DayKey(now(), calendar: calendar) }
}

/// The real clock. THE only Date()/Calendar.current call sites in the app.
struct LiveDateProvider: DateProviding {
    let calendar = Calendar.current
    func now() -> Date { Date() }
}

/// Frozen clock for `--uitest-today=YYYY-MM-DD`: pinned at 14:00 LOCAL on
/// the given day — inside the "afternoon" greeting band, never on the
/// 12:00/18:00 boundary.
struct FrozenDateProvider: DateProviding {
    let fixedNow: Date
    let calendar: Calendar

    /// 14:00 local on `day` in `calendar`.
    init(day: DayKey, calendar: Calendar) {
        self.calendar = calendar
        self.fixedNow = calendar.date(from: DateComponents(
            year: day.year, month: day.month, day: day.day, hour: 14
        ))!
    }

    func now() -> Date { fixedNow }
}
