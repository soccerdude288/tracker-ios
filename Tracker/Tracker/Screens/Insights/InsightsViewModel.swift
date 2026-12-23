// InsightsViewModel.swift — the Insights tab's @MainActor @Observable view
// model (mirrors Trackers/Events). Owns the latest
// InsightsInput plus the chart-surface selection state (selected tracker,
// compare tracker, range, compare-picker visibility) and the Pin-a-link
// sheet state; everything derived is pure (InsightsChartDerivation /
// PinFormModel / PinAnalysisBuilder, package-tested) — this class only
// moves snapshots, reconciles selection when trackers appear/vanish, and
// forwards pin writes to the store.

import Foundation
import Observation
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@MainActor
@Observable
final class InsightsViewModel {
    /// Latest built input (nil until the first snapshot lands).
    private(set) var input: InsightsInputBuilder.InsightsInput?

    /// Selected (main) tracker; nil ⇒ default first chartable.
    var selectedID: UUID?
    /// Compare tracker; nil ⇒ no overlay.
    var compareID: UUID?
    /// The "+ Compare another tracker" picker row visibility.
    var compareOpen = false
    /// Range switcher selection; default 6M.
    var range: ChartRange = .default

    /// The derived chart-card state for the current selection; nil while
    /// loading or when no chartable tracker exists.
    var chart: InsightsChartDerivation.ChartState? {
        guard let input else { return nil }
        return InsightsChartDerivation.derive(input: input,
                                              selectedID: selectedID,
                                              compareID: compareID,
                                              rangeDays: range.days)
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
        let built = InsightsInputBuilder.build(
            from: snapshot,
            today: deps.clock.today(),
            calendar: deps.clock.calendar,
            dismissed: deps.settings.dismissedSuggestions)
        input = built
        // Reconcile selection against the new option set: a vanished
        // selection falls back to the default; a vanished/now-equal compare
        // clears (the derivation also guards, this keeps state honest).
        if let id = selectedID, !built.options.contains(where: { $0.id == id }) {
            selectedID = nil
        }
        if let id = compareID,
           !built.options.contains(where: { $0.id == id }) {
            compareID = nil
        }
    }

    // ── chart-surface interactions ─────────────────────────────

    /// Selector chip tap: switch the main series; if the new selection
    /// equals the current compare, clear the overlay.
    func select(_ id: UUID) {
        selectedID = id
        if compareID == id { compareID = nil }
    }

    /// Compare-picker chip tap: set the overlay, collapse the row.
    func pickCompare(_ id: UUID) {
        compareID = id
        compareOpen = false
    }

    /// The compare chip's ✕.
    func clearCompare() {
        compareID = nil
    }

    // ── pin-a-link ────────────────────────────────

    /// Pin-a-link sheet visibility (the header's Pin pill).
    var pinSheetPresented = false
    /// The sheet's pure state machine; rebuilt from the current option set
    /// on every open, reset after dismissal.
    var pinForm = PinFormModel()

    func openPinSheet() {
        guard let input else { return }
        pinForm = PinFormModel(
            events: input.pinEvents.map {
                PinFormModel.EventOption(
                    id: $0.id,
                    axKey: SeedID.demoID(of: $0.id) ?? $0.id.uuidString,
                    emoji: $0.emoji,
                    title: $0.title)
            },
            trackers: input.options.map {
                PinFormModel.TrackerOption(id: $0.id, axKey: $0.axKey,
                                           emoji: $0.spec.emoji,
                                           name: $0.spec.name)
            })
        pinSheetPresented = true
    }

    /// Reset selections + mode AFTER the dismiss animation (the sheet's
    /// onDismiss).
    func pinSheetDidDismiss() {
        pinForm.reset()
    }

    /// Live Result preview — recomputed on every selection/ stepper change;
    /// nil while inputs are complete but the engine has insufficient data.
    var pinPreview: PinPreviewData? {
        guard let input, let draft = pinForm.draft else { return nil }
        return PinAnalysisBuilder.preview(draft: draft,
                                          stats: input.stats,
                                          options: input.options,
                                          events: input.pinEvents)
    }

