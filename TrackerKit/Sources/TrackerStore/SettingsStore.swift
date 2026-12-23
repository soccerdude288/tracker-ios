// SettingsStore.swift — per-device preferences.
//
// Settings are DEVICE-LOCAL: standard UserDefaults (not the App Group suite,
// and never CloudKit-synced). Keys are plain strings so SwiftUI
// `@AppStorage(SettingsKey.…)` can bind to the exact same storage; this class
// is the non-UI access path (defaults registration + typed accessors +
// tests).

import Foundation
import TrackerDomain

/// Appearance preference (a per-device Setting, NOT profile data — the
/// discrepancy resolution).
public enum Appearance: String, Sendable, Hashable, Codable, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
}

/// UserDefaults keys — shared with @AppStorage call sites. Extend, never rename.
public enum SettingsKey {
    public static let appearance = "settings.appearance"
    public static let remindersEnabled = "settings.remindersEnabled"
    public static let faceIdLock = "settings.faceIdLock"
    public static let analyticsOptIn = "settings.analyticsOptIn"
    public static let crashReports = "settings.crashReports"
    public static let icloudSync = "settings.icloudSync"
    public static let connectedHealthMetrics = "settings.connectedHealthMetrics"
    public static let dismissedSuggestions = "settings.dismissedSuggestions"
    public static let onboardingPending = "settings.onboardingPending"
}

/// Defaults: analytics OFF, crash reports ON, reminders ON, Face-ID lock ON
/// (prototype), appearance System, only Sleep Analysis connected. iCloud
/// sync defaults OFF — a deliberate override of the prototype's "On" stub:
/// sync is inert until the iCloud capability lands, so the stored flag must
/// reflect reality. These settings are DEVICE-LOCAL and explicitly excluded
/// from sync.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            SettingsKey.appearance: Appearance.system.rawValue,
            SettingsKey.remindersEnabled: true,
            SettingsKey.faceIdLock: true,
            SettingsKey.analyticsOptIn: false,
            SettingsKey.crashReports: true,
            SettingsKey.icloudSync: false,   // OFF until the capability
            SettingsKey.connectedHealthMetrics: Self.defaultHealthMetricMap,
            SettingsKey.dismissedSuggestions: [String](),
            SettingsKey.onboardingPending: false,
        ])
    }

    /// Per-metric default connections from the catalog (sleep only).
    static var defaultHealthMetricMap: [String: Bool] {
        Dictionary(
            uniqueKeysWithValues: HealthMetric.catalog.map { ($0.id, $0.connectedByDefault) }
        )
    }

    // MARK: - Typed accessors

    public var appearance: Appearance {
        get {
            defaults.string(forKey: SettingsKey.appearance)
                .flatMap(Appearance.init(rawValue:)) ?? .system
        }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.appearance) }
    }

    public var remindersEnabled: Bool {
        get { defaults.bool(forKey: SettingsKey.remindersEnabled) }
        set { defaults.set(newValue, forKey: SettingsKey.remindersEnabled) }
    }

    public var faceIdLock: Bool {
        get { defaults.bool(forKey: SettingsKey.faceIdLock) }
        set { defaults.set(newValue, forKey: SettingsKey.faceIdLock) }
    }

    public var analyticsOptIn: Bool {
        get { defaults.bool(forKey: SettingsKey.analyticsOptIn) }
        set { defaults.set(newValue, forKey: SettingsKey.analyticsOptIn) }
    }

    public var crashReports: Bool {
        get { defaults.bool(forKey: SettingsKey.crashReports) }
        set { defaults.set(newValue, forKey: SettingsKey.crashReports) }
    }

    public var icloudSync: Bool {
        get { defaults.bool(forKey: SettingsKey.icloudSync) }
        set { defaults.set(newValue, forKey: SettingsKey.icloudSync) }
    }

    /// Sync feature flag — the canonical accessor over the `icloudSync` key
    /// (same storage the Settings sheet's @AppStorage binds). DEFAULT FALSE:
    /// the CloudKit boot path stays unreachable until the iCloud capability
    /// lands AND the user opts in. Read once at boot
    /// (`TrackerStoreFactory.bootContainer`) — changes apply on next launch.
    public var syncEnabled: Bool {
        get { icloudSync }
        set { icloudSync = newValue }
    }

    /// Per-metric connection map, keyed by HealthMetric.id ("sleep", …).
    public var connectedHealthMetrics: [String: Bool] {
        get {
            (defaults.dictionary(forKey: SettingsKey.connectedHealthMetrics) as? [String: Bool])
                ?? Self.defaultHealthMetricMap
        }
        set { defaults.set(newValue, forKey: SettingsKey.connectedHealthMetrics) }
    }

    /// Dismissed suggested-to-track tag ids — persisted, feeds `topTags`.
    public var dismissedSuggestions: [String] {
        get { defaults.stringArray(forKey: SettingsKey.dismissedSuggestions) ?? [] }
        set { defaults.set(newValue, forKey: SettingsKey.dismissedSuggestions) }
    }

    /// Onboarding-pending flag. DEVICE- LOCAL "in-flight" semantics, NOT a
    /// per-account "completed" bit: set true on fresh sign-UP (the only
    /// entry into onboarding), cleared on completion/skip AND on any
    /// returning sign-in — so the boot gate (`onboarded = !pending`)
    /// resumes an interrupted first run but a restored session or returning
    /// sign-in never sees onboarding again.
    public var onboardingPending: Bool {
        get { defaults.bool(forKey: SettingsKey.onboardingPending) }
        set { defaults.set(newValue, forKey: SettingsKey.onboardingPending) }
    }

    public func dismissSuggestion(_ tagID: String) {
        var dismissed = dismissedSuggestions
        guard !dismissed.contains(tagID) else { return }
        dismissed.append(tagID)
        dismissedSuggestions = dismissed
    }
}
