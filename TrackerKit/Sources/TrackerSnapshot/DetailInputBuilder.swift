// DetailInputBuilder.swift — DomainSnapshot → tracker-detail input. Same
// role/placement rationale as Today/TrackersInputBuilder, plus the
// engine-backed pieces the pure DetailDerivation must not compute itself
// (layering): the Links stat count (computeEventImpacts, conf ≥ 80) and the
// chart inputs (engine series + event day offsets + totalDays) that
// TrendChartView/ChartModel consume. One StatsSnapshotBuilder pass feeds
// both, so day indexing can't drift.

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum DetailInputBuilder {
    /// Detail Links tile gating (prototype app.—
    /// `computeEventImpacts(events, TRACKERS, {minConf:80, cap:99})`).
    public static let linksMinConf = 80
    public static let linksCap = 99

    /// Everything TrackerDetail needs for one tracker.
    public struct DetailInput: Sendable {
        public let trackerID: UUID
        public let spec: TrackerSpec
        /// Stable itemId — demo string id for mock trackers.
        public let axKey: String
        public let isArchived: Bool
        /// Ascending by day, note/tags included (recent rows + edit prefill).
        public let entries: [DetailEntryData]
        /// Event-impact links for THIS tracker (conf ≥ 80).
        public let linksCount: Int
        // ── chart inputs (TrendChartView / ChartModel) ──
        public let series: [StatsSeriesPoint]
        public let chartEvents: [ChartEvent]
        public let totalDays: Int
    }

    /// Build the detail input for `trackerID`; nil when the id is unknown.
    /// Archived trackers still resolve (spec/entries from the domain
    /// snapshot) but are excluded from the engine input, so their links
    /// count is 0 and their chart series empty.
    public static func build(from snapshot: DomainSnapshot,
                             trackerID: UUID,
                             today: DayKey,
                             calendar: Calendar) -> DetailInput? {
        guard let stored = snapshot.trackers.first(where: { $0.id == trackerID })
        else { return nil }

        let built = StatsSnapshotBuilder.build(from: snapshot, today: today,
                                               calendar: calendar)
        let impacts = computeEventImpacts(built.snapshot,
                                          events: built.snapshot.events,
                                          trackers: built.snapshot.trackers,
                                          minConf: linksMinConf, cap: linksCap)
        let uuidString = trackerID.uuidString
        let chartEvents = snapshot.activeEvents.map { event in
            ChartEvent(id: SeedID.demoID(of: event.id) ?? event.id.uuidString,
                       day: built.dayIndex(of: event.day, calendar: calendar),
                       emoji: event.emoji,
                       title: event.title)
        }

        return DetailInput(
            trackerID: trackerID,
            spec: stored.spec,
            axKey: SeedID.demoID(of: trackerID) ?? uuidString,
            isArchived: stored.isArchived,
            entries: (snapshot.entries[trackerID] ?? []).map { entry in
                DetailEntryData(day: entry.day, value: entry.value,
                                note: entry.note, tags: entry.tags)
            },
            linksCount: impacts.filter { $0.tId == uuidString }.count,
            series: built.snapshot.series[uuidString] ?? [],
            chartEvents: chartEvents,
            totalDays: built.snapshot.totalDays
        )
    }
}
