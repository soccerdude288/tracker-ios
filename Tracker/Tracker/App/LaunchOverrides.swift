// LaunchOverrides.swift — the --uitest-* launch-argument parser
// (canonical). DEBUG builds ONLY — the whole file compiles out of Release.
// Single-token `--key=value` form; one struct, consumed once by
// AppDependencies at boot.

#if DEBUG

import Foundation
import TrackerDomain
import TrackerSnapshot

struct LaunchOverrides: Equatable {
    /// `--uitest-seed=mock|empty|fresh|min|stats-edge` — any seed implies
    /// an in-memory store.
    var seed: SeedScenario?
    /// `--uitest-today=YYYY-MM-DD` — freezes the clock at 14:00 local.
    var today: DayKey?
    /// `--uitest-screen=<tab|settings|report|detail:id>` — post-launch deep link.
    var screen: ScreenTarget?
    /// `--uitest-auth=signedIn|signedOut` — FakeAuthService initial state
    /// (overrides the seed default — `fresh` ⇒ signedOut, else signedIn).
    var auth: AuthOverride?
    /// `--uitest-auth-outcome=success|error` — FakeAuthService scripted
    /// outcome. "Cancel" is a UI act on the prompt sheet, not a service
    /// outcome, so it has no argument.
    var authOutcome: FakeAuthService.Outcome?
    /// `--uitest-disable-animations` flag.
    var disableAnimations = false
    /// `--uitest-keep-dismissals` flag: seeded launches RESET the persisted
    /// suggestion dismissals for test isolation (UserDefaults is
    /// device-global, unlike the in-memory seeded store); this flag skips
    /// the reset so the dismiss → relaunch → still-absent path is testable.
    var keepDismissals = false
    /// True when ANY `--uitest-*` argument is present: UI-test launches
    /// always get the fakes — the live UNUserNotificationCenter is never
    /// touched under the contract.
    var isUITest = false

    static func parse(_ arguments: [String]) -> LaunchOverrides {
        var parsed = LaunchOverrides()
        for argument in arguments {
            if argument.hasPrefix("--uitest") { parsed.isUITest = true }
            if let value = value(of: "--uitest-seed", in: argument) {
                parsed.seed = SeedScenario(rawValue: value)
            } else if let value = value(of: "--uitest-today", in: argument) {
                parsed.today = dayKey(value)
            } else if let value = value(of: "--uitest-screen", in: argument) {
                parsed.screen = screenTarget(value)
            } else if let value = value(of: "--uitest-auth", in: argument) {
                parsed.auth = AuthOverride(rawValue: value)
            } else if let value = value(of: "--uitest-auth-outcome", in: argument) {
                parsed.authOutcome = FakeAuthService.Outcome(rawValue: value)
            } else if argument == "--uitest-disable-animations" {
                parsed.disableAnimations = true
            } else if argument == "--uitest-keep-dismissals" {
                parsed.keepDismissals = true
            }
        }
        return parsed
    }

    // MARK: - pieces

    private static func value(of key: String, in argument: String) -> String? {
        guard argument.hasPrefix(key + "=") else { return nil }
        return String(argument.dropFirst(key.count + 1))
    }

    /// "YYYY-MM-DD" → DayKey (nil for anything malformed).
    static func dayKey(_ raw: String) -> DayKey? {
        let parts = raw.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, raw.split(separator: "-").count == 3 else { return nil }
        guard (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        return DayKey(year: parts[0], month: parts[1], day: parts[2])
    }

    static func screenTarget(_ raw: String) -> ScreenTarget? {
        if let tab = AppTab(rawValue: raw) { return .tab(tab) }
        if raw == "settings" { return .settings }
        if raw == "report" { return .report }
        if raw.hasPrefix("detail:") {
            let id = String(raw.dropFirst("detail:".count))
            return id.isEmpty ? nil : .detail(trackerID: id)
        }
        return nil
    }
}

#endif
