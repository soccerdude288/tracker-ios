// EventsDerivation.swift — the pure Events-tab derivations. Input is
// snapshot-shaped value data (one item per event, archived flagged); output
// is everything the timeline and the event-detail sheet render: rows sorted
// date DESCENDING (newest on top), the "MMM d" date label, the optional
// note line (nil renders nothing), the detail's full date label and exact
// delete-confirm copy, plus the engine-backed impact-card payload
// (EventImpactCardData — values computed upstream by EventsInputBuilder in
// TrackerSnapshot because TrackerViewState must not depend on TrackerStats,
// mirroring the linksCount placement).
//
// Prototype counterpart: `ScreenEvents` / `EventDetail`;
// date formatting = fmtDate en-US (pure tables, no Foundation Calendar).

import Foundation
import TrackerDomain

// MARK: - Input (DomainSnapshot-shaped value data)

/// One event as the Events tab sees it; archived included so the derivation
/// owns the exclusion rule (archive semantics).
public struct EventListItemData: Sendable, Equatable, Identifiable {
    public let id: UUID
    /// Stable accessibility itemId: prototype string id ("ev_jog") for mock
    /// events, the UUID string for user-created ones.
    public var axKey: String
    public var title: String
    public var emoji: String
    public var day: DayKey
    public var note: String?
    public var isArchived: Bool

    public init(id: UUID = UUID(), axKey: String? = nil, title: String,
                emoji: String, day: DayKey, note: String? = nil,
                isArchived: Bool = false) {
        self.id = id
        self.axKey = axKey ?? id.uuidString
        self.title = title
        self.emoji = emoji
        self.day = day
        self.note = note
        self.isArchived = isArchived
    }
}

// MARK: - Output

/// One timeline node+card (anatomy) — also the detail sheet's header
/// payload and the edit form's seed.
public struct EventListRow: Sendable, Equatable, Identifiable {
    /// Store identity — detail/edit/archive/delete target.
    public let id: UUID
    /// Accessibility itemId (`events.row.<axKey>`).
    public let axKey: String
    public let title: String
    public let emoji: String
    public let day: DayKey
    /// `"MMM d"` — "May 18" (prototype fmtDate month:'short' day:'numeric').
    public let dateLabel: String
    /// nil when the event has no note → the card omits the line.
    public let note: String?
    /// `"{Weekday, Month d, yyyy}"` — "Monday, May 18, 2026".
    public let fullDateLabel: String
    /// Inline delete-confirm copy (exact).
    public let deleteConfirmText: String

    public init(id: UUID, axKey: String, title: String, emoji: String,
                day: DayKey, dateLabel: String, note: String?,
                fullDateLabel: String, deleteConfirmText: String) {
        self.id = id
        self.axKey = axKey
        self.title = title
        self.emoji = emoji
        self.day = day
        self.dateLabel = dateLabel
        self.note = note
        self.fullDateLabel = fullDateLabel
        self.deleteConfirmText = deleteConfirmText
    }
}

/// Everything the Events timeline renders.
public struct EventsListState: Sendable, Equatable {
    /// Active events only, sorted by date DESCENDING.
    public let rows: [EventListRow]
    /// Zero active events → the empty placeholder (port addition).
    public var isEmpty: Bool { rows.isEmpty }

    public init(rows: [EventListRow]) {
        self.rows = rows
    }
}

// MARK: - Derivation

public enum EventsListDerivation {
    /// Empty-state copy (port addition — the prototype ships seeded events
    /// and has no designed empty state).
    public static let emptyTitle = "No events yet"
    public static let emptyMessage = "Add your first event to cross-reference life moments against your trends."

    /// The whole timeline from snapshot-shaped values (pure). Sort is date
    /// descending with input order as the tie-break — the JS
    /// `sort((a,b)=>b.date-a.date)` is stable, Swift's is not.
    public static func derive(events: [EventListItemData]) -> EventsListState {
        let rows = events.enumerated()
            .filter { !$0.element.isArchived }
            .sorted { a, b in
                if a.element.day != b.element.day {
                    return a.element.day > b.element.day
                }
                return a.offset < b.offset                          // stable
            }
            .map { row($0.element) }
        return EventsListState(rows: rows)
    }

    static func row(_ event: EventListItemData) -> EventListRow {
        EventListRow(
            id: event.id,
            axKey: event.axKey,
            title: event.title,
            emoji: event.emoji,
            day: event.day,
            dateLabel: shortDateLabel(event.day),
            note: (event.note?.isEmpty ?? true) ? nil : event.note,
            fullDateLabel: fullDateLabel(event.day),
            deleteConfirmText:
                "Delete “\(event.title)”? This can’t be undone."
        )
    }

    // ── pure date formatting (prototype fmtDate, en-US) ────────

    /// "May 18" — timeline card date (month:'short', day:'numeric').
    public static func shortDateLabel(_ day: DayKey) -> String {
        "\(DetailDerivation.monthShort[day.month - 1]) \(day.day)"
    }

    /// "Monday, May 18, 2026" — detail header date.
    public static func fullDateLabel(_ day: DayKey) -> String {
        let w = MonthGridModel.weekday0(year: day.year, month: day.month,
                                        day: day.day)
        return "\(DetailDerivation.weekdayLong[w]), "
            + "\(DetailDerivation.monthLong[day.month - 1]) \(day.day), "
            + "\(day.year)"
    }
}

// MARK: - Event-impact card payload

