// DetailDerivation.swift — the pure tracker-detail derivation plus the
// EntrySheet interaction model. Input is value data only (spec + entries
// with note/ tags); the Links stat count arrives as a plain Int because
// computing it needs the stats engine, which TrackerViewState must not
// depend on (rule: deps TrackerDomain only) — DetailInputBuilder
// (TrackerSnapshot) owns that computation, mirroring the ChartModel
// placement decision.
//
// Prototype counterpart: `TrackerDetail` + `EntrySheet`.
// Date labels are pure DayKey → string formatting (MonthGridModel's month
// names + Sakamoto weekday — no Foundation Calendar/DateFormatter, fully
// deterministic and locale-independent like the prototype's en-US output).

import TrackerDomain

// MARK: - Input

/// One entry as the detail surface sees it (ascending by day from the
/// store): unlike TodayEntryData this carries note + tags because recent
/// rows display them and edit-entry prefills them.
public struct DetailEntryData: Sendable, Equatable {
    public let day: DayKey
    public let value: EntryValue
    public let note: String?
    public let tags: [String]

    public init(day: DayKey, value: EntryValue, note: String? = nil,
                tags: [String] = []) {
        self.day = day
        self.value = value
        self.note = note
        self.tags = tags
    }
}

// MARK: - Output

/// One recent-entries row: date "EEE, MMM d", optional note in quotes,
/// optional tag mini-chips, trailing value label + chevron.
public struct DetailEntryRow: Sendable, Equatable, Identifiable {
    public let day: DayKey
    /// "YYYY-MM-DD" — the `detail.entry.<dayKey>` itemId.
    public let isoDay: String
    /// "Fri, Jun 5" (prototype fmtDate weekday:'short' month:'short').
    public let dateLabel: String
    /// Raw stored value — the edit-entry prefill.
    public let value: EntryValue
    /// `valLabel` in tracker color.
    public let valueLabel: String
    /// nil when the entry has no note (row omits the quoted line).
    public let note: String?
    /// Raw tag ids (edit-entry prefill).
    public let tags: [String]
    /// Resolved chip metadata (emoji + label) for the mini-chips.
    public let tagChips: [Tag]

    public var id: DayKey { day }

    public init(day: DayKey, isoDay: String, dateLabel: String,
                value: EntryValue, valueLabel: String, note: String?,
                tags: [String], tagChips: [Tag]) {
        self.day = day
        self.isoDay = isoDay
        self.dateLabel = dateLabel
        self.value = value
        self.valueLabel = valueLabel
        self.note = note
        self.tags = tags
        self.tagChips = tagChips
    }
}

/// Everything the detail sheet renders.
public struct TrackerDetailState: Sendable, Equatable {
    /// Item 2 empty-state copy.
    public static let chartEmptyCopy = "Log a few entries to see the trend."
    /// Item 5 health caption.
    public static let healthCaption = "Synced automatically from Apple Health."

    public let spec: TrackerSpec
    /// `"{cue} · {kindLabel}"` + `" · 🔔 {h:mm AM/PM}"` when reminder.on
    /// (kindLabel = TYPES label, not the kind chip).
    public let subtitle: String
    public let showsHealthBadge: Bool
    /// ≥2 entries → trend chart, else the empty-state copy.
    public let showsChart: Bool
    /// `valLabel(latest)` or "—".
    public let latestLabel: String
    /// `"{count}×"`.
    public let loggedLabel: String
    /// Event-impact links, conf ≥ 80 (count computed upstream).
    public let linksLabel: String
    /// Last 10 entries, newest first.
    public let recentRows: [DetailEntryRow]
    /// Health trackers: no "Log a day", rows untappable, caption.
    public var isHealth: Bool { spec.health }
    /// Inline delete-confirm copy (exact).
    public let deleteConfirmText: String
    /// Days carrying entries — the backfill calendar's dot decoration.
    public let loggedDays: Set<DayKey>
    /// Kind locked once entries exist (seeds the edit form).
    public let hasEntries: Bool

    public init(spec: TrackerSpec, subtitle: String, showsHealthBadge: Bool,
                showsChart: Bool, latestLabel: String, loggedLabel: String,
                linksLabel: String, recentRows: [DetailEntryRow],
                deleteConfirmText: String, loggedDays: Set<DayKey>,
                hasEntries: Bool) {
        self.spec = spec
        self.subtitle = subtitle
        self.showsHealthBadge = showsHealthBadge
        self.showsChart = showsChart
        self.latestLabel = latestLabel
        self.loggedLabel = loggedLabel
        self.linksLabel = linksLabel
        self.recentRows = recentRows
        self.deleteConfirmText = deleteConfirmText
        self.loggedDays = loggedDays
        self.hasEntries = hasEntries
    }
}

// MARK: - Derivation

public enum DetailDerivation {
    /// The whole detail state from value data (pure). `entries` ascending
    /// by day (store contract); `linksCount` computed by the engine
    /// upstream (DetailInputBuilder — minConf 80, cap 99).
    public static func derive(spec: TrackerSpec,
                              entries: [DetailEntryData],
                              linksCount: Int) -> TrackerDetailState {
        var subtitle = "\(cueFor(spec.cadence)) · \(spec.kind.label)"
        if let reminder = spec.reminder, reminder.on {
            subtitle += " · 🔔 \(remLabel(reminder.time))"
        }

        let recent = entries.suffix(DomainConstants.recentEntriesShown)
            .reversed()
            .map { entry in
                DetailEntryRow(
                    day: entry.day,
                    isoDay: iso(entry.day),
                    dateLabel: shortDateLabel(entry.day),
                    value: entry.value,
                    valueLabel: valLabel(spec, entry.value),
                    note: (entry.note?.isEmpty ?? true) ? nil : entry.note,
                    tags: entry.tags,
                    tagChips: entry.tags.map { tagMeta($0) }
                )
            }

        return TrackerDetailState(
            spec: spec,
            subtitle: subtitle,
            showsHealthBadge: spec.health,
            showsChart: entries.count > 1,
            latestLabel: entries.last.map { valLabel(spec, $0.value) } ?? "—",
            loggedLabel: "\(entries.count)×",
            linksLabel: "\(linksCount)",
            recentRows: recent,
            deleteConfirmText:
                "Delete “\(spec.name)” and all its entries? This can’t be undone.",
            loggedDays: Set(entries.map(\.day)),
            hasEntries: !entries.isEmpty
        )
    }

