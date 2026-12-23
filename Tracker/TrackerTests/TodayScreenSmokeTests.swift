// TodayScreenSmokeTests.swift — Tier-1 construction smokes for the Today
// screen plus the view-model's sheet-draft contract (prefill from the card,
// note/tags ALWAYS empty on open). Behavior lives in package-tested pure
// models (TodayDerivation, LogControlModel); the UI flow is covered by
// TrackerUITests/TodayFlowTests.

import Foundation
import Testing
import TrackerDomain
import TrackerViewState
@testable import Tracker

@Test @MainActor func todayScreen_constructs() {
    let vm = TodayViewModel()
    _ = TodayScreen(model: vm, deps: AppDependencies(), goInsights: {}, signOut: {})
    _ = LogSheetView(model: vm, deps: AppDependencies())
}

@Test @MainActor func todayViewModel_openLog_seedsDraftPerSpec45() {
    let vm = TodayViewModel()
    let scale = TrackerSpec(id: "impat", name: "Impatience", emoji: "😤",
                            kind: .scale, cadence: .daily, min: 0, max: 5)
    vm.openLog(TodayCard(id: UUID(), axKey: "impat", spec: scale,
                         subtitle: "Every day", prefillValue: .number(2)))
    // re-log pre-selects today's value…
    #expect(vm.logDraft?.control.value == .number(2))
    #expect(vm.logDraft?.control.canSave == true)
    // …while note and tags always start empty
    #expect(vm.logDraft?.noteTags.note == "")
    #expect(vm.logDraft?.noteTags.tags == [])
    #expect(vm.logDraft?.noteTags.hideNote == false)

    // note-kind trackers hide the separate note field
    let note = TrackerSpec(id: "mood", name: "Mood note", emoji: "📝",
                           kind: .note, cadence: .daily)
    vm.openLog(TodayCard(id: UUID(), axKey: "mood", spec: note,
                         subtitle: "Every day"))
    #expect(vm.logDraft?.noteTags.hideNote == true)
    #expect(vm.logDraft?.control.canSave == false)
}