/// One event-impact card: tracker identity + delta direction + confidence,
/// plus the full expandable detail (prototype EventImpactCard — shared by
/// the Insights "Event impact" section AND the event detail's "What changed
/// around this"). VALUES come from the stats engine via EventsInputBuilder /
/// InsightsCardsBuilder (TrackerSnapshot) — this type only owns the pure
/// label derivations.
public struct EventImpactCardData: Sendable, Equatable, Identifiable {
    /// `eventdetail.impact.<trackerAXKey>` /
    /// `insights.impact.<eventAXKey>.<trackerAXKey>` itemIds.
    public let trackerAXKey: String
    /// itemId of the source event ("" when built with the short init).
    public let eventAXKey: String
    public let trackerEmoji: String
    public let trackerName: String
    /// Tracker color css value ("var(--teal)" / "oklch(…)") for the tile.
    public let trackerColorCSS: String
    /// Event emoji badged on the tile corner ("" hides the badge).
    public let eventEmoji: String
    /// delta > 0 → "rose", coral ↑; else "fell", good ↓ (prototype).
    public let isUp: Bool
    /// "Sleep rose after “Cut caffeine”" (prototype EventImpactCard title).
    public let headline: String
    /// "↑23%" / "↓8%" — |round(delta·100)| with the direction arrow.
    public let deltaLabel: String
    /// "Likely · 94% conf." (the single-line conf rendering).
    public let confidenceLabel: String
    /// SigPill split parts: chip text + grey conf text.
    public let sigText: String
    public let confText: String
    /// Expanded detail; nil when built with the short init.
    public let expanded: Expanded?

    /// The expandable body: before/after bars + StatGrid + footnote.
    public struct Expanded: Sendable, Equatable {
        /// `"{wkLabel(W)} before"` / `"{wkLabel(W)} after"`.
        public let beforeLabel: String
        public let afterLabel: String
        /// `fmtAvg(t, rawBefore/rawAfter)` under the bars.
        public let beforeValue: String
        public let afterValue: String
        /// Normalized window means — bar fill fractions (min 4% at render).
        public let beforeFrac: Double?
        public let afterFrac: Double?
        /// StatGrid: Effect (Cohen's-d label) / p-value / Samples.
        public let effectText: String
        public let pText: String
        public let samplesText: String
        /// Methodology footnote.
        public let footnote: String

        public init(beforeLabel: String, afterLabel: String,
                    beforeValue: String, afterValue: String,
                    beforeFrac: Double?, afterFrac: Double?,
                    effectText: String, pText: String, samplesText: String,
                    footnote: String) {
            self.beforeLabel = beforeLabel
            self.afterLabel = afterLabel
            self.beforeValue = beforeValue
            self.afterValue = afterValue
            self.beforeFrac = beforeFrac
            self.afterFrac = afterFrac
            self.effectText = effectText
            self.pText = pText
            self.samplesText = samplesText
            self.footnote = footnote
        }
    }

    public var id: String {
        eventAXKey.isEmpty ? trackerAXKey : "\(eventAXKey).\(trackerAXKey)"
    }

    /// Short init (header-row strings only; expanded = nil).
    public init(trackerAXKey: String, trackerEmoji: String,
                trackerName: String, trackerColorCSS: String,
                eventTitle: String, delta: Double, conf: Int,
                sigLabel: String) {
        self.trackerAXKey = trackerAXKey
        self.eventAXKey = ""
        self.trackerEmoji = trackerEmoji
        self.trackerName = trackerName
        self.trackerColorCSS = trackerColorCSS
        self.eventEmoji = ""
        let up = delta > 0
        self.isUp = up
        self.headline = "\(trackerName) \(up ? "rose" : "fell") after “\(eventTitle)”"
        self.deltaLabel = InsightFormat.deltaLabel(delta)
        self.confidenceLabel = "\(sigLabel) · \(conf)% conf."
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."
        self.expanded = nil
    }

    /// Full init — every engine field of one `eventImpact` result; the bar
    /// fractions are `normVal(spec, raw window mean)`.
    public init(spec: TrackerSpec, trackerAXKey: String, eventAXKey: String,
                eventTitle: String, eventEmoji: String, eventNote: String?,
                delta: Double, conf: Int, sigLabel: String,
                p: Double, effectLabel: String, W: Int, lag: Int,
                nB: Int, nA: Int, rawBefore: Double?, rawAfter: Double?) {
        self.trackerAXKey = trackerAXKey
        self.eventAXKey = eventAXKey
        self.trackerEmoji = spec.emoji
        self.trackerName = spec.name
        self.trackerColorCSS = spec.color
        self.eventEmoji = eventEmoji
        let up = delta > 0
        self.isUp = up
        self.headline = "\(spec.name) \(up ? "rose" : "fell") after “\(eventTitle)”"
        self.deltaLabel = InsightFormat.deltaLabel(delta)
        self.confidenceLabel = "\(sigLabel) · \(conf)% conf."
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."

        // "Welch’s t-test, {wkLabel(W)} each side[, starting {wkLabel(lag)}
        // after the event]. [Note: “{note}”.]"
        var footnote = "Welch’s t-test, \(InsightFormat.wkLabel(W)) each side"
        if lag > 0 {
            footnote += ", starting \(InsightFormat.wkLabel(lag)) after the event"
        }
        footnote += "."
        if let note = eventNote, !note.isEmpty {
            footnote += " Note: “\(note)”."
        }

        self.expanded = Expanded(
            beforeLabel: "\(InsightFormat.wkLabel(W)) before",
            afterLabel: "\(InsightFormat.wkLabel(W)) after",
            beforeValue: InsightFormat.fmtAvg(spec, rawBefore),
            afterValue: InsightFormat.fmtAvg(spec, rawAfter),
            beforeFrac: rawBefore.flatMap { normVal(spec, .number($0)) },
            afterFrac: rawAfter.flatMap { normVal(spec, .number($0)) },
            effectText: effectLabel,
            pText: InsightFormat.pLabel(p),
            samplesText: "\(nB) / \(nA)",
            footnote: footnote
        )
    }
}
