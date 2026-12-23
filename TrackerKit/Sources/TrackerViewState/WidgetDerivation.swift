// WidgetDerivation.swift — the pure widget layer (reuses
// TodayDerivation).
//
// Three pieces, all UI-free and store-free (TrackerViewState charter):
//   • WidgetSnapshot — the versioned Codable payload the app writes to the
//     shared App Group container on every store change. It serializes the
//     EXACT TodayDerivation input (TodayTrackerData, entries trimmed to the
//     recent window by WidgetSnapshotBuilder in TrackerSnapshot), so the
//     widget extension derives its timeline content by running the SAME
//     TodayDerivation the app's Today tab runs — counts can never drift.
//   • WidgetTimelineDerivation — snapshot (+ injected today/hour) → the
//     content every widget family renders: completion ring (Lock circular),
//     "n left to log" line (Lock inline), and up to `maxRows` quick rows
//     with deep-link keys (Home medium). Nil snapshot (no App Group yet —
//     the entitlement is not set up) ⇒ placeholder content.
//   • WidgetDeepLink — the tracker://log/<axKey-or-uuid> URL scheme shared
//     by the widget rows and the app's onOpenURL handler.

import Foundation
import TrackerDomain

// MARK: - Snapshot payload (written by the app, read by the extension)

/// Versioned widget snapshot. `day` records the local day the app wrote it —
/// informational only: TodayDerivation counts entries ON the reader's
/// injected `today`, so a stale snapshot from yesterday correctly shows
/// today's check-ins as unlogged.
public struct WidgetSnapshot: Sendable, Equatable, Codable {
    public static let currentVersion = 1

    public var version: Int
    public var day: DayKey
    public var trackers: [TodayTrackerData]

    public init(version: Int = Self.currentVersion, day: DayKey,
                trackers: [TodayTrackerData]) {
        self.version = version
        self.day = day
        self.trackers = trackers
    }
}

// MARK: - Timeline content

/// One quick row on the medium widget. `key` doubles as the deep-link
/// target (`tracker://log/<key>`) and the stable identity.
public struct WidgetRow: Sendable, Equatable, Identifiable {
    /// The axKey: prototype string id for mock trackers, UUID string for
    /// user-created ones — same key TodayCard carries.
    public let key: String
    public let name: String
    public let emoji: String
    /// CSS-ish color token (TrackerSpec.color) — the view maps it.
    public let colorCSS: String
    /// True for Logged-today rows (check, value label); false for To-log /
    /// overdue rows (the tappable deep-link rows).
    public let logged: Bool
    /// Logged value label ("7.5h") — nil on unlogged rows.
    public let valueLabel: String?

    public var id: String { key }

    public init(key: String, name: String, emoji: String, colorCSS: String,
                logged: Bool, valueLabel: String? = nil) {
        self.key = key
        self.name = name
        self.emoji = emoji
        self.colorCSS = colorCSS
        self.logged = logged
        self.valueLabel = valueLabel
    }
}

/// Everything any widget family renders for one timeline entry.
public struct WidgetContent: Sendable, Equatable {
    /// Completion ring — TodayDerivation's dueDaily semantics (weekly and
    /// health trackers are never in the denominator).
    public let ring: RingModel
    /// Up to `maxRows` rows: overdue-weekly + To-log first (deep-linkable),
    /// then Logged-today fillers.
    public let rows: [WidgetRow]
    /// Unlogged dueDaily count (`ring.total - ring.done`).
    public let remaining: Int
    /// Lock inline text: "3 left to log" / "All logged today" /
    /// "No check-ins today".
    public let inlineText: String
    /// True when no snapshot could be read (no App Group container yet) —
    /// the views render sample content and disable deep links.
    public let isPlaceholder: Bool

    public init(ring: RingModel, rows: [WidgetRow], remaining: Int,
                inlineText: String, isPlaceholder: Bool = false) {
        self.ring = ring
        self.rows = rows
        self.remaining = remaining
        self.inlineText = inlineText
        self.isPlaceholder = isPlaceholder
    }
}

