// AppDependencies.swift — the composition root. Owns the ModelContainer,
// the TrackerStore actor, the injected clock, and scenario boot. Normal
// launches get the persistent store + live clock; DEBUG launches honor the
// --uitest-* contract via LaunchOverrides — any seed implies an in-memory
// store, --uitest-today freezes the clock at 14:00 local.

import Foundation
import SwiftData
import TrackerDomain
import TrackerStore
#if DEBUG
import TrackerSnapshot
import UIKit
#endif

@MainActor
final class AppDependencies {
    /// The process-wide composition root for App Intents —
    /// LogEntryIntent/TrackerEntityQuery run in the app's process and reach
    /// the store through this reference (set once below; weak so tests that
    /// build throwaway graphs never pin one).
    private(set) static weak var current: AppDependencies?

    /// The app's only time source (DateProviding — live or frozen).
    let clock: any DateProviding
    let container: ModelContainer
    /// The single write API over the container (actor).
    let store: TrackerStore
    /// Per-device preferences (UserDefaults-backed).
    let settings: SettingsStore
    /// Notification executor seam: live UNUserNotificationCenter on normal
    /// launches; the recording fake whenever ANY --uitest-* argument is
    /// present (the live center is never touched under UI tests).
    let notifications: any NotificationScheduling
    /// Face-ID seam: live LAContext on normal launches, fake under any
    /// --uitest-* argument (Face ID is not automatable in CI).
    let biometrics: any BiometricAuthenticating
    /// Auth seam: UI-test boots ALWAYS get FakeAuthService (initial state =
    /// --uitest-auth, else seed default: fresh ⇒ signedOut, else signedIn);
    /// DEBUG non-test boots get the fake signed-in (every earlier flow
    /// keeps working without a backend); Release gets the
    /// Keychain-restoring LiveAuthService stub that fails gracefully on
    /// credential ops pending the backend.
    let auth: any AuthServicing
    /// The reconciler — retained so the master Reminders toggle can trigger
    /// an immediate pass (the toggle is a UserDefaults write, not a
    /// StoreChange, so the change feed alone would not pick it up).
    let reminderReconciler: ReminderReconciler
    /// The observer: boot → reconcile, then reconcile per StoreChange
    /// (create/edit/delete/archive/cadence/time/master toggle).
    let reminderTask: Task<Void, Never>
    /// HealthKit seam: live (entitlement-gated, degrades to silence until
    /// the capability lands) on normal launches; the deterministic fake
    /// under ANY --uitest-* argument — booted DATA-EMPTY so seeded
    /// `.health` entries are never clobbered.
    let health: any HealthStoreProviding
    /// The observer/engine — retained so Settings' connect flow and the
    /// app-foreground hook can trigger targeted passes directly.
    let healthSyncEngine: HealthSyncEngine
    /// Boot → syncAll, then a targeted pass per observed HealthChange.
    let healthTask: Task<Void, Never>
    /// Export/share seam: temp-dir writer behind the ShareLink — CSV (and
    /// later PDF) tests run against the bytes/URL, not the sheet.
    let exporter: any FileExporting = TempDirExporter()
    /// Intent-donation seam: live IntentDonationManager on normal launches;
    /// the recording fake under ANY --uitest-* argument. Donates ONLY at
    /// the EntryLogging manual-log choke point.
    let donations: any IntentDonating
    /// How the boot-time group-container relocation resolved
    /// (.skippedNoGroupContainer on every boot until the App Group
    /// capability lands and `appGroupBuildGate` is flipped).
    let relocationOutcome: TrackerStoreFactory.RelocationOutcome?
    /// Boot write + change-feed loop for the widget snapshot JSON (nil
    /// under --uitest-* — no WidgetCenter side effects in tests).
    let widgetTask: Task<Void, Never>?
    /// How the boot factory resolved the container this launch (.localOnly
    /// while the sync flag is off — every CI/test boot).
    let syncBootOutcome: TrackerStoreFactory.SyncBootOutcome
    /// Post-sync duplicate-repair audit (no-op while the flag is off).
    let syncAuditTask: Task<Void, Never>

    /// `--uitest-screen=` deep-link target (nil in Release / when absent).
    let initialScreen: ScreenTarget?
    /// `--uitest-auth=` state — stored, consumed by FakeAuthService.
    let authOverride: AuthOverride?
    /// `--uitest-disable-animations` — RootView also kills SwiftUI transactions.
    let animationsDisabled: Bool

