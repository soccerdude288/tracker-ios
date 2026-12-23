// TodayDerivation.swift — the pure Today-tab derivation. Input is
// DomainSnapshot-shaped value data (one TodayTrackerData per active tracker,
// entries ascending by day) plus the injected today/hour; output is
// everything the screen renders: greeting, date header, completion ring, the
// four ordered sections with per-card view state, and the insight-teaser
// visibility.
//
// Grouping:
//   health        → Synced from Health      (never To log/Logged)
//   !weekly !health = dueDaily              (the ring denominator)
//     unlogged    → To log
//     logged      → Logged today
//   weekly        → Needs attention iff overdue (never the ring)
//
// "Logged" means a USER-LOGGED entry: an entry whose data arrived without
// the user logging it (HealthKit write-through `source: .health`, and the
// mock fixture's pre-filled current-period rows — see StoreSeeder note)
// never satisfies a check-in. This extends the health-tracker rule
// to every auto-filled entry and is what reconciles the seeded mock
// store (which carries demo series rows ON today, d=154) with the
// prototype's session `todayLog = {}` Today state: untouched mock ⇒ ring
// 0/4, To log · 4, Productivity overdue.

import Foundation
import TrackerDomain

// MARK: - Input (DomainSnapshot-shaped value data)

/// One entry, reduced to what Today needs. `userLogged == false` marks
/// auto-filled rows (entry source `.health`). Codable: the widget snapshot
/// JSON serializes exactly this derive input so the extension runs the SAME
/// TodayDerivation the app does.
public struct TodayEntryData: Sendable, Equatable, Codable {
    public var day: DayKey
    public var value: EntryValue
    public var userLogged: Bool

    public init(day: DayKey, value: EntryValue, userLogged: Bool = true) {
        self.day = day
        self.value = value
        self.userLogged = userLogged
    }
}

/// One active tracker + its entries (ascending by day). `axKey` is the
/// stable accessibility itemId: the prototype string id for mock trackers,
/// the UUID string for user-created ones; defaults to `spec.id`. Codable
/// since (widget snapshot JSON — see TodayEntryData).
public struct TodayTrackerData: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var spec: TrackerSpec
    public var axKey: String
    public var entries: [TodayEntryData]

    public init(id: UUID = UUID(), spec: TrackerSpec, axKey: String? = nil,
                entries: [TodayEntryData] = []) {
        self.id = id
        self.spec = spec
        self.axKey = axKey ?? spec.id
        self.entries = entries
    }
}

// MARK: - Output

/// Per-row view state (row anatomies).
public struct TodayCard: Sendable, Equatable, Identifiable {
    /// Store identity — the upsert target for the log sheet.
    public let id: UUID
    /// Accessibility itemId (`today.pending.<axKey>` etc.).
    public let axKey: String
    public let spec: TrackerSpec
    /// Cue (To log), "This week's check-in · due Sunday" (attention),
    /// or "Auto-filled · no logging needed" (health).
    public let subtitle: String
    /// Logged-today value label / latest health value ("—" when no sample).
    public let valueLabel: String?
    /// Today's user-logged value — pre-selects the log sheet on re-log; nil
    /// on a fresh log.
    public let prefillValue: EntryValue?
    /// Amber styling for Needs attention rows.
    public let isAmber: Bool

    public init(id: UUID, axKey: String, spec: TrackerSpec, subtitle: String,
                valueLabel: String? = nil, prefillValue: EntryValue? = nil,
                isAmber: Bool = false) {
        self.id = id
        self.axKey = axKey
        self.spec = spec
        self.subtitle = subtitle
        self.valueLabel = valueLabel
        self.prefillValue = prefillValue
        self.isAmber = isAmber
    }
}

public enum TodaySectionKind: String, Sendable {
    case attention, pending, done, health
}

/// A rendered section — only non-empty sections are emitted.
public struct TodaySection: Sendable, Equatable {
    public let kind: TodaySectionKind
    /// "Needs attention" / "To log · 4" / "Logged today" / "Synced from
    /// Health" — the view uppercases (SectionLabel) and decorates (badge/❤️).
    public let title: String
    /// Amber count badge (attention section only).
    public let badgeCount: Int?
    public let cards: [TodayCard]

    public init(kind: TodaySectionKind, title: String, badgeCount: Int? = nil,
                cards: [TodayCard]) {
        self.kind = kind
        self.title = title
        self.badgeCount = badgeCount
        self.cards = cards
    }
}

/// Everything the Today screen renders.
public struct TodayState: Sendable, Equatable {
    /// "Good morning" / "Good afternoon" / "Good evening".
    public let greeting: String
    /// "{Weekday, Month D}" — "Tuesday, June 9" (view uppercases).
    public let dateHeader: String
    public let ring: RingModel
    public let needsAttention: [TodayCard]
    public let toLog: [TodayCard]
    public let loggedToday: [TodayCard]
    public let syncedFromHealth: [TodayCard]
    /// Ordered, non-empty only: attention → pending → done → health.
    public let sections: [TodaySection]
    /// Teaser body line; nil hides the card entirely.
    public let teaserLine: String?
    /// No section has anything to show (e.g. the `empty` seed).
    public var isEmpty: Bool { sections.isEmpty }
}

// MARK: - Derivation

public enum TodayDerivation {
    public static let attentionTitle = "Needs attention"
    public static let loggedTodayTitle = "Logged today"
    public static let healthTitle = "Synced from Health"
    public static let healthCaption = "Auto-filled · no logging needed"
    public static let teaserTitle = "New correlation found"

