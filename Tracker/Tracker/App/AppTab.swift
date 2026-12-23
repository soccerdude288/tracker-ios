// AppTab.swift — the four top-level tabs plus the deep-link/auth override
// value types. These types exist in Release too (fields on
// AppDependencies); only the launch-arg PARSER is DEBUG-gated
// (LaunchOverrides.swift).

import TrackerFixtures

/// `today | trackers | insights | events` — raw values are the prototype
/// tab ids and the `--uitest-screen=` argument values.
enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case today
    case trackers
    case insights
    case events

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .trackers: "Trackers"
        case .insights: "Insights"
        case .events: "Events"
        }
    }

    /// Prototype icon name (DS.symbol maps it to the SF Symbol).
    var iconName: String { rawValue }

    /// Tab-bar button id (canonical table).
    var axid: String {
        switch self {
        case .today: AXID.tabbarToday
        case .trackers: AXID.tabbarTrackers
        case .insights: AXID.tabbarInsights
        case .events: AXID.tabbarEvents
        }
    }

    /// Screen-container id for the tab's root view. App-local convention
    /// (`screen.<tab>`). AXID.swift holds the per-element ids.
    var screenAXID: String { "screen.\(rawValue)" }
}

/// Parsed `--uitest-screen=` target. Tab targets select the tab;
/// `detail:<axKey>` selects Trackers and TrackersViewModel presents that
/// tracker's detail sheet; `settings`/`report` parse now and no-op until
/// their sheets exist.
enum ScreenTarget: Equatable, Sendable {
    case tab(AppTab)
    case settings
    case report
    case detail(trackerID: String)
}

/// Parsed `--uitest-auth=` state. Stored on AppDependencies; consumed by
/// FakeAuthService — a no-op until then.
enum AuthOverride: String, Sendable {
    case signedIn
    case signedOut
}
