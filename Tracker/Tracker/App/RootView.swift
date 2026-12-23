// RootView.swift — the app shell (flow gating + tabs). Gating is fully
// live: auth → onboarding → the four-tab floating-bar shell.

import SwiftUI
import TrackerStore
import TrackerViewState

struct RootView: View {
    @Bindable var model: AppModel
    /// Health re-sync on every return to foreground (background delivery is
    /// entitlement-gated, so foreground pulls keep health-bound entries
    /// current in the meantime).
    @Environment(\.scenePhase) private var scenePhase
    /// Appearance preference — same UserDefaults key the SettingsStore
    /// owns; changing it in Settings re-renders here and the whole scene
    /// (sheets included) restyles immediately.
    @AppStorage(SettingsKey.appearance) private var appearance = "System"
    /// Today's view model survives tab switches; its change-feed task is
    /// owned by the screen's `.task` (restarted on each return to the tab).
    @State private var todayModel = TodayViewModel()
    /// Same lifetime contract for the Trackers tab.
    @State private var trackersModel = TrackersViewModel()
    /// Same lifetime contract for the Events tab.
    @State private var eventsModel = EventsViewModel()
    /// Same lifetime contract for the Insights tab.
    @State private var insightsModel = InsightsViewModel()

    var body: some View {
        Group {
            if !model.signedIn {
                // Full-screen auth flow.
                AuthFlowView(deps: model.deps) { profile in
                    model.handleAuthed(newAccountProfile: profile)
                }
            } else if !model.onboarded {
                // First-run onboarding — only ever entered via the fresh
                // sign-UP path.
                OnboardingView(deps: model.deps,
                               profileName: model.onboardingProfileName) { picks in
                    model.completeOnboarding(picks: picks)
                }
            } else {
                shell
            }
        }
        .preferredColorScheme(colorScheme)
        // Widget deep link (tracker://log/<axKey-or-uuid>) — select Today
        // and open the matching log sheet. Signed-out/onboarding boots
        // ignore it (no shell to land in).
        .onOpenURL { url in
            guard model.signedIn, model.onboarded,
                  let key = WidgetDeepLink.logKey(from: url) else { return }
            model.selectedTab = .today
            todayModel.openLogDeepLink(key: key, deps: model.deps)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            let engine = model.deps.healthSyncEngine
            Task { await engine.syncAll() }
        }
        .transaction { transaction in
            if model.deps.animationsDisabled {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }

    /// System → nil (match device), Light → .light, Dark → .dark.
    private var colorScheme: ColorScheme? {
        switch Appearance(rawValue: appearance) {
        case .light: .light
        case .dark: .dark
        case .system, nil: nil
        }
    }

    private var shell: some View {
        ZStack(alignment: .bottom) {
            DS.bg.ignoresSafeArea()

            switch model.selectedTab {
            case .today:
                TodayScreen(model: todayModel, deps: model.deps,
                            goInsights: { model.selectedTab = .insights },
                            signOut: { model.signOut() })
            case .trackers:
                TrackersScreen(model: trackersModel, deps: model.deps)
            case .insights:
                InsightsScreen(model: insightsModel, deps: model.deps)
            case .events:
                EventsScreen(model: eventsModel, deps: model.deps)
            }

            TabBarView(selected: $model.selectedTab)
        }
    }

}

#Preview {
    RootView(model: AppModel(deps: AppDependencies()))
}
