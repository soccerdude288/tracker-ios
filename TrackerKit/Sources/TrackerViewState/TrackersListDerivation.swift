// TrackersListDerivation.swift — the pure Trackers-tab list derivation.
// Input is snapshot-shaped value data (one item per tracker, entries
// ascending by day, archived flagged); output is everything the list
// renders: rows in store order (createdAt — declaration order for the seeded
// demo catalog), the count subtitle, and the empty-state flag (the port
// addition).
//
// Prototype counterpart: `ScreenTrackers`/`TrackerRow`. Row
// anatomy: tile · name · "cue · (HealthBadge | kind chip)" · sparkline over
// the latest-value label. The cue derives from cadence (cueFor — production
// has no bespoke per-tracker cue strings), the kind chip uses KindChip.label
// ("{min}–{max}" port fix), the latest label is valLabel of the last entry
// or "—", and the sparkline is SparklineModel over the normalized full
// series (last 22 non-nil points; <2 points renders the empty fixed-size
// spacer).

import Foundation
import TrackerDomain

// MARK: - Input (DomainSnapshot-shaped value data)

/// One tracker + its entries (ascending by day), archived included so the
/// derivation owns the exclusion rule. Entries reuse TodayEntryData; the
/// list ignores `userLogged` (sparkline/latest cover the whole series,
/// auto-filled rows included — prototype SERIES parity).
public struct TrackerListItemData: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var spec: TrackerSpec
    /// Stable accessibility itemId: prototype string id for mock trackers,
    /// the UUID string for user-created ones.
    public var axKey: String
    public var isArchived: Bool
    public var entries: [TodayEntryData]

    public init(id: UUID = UUID(), spec: TrackerSpec, axKey: String? = nil,
                isArchived: Bool = false, entries: [TodayEntryData] = []) {
        self.id = id
        self.spec = spec
        self.axKey = axKey ?? spec.id
        self.isArchived = isArchived
        self.entries = entries
    }
}

// MARK: - Output

/// Per-row view state (row anatomy).
public struct TrackerListRow: Sendable, Equatable, Identifiable {
    /// Store identity — edit/detail target.
    public let id: UUID
    /// Accessibility itemId (`trackers.row.<axKey>`).
    public let axKey: String
    public let spec: TrackerSpec
    /// "Every day" / "Every evening" / "Anytime".
    public let cue: String
    /// Kind chip text ("0–5", "3 options", "Number (h)", …) — shown when
    /// the row is not health-synced (shows HealthBadge instead).
    public let kindLabel: String
    public let showsHealthBadge: Bool
    /// Full series mapped through `normVal` (nil for note entries) — the
    /// Sparkline view input; SparklineModel windows to the last 22 non-nil.
    public let normalizedValues: [Double?]
    /// `valLabel` of the latest entry, "—" with no entries.
    public let latestValueLabel: String
    /// Kind is locked once entries exist (feeds the edit form).
    public let hasEntries: Bool

    /// Sparkline path points at the default 64×26 canvas (`[]` means the
    /// view renders the empty fixed-size spacer).
    public var sparklinePoints: [SparklinePoint] {
        SparklineModel.points(normalizedValues: normalizedValues)
    }

    public init(id: UUID, axKey: String, spec: TrackerSpec, cue: String,
                kindLabel: String, showsHealthBadge: Bool,
                normalizedValues: [Double?], latestValueLabel: String,
                hasEntries: Bool) {
        self.id = id
        self.axKey = axKey
        self.spec = spec
        self.cue = cue
        self.kindLabel = kindLabel
        self.showsHealthBadge = showsHealthBadge
        self.normalizedValues = normalizedValues
        self.latestValueLabel = latestValueLabel
        self.hasEntries = hasEntries
    }
}

/// Everything the Trackers list renders.
public struct TrackersListState: Sendable, Equatable {
    /// Active trackers only, input (store/creation) order preserved.
    public let rows: [TrackerListRow]
    /// `"{count} things tracked on their own schedule."` — count = active
    /// trackers (prototype string verbatim, no singularization).
    public let countSubtitle: String
    /// Zero active trackers → empty placeholder + dashed button.
    public var isEmpty: Bool { rows.isEmpty }

    public init(rows: [TrackerListRow], countSubtitle: String) {
        self.rows = rows
        self.countSubtitle = countSubtitle
    }
}

// MARK: - Derivation

public enum TrackersListDerivation {
    /// The whole list from snapshot-shaped values (pure).
    public static func derive(trackers: [TrackerListItemData]) -> TrackersListState {
        let rows = trackers.filter { !$0.isArchived }.map { t in
            TrackerListRow(
                id: t.id,
                axKey: t.axKey,
                spec: t.spec,
                cue: cueFor(t.spec.cadence),
                kindLabel: KindChip.label(for: t.spec),
                showsHealthBadge: t.spec.health,
                normalizedValues: t.entries.map { normVal(t.spec, $0.value) },
                latestValueLabel: t.entries.last.map { valLabel(t.spec, $0.value) }
                    ?? "—",
                hasEntries: !t.entries.isEmpty
            )
        }
        return TrackersListState(
            rows: rows,
            countSubtitle: "\(rows.count) things tracked on their own schedule."
        )
    }
}