    static let weekdayNames = [
        "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday",
        "Saturday",
    ]
    static let monthNames = [
        "January", "February", "March", "April", "May", "June", "July",
        "August", "September", "October", "November", "December",
    ]

    /// The whole screen from snapshot-shaped values (pure; injected clock).
    public static func derive(trackers: [TodayTrackerData], today: DayKey,
                              hour: Int, teaserLine: String? = nil) -> TodayState {
        let todayWeekday = MonthGridModel.weekday0(
            year: today.year, month: today.month, day: today.day)

        var attention: [TodayCard] = []
        var pending: [TodayCard] = []
        var done: [TodayCard] = []
        var health: [TodayCard] = []
        var dueDailyCount = 0

        for t in trackers {
            if t.spec.health {
                // Health row: latest synced value, "—" when no sample;
                // never To log/Logged today.
                health.append(TodayCard(
                    id: t.id, axKey: t.axKey, spec: t.spec,
                    subtitle: healthCaption,
                    valueLabel: valLabel(t.spec, t.entries.last?.value)
                ))
                continue
            }

            let todayEntry = t.entries.last { $0.day == today && $0.userLogged }

            if t.spec.cadence == .weekly {
                // Weekly is never in To log and never in the ring; it
                // surfaces only as overdue (on the due day itself it is
                // due-not-overdue and appears nowhere — the gap).
                let logged = hasUserEntryThisWeek(t, today: today,
                                                  todayWeekday: todayWeekday)
                if dueStatus(t.spec, logged: logged, todayWeekday: todayWeekday).overdue {
                    attention.append(TodayCard(
                        id: t.id, axKey: t.axKey, spec: t.spec,
                        subtitle: "This week's check-in · due "
                            + Self.weekdayNames[t.spec.weeklyWeekday],
                        prefillValue: todayEntry?.value,
                        isAmber: true
                    ))
                }
                continue
            }

            // dueDaily: everything non-weekly, non-health — the ring
            // denominator.
            dueDailyCount += 1
            if let entry = todayEntry {
                done.append(TodayCard(
                    id: t.id, axKey: t.axKey, spec: t.spec,
                    subtitle: cueFor(t.spec.cadence),
                    valueLabel: valLabel(t.spec, entry.value),
                    prefillValue: entry.value
                ))
            } else {
                pending.append(TodayCard(
                    id: t.id, axKey: t.axKey, spec: t.spec,
                    subtitle: cueFor(t.spec.cadence)
                ))
            }
        }

        var sections: [TodaySection] = []
        if !attention.isEmpty {
            sections.append(TodaySection(kind: .attention, title: attentionTitle,
                                         badgeCount: attention.count,
                                         cards: attention))
        }
        if !pending.isEmpty {
            sections.append(TodaySection(kind: .pending,
                                         title: "To log · \(pending.count)",
                                         cards: pending))
        }
        if !done.isEmpty {
            sections.append(TodaySection(kind: .done, title: loggedTodayTitle,
                                         cards: done))
        }
        if !health.isEmpty {
            sections.append(TodaySection(kind: .health, title: healthTitle,
                                         cards: health))
        }

        return TodayState(
            greeting: greeting(forHour: hour),
            dateHeader: dateHeader(for: today),
            ring: RingModel(done: done.count, total: dueDailyCount),
            needsAttention: attention,
            toLog: pending,
            loggedToday: done,
            syncedFromHealth: health,
            sections: sections,
            teaserLine: teaserLine
        )
    }

    /// "{Weekday, Month D}" — fmtDate(TODAY, {weekday:'long', month:'long',
    /// day:'numeric'}): "Tuesday, June 9". Pure proleptic-Gregorian math,
    /// fixed English names (the prototype's en-US strings), no Foundation
    /// Calendar/locale.
    public static func dateHeader(for day: DayKey) -> String {
        let weekday = MonthGridModel.weekday0(year: day.year, month: day.month,
                                              day: day.day)
        return "\(weekdayNames[weekday]), \(monthNames[day.month - 1]) \(day.day)"
    }

    /// Any user-logged entry since the start of the current week — the most
    /// recent `weeklyWeekday` on-or-before today ("any entry since the start
    /// of the current week (Sunday)").
    static func hasUserEntryThisWeek(_ t: TodayTrackerData, today: DayKey,
                                     todayWeekday: Int) -> Bool {
        let daysSinceDueWeekday = (todayWeekday - t.spec.weeklyWeekday + 7) % 7
        let weekStart = addDays(today, -daysSinceDueWeekday)
        return t.entries.contains {
            $0.userLogged && $0.day >= weekStart && $0.day <= today
        }
    }

    /// Pure DayKey day-shift (small deltas; proleptic-Gregorian rollover).
    /// Public: WidgetSnapshotBuilder (TrackerSnapshot) uses it to trim
    /// snapshot entries to the recent window.
    public static func addDays(_ day: DayKey, _ delta: Int) -> DayKey {
        var (y, m, d) = (day.year, day.month, day.day)
        var remaining = delta
        while remaining < 0 {
            d -= 1
            if d < 1 {
                m -= 1
                if m < 1 { m = 12; y -= 1 }
                d = MonthGridModel.daysInMonth(year: y, month: m)
            }
            remaining += 1
        }
        while remaining > 0 {
            d += 1
            if d > MonthGridModel.daysInMonth(year: y, month: m) {
                d = 1
                m += 1
                if m > 12 { m = 1; y += 1 }
            }
            remaining -= 1
        }
        return DayKey(year: y, month: m, day: d)
    }
}
