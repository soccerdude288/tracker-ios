// TrackersViewModel.swift — the Trackers tab's @MainActor @Observable view
// model (mirrors TodayViewModel). Owns the latest
// TrackersListState, the single presented sheet (the TrackerDetail OR the
// create/edit form — a row tap's Edit swaps the case in place under a
// stable sheet id), the detail's derived state (re-derived on every
// StoreChange so backfill/edit/delete reflect live), and the EntrySheet
// draft (presented OVER the detail). All list/detail/ form logic is pure
// (TrackersListDerivation / DetailDerivation / CreateEditTrackerModel,
// package-tested) — this class only moves snapshots and forwards writes to
// the store.

import Foundation
import Observation
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@MainActor
@Observable
final class TrackersViewModel {
    /// Latest derived list state (nil until the first snapshot lands).
    private(set) var state: TrackersListState?

    /// The single presented sheet (nil = closed). A row tap presents the
    /// detail; its Edit affordance swaps the content to the form in place
    /// (stable id), realizing the "detail dismisses → edit presents"
    /// sequencing without a fragile dismiss-then-present timer.
    var sheet: Sheet?

    /// The last row the user opened — the detail/refresh target.
    private(set) var selectedTrackerID: UUID?

    /// The open detail's input + derived state (nil while loading or when
    /// no detail sheet is up). Rebuilt by `refresh` on every store change.
    private(set) var detail: DetailContext?

    /// The EntrySheet draft (nil = closed) — presented over the detail
    /// sheet. Dismissing without saving persists nothing.
    var entryDraft: EntryDraft?

    /// `--uitest-screen=detail:<id>` is consumed exactly once.
    private var deepLinkConsumed = false

    enum Sheet: Identifiable {
        /// The tracker detail (content derives from `detail`).
        case detail(UUID)
        /// The create/edit form. `target` nil ⇒ create (store mints the
        /// id); set ⇒ updateTracker on that row.
        case form(CreateEditTrackerModel, target: UUID?)

        /// Constant id: the detail's Edit affordance swaps the case while
        /// PRESENTED — a stable id keeps SwiftUI updating the sheet content
        /// in place instead of dismiss-and-re-present.
        var id: String { "trackers.sheet" }
    }

    struct DetailContext {
        let input: DetailInputBuilder.DetailInput
        let state: TrackerDetailState
    }

    struct EntryDraft: Identifiable {
        /// Tracker store identity — the upsert/delete target.
        let trackerID: UUID
        var model: EntrySheetModel
        var id: String { "trackers.entrysheet" }
    }

    /// Awaits scenario boot, derives once (then presents a deep-linked
    /// detail, if any), then re-derives on every store change (fresh stream
    /// per `.task` run — pattern).
    func start(deps: AppDependencies) async {
        await deps.bootTask.value
        // Subscribe BEFORE the first read so no change can fall in between.
        let changes = deps.store.changes()
        await refresh(deps)
        consumeDeepLink(deps)
        for await _ in changes {
            guard !Task.isCancelled else { return }
            await refresh(deps)
        }
    }

    func refresh(_ deps: AppDependencies) async {
        guard let snapshot = try? await deps.store.snapshot() else { return }
        state = TrackersListDerivation.derive(
            trackers: TrackersInputBuilder.trackers(from: snapshot))
        rebuildDetail(from: snapshot, deps: deps)
    }

    /// Re-derive the open detail from the same snapshot the list used —
    /// recent entries / stat tiles update live after backfill/edit/delete.
    private func rebuildDetail(from snapshot: DomainSnapshot, deps: AppDependencies) {
        guard case .detail(let id) = sheet else {
            detail = nil
            return
        }
        guard let input = DetailInputBuilder.build(
            from: snapshot, trackerID: id,
            today: deps.clock.today(), calendar: deps.clock.calendar)
        else {
            // Tracker vanished (deleted elsewhere) — close the sheet.
            detail = nil
            sheet = nil
            return
        }
        detail = DetailContext(
            input: input,
            state: DetailDerivation.derive(spec: input.spec,
                                           entries: input.entries,
                                           linksCount: input.linksCount))
    }

    /// `--uitest-screen=detail:<axKey>` → present that tracker's detail
    /// (deferred the presentation here). Demo string ids and UUID strings
    /// both resolve via the rows' axKeys.
    private func consumeDeepLink(_ deps: AppDependencies) {
        guard !deepLinkConsumed,
              case .detail(let key) = deps.initialScreen,
              let row = state?.rows.first(where: { $0.axKey == key })
        else { return }
        deepLinkConsumed = true
        openRow(row, deps: deps)
    }

    // ── presentation ───────────────────────────────────────────

    /// Header "+" and dashed footer button — the SAME create sheet.
    func openCreate() {
        sheet = .form(CreateEditTrackerModel(), target: nil)
    }

