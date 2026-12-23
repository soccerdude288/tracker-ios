// InteractiveControlSmokeTests.swift — thin construction smoke for the four
// interactive primitives (LogControl, NoteTagsSection, MonthCalendarView,
// TimeStepperView). The behavior assertions live in
// TrackerViewStateTests on the pure models; these tests only prove each
// view builds its body for every kind/state without crashing.

import SwiftUI
import Testing
import TrackerDomain
import TrackerViewState
@testable import Tracker

@Suite("Interactive primitives construct")
@MainActor
struct InteractiveControlSmokeTests {

    private func spec(_ kind: TrackerKind,
                      min: Int? = nil, max: Int? = nil,
                      unit: String? = nil, options: [String]? = nil) -> TrackerSpec {
        TrackerSpec(id: "t", name: "T", emoji: "🌙",
                    color: "oklch(0.62 0.11 230)", kind: kind, cadence: .daily,
                    min: min, max: max, unit: unit, options: options)
    }

    @Test func logControlConstructsForEveryKind() {
        var models = [
            LogControlModel(spec: spec(.scale, min: 0, max: 5), value: .number(3)),
            LogControlModel(spec: spec(.options, options: ["Not productive", "Mixed", "Productive"])),
            LogControlModel(spec: spec(.options, options: ["None", "Light", "Heavy"]), value: .number(1)),
            LogControlModel(spec: spec(.yesno)),
            LogControlModel(spec: spec(.number, min: 3, max: 10, unit: "h")),   // Midpoint display
            LogControlModel(spec: spec(.note), value: .text("rough day")),
        ]
        for i in models.indices {
            let binding = Binding(get: { models[i] }, set: { models[i] = $0 })
            _ = LogControl(model: binding).body
        }
    }

    @Test func noteTagsSectionConstructs() {
        var m = NoteTagsModel(note: "work had me wired", tags: ["calm"])
        _ = NoteTagsSection(model: Binding(get: { m }, set: { m = $0 })).body

        var hidden = NoteTagsModel(hideNote: true)                              // Variant
        _ = NoteTagsSection(model: Binding(get: { hidden }, set: { hidden = $0 })).body
    }

    @Test func monthCalendarConstructs() {
        let today = DayKey(year: 2026, month: 6, day: 9)
        var m = MonthGridModel(selection: DayKey(year: 2026, month: 6, day: 5),
                               today: today,
                               loggedDays: [DayKey(year: 2026, month: 6, day: 2)])
        _ = MonthCalendarView(model: Binding(get: { m }, set: { m = $0 })).body
        #expect(MonthCalendarView.iso(today) == "2026-06-09")
    }

    @Test func timeStepperConstructs() {
        var m = TimeStepperModel(time: "21:00")
        _ = TimeStepperView(model: Binding(get: { m }, set: { m = $0 })).body
    }
}
