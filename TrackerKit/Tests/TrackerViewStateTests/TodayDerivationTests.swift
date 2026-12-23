// TodayDerivationTests.swift — (unit tier) + the save gating
// transcribed against hand-built snapshots. The mock-seeded path (StoreSeeder
// → DomainSnapshot → TodayInputBuilder → derive) is pinned in
// TrackerSnapshotTests/TodaySeededDerivationTests.

import Foundation
import Testing
import TrackerDomain
@testable import TrackerViewState

// MARK: - The fixture (hand-built, prototype-shaped)

/// 2026-06-09 — the demo TODAY, a Tuesday.
private let tuesday = DayKey(year: 2026, month: 6, day: 9)

private func scaleImpat() -> TrackerSpec {
    TrackerSpec(id: "impat", name: "Impatience", emoji: "😤",
                color: "var(--teal)", kind: .scale, cadence: .daily,
                min: 0, max: 5, desc: "How on-edge did you feel today?")
}

private func optionsThirst() -> TrackerSpec {
    TrackerSpec(id: "thirst", name: "Thirst", emoji: "💧",
                color: "oklch(0.62 0.11 230)", kind: .options, cadence: .afternoon,
                options: ["None", "Light", "Heavy"], desc: "Daytime thirst level.")
}

private func weeklyProd() -> TrackerSpec {
    TrackerSpec(id: "prod", name: "Productivity", emoji: "⚡️",
                color: "oklch(0.64 0.12 95)", kind: .options, cadence: .weekly,
                options: ["Not productive", "Mixed", "Productive"],
                desc: "Overall for the week.")
}

private func healthSleep() -> TrackerSpec {
    TrackerSpec(id: "sleep", name: "Sleep", emoji: "🌙",
                color: "oklch(0.55 0.10 285)", kind: .number, cadence: .daily,
                min: 3, max: 10, unit: "h", health: true,
                desc: "Hours slept last night.")
}

private func yesnoHead() -> TrackerSpec {
    TrackerSpec(id: "head", name: "Headache", emoji: "🤕",
                color: "var(--coral)", kind: .yesno, cadence: .daily,
                desc: "Any headache today?")
}

private func noteMood() -> TrackerSpec {
    TrackerSpec(id: "mood", name: "Mood note", emoji: "📝",
                color: "oklch(0.60 0.08 330)", kind: .note, cadence: .daily,
                desc: "A line about your day.")
}

/// The exact state: every manual tracker unlogged today, sleep
/// health-synced with a sample, on a Tuesday.
private func fixture(sleepEntries: [TodayEntryData] =
                        [TodayEntryData(day: tuesday, value: .number(6.8),
                                        userLogged: false)]) -> [TodayTrackerData] {
    [
        TodayTrackerData(spec: scaleImpat()),
        TodayTrackerData(spec: optionsThirst()),
        TodayTrackerData(spec: weeklyProd()),
        TodayTrackerData(spec: healthSleep(), entries: sleepEntries),
        TodayTrackerData(spec: yesnoHead()),
        TodayTrackerData(spec: noteMood()),
    ]
}

private func derive(_ trackers: [TodayTrackerData], today: DayKey = tuesday,
                    hour: Int = 14, teaser: String? = nil) -> TodayState {
    TodayDerivation.derive(trackers: trackers, today: today, hour: hour,
                           teaserLine: teaser)
}

// MARK: - Header

@Suite("Today header")
struct TodayHeaderTests {
    @Test("Greeting bands incl. the 12:00/18:00 boundaries",
          arguments: [
            (9, "Good morning"), (11, "Good morning"),      // 11:59 → morning
            (12, "Good afternoon"), (14, "Good afternoon"),
            (17, "Good afternoon"),                          // 17:59 → afternoon
            (18, "Good evening"), (19, "Good evening"), (23, "Good evening"),
            (0, "Good morning"),
          ])
    func greetingBands(hour: Int, expected: String) {
        #expect(derive(fixture(), hour: hour).greeting == expected)
    }

    @Test("date header is \"{Weekday, Month D}\" — Tuesday, June 9")
    func dateHeader() {
        #expect(derive(fixture()).dateHeader == "Tuesday, June 9")
        #expect(TodayDerivation.dateHeader(for: DayKey(year: 2026, month: 1, day: 6))
                == "Tuesday, January 6")
        #expect(TodayDerivation.dateHeader(for: DayKey(year: 2026, month: 5, day: 18))
                == "Monday, May 18")
    }
}

// MARK: - Insight teaser

@Suite("Insight teaser")
struct TodayTeaserTests {
    @Test("No insight ⇒ teaser hidden; insight ⇒ shown")
    func teaserVisibility() {
        #expect(derive(fixture()).teaserLine == nil)
        let line = "Thirst rose after “Started morning jog”"
        #expect(derive(fixture(), teaser: line).teaserLine == line)
        #expect(TodayDerivation.teaserTitle == "New correlation found")
    }
}

