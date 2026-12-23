// SettingsDerivation.swift — pure Settings-surface derivations. Route model,
// profile strings (member-since per prototype `profile.since` "Jan 2026"),
// main-page row details, Apple-Health header copy, appearance option cards,
// edit-profile save semantics, the archived-items derivation, the export
// counts page labels , and the delete-all confirm copy.
//
// No store/UI imports — the appearance VALUES are the raw strings shared
// with TrackerStore.Appearance ("System"/"Light"/"Dark"); a unit test on
// the store side pins the two in sync.

import Foundation
import TrackerDomain

// MARK: - Route stack

/// The settings sheet's internal route: `main → sub-page`, one level deep.
/// The Doctor-report row is NOT a route: it closes Settings and then
/// presents the Report sheet (sequenced, not stacked) — removed the
/// placeholder route.
public enum SettingsRoute: String, Sendable, Hashable, CaseIterable {
    case main, profile, health, appearance, widgets, privacy, export,
         archived

    /// Header title per page (prototype SettingsHeader).
    public var title: String {
        switch self {
        case .main: "Settings"
        case .profile: "Edit profile"
        case .health: "Apple Health"
        case .appearance: "Appearance"
        case .widgets: "Widgets"
        case .privacy: "Privacy & security"
        case .export: "Export data"
        case .archived: "Archived"
        }
    }

    /// Sub-routes show the back chevron; `main` shows close.
    public var showsBack: Bool { self != .main }
}

// MARK: - Derivation

public enum SettingsDerivation {

    // ── profile / footer ────────────────────

    /// "Jan 2026" — the prototype `profile.since` format (member-since month).
    public static func sinceLabel(_ day: DayKey) -> String {
        "\(DetailDerivation.monthShort[day.month - 1]) \(day.year)"
    }

    /// Footer verbatim: "Tracker v1.0 · member since {since}".
    public static func footerText(sinceLabel: String) -> String {
        "Tracker v1.0 · member since \(sinceLabel)"
    }

    /// Edit-profile save: trims both fields; an emptied field falls back to
    /// its prior value.
    public static func savedProfile(
        name: String, email: String,
        priorName: String, priorEmail: String
    ) -> (name: String, email: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmedName.isEmpty ? priorName : trimmedName,
                trimmedEmail.isEmpty ? priorEmail : trimmedEmail)
    }

    /// "Save changes" is disabled while the TRIMMED name is empty.
    public static func canSaveProfile(name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // ── main-page row details ──────────────────────────────────

    /// Apple Health detail: "{n} connected" when n ≥ 1 else "Off".
    public static func healthDetail(connected: Int) -> String {
        connected >= 1 ? "\(connected) connected" : "Off"
    }

    /// Health page header: "{c} of {t} metrics syncing".
    public static func healthHeader(connected: Int, total: Int) -> String {
        "\(connected) of \(total) metrics syncing"
    }

    /// Header copy, verbatim.
    public static let healthHeaderCopy =
        "Synced metrics fill matching trackers automatically — no manual logging needed."

    /// Apple Health metric-row detail: the auto-fill range in the catalog
    /// unit — "3–10 h", "0–20000 steps".
    public static func healthMetricDetail(_ metric: HealthMetric) -> String {
        let rule = metric.rule
        return "\(rule.min)–\(rule.max) \(metric.unit)"
    }

    /// Archived detail: the combined count, or "None" when zero.
    public static func archivedDetail(count: Int) -> String {
        count > 0 ? "\(count)" : "None"
    }

    // ── appearance ────────────────────────────

    /// One appearance option card: value (== TrackerStore.Appearance raw),
    /// subtitle, emoji. Order fixed: System / Light / Dark.
    public struct AppearanceOption: Sendable, Equatable, Identifiable {
        public let value: String
        public let subtitle: String
        public let emoji: String
        public var id: String { value }

        public init(value: String, subtitle: String, emoji: String) {
            self.value = value
            self.subtitle = subtitle
            self.emoji = emoji
        }
    }

    public static let appearanceOptions: [AppearanceOption] = [
        AppearanceOption(value: "System", subtitle: "Match device", emoji: "📱"),
        AppearanceOption(value: "Light", subtitle: "Always light", emoji: "☀️"),
        AppearanceOption(value: "Dark", subtitle: "Always dark", emoji: "🌙"),
    ]

    /// iCloud Sync footnote (posture: data lives in the user's own iCloud,
    /// syncs across their devices, invisible to us; analysis runs on
    /// device). Also notes the two realities: the flag applies on the next
    /// launch (the container is built once at boot) and stays inert until
    /// the iCloud capability ships.
    public static let icloudSyncFooter =
        "Your data lives in your own iCloud, syncs across your devices, and "
        + "is invisible to us — analysis runs on device. Sync applies on your "
        + "next launch, once iCloud is enabled for this build."

    // ── privacy ─────────────────────────────────────────

    /// Footer, verbatim.
    public static let privacyFooter =
        "Your tracking data stays on this device and is protected by iOS file encryption."

    /// Minimal invented copy — the two-step delete-all confirm. Step 1 is
    /// the destructive row; step 2 this dialog.
    public static let deleteAllTitle = "Delete all data?"
    public static let deleteAllMessage =
        "This permanently deletes all trackers, entries, events, tags, and pins. This can’t be undone."
    public static let deleteAllConfirmLabel = "Delete everything"

    // ── export shell (generation lands) ───

    /// "{n} rows" with thousands grouping ("1,240 rows") — pure, no
    /// locale-dependent NumberFormatter.
    public static func rowsLabel(_ n: Int) -> String {
        "\(grouped(n)) rows"
    }

    static func grouped(_ n: Int) -> String {
        let digits = Array(String(n))
        var out: [Character] = []
        for (i, ch) in digits.enumerated() {
            let remaining = digits.count - i
            if i > 0, remaining % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return String(out)
    }

    // ── archived items ──────────────────────────────────

    /// Empty-state copy, verbatim.
    public static let archivedEmptyCopy =
        "Nothing archived. Archive a tracker or event to tuck it away without losing its history."

    /// One archived row's input (snapshot-shaped value data).
    public struct ArchivedItemData: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// Stable itemId (prototype string id for mock, else UUID).
        public let axKey: String
        public let name: String
        public let emoji: String
        public let isArchived: Bool

        public init(id: UUID, axKey: String? = nil, name: String,
                    emoji: String, isArchived: Bool) {
            self.id = id
            self.axKey = axKey ?? id.uuidString
            self.name = name
            self.emoji = emoji
            self.isArchived = isArchived
        }
    }

    /// Everything the Archived page renders (two groups).
    public struct ArchivedState: Sendable, Equatable {
        public let trackers: [ArchivedItemData]
        public let events: [ArchivedItemData]
        public var totalCount: Int { trackers.count + events.count }
        public var isEmpty: Bool { trackers.isEmpty && events.isEmpty }

        public init(trackers: [ArchivedItemData], events: [ArchivedItemData]) {
            self.trackers = trackers
            self.events = events
        }
    }

    /// Owns the inclusion rule: archived-only, input order preserved.
    public static func deriveArchived(
        trackers: [ArchivedItemData], events: [ArchivedItemData]
    ) -> ArchivedState {
        ArchivedState(
            trackers: trackers.filter(\.isArchived),
            events: events.filter(\.isArchived)
        )
    }
}
