// SettingsViewModel.swift — the Settings sheet's @MainActor @Observable
// view model. Owns the internal route stack, the profile + archived/export
// snapshot state, and the mirrored health-metric map (SettingsStore's
// dictionary isn't observable, so the sheet mirrors it and writes through).
// Bool toggles bind via @AppStorage(SettingsKey.…) directly in the views —
// same UserDefaults.
//
// Created fresh per presentation (@State inside the sheet's content view),
// so reopening always lands on `main` — the reset for free.

import Foundation
import Observation
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@MainActor
@Observable
final class SettingsViewModel {
    /// Current page of the internal route stack.
    var route: SettingsRoute = .main

    private(set) var profile: StoredProfile?
    private(set) var archived = SettingsDerivation.ArchivedState(trackers: [], events: [])
    private(set) var entryRows = 0
    private(set) var eventRows = 0

    /// Mirrored per-metric connection map (writes go through to the store).
    private(set) var metrics: [String: Bool] = [:]

    /// Edit-profile draft, seeded from the stored profile.
    var draftName = ""
    var draftEmail = ""

    /// Two-step delete-all: row tap arms the dialog.
    var confirmingDeleteAll = false

    /// Export success state: the written CSV's temp URL + user-visible
    /// filename. Nil until "Export .csv" runs; the model is created fresh
    /// per presentation, so reopening clears it for free.
    struct ExportResult: Equatable {
        let url: URL
        let fileName: String
    }
    private(set) var exportResult: ExportResult?

    // ── derived labels ─────────────────────────────────────────

    var initials: String {
        TrackerDomain.initials(fromName: profile?.name ?? "")
    }

    func sinceLabel(calendar: Calendar) -> String {
        guard let profile else { return "" }
        return SettingsDerivation.sinceLabel(DayKey(profile.since, calendar: calendar))
    }

    /// Connected count over the catalog.
    var connectedCount: Int {
        HealthMetric.catalog.filter { metrics[$0.id] == true }.count
    }

    // ── lifecycle ────────────────────────

    func start(deps: AppDependencies) async {
        metrics = deps.settings.connectedHealthMetrics
        await deps.bootTask.value
        let changes = deps.store.changes()
        await refresh(deps)
        for await _ in changes {
            guard !Task.isCancelled else { return }
            await refresh(deps)
        }
    }

    func refresh(_ deps: AppDependencies) async {
        guard let snapshot = try? await deps.store.snapshot() else { return }
        profile = try? await deps.store.profile()
        archived = SettingsDerivation.deriveArchived(
            trackers: SettingsInputBuilder.trackerItems(from: snapshot),
            events: SettingsInputBuilder.eventItems(from: snapshot)
        )
        let counts = SettingsInputBuilder.exportCounts(from: snapshot)
        entryRows = counts.entries
        eventRows = counts.events
    }

    // ── actions ────────────────────────────────────────────────

    func openProfileEditor() {
        draftName = profile?.name ?? ""
        draftEmail = profile?.email ?? ""
        route = .profile
    }

    /// Trim, fall back to prior values on emptied fields, persist, return
    /// to `main`.
    func saveProfile(deps: AppDependencies) {
        guard let prior = profile else { return }
        let saved = SettingsDerivation.savedProfile(
            name: draftName, email: draftEmail,
            priorName: prior.name, priorEmail: prior.email
        )
        route = .main
        Task {
            try? await deps.store.saveProfile(
                StoredProfile(name: saved.name, email: saved.email,
                              since: prior.since))
        }
    }

    /// Connect flow: turning a metric ON requests READ authorization through
    /// the HealthStoreProviding seam; only a grant persists the connection —
    /// a denial bounces the toggle back off. On grant the sync engine
    /// ensures a bound auto-tracker exists (the seeded/user binding is
    /// reused when present) and fills it. Turning OFF just stops syncing —
    /// the tracker and its entries stay.
    func setMetric(_ id: String, connected: Bool, deps: AppDependencies) {
        metrics[id] = connected               // optimistic; reverted on deny
        guard connected else {
            deps.settings.connectedHealthMetrics = metrics
            return
        }
        Task {
            let granted = await deps.health.requestRead(metricIDs: [id])[id]
            guard granted == .authorized else {
                metrics[id] = false           // denied ⇒ toggle bounces back
                deps.settings.connectedHealthMetrics = metrics
                return
            }
            metrics[id] = true
            deps.settings.connectedHealthMetrics = metrics
            await deps.healthSyncEngine.metricConnected(id)
        }
    }

    /// Build the export CSV from the live snapshot, write it through the
    /// FileExporting seam, surface the success state. CSV content is the
    /// package-tested CSVExportBuilder (golden-tested); the filename comes
    /// from the injected clock's today.
    func exportCSV(deps: AppDependencies) async {
        guard let snapshot = try? await deps.store.snapshot() else { return }
        let today = deps.clock.today()
        let data = CSVExportBuilder.exportData(from: snapshot, today: today,
                                               calendar: deps.clock.calendar)
        let name = CSVFormat.exportFileName(for: today)
        guard let url = try? await deps.exporter.write(data: data,
                                                       suggestedName: name)
        else { return }
        exportResult = ExportResult(url: url, fileName: name)
    }

    /// Seam: the master toggle is a UserDefaults write (no StoreChange), so
    /// trigger a reconcile pass directly.
    func remindersToggled(deps: AppDependencies) {
        Task { await deps.reminderReconciler.reconcile() }
    }

    /// Restore — clears archivedAt; the change feed refreshes us.
    func restore(_ ref: ItemRef, deps: AppDependencies) {
        Task { try? await deps.store.restore(ref) }
    }

    /// Delete — permanent (trackers cascade their entries).
    func deleteItem(_ ref: ItemRef, deps: AppDependencies) {
        Task { try? await deps.store.delete(ref) }
    }

    /// Step 2: the real wipe; `dismiss` closes the sheet so the Today empty
    /// state is what the user lands on.
    func deleteAllData(deps: AppDependencies, dismiss: @escaping () -> Void) {
        confirmingDeleteAll = false
        Task {
            try? await deps.store.deleteAllData()
            dismiss()
        }
    }
}
