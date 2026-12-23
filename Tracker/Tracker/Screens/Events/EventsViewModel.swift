// EventsViewModel.swift — the Events tab's @MainActor @Observable view
// model (mirrors TrackersViewModel). Owns the latest
// EventsListState, the single presented sheet (the EventDetail OR the
// add/edit form — the detail's Edit swaps the case in place under a stable
// sheet id), and the open detail's derived state (row + engine-backed
// impact cards), re-derived on every StoreChange. All timeline/form logic
// is pure (EventsListDerivation / EventFormModel, package-tested); the
// impacts come from EventsInputBuilder — this class only moves snapshots
// and forwards writes to the store.

import Foundation
import Observation
import TrackerStore
import TrackerSnapshot
import TrackerViewState

@MainActor
@Observable
final class EventsViewModel {
    /// Latest derived timeline state (nil until the first snapshot lands).
    private(set) var state: EventsListState?

    /// The single presented sheet (nil = closed). A row tap presents the
    /// detail; its Edit affordance swaps the content to the form in place
    /// (stable id — the sequencing pattern).
    var sheet: Sheet?

    /// The open detail's derived state (nil while loading or closed).
    /// Rebuilt by `refresh` on every store change.
    private(set) var detail: DetailContext?

    enum Sheet: Identifiable {
        /// The event detail (content derives from `detail`).
        case detail(UUID)
        /// The add/edit form. `target` nil ⇒ add (new id minted on save) ⇒
        /// set ⇒ saveEvent preserves that id.
        case form(EventFormModel, target: UUID?)

        /// Constant id keeps SwiftUI updating the sheet content in place
        /// when Edit swaps the case while presented.
        var id: String { "events.sheet" }
    }

    struct DetailContext {
        let row: EventListRow
        /// "What changed around this" cards (conf ≥ 60, cap 6).
        let impacts: [EventImpactCardData]
    }

    /// Awaits scenario boot, derives once, then re-derives on every store
    /// change (fresh stream per `.task` run — pattern).
    func start(deps: AppDependencies) async {
        await deps.bootTask.value
        // Subscribe BEFORE the first read so no change can fall in between.
        let changes = deps.store.changes()
        await refresh(deps)
        for await _ in changes {
            guard !Task.isCancelled else { return }
            await refresh(deps)
        }
    }

    func refresh(_ deps: AppDependencies) async {
        guard let snapshot = try? await deps.store.snapshot() else { return }
        state = EventsListDerivation.derive(
            events: EventsInputBuilder.events(from: snapshot))
        rebuildDetail(from: snapshot, deps: deps)
    }

    /// Re-derive the open detail from the same snapshot the timeline used
    /// (an edit while presented reflects live).
    private func rebuildDetail(from snapshot: DomainSnapshot,
                               deps: AppDependencies) {
        guard case .detail(let id) = sheet else {
            detail = nil
            return
        }
        guard let row = state?.rows.first(where: { $0.id == id }) else {
            // Event vanished (deleted/archived elsewhere) — close the sheet.
            detail = nil
            sheet = nil
            return
        }
        detail = DetailContext(
            row: row,
            impacts: EventsInputBuilder.detailImpacts(
                from: snapshot, eventID: id,
                today: deps.clock.today(), calendar: deps.clock.calendar))
    }

    // ── presentation ───────────────────────────────────────────

    /// Header coral "+" → blank add form (defaults).
    func openAdd(_ deps: AppDependencies) {
        sheet = .form(EventFormModel(today: deps.clock.today()), target: nil)
    }

    /// Timeline card tap → present the detail and derive its state.
    func openRow(_ row: EventListRow, deps: AppDependencies) {
        detail = nil                    // stale-content guard while loading
        sheet = .detail(row.id)
        Task { await refresh(deps) }
    }

    /// Detail's Edit: swap the sheet content to the form in place,
    /// pre-filled with title/emoji/note/date.
    func openEditFromDetail(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet, let context = detail else { return }
        sheet = .form(
            EventFormModel(editingTitle: context.row.title,
                           emoji: context.row.emoji,
                           note: context.row.note,
                           date: context.row.day,
                           today: deps.clock.today()),
            target: id)
    }

    /// Detail's Archive: dismiss, then archive — hidden from the timeline
    /// and from insight computations; restorable in Settings.
    func archiveFromDetail(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet else { return }
        sheet = nil
        detail = nil
        Task {
            do { try await deps.store.archive(.event(id)) }
            catch { assertionFailure("Event archive failed: \(error)") }
        }
    }

    /// Detail's confirmed Delete: permanent.
    func deleteFromDetail(_ deps: AppDependencies) {
        guard case .detail(let id) = sheet else { return }
        sheet = nil
        detail = nil
        Task {
            do { try await deps.store.delete(.event(id)) }
            catch { assertionFailure("Event delete failed: \(error)") }
        }
    }

    // ── save (add or edit, "Save") ────────────────────────

    func saveForm(_ deps: AppDependencies) {
        guard case .form(let form, let target) = sheet, form.canSave else { return }
        let event = StoredEvent(
            id: target ?? UUID(),       // original id preserved on edit
            title: form.trimmedTitle,
            emoji: form.emoji,
            day: form.date,
            note: form.trimmedNote)
        sheet = nil
        Task {
            do { try await deps.store.saveEvent(event) }
            catch { assertionFailure("Event save failed: \(error)") }
        }
    }
}
