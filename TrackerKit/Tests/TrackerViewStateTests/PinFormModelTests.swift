// PinFormModelTests.swift — the Pin-a-link sheet's pure state machine + the
// PinPreviewData label derivations. Stepper clamping at both ends and the
// 7-day step are the explicitly demanded unit tests.

import Foundation
import Testing
import TrackerDomain
@testable import TrackerViewState

private func uuid(_ byte: UInt8) -> UUID {
    UUID(uuid: (byte, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
}

private let ev1 = PinFormModel.EventOption(id: uuid(1), axKey: "ev_jog",
                                           emoji: "🏃", title: "Started morning jog")
private let ev2 = PinFormModel.EventOption(id: uuid(2), axKey: "ev_caff",
                                           emoji: "☕️", title: "Cut caffeine")
private let tA = PinFormModel.TrackerOption(id: uuid(11), axKey: "impat",
                                            emoji: "😠", name: "Impatience")
private let tB = PinFormModel.TrackerOption(id: uuid(12), axKey: "thirst",
                                            emoji: "💧", name: "Thirst")
private let tC = PinFormModel.TrackerOption(id: uuid(13), axKey: "sleep",
                                            emoji: "🌙", name: "Sleep")

private func makeForm() -> PinFormModel {
    PinFormModel(events: [ev1, ev2], trackers: [tA, tB, tC])
}

@Suite("PinFormModel")
struct PinFormModelTests {

    // ── defaults ─────────────────────────────────

    @Test func defaults_eventMode_window42_lag0() {
        let form = makeForm()
        #expect(form.mode == .event)
        #expect(form.windowDays == 42)
        #expect(form.lagDays == 0)
        #expect(form.windowLabel == "6 wk")
        #expect(form.lagLabel == "None")
        #expect(form.eventID == nil && form.trackerID == nil)
        #expect(form.firstID == nil && form.secondID == nil)
    }

    @Test func modeAXKeys_areEventAndPair() {        // event|pair
        #expect(PinFormModel.Mode.event.axKey == "event")
        #expect(PinFormModel.Mode.connection.axKey == "pair")
        #expect(PinFormModel.Mode.event.label == "Event → Tracker")
        #expect(PinFormModel.Mode.connection.label == "Tracker ↔ Tracker")
    }

    // ── stepper clamping + 7-day step ───────────────

    @Test func window_steps_by7_andClampsAt14() {
        var form = makeForm()
        form.stepWindow(up: false)          // 42 → 35
        #expect(form.windowDays == 35)
        for _ in 0..<10 { form.stepWindow(up: false) }
        #expect(form.windowDays == 14)      // floor holds
        form.stepWindow(up: false)
        #expect(form.windowDays == 14)
        #expect(form.windowLabel == "2 wk")
    }

    @Test func window_clampsAt84() {
        var form = makeForm()
        for _ in 0..<20 { form.stepWindow(up: true) }
        #expect(form.windowDays == 84)      // ceiling holds
        form.stepWindow(up: true)
        #expect(form.windowDays == 84)
        #expect(form.windowLabel == "12 wk")
    }

    @Test func lag_steps_by7_andClampsAt0and84() {
        var form = makeForm()
        form.stepLag(up: false)
        #expect(form.lagDays == 0)          // floor holds at default
        form.stepLag(up: true)
        #expect(form.lagDays == 7)
        #expect(form.lagLabel == "1 wk")
        form.stepLag(up: true)
        #expect(form.lagDays == 14)
        #expect(form.lagLabel == "2 wk")
        for _ in 0..<20 { form.stepLag(up: true) }
        #expect(form.lagDays == 84)         // ceiling holds
        form.stepLag(up: true)
        #expect(form.lagDays == 84)
        #expect(form.lagLabel == "12 wk")
    }

    // ── explainer ───────────────────────────────────

    @Test func explainer_reflectsCurrentValues() {
        var form = makeForm()
        #expect(form.explainer == "Compares the 6 weeks before the event "
                + "against the 6 weeks starting immediately after.")
        form.stepLag(up: true)
        form.stepLag(up: true)              // lag 14
        form.stepWindow(up: false)          // window 35
        #expect(form.explainer == "Compares the 5 weeks before the event "
                + "against the 5 weeks starting 2 week(s) after.")
    }

    // ── completion gating ────────────────────────

    @Test func eventMode_completeOnlyWithBothPicks() {
        var form = makeForm()
        #expect(!form.isComplete)
        #expect(form.draft == nil)
        form.selectEvent(ev1.id)
        #expect(!form.isComplete)
        form.selectTracker(tB.id)
        #expect(form.isComplete)
        #expect(form.draft == .impact(eventID: ev1.id, trackerID: tB.id,
                                      windowDays: 42, lagDays: 0))
    }

    @Test func draft_carriesSteppedTiming() {
        var form = makeForm()
        form.selectEvent(ev2.id)
        form.selectTracker(tA.id)
        form.stepWindow(up: true)           // 49
        form.stepLag(up: true)              // 7
        #expect(form.draft == .impact(eventID: ev2.id, trackerID: tA.id,
                                      windowDays: 49, lagDays: 7))
    }

    @Test func connectionMode_requiresDistinctPair() {
        var form = makeForm()
        form.selectMode(.connection)
        #expect(!form.isComplete)
        form.selectFirst(tA.id)
        #expect(!form.isComplete)
        form.selectSecond(tC.id)
        #expect(form.isComplete)
        #expect(form.draft == .connection(aID: tA.id, bID: tC.id))
    }

    // ── pair rules ──────────────────────────────────

    @Test func secondOptions_excludeFirstPick() {
        var form = makeForm()
        form.selectMode(.connection)
        form.selectFirst(tB.id)
        #expect(form.secondOptions.map(\.id) == [tA.id, tC.id])
    }

    @Test func sameTracker_neverOccupiesBothSlots() {
        var form = makeForm()
        form.selectMode(.connection)
        form.selectFirst(tA.id)
        form.selectSecond(tA.id)            // no-op (chip not even rendered)
        #expect(form.secondID == nil)
        form.selectSecond(tB.id)
        form.selectFirst(tB.id)             // collision clears the second slot
        #expect(form.firstID == tB.id)
        #expect(form.secondID == nil)
        #expect(!form.isComplete)
    }

    // ── reset (close semantics) ───────────────────────

    @Test func reset_restoresModeSelectionsAndTiming() {
        var form = makeForm()
        form.selectMode(.connection)
        form.selectFirst(tA.id)
        form.selectSecond(tB.id)
        form.selectMode(.event)
        form.selectEvent(ev1.id)
        form.selectTracker(tC.id)
        form.stepWindow(up: true)
        form.stepLag(up: true)
        form.reset()
        #expect(form == makeForm())
    }
}

