// SettingsSmokeTests.swift — Tier-1 construction smokes for the Settings
// surface. Behavior lives in the package-tested
// SettingsDerivation/SettingsStore; the flows are covered by
// TrackerUITests/SettingsTests. The Widgets page smoke is the "renders all
// three preview blocks" assertion at the construction tier (no snapshot
// infra — precedent).

import Foundation
import Testing
import TrackerStore
import TrackerViewState
@testable import Tracker

@Suite("Settings surface constructs")
@MainActor
struct SettingsSmokeTests {

    @Test func sheetAndStaticPagesConstruct() {
        let deps = AppDependencies()
        _ = SettingsSheet(deps: deps, dismiss: {}, signOut: {},
                          openReport: {})                  // @State model — no .body
        _ = SettingsAppearancePage().body                  // Cards
        _ = SettingsWidgetsPage().body                     // Previews
        for route in SettingsRoute.allCases {
            _ = SettingsHeader(route: route, goBack: {}, onClose: {}).body
        }
    }

    @Test func modelPagesConstruct() {
        let deps = AppDependencies()
        let model = SettingsViewModel()
        _ = SettingsMainPage(model: model, deps: deps, dismiss: {}, signOut: {},
                             openReport: {}).body
        _ = SettingsProfilePage(model: model, deps: deps).body
        _ = SettingsHealthPage(model: model, deps: deps).body
        _ = SettingsPrivacyPage(model: model, deps: deps, dismiss: {}).body
        _ = SettingsExportPage(model: model, deps: deps).body
        _ = ArchivedItemsView(model: model, deps: deps).body
    }

    /// The route stack starts on `main` and the profile editor seeds its
    /// draft from the stored profile (entry path).
    @Test func viewModel_routeAndProfileDraft() {
        let model = SettingsViewModel()
        #expect(model.route == .main)                      // Root
        model.openProfileEditor()
        #expect(model.route == .profile)
        #expect(model.draftName.isEmpty)                   // no profile yet
    }

    /// The biometric seam: the fake is scriptable, the protocol is what
    /// AppDependencies vends (Face ID itself is not set up yet).
    @Test func biometricSeam_fakeOutcomes() async {
        let ok = FakeBiometricAuthenticator(available: true, succeeds: true)
        #expect(ok.canAuthenticate())
        #expect(await ok.authenticate(reason: "unlock"))

        let cancel = FakeBiometricAuthenticator(available: true, succeeds: false)
        #expect(!(await cancel.authenticate(reason: "unlock")))

        let none = FakeBiometricAuthenticator(available: false, succeeds: true)
        #expect(!none.canAuthenticate())
        #expect(!(await none.authenticate(reason: "unlock")))
    }
}