// MARK: - Grouping

@Suite("Today grouping")
struct TodayGroupingTests {
    @Test("The canonical Tuesday fixture groups exactly")
    func canonicalFixture() {
        let state = derive(fixture())

        #expect(state.needsAttention.map(\.spec.name) == ["Productivity"])
        #expect(state.toLog.map(\.spec.name)
                == ["Impatience", "Thirst", "Headache", "Mood note"])
        #expect(state.loggedToday.isEmpty)
        #expect(state.syncedFromHealth.map(\.spec.name) == ["Sleep"])

        #expect(state.ring == RingModel(done: 0, total: 4))
        #expect(state.ring.label == "0/4")

        // section order + visibility: attention → pending → health (done absent)
        #expect(state.sections.map(\.kind) == [.attention, .pending, .health])
        #expect(state.sections[0].title == "Needs attention")
        #expect(state.sections[0].badgeCount == 1)          // count badge "1"
        #expect(state.sections[1].title == "To log · 4")
        #expect(state.sections[2].title == "Synced from Health")
        #expect(!state.isEmpty)
    }

    @Test("Logging Impatience=2 moves it to Logged today, ring 1/4")
    func loggingMovesCard() {
        var trackers = fixture()
        trackers[0].entries = [TodayEntryData(day: tuesday, value: .number(2))]
        let state = derive(trackers)

        #expect(state.toLog.map(\.spec.name) == ["Thirst", "Headache", "Mood note"])
        #expect(state.loggedToday.map(\.spec.name) == ["Impatience"])
        let card = state.loggedToday[0]
        #expect(card.valueLabel == "2")                     // scale label, tracker color
        #expect(card.prefillValue == .number(2))            // Re-log prefill
        #expect(state.ring == RingModel(done: 1, total: 4))
        #expect(state.sections.map(\.kind) == [.attention, .pending, .done, .health])
    }

    @Test("Health trackers never enter To log/Logged today or the ring")
    func healthNeverCounts() {
        // sleep has a USER-shaped entry today (counterfactual) — still health
        let state = derive(fixture(sleepEntries:
            [TodayEntryData(day: tuesday, value: .number(7.5), userLogged: true)]))
        #expect(!state.toLog.contains { $0.spec.name == "Sleep" })
        #expect(!state.loggedToday.contains { $0.spec.name == "Sleep" })
        #expect(state.ring.total == 4)                      // denominator excludes sleep
        #expect(state.syncedFromHealth.map(\.spec.name) == ["Sleep"])
    }

    @Test("auto-filled rows never satisfy a check-in (rule — seeded mock today)")
    func autoFilledNeverSatisfies() {
        var trackers = fixture()
        // the seeded-mock shape: impat has an AUTO-FILLED row dated today
        trackers[0].entries = [TodayEntryData(day: tuesday, value: .number(2),
                                              userLogged: false)]
        let state = derive(trackers)
        #expect(state.toLog.map(\.spec.name)
                == ["Impatience", "Thirst", "Headache", "Mood note"])
        #expect(state.loggedToday.isEmpty)
        #expect(state.ring.label == "0/4")
        // and the auto-filled value is NOT a re-log prefill (prototype opens empty)
        #expect(state.toLog[0].prefillValue == nil)
    }

    @Test("Weekly is never in To log/ring; overdue only past the due day")
    func weeklySemantics() {
        // Tuesday, unlogged since Sunday → overdue
        let tue = derive(fixture())
        #expect(!tue.toLog.contains { $0.spec.name == "Productivity" })
        #expect(tue.ring.total == 4)
        #expect(tue.needsAttention.map(\.spec.name) == ["Productivity"])

        // logged THIS week (Sunday 6/7, user) → not overdue
        var trackers = fixture()
        trackers[2].entries = [TodayEntryData(day: DayKey(year: 2026, month: 6, day: 7),
                                              value: .number(1))]
        let loggedState = derive(trackers)
        #expect(loggedState.needsAttention.isEmpty)
        #expect(!loggedState.loggedToday.contains { $0.spec.name == "Productivity" })

        // a LAST-week entry (Saturday 6/6) does not count
        trackers[2].entries = [TodayEntryData(day: DayKey(year: 2026, month: 6, day: 6),
                                              value: .number(1))]
        #expect(derive(trackers).needsAttention.map(\.spec.name) == ["Productivity"])

        // on the due day itself (Sunday 6/7), unlogged → due, not overdue —
        // the weekly tracker appears NOWHERE (the prototype gap)
        let sunday = DayKey(year: 2026, month: 6, day: 7)
        let sun = derive(fixture(), today: sunday)
        #expect(sun.needsAttention.isEmpty)
        #expect(!sun.toLog.contains { $0.spec.name == "Productivity" })
    }

    @Test("All logged ⇒ To log absent, ring full; none ⇒ Logged absent")
    func fullAndEmptyStates() {
        var trackers = fixture()
        for i in [0, 1, 4] {                                 // impat, thirst, head
            trackers[i].entries = [TodayEntryData(day: tuesday, value: .number(1))]
        }
        trackers[5].entries = [TodayEntryData(day: tuesday, value: .text("fine day"))]
        let full = derive(trackers)
        #expect(full.toLog.isEmpty)
        #expect(full.ring == RingModel(done: 4, total: 4))
        #expect(full.ring.label == "4/4")
        #expect(!full.sections.contains { $0.kind == .pending })

        let none = derive(fixture())
        #expect(none.loggedToday.isEmpty)
        #expect(!none.sections.contains { $0.kind == .done })
    }

    @Test("Attention rows are amber with the check-in subtitle")
    func attentionStyling() {
        let state = derive(fixture())
        let prod = state.needsAttention[0]
        #expect(prod.isAmber)
        #expect(prod.subtitle == "This week's check-in · due Sunday")
        #expect(state.sections[0].badgeCount == 1)
        // no other section is amber
        #expect(state.toLog.allSatisfy { !$0.isAmber })
        #expect(state.syncedFromHealth.allSatisfy { !$0.isAmber })
    }

    @Test("(model tier): logging the overdue weekly clears attention without entering Logged today")
    func weeklyLogClearsAttentionOnly() {
        var trackers = fixture()
        trackers[2].entries = [TodayEntryData(day: tuesday, value: .number(2))]
        let state = derive(trackers)
        #expect(state.needsAttention.isEmpty)
        #expect(state.loggedToday.isEmpty)                  // weekly ≠ daily ring
        #expect(state.ring.label == "0/4")
    }

    @Test("no trackers at all ⇒ empty state (empty seed)")
    func emptySeed() {
        let state = derive([])
        #expect(state.isEmpty)
        #expect(state.sections.isEmpty)
        #expect(state.ring == RingModel(done: 0, total: 0))
        #expect(state.ring.fraction == 0)
    }
}