    // ── pure date formatting (prototype fmtDate, en-US) ────────

    static let weekdayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let weekdayLong = ["Sunday", "Monday", "Tuesday", "Wednesday",
                              "Thursday", "Friday", "Saturday"]
    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                             "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let monthLong = ["January", "February", "March", "April", "May",
                            "June", "July", "August", "September", "October",
                            "November", "December"]

    /// "Fri, Jun 5" — recent-entries row (weekday/month short).
    public static func shortDateLabel(_ day: DayKey) -> String {
        let w = MonthGridModel.weekday0(year: day.year, month: day.month, day: day.day)
        return "\(weekdayShort[w]), \(monthShort[day.month - 1]) \(day.day)"
    }

    /// "Friday, June 5" — edit-entry static date banner.
    public static func longDateLabel(_ day: DayKey) -> String {
        let w = MonthGridModel.weekday0(year: day.year, month: day.month, day: day.day)
        return "\(weekdayLong[w]), \(monthLong[day.month - 1]) \(day.day)"
    }

    /// "YYYY-MM-DD" for `detail.entry.<dayKey>` / `calendar.day.<isoDate>`.
    public static func iso(_ day: DayKey) -> String {
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return "\(pad(day.year, 4))-\(pad(day.month, 2))-\(pad(day.day, 2))"
    }
}

// MARK: - EntrySheet model

/// Pure state behind the backfill / edit-entry sheet: one component, two
/// modes (the prototype EntrySheet). The view binds to `calendar` /
/// `control` / `noteTags`; the view model performs the store lookup when a
/// calendar day is picked and routes the result through `applyEntry` /
/// `clearEntry` (load-on-date-pick).
public struct EntrySheetModel: Sendable, Equatable {
    public enum Mode: Sendable, Equatable {
        /// "+ Log a day" — calendar, "Save entry".
        case backfill
        /// Recent-entries row — static date banner, "Update entry" + delete.
        case edit(DayKey)
    }

    public let mode: Mode
    public let spec: TrackerSpec
    public let today: DayKey
    /// Backfill date field (no future dates). Present but unused in edit
    /// mode (the view shows the static banner instead).
    public var calendar: MonthGridModel
    public var control: LogControlModel
    public var noteTags: NoteTagsModel

    /// Backfill mode: date defaults to today, value unset — prototype seeds
    /// val=undefined even when today has an entry; only *picking* a date
    /// loads (pickDate → applyEntry).
    public init(backfill spec: TrackerSpec, today: DayKey,
                loggedDays: Set<DayKey> = []) {
        self.mode = .backfill
        self.spec = spec
        self.today = today
        self.calendar = MonthGridModel(selection: today, today: today,
                                       loggedDays: loggedDays)
        self.control = LogControlModel(spec: spec)
        self.noteTags = NoteTagsModel(hideNote: spec.kind == .note)
    }

    /// Edit mode: controls seeded from the entry.
    public init(edit spec: TrackerSpec, day: DayKey, value: EntryValue,
                note: String?, tags: [String], today: DayKey) {
        self.mode = .edit(day)
        self.spec = spec
        self.today = today
        self.calendar = MonthGridModel(selection: day, today: today)
        self.control = LogControlModel(spec: spec, value: value)
        self.noteTags = NoteTagsModel(note: note ?? "", tags: tags,
                                      hideNote: spec.kind == .note)
    }

    public var isBackfill: Bool { mode == .backfill }

    /// Sheet title: "Log a past day" / "Edit entry".
    public var title: String { isBackfill ? "Log a past day" : "Edit entry" }

    /// Button label: "Save entry" / "Update entry".
    public var saveTitle: String { isBackfill ? "Save entry" : "Update entry" }

    /// Edit mode's static date banner ("Friday, June 5").
    public var staticDateLabel: String? {
        guard case .edit(let day) = mode else { return nil }
        return DetailDerivation.longDateLabel(day)
    }

    /// The upsert/delete target day: the calendar selection in backfill
    /// (today until changed), the fixed entry day in edit.
    public var selectedDay: DayKey {
        switch mode {
        case .backfill: calendar.selection ?? today
        case .edit(let day): day
        }
    }

    /// Save gating: disabled until a value is set (prototype `ready = val
    /// !== undefined && val !== ''`).
    public var canSave: Bool { control.canSave }

    /// A picked date HAS an entry → pre-fill value/note/tags.
    public mutating func applyEntry(value: EntryValue, note: String?,
                                    tags: [String]) {
        control = LogControlModel(spec: spec, value: value)
        noteTags = NoteTagsModel(note: note ?? "", tags: tags,
                                 hideNote: spec.kind == .note)
    }

    /// A picked date has NO entry → clear the controls; value nil keeps
    /// Save disabled.
    public mutating func clearEntry() {
        control = LogControlModel(spec: spec)
        noteTags = NoteTagsModel(hideNote: spec.kind == .note)
    }
}
