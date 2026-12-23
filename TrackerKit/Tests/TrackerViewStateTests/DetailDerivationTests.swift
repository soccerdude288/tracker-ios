// DetailDerivationTests.swift — the pure tracker-detail derivation and the
// EntrySheet model (pure tiers). Store-backed pieces (links count, backfill
// upsert flow) live in TrackerSnapshotTests/DetailInputBuilderTests and
// TrackerUITests/DetailAndEntryTests.

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("DetailDerivation")
struct DetailDerivationTests {

    static let today = DayKey(year: 2026, month: 6, day: 9)

    static let thirstLike = TrackerSpec(
        id: "thirst", name: "Thirst", emoji: "💧", color: "oklch(0.62 0.11 230)",
        kind: .options, cadence: .afternoon, options: ["None", "Light", "Heavy"])

    static let impatLike = TrackerSpec(
        id: "impat", name: "Impatience", emoji: "😤", color: "var(--teal)",
        kind: .scale, cadence: .daily, min: 0, max: 5,
        reminder: Reminder(on: true, time: "21:00"))

    static func days(_ count: Int, value: Double = 1) -> [DetailEntryData] {
        (0..<count).map {
            DetailEntryData(day: DayKey(year: 2026, month: 1, day: 1 + $0),
                            value: .number(value))
        }
    }

    // ── stat tile formats ─────────────────────────────

    @Test("stat tiles: 57 days, latest Light, 2 links → Light / 57× / 2")
    func statTileFormats() {
        var entries = Self.days(56, value: 2)                 // "Heavy"
        entries.append(DetailEntryData(day: DayKey(year: 2026, month: 6, day: 8),
                                       value: .number(1)))  // latest "Light"
        let state = DetailDerivation.derive(spec: Self.thirstLike,
                                            entries: entries, linksCount: 2)
        #expect(state.latestLabel == "Light")
        #expect(state.loggedLabel == "57×")
        #expect(state.linksLabel == "2")
    }

    @Test("stat tiles: no entries → Latest — / Logged 0×")
    func statTilesEmpty() {
        let state = DetailDerivation.derive(spec: Self.impatLike,
                                            entries: [], linksCount: 0)
        #expect(state.latestLabel == "—")
        #expect(state.loggedLabel == "0×")
        #expect(state.linksLabel == "0")
        #expect(!state.hasEntries)
    }

    // ── chart gating ──────────────────────────────────

    @Test("chart: 1 entry → empty state, 2 entries → chart")
    func chartGating() {
        #expect(!DetailDerivation.derive(spec: Self.impatLike,
                                         entries: Self.days(1), linksCount: 0).showsChart)
        #expect(DetailDerivation.derive(spec: Self.impatLike,
                                        entries: Self.days(2), linksCount: 0).showsChart)
        #expect(TrackerDetailState.chartEmptyCopy
                == "Log a few entries to see the trend.")
    }

    // ── recent rows — cap 10, newest first, labels ────

    @Test("recent rows: ≤10, newest first, valLabel + note + tag chips")
    func recentRows() {
        var entries = Self.days(12, value: 3)                 // Jan 1…12
        entries[11] = DetailEntryData(day: DayKey(year: 2026, month: 1, day: 12),
                                      value: .number(4),
                                      note: "rough day", tags: ["work", "stress"])
        let state = DetailDerivation.derive(spec: Self.impatLike,
                                            entries: entries, linksCount: 0)
        #expect(state.recentRows.count == 10)
        // newest first: Jan 12 … Jan 3
        #expect(state.recentRows.first?.day == DayKey(year: 2026, month: 1, day: 12))
        #expect(state.recentRows.last?.day == DayKey(year: 2026, month: 1, day: 3))
        let top = state.recentRows[0]
        #expect(top.valueLabel == "4")
        #expect(top.note == "rough day")
        #expect(top.tags == ["work", "stress"])
        #expect(top.tagChips.map { $0.label } == ["Work", "Stress"])
        #expect(top.isoDay == "2026-01-12")
        #expect(top.dateLabel == "Mon, Jan 12")          // Jan 12 2026 = Monday
        // empty note normalizes to nil (row omits the quoted line)
        #expect(state.recentRows[1].note == nil)
        #expect(state.loggedDays.count == 12)
    }

    // ── header subtitle ───────────────────────────

    @Test("subtitle: cue · TYPES label · 🔔 reminder when on")
    func subtitle() {
        let withReminder = DetailDerivation.derive(spec: Self.impatLike,
                                                   entries: [], linksCount: 0)
        #expect(withReminder.subtitle == "Every day · Scale · 🔔 9:00 PM")

        let noReminder = DetailDerivation.derive(spec: Self.thirstLike,
                                                 entries: [], linksCount: 0)
        #expect(noReminder.subtitle == "Every afternoon · Pick one")

        var off = Self.impatLike
        off.reminder = Reminder(on: false, time: "21:00")
        #expect(DetailDerivation.derive(spec: off, entries: [], linksCount: 0)
            .subtitle == "Every day · Scale")
    }

    // ── flags + copy ───────────────────────

    @Test("health tracker flags + delete-confirm copy")
    func healthAndDeleteCopy() {
        var sleep = Self.impatLike
        sleep.name = "Sleep"
        sleep.health = true
        sleep.reminder = nil
        let state = DetailDerivation.derive(spec: sleep, entries: Self.days(3),
                                            linksCount: 0)
        #expect(state.isHealth && state.showsHealthBadge)
        #expect(TrackerDetailState.healthCaption
                == "Synced automatically from Apple Health.")
        #expect(state.deleteConfirmText
                == "Delete “Sleep” and all its entries? This can’t be undone.")
    }

    // ── pure date labels ───────────────────────────────────────

    @Test("date labels: short / long / iso")
    func dateLabels() {
        let jun5 = DayKey(year: 2026, month: 6, day: 5)
        #expect(DetailDerivation.shortDateLabel(jun5) == "Fri, Jun 5")
        #expect(DetailDerivation.longDateLabel(jun5) == "Friday, June 5")
        #expect(DetailDerivation.iso(jun5) == "2026-06-05")
        #expect(DetailDerivation.shortDateLabel(Self.today) == "Tue, Jun 9")
    }
}