    /// Row tap → present the detail and derive its state.
    func openRow(_ row: TrackerListRow, deps: AppDependencies) {
        selectedTrackerID = row.id
        detail = nil                    // stale-content guard while loading
        sheet = .detail(row.id)
        Task { await refresh(deps) }
    }

    /// Detail's Edit: swap the sheet content to the form in place, seeded
    /// from the detail's current spec; kind locked once entries exist (the
    /// store enforces kindChangeWithEntries too).
    func openEditFromDetail() {
        guard case .detail(let id) = sheet, let context = detail else { return }
        sheet = .form(CreateEditTrackerModel(editing: context.input.spec,
                                             hasEntries: context.state.hasEntries),
                      target: id)
    }

    /// Detail's Archive: dismiss, then archive — the change feed drops the
    /// row from the list/Today; restorable from Settings.
    func archiveFromDetail(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet else { return }
        sheet = nil
        detail = nil
        Task {
            do { try await deps.store.archive(.tracker(id)) }
            catch { assertionFailure("Tracker archive failed: \(error)") }
        }
    }

    /// Detail's confirmed Delete: tracker + entries removed permanently
    /// (store cascade).
    func deleteFromDetail(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet else { return }
        sheet = nil
        detail = nil
        Task {
            do { try await deps.store.delete(.tracker(id)) }
            catch { assertionFailure("Tracker delete failed: \(error)") }
        }
    }

    // ── save (create or edit, "On create / On edit") ──────

    func saveForm(_ deps: AppDependencies) {
        guard case .form(let form, let target) = sheet, form.canSave else { return }
        let spec = form.draftSpec()
        sheet = nil
        Task {
            do {
                if let target {
                    try await deps.store.updateTracker(id: target, spec: spec)
                } else {
                    try await deps.store.createTracker(spec)
                }
            } catch {
                assertionFailure("Tracker save failed: \(error)")
            }
        }
    }

    // ── EntrySheet ──────────────────────────────────────

    /// "+ Log a day" → backfill mode: calendar defaulting to today,
    /// controls unset until a date with an entry is picked.
    func openBackfill(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet, let context = detail else { return }
        entryDraft = EntryDraft(
            trackerID: id,
            model: EntrySheetModel(backfill: context.input.spec,
                                   today: deps.clock.today(),
                                   loggedDays: context.state.loggedDays))
    }

    /// Recent-entries row tap → edit mode, seeded from the entry.
    func openEditEntry(_ row: DetailEntryRow, deps: AppDependencies) {
        guard case .detail(let id) = sheet, let context = detail,
              !context.state.isHealth else { return }
        entryDraft = EntryDraft(
            trackerID: id,
            model: EntrySheetModel(edit: context.input.spec, day: row.day,
                                   value: row.value, note: row.note,
                                   tags: row.tags,
                                   today: deps.clock.today()))
    }

    /// Backfill calendar pick → load any existing entry for that date into
    /// the controls; empty date clears them.
    func backfillDayPicked(_ day: DayKey, deps: AppDependencies) {
        guard let draft = entryDraft else { return }
        Task {
            let entry = try? await deps.store.entry(trackerID: draft.trackerID,
                                                    on: day)
            guard var current = entryDraft, current.model.isBackfill,
                  current.model.selectedDay == day else { return }
            if let entry {
                current.model.applyEntry(value: entry.value, note: entry.note,
                                         tags: entry.tags)
            } else {
                current.model.clearEntry()
            }
            entryDraft = current
        }
    }

    /// "Save entry" / "Update entry" → upsert on the selected day
    /// (overwrite semantics); note/tags always written (.set), matching the
    /// prototype's onCommit(d, v, note, tags).
    func saveEntry(_ deps: AppDependencies) {
        guard let draft = entryDraft, draft.model.canSave,
              let value = draft.model.control.value else { return }
        let day = draft.model.selectedDay
        let note = draft.model.noteTags.note
        let tags = draft.model.noteTags.tags
        let trackerName = draft.model.spec.name
        entryDraft = nil
        Task {
            do {
                // Through the EntryLogging choke point — a successful
                // manual log donates the matching intent.
                try await EntryLogging.upsert(EntryUpsert(
                    trackerID: draft.trackerID,
                    day: day,
                    value: value,
                    note: .set(note.isEmpty ? nil : note),
                    tags: .set(tags),
                    source: .manual
                ), trackerName: trackerName,
                   store: deps.store, donations: deps.donations)
            } catch {
                assertionFailure("Entry upsert failed: \(error)")
            }
        }
    }

    /// Edit mode's "Delete this entry": removes just that day's entry and
    /// dismisses (no extra confirm — prototype parity).
    func deleteEntry(_ deps: AppDependencies) {
        guard let draft = entryDraft, case .edit(let day) = draft.model.mode
        else { return }
        entryDraft = nil
        Task {
            do {
                try await deps.store.deleteEntry(trackerID: draft.trackerID,
                                                 day: day)
            } catch {
                assertionFailure("Entry delete failed: \(error)")
            }
        }
    }
}