// ── preview labels ──────────────────────────────────

@Suite("PinPreviewData (preview line)")
struct PinPreviewDataTests {

    /// The mock thirst tracker's shape (options kind) with the golden
    /// ev_jog×thirst W42 lag0 numbers: delta 0.5604…, conf 99 Strong,
    /// rawBefore 0.3077 → "None", rawAfter 1.4286 → "Light".
    @Test func eventLine_rose_withFmtAvgEndpoints() {
        let thirst = TrackerSpec(id: "thirst", name: "Thirst", emoji: "💧",
                                kind: .options, cadence: .daily,
                                options: ["None", "Light", "Medium", "Heavy"])
        let data = PinPreviewData(eventSpec: thirst,
                                  delta: 0.5604395604395604,
                                  conf: 99, sigLabel: "Strong",
                                  rawBefore: 0.3076923076923077,
                                  rawAfter: 1.4285714285714286)
        #expect(data.sigText == "Strong")
        #expect(data.confText == "99% conf.")
        #expect(data.line == "Thirst rose 56% · None → Light")
    }

    @Test func eventLine_fell_negativeDelta() {
        let sleep = TrackerSpec(id: "sleep", name: "Sleep", emoji: "🌙",
                                kind: .number, cadence: .daily,
                                min: 3, max: 10, unit: "h")
        let data = PinPreviewData(eventSpec: sleep, delta: -0.12,
                                  conf: 88, sigLabel: "Likely",
                                  rawBefore: 7.2, rawAfter: 6.4)
        #expect(data.line == "Sleep fell 12% · 7.2h → 6.4h")
    }

    @Test func connectionLine_strongNegative() {
        // Golden impat↔sleep: r −0.560789578494126 (|r| ≥ 0.5 → strong).
        let data = PinPreviewData(connectionRText: "r −0.56",
                                  r: -0.560789578494126,
                                  conf: 99, sigLabel: "Strong")
        #expect(data.line == "r −0.56 · strong negative link")
        #expect(data.confText == "99% conf.")
    }

    @Test func connectionLine_moderatePositive() {
        let data = PinPreviewData(connectionRText: "r +0.34", r: 0.34,
                                  conf: 90, sigLabel: "Likely")
        #expect(data.line == "r +0.34 · moderate positive link")
    }
}
