// InsightsInputBuilder.swift — DomainSnapshot → Insights chart-surface input
// (the prototype ScreenInsights). Same role/placement rationale as
// Today/Trackers/Detail/ EventsInputBuilder: the engine-touching pieces
// (StatsSnapshotBuilder day indexing, the StatsSnapshot that pearsonPair
// consumes) live in TrackerSnapshot, the sees-the-whole-stack bridge layer.
//
// One StatsSnapshotBuilder pass feeds the chart series, the event day
// offsets, AND the Pearson input, so indexing can never drift between the
// markers and the r badge.

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum InsightsInputBuilder {

    /// One selectable (chartable) tracker: spec + engine series + the
    /// latest logged value (prototype `latest(t.id)` —'s "Now …").
    public struct TrackerOption: Sendable, Equatable {
        public let id: UUID
        /// Stable itemId — demo string id for seeded trackers.
        public let axKey: String
        public let spec: TrackerSpec
        /// Engine series (StatsSnapshot.series) — chart + compare input.
        public let series: [StatsSeriesPoint]
        /// Last entry's value, nil when never logged.
        public let latestValue: EntryValue?

        public init(id: UUID, axKey: String, spec: TrackerSpec,
                    series: [StatsSeriesPoint], latestValue: EntryValue?) {
            self.id = id
            self.axKey = axKey
            self.spec = spec
            self.series = series
            self.latestValue = latestValue
        }
    }

    /// Everything the Insights chart surface needs for one snapshot.
    public struct InsightsInput: Sendable {
        /// Chartable trackers: ACTIVE, kind ≠ note, store order (createdAt,
        /// uuidString — declaration order for seeded fixtures); the
        /// selector chips and both pickers render exactly this list.
        public let options: [TrackerOption]
        /// Active events with resolved day offsets (markers + legend).
        public let chartEvents: [ChartEvent]
        /// Today's engine day index (StatsSnapshot.totalDays).
        public let totalDays: Int
        /// The full engine input — `pearsonPair` runs on ALL overlapping
        /// days (NOT range-restricted).
        public let stats: StatsSnapshot
        /// The auto-surfaced card sections (same engine pass).
        public let cards: InsightsCardsBuilder.Sections
        /// Active events — the pin sheet's event picker + the pinned-card
        /// re-evaluation lookups.
        public let pinEvents: [StoredEvent]
        /// "Pinned by you" cards: saved pins re-evaluated against THIS
        /// snapshot, most recent first.
        public let pinned: [PinnedCardData]

        public init(options: [TrackerOption], chartEvents: [ChartEvent],
                    totalDays: Int, stats: StatsSnapshot,
                    cards: InsightsCardsBuilder.Sections = .empty,
                    pinEvents: [StoredEvent] = [],
                    pinned: [PinnedCardData] = []) {
            self.options = options
            self.chartEvents = chartEvents
            self.totalDays = totalDays
            self.stats = stats
            self.cards = cards
            self.pinEvents = pinEvents
            self.pinned = pinned
        }
    }

    /// `dismissed` — the persisted suggestion dismissals
    /// (SettingsStore.dismissedSuggestions) feeding the topTags gate.
    public static func build(from snapshot: DomainSnapshot,
                             today: DayKey,
                             calendar: Calendar,
                             dismissed: [String] = []) -> InsightsInput {
        let built = StatsSnapshotBuilder.build(from: snapshot, today: today,
                                               calendar: calendar)

        let options = snapshot.activeTrackers
            .filter { $0.spec.kind != .note }
            .map { stored in
                TrackerOption(
                    id: stored.id,
                    axKey: SeedID.demoID(of: stored.id) ?? stored.id.uuidString,
                    spec: stored.spec,
                    series: built.snapshot.series[stored.id.uuidString] ?? [],
                    latestValue: snapshot.entries[stored.id]?.last?.value
                )
            }

        let chartEvents = snapshot.activeEvents.map { event in
            ChartEvent(id: SeedID.demoID(of: event.id) ?? event.id.uuidString,
                       day: built.dayIndex(of: event.day, calendar: calendar),
                       emoji: event.emoji,
                       title: event.title)
        }

        let pinEvents = snapshot.activeEvents
        return InsightsInput(options: options,
                             chartEvents: chartEvents,
                             totalDays: built.snapshot.totalDays,
                             stats: built.snapshot,
                             cards: InsightsCardsBuilder.sections(built: built,
                                                                  domain: snapshot,
                                                                  dismissed: dismissed),
                             pinEvents: pinEvents,
                             pinned: PinAnalysisBuilder.pinnedCards(
                                 pins: snapshot.pins,
                                 stats: built.snapshot,
                                 options: options,
                                 events: pinEvents))
    }
}
