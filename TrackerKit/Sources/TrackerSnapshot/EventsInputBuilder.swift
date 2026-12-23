// EventsInputBuilder.swift — DomainSnapshot → Events-tab input. Same
// role/placement rationale as Today/Trackers/DetailInputBuilder: the timeline
// mapping plus the engine-backed piece the pure EventsListDerivation must not
// compute itself (layering) — the detail sheet's "What changed around this"
// event impacts (the prototype EventDetail: `computeEventImpacts([event],
// TRACKERS, {minConf:60, cap:6})`).

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum EventsInputBuilder {
    /// Event-detail impact gating.
    public static let detailMinConf = 60
    public static let detailCap = 6

    /// Item 3 empty-state copy (exact).
    public static let impactsEmptyCopy = "No clear shifts in your trackers near this date."

    /// Timeline input: every event (archived included — the derivation owns
    /// the exclusion rule), axKey = demo string id for seeded events.
    public static func events(from snapshot: DomainSnapshot) -> [EventListItemData] {
        snapshot.events.map { event in
            EventListItemData(
                id: event.id,
                axKey: SeedID.demoID(of: event.id) ?? event.id.uuidString,
                title: event.title,
                emoji: event.emoji,
                day: event.day,
                note: event.note,
                isArchived: event.isArchived
            )
        }
    }

    /// "What changed around this" cards for ONE event across all active
    /// trackers at engine defaults (W 42, lag 0), conf ≥ 60, cap 6 —
    /// exactly the prototype's EventDetail call. Returns [] when the id is
    /// unknown (deleted while the sheet was up).
    public static func detailImpacts(from snapshot: DomainSnapshot,
                                     eventID: UUID,
                                     today: DayKey,
                                     calendar: Calendar) -> [EventImpactCardData] {
        guard let event = snapshot.events.first(where: { $0.id == eventID })
        else { return [] }

        let built = StatsSnapshotBuilder.build(from: snapshot, today: today,
                                               calendar: calendar)
        let statsEvent = StatsEvent(id: event.id.uuidString,
                                    day: built.dayIndex(of: event.day,
                                                        calendar: calendar))
        let impacts = computeEventImpacts(built.snapshot,
                                          events: [statsEvent],
                                          trackers: built.snapshot.trackers,
                                          minConf: detailMinConf,
                                          cap: detailCap)

        var specByID: [String: TrackerSpec] = [:]
        for tracker in snapshot.activeTrackers {
            specByID[tracker.id.uuidString] = tracker.spec
        }
        return impacts.compactMap { impact in
            guard let spec = specByID[impact.tId],
                  let trackerID = UUID(uuidString: impact.tId)
            else { return nil }
            // Full init — the detail sheet renders the same expandable
            // EventImpactCard as the Insights section (prototype EventDetail
            // reuses the component verbatim, screen-events.).
            return EventImpactCardData(
                spec: spec,
                trackerAXKey: SeedID.demoID(of: trackerID) ?? impact.tId,
                eventAXKey: SeedID.demoID(of: event.id) ?? event.id.uuidString,
                eventTitle: event.title,
                eventEmoji: event.emoji,
                eventNote: event.note,
                delta: impact.delta,
                conf: impact.conf,
                sigLabel: impact.sig.rawValue,
                p: impact.p,
                effectLabel: impact.effect.rawValue,
                W: impact.W, lag: impact.lag,
                nB: impact.nB, nA: impact.nA,
                rawBefore: impact.rawBefore,
                rawAfter: impact.rawAfter
            )
        }
    }
}
