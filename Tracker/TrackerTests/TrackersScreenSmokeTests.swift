// TrackersScreenSmokeTests.swift — Tier-1 construction smokes for the
// Trackers screen plus the view-model's sheet contract (open create vs
// edit, same-sheet rule, kind lock seeding). Behavior lives in
// package-tested pure models (TrackersListDerivation,
// CreateEditTrackerModel); the UI flow is covered by
// TrackerUITests/TrackerCRUDTests.

import Foundation
import SwiftUI
import Testing
import TrackerDomain
import TrackerViewState
@testable import Tracker

@Test @MainActor func trackersScreen_constructs() {
    let vm = TrackersViewModel()
    _ = TrackersScreen(model: vm, deps: AppDependencies())
    // The sheet is host-agnostic (binding + closures) so the Insights
    // promote-a-tag flow can present the same form.
    _ = CreateEditTrackerSheet(form: .constant(CreateEditTrackerModel()),
                               onSave: {}, onClose: {})
}

@Test @MainActor func trackersViewModel_bothPlusButtonsShareTheCreateSheet() {
    // Header "+" and the dashed footer call the same openCreate().
    let vm = TrackersViewModel()
    vm.openCreate()
    guard case .form(let form, let target) = vm.sheet else {
        Issue.record("expected .form sheet")
        return
    }
    #expect(target == nil)               // create mode → store mints the id
    #expect(!form.isEdit && !form.kindLocked)
    #expect(form.sheetTitle == "New tracker")
}

@Test @MainActor func trackersViewModel_rowTap_presentsDetail_andEditSeedsForm() {
    let vm = TrackersViewModel()
    let deps = AppDependencies()
    let spec = TrackerSpec(id: "impat", name: "Impatience", emoji: "😤",
                           color: "var(--teal)", kind: .scale, cadence: .daily,
                           min: 0, max: 5)
    let row = TrackerListRow(
        id: UUID(), axKey: "impat", spec: spec, cue: "Every day",
        kindLabel: "0–5", showsHealthBadge: false, normalizedValues: [0.2, 0.4],
        latestValueLabel: "2", hasEntries: true)

    // row tap records the selection and presents the detail sheet
    vm.openRow(row, deps: deps)
    #expect(vm.selectedTrackerID == row.id)
    guard case .detail(let presented) = vm.sheet else {
        Issue.record("expected .detail sheet")
        return
    }
    #expect(presented == row.id)
    _ = TrackerDetailSheet(model: vm, deps: deps)
    _ = EntrySheetView(model: vm, deps: deps)

    // Edit/backfill are gated on a loaded detail context (derivation +
    // store flows live in DetailDerivationTests / DetailAndEntryTests)
    vm.openEditFromDetail()
    if case .form = vm.sheet {
        Issue.record("openEditFromDetail must no-op while detail is loading")
    }
    vm.openBackfill(deps)
    #expect(vm.entryDraft == nil)
}

@Test @MainActor func trackersViewModel_saveForm_requiresValidDraft() {
    // canSave gate: an empty-name draft never reaches the store.
    let vm = TrackersViewModel()
    vm.openCreate()
    vm.saveForm(AppDependencies())
    if case .form = vm.sheet {} else {
        Issue.record("invalid draft must keep the sheet open")
    }
}