@Suite("EntrySheetModel")
struct EntrySheetModelTests {

    static let today = DayKey(year: 2026, month: 6, day: 9)
    static let impat = DetailDerivationTests.impatLike

    @Test("backfill defaults: today selected, value unset, Save disabled")
    func backfillDefaults() {
        let m = EntrySheetModel(backfill: Self.impat, today: Self.today,
                                loggedDays: [DayKey(year: 2026, month: 6, day: 5)])
        #expect(m.isBackfill)
        #expect(m.title == "Log a past day")
        #expect(m.saveTitle == "Save entry")
        #expect(m.selectedDay == Self.today)
        #expect(m.calendar.selection == Self.today)
        #expect(m.calendar.title == "June 2026")
        #expect(m.control.value == nil)
        #expect(!m.canSave)
        #expect(m.staticDateLabel == nil)
        // Tomorrow is unselectable
        var cal = m.calendar
        cal.select(DayKey(year: 2026, month: 6, day: 10))
        #expect(cal.selection == Self.today)
    }

    @Test("picking a date with an entry prefills; empty date clears")
    func pickPrefillsAndClears() {
        var m = EntrySheetModel(backfill: Self.impat, today: Self.today)
        m.calendar.select(DayKey(year: 2026, month: 6, day: 5))
        m.applyEntry(value: .number(3), note: "rough", tags: ["work"])
        #expect(m.selectedDay == DayKey(year: 2026, month: 6, day: 5))
        #expect(m.control.value == .number(3))
        #expect(m.noteTags.note == "rough")
        #expect(m.noteTags.tags == ["work"])
        #expect(m.canSave)

        m.calendar.select(DayKey(year: 2026, month: 6, day: 4))
        m.clearEntry()
        #expect(m.control.value == nil)
        #expect(m.noteTags.note.isEmpty && m.noteTags.tags.isEmpty)
        #expect(!m.canSave)
    }

    @Test("edit mode: seeded controls, static banner, Update entry")
    func editMode() {
        let day = DayKey(year: 2026, month: 6, day: 5)
        let m = EntrySheetModel(edit: Self.impat, day: day, value: .number(2),
                                note: "meh", tags: ["stress"], today: Self.today)
        #expect(!m.isBackfill)
        #expect(m.title == "Edit entry")
        #expect(m.saveTitle == "Update entry")
        #expect(m.selectedDay == day)
        #expect(m.staticDateLabel == "Friday, June 5")
        #expect(m.control.value == .number(2))
        #expect(m.noteTags.note == "meh")
        #expect(m.noteTags.tags == ["stress"])
        #expect(m.canSave)
    }

    @Test("note-kind tracker hides the free-text note")
    func noteKindHidesNote() {
        var mood = Self.impat
        mood.kind = .note
        mood.min = nil
        mood.max = nil
        let m = EntrySheetModel(backfill: mood, today: Self.today)
        #expect(m.noteTags.hideNote)
    }
}
