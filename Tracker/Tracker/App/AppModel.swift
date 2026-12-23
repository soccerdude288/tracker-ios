// AppModel.swift — observable app shell state. Holds the selected tab + the
// dependency graph. `signedIn` is live (read from the AuthServicing session
// at boot; flipped by the auth flow / sign-out). `onboarded` is live: false
// only after a fresh sign-UP (or a relaunch mid-onboarding — the
// device-local `onboardingPending` flag); completion/skip materializes the
// picks and flips it back.

import Foundation
import Observation
import TrackerDomain
import TrackerStore
import TrackerViewState

@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let deps: AppDependencies

    var selectedTab: AppTab = .today

    /// Auth gate — seeded from the auth service's session (FakeAuthService
    /// initial state in DEBUG/UI tests; Keychain restore in Release).
    var signedIn: Bool
    /// Onboarding gate: false ⇒ the full-screen onboarding shell. Seeded
    /// from the persisted pending flag so a relaunch mid-onboarding resumes
    /// it (completed = never shown again; returning sign-ins always boot
    /// with pending false).
    var onboarded: Bool
    /// Sign-up profile name for the welcome title — set by the
    /// fresh-sign-up path; a mid-onboarding relaunch falls back to the
    /// store profile saved by `handleAuthed`.
    private(set) var onboardingProfileName: String?

    init(deps: AppDependencies) {
        self.deps = deps
        signedIn = deps.auth.session.isSignedIn
        onboarded = !deps.settings.onboardingPending
        switch deps.initialScreen {
        case .tab(let tab):
            selectedTab = tab
        case .detail:
            // Select the owning tab; TrackersViewModel presents the detail
            // sheet for the deep-linked id after its first derive.
            selectedTab = .trackers
        case .settings, .report, nil:
            // Settings / Report: stay on Today — TodayViewModel presents
            // the matching sheet post-boot.
            break
        }
    }

    /// AuthFlow.onAuthed: a non-nil payload is the sign-UP profile — it
    /// becomes the store profile and routes to onboarding. Nil payload
    /// (returning sign-in or Apple/Google) ⇒ straight to the shell —
    /// onboarding NEVER shows on returning sign-in.
    func handleAuthed(newAccountProfile profile: AuthProfile?) {
        if let profile {
            let stored = StoredProfile(name: profile.name, email: profile.email,
                                       since: deps.clock.now())
            Task { try? await deps.store.saveProfile(stored) }
            onboardingProfileName = profile.name
            deps.settings.onboardingPending = true
            onboarded = false
        } else {
            // Returning sign-in: clear any stale pending flag so the next
            // boot's gate cannot resurrect onboarding.
            deps.settings.onboardingPending = false
            onboarded = true
        }
        selectedTab = .today
        signedIn = true
    }

    /// Onboarding.onDone: materialize one tracker per picked template
    /// (fresh UUIDs, reminder defaults, hue from color); empty picks =
    /// "Skip for now". Either way the completed state persists (pending
    /// flag cleared) and we land on Today — which shows the new trackers in
    /// TO LOG, or a coherent empty state in the skip case.
    func completeOnboarding(picks: [TrackerTemplate]) {
        Task { @MainActor in
            for template in picks {
                let id = UUID()
                let spec = materializeTemplate(template, id: id.uuidString)
                _ = try? await deps.store.createTracker(spec, id: id)
            }
            deps.settings.onboardingPending = false
            selectedTab = .today
            onboarded = true
        }
    }

    /// Sign-out from Settings: the caller closes the sheet, then after the
    /// 300 ms transition the session is cleared and the gate returns to
    /// sign-in. User data is NOT wiped — only Settings → "Delete all data"
    /// does that.
    func signOut() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            deps.auth.signOut()
            selectedTab = .today
            signedIn = false
        }
    }
}