// MARK: - Row anatomy values

@Suite("Today row values")
struct TodayRowValueTests {
    @Test("Health tracker with no samples reads \"—\"")
    func healthNoSamples() {
        let state = derive(fixture(sleepEntries: []))
        #expect(state.syncedFromHealth[0].valueLabel == "—")
    }

    @Test("health row shows the LATEST synced value via valLabel (6.8h)")
    func healthLatestValue() {
        let state = derive(fixture(sleepEntries: [
            TodayEntryData(day: DayKey(year: 2026, month: 6, day: 8),
                           value: .number(8.3), userLogged: false),
            TodayEntryData(day: tuesday, value: .number(6.8), userLogged: false),
        ]))
        let sleep = state.syncedFromHealth[0]
        #expect(sleep.valueLabel == "6.8h")
        #expect(sleep.subtitle == "Auto-filled · no logging needed")
    }

    @Test("pending card subtitle is the derived cue (cueFor)")
    func pendingCue() {
        let state = derive(fixture())
        #expect(state.toLog.map(\.subtitle)
                == ["Every day", "Every afternoon", "Every day", "Every day"])
    }

    @Test("done card labels: options/yesno/note kinds")
    func doneLabels() {
        var trackers = fixture()
        trackers[1].entries = [TodayEntryData(day: tuesday, value: .number(2))]
        trackers[4].entries = [TodayEntryData(day: tuesday, value: .number(1))]
        trackers[5].entries = [TodayEntryData(day: tuesday, value: .text("rough day"))]
        let state = derive(trackers)
        #expect(state.loggedToday.map(\.valueLabel)
                == ["Heavy", "Yes", "rough day"])           // Shapes
    }
}

// MARK: - Log-sheet save gating (unit tier)

@Suite("Log sheet gating")
struct TodayLogSheetGatingTests {
    @Test("Scale Save disabled until a segment is selected")
    func scaleGating() {
        var control = LogControlModel(spec: scaleImpat())
        #expect(!control.canSave)
        control.select(3)
        #expect(control.canSave)
        #expect(control.value == .number(3))
    }

    @Test("Note Save disabled for empty string, enabled otherwise")
    func noteGating() {
        var control = LogControlModel(spec: noteMood())
        #expect(!control.canSave)
        control.setNote("")
        #expect(!control.canSave)
        control.setNote("rough day at work")
        #expect(control.canSave)
    }

    @Test("Re-log opens pre-selected with today's value")
    func relogPrefill() {
        var trackers = fixture()
        trackers[0].entries = [TodayEntryData(day: tuesday, value: .number(4))]
        let card = derive(trackers).loggedToday[0]
        let control = LogControlModel(spec: card.spec, value: card.prefillValue)
        #expect(control.isSelected(4))
        #expect(control.canSave)
    }
}
