// TodayViewModel.swift — the Today tab's @MainActor @Observable view model.
// Owns the latest TodayState plus the ephemeral log-sheet draft; re-derives
// on every StoreChange via a per-subscriber changes() stream. All derivation
// logic is pure (TodayDerivation, package-tested) — this class only moves
// snapshots.

import Foundation
import Observation
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@MainActor
@Observable
final class TodayViewModel {
    /// Latest derived screen state (nil until the first snapshot lands).
    private(set) var state: TodayState?
    /// Avatar initials — profile-derived, prototype default "JA".
    private(set) var initials = "JA"

    /// The log sheet's draft (nil = sheet closed). Dismissing without
    /// saving persists nothing — the draft is thrown away.
    var logDraft: LogDraft?
    /// The Settings sheet (SettingsSheet over Today).
    var settingsPresented = false
    /// The Report sheet (presented from Today).
    var reportPresented = false
    /// Sequencing: the Settings report row arms this, the sheet's onDismiss
    /// fires it — Settings closes, THEN Report presents (never stacked).
    var pendingReport = false
    /// `--uitest-screen=settings|report` deep link — consumed once.
    private var settingsDeepLinkConsumed = false

    struct LogDraft: Identifiable {
        /// Tracker store identity — the upsert target.
        let id: UUID
        let card: TodayCard
        var control: LogControlModel
        var noteTags: NoteTagsModel
    }

    /// Awaits scenario boot, derives once, then re-derives on every store
    /// change. Runs inside the screen's `.task` — cancelled when the tab
    /// disappears, restarted (fresh stream + refresh) when it returns.
    func start(deps: AppDependencies) async {
        await deps.bootTask.value
        // `--uitest-screen=settings|report`: present the sheet once,
        // post-boot — screenshots deep-link here without UI automation.
        if deps.initialScreen == .settings, !settingsDeepLinkConsumed {
            settingsDeepLinkConsumed = true
            settingsPresented = true
        }
        if deps.initialScreen == .report, !settingsDeepLinkConsumed {
            settingsDeepLinkConsumed = true
            reportPresented = true
        }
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
        let profile = try? await deps.store.profile()

        let now = deps.clock.now()
        let calendar = deps.clock.calendar
        let today = DayKey(now, calendar: calendar)
        state = TodayDerivation.derive(
            trackers: TodayInputBuilder.trackers(from: snapshot),
            today: today,
            hour: calendar.component(.hour, from: now),
            // The top auto-surfaced insight's headline; nil (teaser hidden)
            // when the engine surfaces nothing.
            teaserLine: InsightsCardsBuilder.teaserHeadline(from: snapshot,
                                                            today: today,
                                                            calendar: calendar)
        )
        if let profile {
            initials = TrackerDomain.initials(fromName: profile.name)
        }
    }

    // ── log sheet ───────────────────────────────────────

    /// PendingCard / attention-card / DoneCard tap → open the sheet, seeded
    /// with today's user-logged value when re-logging; note and tags ALWAYS
    /// start empty on a fresh open.
    func openLog(_ card: TodayCard) {
        logDraft = LogDraft(
            id: card.id,
            card: card,
            control: LogControlModel(spec: card.spec, value: card.prefillValue),
            noteTags: NoteTagsModel(hideNote: card.spec.kind == .note)
        )
    }

    /// Save entry → upsert (one entry per tracker per day; relog overwrites)
    /// and dismiss; the change feed regroups the sections. Through the
    /// EntryLogging choke point: a successful MANUAL log donates the
    /// matching LogEntryIntent for Siri/Shortcuts prediction.
    func saveLog(_ deps: AppDependencies) {
        guard let draft = logDraft, let value = draft.control.value,
              draft.control.canSave else { return }
        logDraft = nil
        let note = draft.noteTags.note
        let tags = draft.noteTags.tags
        let day = deps.clock.today()
        let trackerName = draft.card.spec.name
        Task {
            do {
                try await EntryLogging.upsert(EntryUpsert(
                    trackerID: draft.id,
                    day: day,
                    value: value,
                    note: .set(note.isEmpty ? nil : note),
                    tags: .set(tags),
                    source: .manual
                ), trackerName: trackerName,
                   store: deps.store, donations: deps.donations)
            } catch {
                assertionFailure("Today log upsert failed: \(error)")
            }
        }
    }

    // ── widget deep link (tracker://log/<axKey-or-uuid>) ──

    /// Opens the log sheet for the deep-linked tracker: switch happens in
    /// RootView (Today tab); here we wait for boot/state and match the key
    /// against the LOGGABLE cards (attention/pending/done — health rows
    /// auto-fill and never open a sheet).
    func openLogDeepLink(key: String, deps: AppDependencies) {
        Task { @MainActor in
            await deps.bootTask.value
            if state == nil { await refresh(deps) }
            guard let state else { return }
            let loggable = state.needsAttention + state.toLog + state.loggedToday
            guard let card = loggable.first(where: {
                $0.axKey == key || $0.id.uuidString.lowercased() == key.lowercased()
            }) else { return }
            // A deep link lands over whatever sheet is up — close those
            // first so the log sheet is never stacked.
            settingsPresented = false
            reportPresented = false
            openLog(card)
        }
    }
}
