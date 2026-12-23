// EventsDerivationTests.swift — hand-built coverage for the Events-tab
// derivations: newest-first ordering, note omission, empty state,
// date-label formats (prototype fmtDate en-US), the exact delete-confirm
// copy, archived exclusion, and the EventImpactCardData label derivations
// (prototype EventImpactCard).

import Foundation
import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("EventsListDerivation")
struct EventsListDerivationTests {

    /// The 4 demo events' calendar days (offsets 12/56/95/132 from START
    /// 2026-01-06 — DemoCatalog).
    static let demoItems = [
        EventListItemData(title: "Weekly soccer started", emoji: "⚽️",
                          day: DayKey(year: 2026, month: 1, day: 18),
                          note: "Sundays 6pm, rec league."),
        EventListItemData(title: "Started morning jog", emoji: "🏃",
                          day: DayKey(year: 2026, month: 3, day: 3),
                          note: "3 miles, before breakfast."),
        EventListItemData(title: "Started project XYZ", emoji: "🗂️",
                          day: DayKey(year: 2026, month: 4, day: 11),
                          note: "Big launch, lots of late nights."),
        EventListItemData(title: "Cut caffeine", emoji: "☕️",
                          day: DayKey(year: 2026, month: 5, day: 18),
                          note: "No coffee after noon."),
    ]

    @Test("Jan 18 / Mar 3 / Apr 11 / May 18 render May 18 → Jan 18")
    func newestFirst() {
        let state = EventsListDerivation.derive(events: Self.demoItems)
        #expect(state.rows.map(\.title) == [
            "Cut caffeine", "Started project XYZ",
            "Started morning jog", "Weekly soccer started",
        ])
        #expect(state.rows.map(\.dateLabel) == ["May 18", "Apr 11", "Mar 3", "Jan 18"])
    }

    @Test("equal dates keep input order (JS stable-sort parity)")
    func stableTieBreak() {
        let day = DayKey(year: 2026, month: 6, day: 1)
        let items = [
            EventListItemData(title: "first", emoji: "💊", day: day),
            EventListItemData(title: "second", emoji: "🗂️", day: day),
            EventListItemData(title: "third", emoji: "⚽️", day: day),
        ]
        let state = EventsListDerivation.derive(events: items)
        #expect(state.rows.map(\.title) == ["first", "second", "third"])
    }

    @Test("Nil and empty notes render no note line")
    func noteOmission() {
        let items = [
            EventListItemData(title: "no note", emoji: "💊",
                              day: DayKey(year: 2026, month: 6, day: 1)),
            EventListItemData(title: "empty note", emoji: "💊",
                              day: DayKey(year: 2026, month: 6, day: 2), note: ""),
            EventListItemData(title: "with note", emoji: "💊",
                              day: DayKey(year: 2026, month: 6, day: 3), note: "x"),
        ]
        let rows = EventsListDerivation.derive(events: items).rows
        #expect(rows.first(where: { $0.title == "no note" })?.note == nil)
        #expect(rows.first(where: { $0.title == "empty note" })?.note == nil)
        #expect(rows.first(where: { $0.title == "with note" })?.note == "x")
    }

    @Test("Zero active events → isEmpty (archived excluded)")
    func emptyAndArchived() {
        #expect(EventsListDerivation.derive(events: []).isEmpty)
        let archived = [
            EventListItemData(title: "gone", emoji: "💊",
                              day: DayKey(year: 2026, month: 6, day: 1),
                              isArchived: true),
        ]
        #expect(EventsListDerivation.derive(events: archived).isEmpty)
        let mixed = archived + [
            EventListItemData(title: "kept", emoji: "💊",
                              day: DayKey(year: 2026, month: 5, day: 1)),
        ]
        let state = EventsListDerivation.derive(events: mixed)
        #expect(state.rows.map(\.title) == ["kept"])
    }

    @Test("date labels: 'MMM d' card + full detail format")
    func dateLabels() {
        let may18 = DayKey(year: 2026, month: 5, day: 18)
        #expect(EventsListDerivation.shortDateLabel(may18) == "May 18")
        // 2026-05-18 is a Monday (START Tue Jan 6 + 132 days; (2+132)%7 = 1)
        #expect(EventsListDerivation.fullDateLabel(may18) == "Monday, May 18, 2026")
        let jan18 = DayKey(year: 2026, month: 1, day: 18)
        #expect(EventsListDerivation.shortDateLabel(jan18) == "Jan 18")
        #expect(EventsListDerivation.fullDateLabel(jan18) == "Sunday, January 18, 2026")
    }

    @Test("delete-confirm copy is exact")
    func deleteConfirmCopy() {
        let row = EventsListDerivation.row(
            EventListItemData(title: "Cut caffeine", emoji: "☕️",
                              day: DayKey(year: 2026, month: 5, day: 18)))
        #expect(row.deleteConfirmText == "Delete “Cut caffeine”? This can’t be undone.")
    }

    @Test("axKey defaults to the uuidString; explicit key wins")
    func axKeys() {
        let id = UUID()
        #expect(EventListItemData(id: id, title: "t", emoji: "💊",
                                  day: DayKey(year: 2026, month: 1, day: 1))
            .axKey == id.uuidString)
        #expect(EventListItemData(id: id, axKey: "ev_jog", title: "t", emoji: "🏃",
                                  day: DayKey(year: 2026, month: 1, day: 1))
            .axKey == "ev_jog")
    }
}

@Suite("EventImpactCardData labels")
struct EventImpactCardDataTests {

    private func card(delta: Double, conf: Int = 94,
                      sig: String = "Likely") -> EventImpactCardData {
        EventImpactCardData(trackerAXKey: "sleep", trackerEmoji: "😴",
                            trackerName: "Sleep", trackerColorCSS: "var(--teal)",
                            eventTitle: "Cut caffeine", delta: delta,
                            conf: conf, sigLabel: sig)
    }

    @Test("headline: rose/fell after “title” (prototype EventImpactCard)")
    func headline() {
        #expect(card(delta: 0.2).headline == "Sleep rose after “Cut caffeine”")
        #expect(card(delta: -0.2).headline == "Sleep fell after “Cut caffeine”")
        #expect(card(delta: 0.2).isUp)
        #expect(!card(delta: -0.2).isUp)
    }

    @Test("delta percent: JS Math.abs(Math.round(delta·100)) parity")
    func deltaLabel() {
        #expect(card(delta: 0.234).deltaLabel == "↑23%")
        #expect(card(delta: 0.235).deltaLabel == "↑24%")    // half-up
        // JS Math.round(-8.5) = -8 (half rounds toward +∞), abs → 8
        #expect(card(delta: -0.085).deltaLabel == "↓8%")
        #expect(card(delta: -0.086).deltaLabel == "↓9%")
    }

    @Test("confidence pill: '{sig} · {conf}% conf.'")
    func confidenceLabel() {
        #expect(card(delta: 0.2).confidenceLabel == "Likely · 94% conf.")
    }
}