    /// Completes when scenario seeding is done (immediate for normal boots).
    /// Screens that read the store await this.
    let bootTask: Task<Void, Never>

    init() {
        var clock: any DateProviding = LiveDateProvider()
        var initialScreen: ScreenTarget?
        var authOverride: AuthOverride?
        var animationsDisabled = false
        var seedScenario: SeedScenarioBox?

        #if DEBUG
        let overrides = LaunchOverrides.parse(ProcessInfo.processInfo.arguments)
        if let day = overrides.today {
            // The live provider's calendar — still the only Calendar.current site.
            clock = FrozenDateProvider(day: day, calendar: clock.calendar)
        }
        initialScreen = overrides.screen
        authOverride = overrides.auth
        animationsDisabled = overrides.disableAnimations
        if animationsDisabled {
            UIView.setAnimationsEnabled(false)
        }
        if let scenario = overrides.seed {
            seedScenario = SeedScenarioBox(scenario: scenario)
        }
        #endif

        self.clock = clock
        self.initialScreen = initialScreen
        self.authOverride = authOverride
        self.animationsDisabled = animationsDisabled

        let settings = SettingsStore()
        self.settings = settings
        #if DEBUG
        // Seeded launches reset the persisted suggestion dismissals
        // (UserDefaults is device-global; the seeded store is in-memory —
        // without this, one test's dismissal leaks into the next seeded
        // launch). `--uitest-keep-dismissals` opts out so the dismiss →
        // relaunch → still-absent flow stays testable.
        if seedScenario != nil, !overrides.keepDismissals {
            settings.dismissedSuggestions = []
        }
        // Seeded launches also reset the Settings-surface preferences to
        // their defaults — same isolation rationale (e.g. One test's Dark
        // appearance must not tint the next test's launch or a --screens
        // capture).
        if seedScenario != nil {
            settings.appearance = .system
            // The onboarding-pending flag is device-global UserDefaults; a
            // test that quits mid-onboarding must not leak it into the next
            // seeded launch.
            settings.onboardingPending = false
            settings.remindersEnabled = true
            settings.faceIdLock = true
            settings.analyticsOptIn = false
            settings.crashReports = true
            settings.icloudSync = false   // Spec-default OFF (not set up yet)
            settings.connectedHealthMetrics = Dictionary(
                uniqueKeysWithValues: HealthMetric.catalog.map {
                    ($0.id, $0.connectedByDefault)
                })
        }
        #endif

        do {
            // Any seed implies in-memory; no seed = the normal app through
            // the boot factory: local container while the sync flag is off
            // (the default), guarded CloudKit open with graceful local
            // fallback once the flag is on (read once here — flag changes
            // apply on the next launch).
            if seedScenario != nil {
                self.container = try TrackerStoreFactory.inMemoryContainer()
                self.syncBootOutcome = .localOnly
                self.relocationOutcome = nil
            } else {
                // The one-time group-container relocation runs BEFORE the
                // container opens (no open handles to checkpoint). Doubly
                // gated: the appGroupBuildGate build constant keeps
                // CI/simulator boots from relocating permissively, and
                // relocate itself returns .skippedNoGroupContainer on
                // unentitled devices. Flag-checked: once relocated,
                // resolvedStoreURL() inside bootContainer opens the group
                // copy on every subsequent launch.
                self.relocationOutcome = TrackerStoreFactory.appGroupBuildGate
                    ? TrackerStoreFactory.relocateToGroupContainer()
                    : nil
                let boot = try TrackerStoreFactory.bootContainer(
                    syncEnabled: settings.syncEnabled)
                self.container = boot.container
                self.syncBootOutcome = boot.outcome
            }
        } catch {
            fatalError("AppDependencies: cannot open the model container — \(error)")
        }

        let resolvedClock = clock
        let store = TrackerStore(
            container: container,
            today: { resolvedClock.today() },
            now: { resolvedClock.now() }
        )
        self.store = store

        // Notification scheduler: fake under ANY --uitest-* launch (the live
        // center would otherwise prompt for permission mid-test; simctl
        // privacy has no notifications service to pre-grant).
        #if DEBUG
        let notifications: any NotificationScheduling = overrides.isUITest
            ? FakeNotificationScheduler()
            : NotificationCenterScheduler()
        // Same rule for the Face-ID seam: UI-test launches never touch
        // LAContext — the simulator would block on a system prompt.
        self.biometrics = overrides.isUITest
            ? FakeBiometricAuthenticator()
            : BiometricAuthenticator()
        // Auth seam. DEBUG default = fake; only the INITIAL state varies:
        // --uitest-auth wins, then the seed scenario's documented default
        // (`fresh` = signed-out), else signed-in.
        let initialAuthSession: AuthSession =
            switch (overrides.auth, overrides.seed) {
            case (.signedOut, _): .signedOut
            case (.signedIn, _): .signedIn(FakeAuthService.mockProfile)
            case (nil, .fresh): .signedOut
            case (nil, _): .signedIn(FakeAuthService.mockProfile)
            }
        self.auth = FakeAuthService(session: initialAuthSession,
                                    outcome: overrides.authOutcome ?? .success)
        // Health seam: same rule — UI-test launches never touch
        // HKHealthStore (CI has no HealthKit entitlement; the fake's seed
        // posture is documented on FakeHealthStore).
        self.health = overrides.isUITest
            ? FakeHealthStore()
            : LiveHealthStore(calendar: clock.calendar)
        // Intent-donation seam: same rule — UI-test launches never touch
        // IntentDonationManager.
        self.donations = overrides.isUITest
            ? FakeIntentDonator()
            : LiveIntentDonator()
        let isUITestBoot = overrides.isUITest
        #else
        let notifications: any NotificationScheduling = NotificationCenterScheduler()
        self.biometrics = BiometricAuthenticator()
        self.auth = LiveAuthService()
        self.health = LiveHealthStore(calendar: clock.calendar)
        self.donations = LiveIntentDonator()
        let isUITestBoot = false
        #endif
        self.notifications = notifications

        var bootTask = Task {}
        #if DEBUG
        if let box = seedScenario {
            let today = clock.today()
            let calendar = clock.calendar
            bootTask = Task {
                do {
                    try await StoreSeeder.seed(box.scenario, into: store,
                                               today: today, calendar: calendar)
                } catch {
                    // Test-only path — fail loudly, never ship a half-seeded scenario.
                    assertionFailure("--uitest-seed=\(box.scenario.rawValue) failed: \(error)")
                }
            }
        }
        #endif
        self.bootTask = bootTask

        // Store change feed → reminder reconciliation. Awaits scenario boot
        // first so seeded trackers are reconciled exactly once.
        let reconciler = ReminderReconciler(store: store, settings: settings,
                                            scheduler: notifications,
                                            clock: resolvedClock)
        self.reminderReconciler = reconciler
        self.reminderTask = Task {
            await bootTask.value
            await reconciler.run()
        }

        // Post-sync duplicate-repair audit — CloudKit merges from two
        // offline devices can re-introduce (trackerID, day) duplicates.
        // When the sync flag is on, audit right after container open (and
        // scenario boot); flag off ⇒ skipped entirely, zero local-mode
        // behavior change.
        let syncEnabled = settings.syncEnabled
        self.syncAuditTask = Task {
            await bootTask.value
            await SyncBootstrap.postOpenAudit(store: store, syncEnabled: syncEnabled)
        }

        // Health change feed → entry write-through. Awaits scenario boot so
        // a seeded store is never half-synced.
        let healthEngine = HealthSyncEngine(store: store, settings: settings,
                                            health: health, clock: resolvedClock)
        self.healthSyncEngine = healthEngine
        self.healthTask = Task {
            await bootTask.value
            await healthEngine.run()
        }

        // Widget snapshot writer — boot write + change feed →
        // shared-container JSON + WidgetCenter reload. Normal launches only
        // (no system side effects under --uitest-*); without the App Group
        // entitlement the write itself is a graceful no-op.
        if isUITestBoot {
            self.widgetTask = nil
        } else {
            let widgetRefresher = WidgetSnapshotRefresher(store: store,
                                                          clock: resolvedClock)
            self.widgetTask = Task {
                await bootTask.value
                await widgetRefresher.run()
            }
        }

        AppDependencies.current = self
    }
}

/// Erases the DEBUG-only SeedScenario from the init's control flow so the
/// Release build has no dangling type. Compiled (empty) out of Release.
private struct SeedScenarioBox {
    #if DEBUG
    let scenario: SeedScenario
    #endif
}