    /// "Pin this link" gating: inputs complete AND preview computed
    /// successfully.
    var canPin: Bool { pinForm.draft != nil && pinPreview != nil }

    /// Persist the parameters and close; the store change feed re-derives
    /// the input, so the Pinned-by-you section appears live.
    func pinCurrent(_ deps: AppDependencies) {
        guard canPin, let draft = pinForm.draft else { return }
        let pin: PinnedLink
        switch draft {
        case .impact(let eventID, let trackerID, let windowDays, let lagDays):
            pin = PinnedLink(mode: .event, eventID: eventID,
                             trackerAID: trackerID, windowDays: windowDays,
                             lagDays: lagDays, createdAt: deps.clock.now())
        case .connection(let aID, let bID):
            pin = PinnedLink(mode: .connection, trackerAID: aID,
                             trackerBID: bID, createdAt: deps.clock.now())
        }
        pinSheetPresented = false
        Task {
            do { try await deps.store.savePin(pin) }
            catch { assertionFailure("savePin failed: \(error)") }
        }
    }

    /// "Remove pin": deletes that pin only.
    func unpin(_ pinID: UUID, _ deps: AppDependencies) {
        Task {
            do { try await deps.store.removePin(id: pinID) }
            catch { assertionFailure("removePin failed: \(error)") }
        }
    }

    // ── suggested-to-track ─────────────────────────

    /// The presented promotion sheet: "Make tracker" → the create form
    /// prefilled from the tag; "Log as event" → the event editor prefilled
    /// likewise. One at a time, nil = closed.
    var promotionSheet: PromotionSheet?

    enum PromotionSheet: Identifiable {
        case tracker(CreateEditTrackerModel)
        case event(EventFormModel)
        /// Constant id — the stable-sheet-id precedent.
        var id: String { "insights.promotion" }
    }

    /// ✕ on a suggestion card: persist the dismissal, then re-derive —
    /// settings changes don't flow through store.changes().
    func dismissSuggestion(_ tagID: String, _ deps: AppDependencies) {
        deps.settings.dismissSuggestion(tagID)
        Task { await refresh(deps) }
    }

    /// "Make tracker": create form prefilled name = tag label, emoji = tag
    /// emoji (+ teal / yesno / daily / promoted desc).
    func promoteToTracker(_ suggestion: SuggestionCardData) {
        promotionSheet = .tracker(
            CreateEditTrackerModel(promotingTagLabel: suggestion.label,
                                   emoji: suggestion.emoji))
    }

    /// "Log as event": event editor prefilled likewise.
    func promoteToEvent(_ suggestion: SuggestionCardData,
                        _ deps: AppDependencies) {
        promotionSheet = .event(
            EventFormModel(today: deps.clock.today(),
                           prefillTitle: suggestion.label,
                           prefillEmoji: suggestion.emoji))
    }

    /// Save the promoted tracker (mirrors TrackersViewModel.saveForm —
    /// store mints the id). The store change feed re-derives the input, so
    /// the suggestion disappears via the name-collision gate.
    func savePromotedTracker(_ deps: AppDependencies) {
        guard case .tracker(let form) = promotionSheet, form.canSave
        else { return }
        let spec = form.draftSpec()
        promotionSheet = nil
        Task {
            do { try await deps.store.createTracker(spec) }
            catch { assertionFailure("Promoted tracker save failed: \(error)") }
        }
    }

    /// Save the promoted event (mirrors EventsViewModel.saveForm).
    func savePromotedEvent(_ deps: AppDependencies) {
        guard case .event(let form) = promotionSheet, form.canSave
        else { return }
        let event = StoredEvent(id: UUID(),
                                title: form.trimmedTitle,
                                emoji: form.emoji,
                                day: form.date,
                                note: form.trimmedNote)
        promotionSheet = nil
        Task {
            do { try await deps.store.saveEvent(event) }
            catch { assertionFailure("Promoted event save failed: \(error)") }
        }
    }
}
