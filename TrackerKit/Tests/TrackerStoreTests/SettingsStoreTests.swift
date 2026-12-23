// SettingsStoreTests.swift — defaults + persistence. Each test runs
// against an isolated UserDefaults suite.

import Foundation
import Testing
import TrackerDomain
@testable import TrackerStore

@Suite struct SettingsStoreTests {
    private func makeSuite() -> (UserDefaults, String) {
        let name = "m07-settings-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    @Test func specDefaults_matchSpecDomain2_6() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)

        #expect(settings.appearance == .system)
        #expect(settings.remindersEnabled == true)
        #expect(settings.faceIdLock == true)
        #expect(settings.analyticsOptIn == false)       // default OFF
        #expect(settings.crashReports == true)
        // Reality fix: sync defaults OFF (the prototype's "On" stub is
        // superseded — the capability is not set up yet; see syncEnabled).
        #expect(settings.icloudSync == false)
        #expect(settings.dismissedSuggestions.isEmpty)

        // Only Sleep Analysis connected by default (catalog).
        let metrics = settings.connectedHealthMetrics
        #expect(metrics["sleep"] == true)
        #expect(metrics.filter { $0.value }.count == 1)
        #expect(metrics.count == HealthMetric.catalog.count)
    }

    @Test func mutations_persistAcrossInstancesOnTheSameSuite() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }

        let first = SettingsStore(defaults: defaults)
        first.appearance = .dark
        first.analyticsOptIn = true
        first.connectedHealthMetrics["steps"] = true

        let second = SettingsStore(defaults: defaults)
        #expect(second.appearance == .dark)
        #expect(second.analyticsOptIn == true)
        #expect(second.connectedHealthMetrics["steps"] == true)
        #expect(second.connectedHealthMetrics["sleep"] == true)
    }

    /// Every Settings-surface toggle round-trips through a fresh instance
    /// on the same suite (the @AppStorage bindings share these exact keys,
    /// so this pins the persistence the sheet relies on).
    @Test func toggles_roundTripAcrossInstances() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }

        let first = SettingsStore(defaults: defaults)
        first.remindersEnabled = false
        first.faceIdLock = false
        first.crashReports = false
        first.icloudSync = false
        first.analyticsOptIn = true
        first.appearance = .light

        let second = SettingsStore(defaults: defaults)
        #expect(second.remindersEnabled == false)
        #expect(second.faceIdLock == false)
        #expect(second.crashReports == false)
        #expect(second.icloudSync == false)
        #expect(second.analyticsOptIn == true)
        #expect(second.appearance == .light)
    }

    /// The sync feature flag — defaults OFF, `syncEnabled` aliases the
    /// `icloudSync` key (one storage cell shared with the sheet's
    /// @AppStorage), and the toggle round-trips across instances. The boot
    /// factory reads it once per launch, so persistence IS the contract.
    @Test func syncFlag_defaultsOff_aliasesIcloudKey_roundTrips() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = SettingsStore(defaults: defaults)
        #expect(settings.syncEnabled == false)
        #expect(settings.icloudSync == false)

        settings.syncEnabled = true
        #expect(settings.icloudSync == true)                          // alias
        #expect(defaults.bool(forKey: SettingsKey.icloudSync) == true) // same key
        #expect(SettingsStore(defaults: defaults).syncEnabled == true) // persists

        settings.icloudSync = false
        #expect(settings.syncEnabled == false)
    }

    /// connecting/disconnecting metrics moves the connected count the
    /// main-page detail derives from.
    @Test func connectedHealthMetrics_countFollowsToggles() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)

        #expect(settings.connectedHealthMetrics.values.filter { $0 }.count == 1)
        var map = settings.connectedHealthMetrics
        map["steps"] = true
        map["weight"] = true
        settings.connectedHealthMetrics = map
        #expect(settings.connectedHealthMetrics.values.filter { $0 }.count == 3)

        map["sleep"] = false
        map["steps"] = false
        map["weight"] = false
        settings.connectedHealthMetrics = map
        #expect(settings.connectedHealthMetrics.values.filter { $0 }.count == 0)
    }

    /// The Appearance raw values are the exact strings the pure
    /// SettingsDerivation.appearanceOptions cards use ("System"/
    /// "Light"/"Dark") — pinned here since the two live in different
    /// modules with no shared dependency.
    @Test func appearanceRawValues_matchTheOptionCardStrings() {
        #expect(Appearance.allCases.map(\.rawValue) == ["System", "Light", "Dark"])
    }

    @Test func dismissedSuggestions_persistAndDeduplicate() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)

        settings.dismissSuggestion("caffeine")
        settings.dismissSuggestion("alcohol")
        settings.dismissSuggestion("caffeine")
        #expect(settings.dismissedSuggestions == ["caffeine", "alcohol"])
    }

    /// The onboarding-pending flag defaults false (a returning sign-in /
    /// restored session never sees onboarding) and round-trips across
    /// instances (relaunch mid-onboarding resumes it; completion persists
    /// "never again").
    @Test func onboardingPending_defaultsFalse_andRoundTrips() {
        let (defaults, name) = makeSuite()
        defer { defaults.removePersistentDomain(forName: name) }

        let first = SettingsStore(defaults: defaults)
        #expect(first.onboardingPending == false)
        first.onboardingPending = true
        #expect(SettingsStore(defaults: defaults).onboardingPending == true)
        first.onboardingPending = false
        #expect(SettingsStore(defaults: defaults).onboardingPending == false)
    }
}