public enum WidgetTimelineDerivation {
    /// Medium-family row capacity.
    public static let defaultMaxRows = 3

    /// Snapshot → widget content via TodayDerivation (the same rules
    /// the app uses). Nil snapshot ⇒ placeholder.
    public static func content(from snapshot: WidgetSnapshot?, today: DayKey,
                               hour: Int,
                               maxRows: Int = defaultMaxRows) -> WidgetContent {
        guard let snapshot, snapshot.version == WidgetSnapshot.currentVersion
        else { return placeholder() }

        let state = TodayDerivation.derive(trackers: snapshot.trackers,
                                           today: today, hour: hour)
        var rows: [WidgetRow] = []
        // Loggable first (overdue weekly, then To log — Today's order), then
        // Logged-today fillers so a finished day still shows substance.
        for card in state.needsAttention + state.toLog {
            rows.append(WidgetRow(key: card.axKey, name: card.spec.name,
                                  emoji: card.spec.emoji,
                                  colorCSS: card.spec.color, logged: false))
        }
        for card in state.loggedToday {
            rows.append(WidgetRow(key: card.axKey, name: card.spec.name,
                                  emoji: card.spec.emoji,
                                  colorCSS: card.spec.color, logged: true,
                                  valueLabel: card.valueLabel))
        }
        let remaining = max(0, state.ring.total - state.ring.done)
        return WidgetContent(
            ring: state.ring,
            rows: Array(rows.prefix(maxRows)),
            remaining: remaining,
            inlineText: inlineText(remaining: remaining,
                                   total: state.ring.total,
                                   hasRows: !rows.isEmpty)
        )
    }

    /// "3 left to log" (spec wording) / "1 left to log" / "All logged
    /// today" / "No check-ins today".
    static func inlineText(remaining: Int, total: Int, hasRows: Bool) -> String {
        if total == 0 && !hasRows { return "No check-ins today" }
        if remaining == 0 { return "All logged today" }
        return "\(remaining) left to log"
    }

    /// Sample content for redacted/placeholder rendering and the no-App-
    /// Group degraded state (the entitlement is not set up yet).
    public static func placeholder() -> WidgetContent {
        WidgetContent(
            ring: RingModel(done: 1, total: 3),
            rows: [
                WidgetRow(key: "mood", name: "Mood", emoji: "🙂",
                          colorCSS: "var(--teal)", logged: false),
                WidgetRow(key: "sleep", name: "Sleep", emoji: "🌙",
                          colorCSS: "var(--lav)", logged: false),
                WidgetRow(key: "energy", name: "Energy", emoji: "⚡️",
                          colorCSS: "var(--amber)", logged: true,
                          valueLabel: "4"),
            ],
            remaining: 2,
            inlineText: "2 left to log",
            isPlaceholder: true
        )
    }
}

// MARK: - Deep link (tracker://log/<axKey-or-uuid>)

/// The widget→app deep-link scheme. Rows on the medium widget link to
/// `tracker://log/<key>`; the app's onOpenURL parses it back and opens the
/// matching Today log sheet. The --uitest infrastructure can reuse it.
public enum WidgetDeepLink {
    public static let scheme = "tracker"
    public static let logHost = "log"

    /// `tracker://log/<key>` — keys are axKeys (lowercase slugs) or UUID
    /// strings; both are URL-path-safe, percent-encoding defends the rest.
    public static func logURL(forKey key: String) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = logHost
        components.path = "/" + key
        return components.url
    }

    /// Inverse of `logURL(forKey:)` — nil for anything that is not a
    /// well-formed log link.
    public static func logKey(from url: URL) -> String? {
        guard url.scheme?.lowercased() == scheme,
              url.host?.lowercased() == logHost else { return nil }
        let key = url.lastPathComponent
        guard !key.isEmpty, key != "/" else { return nil }
        return key
    }
}
