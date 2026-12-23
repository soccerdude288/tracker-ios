// PinAnalysisBuilder.swift — pin-a-link engine calls (the prototype
// ManualLink + the pinned mapping in ScreenInsights). Lives in
// TrackerSnapshot for the reason: the preview and every pinned card CALL
// the engine's golden-tested `eventImpact` / `connectionFor` directly (NO
// threshold gating — nil only via the data-sufficiency gates), so rendered
// values are the golden-verified outputs by construction.
//
// Pins store parameters; this builder re-runs the analysis on every render
// so pinned cards stay live as data changes. A pin whose analysis returns
// nil (or whose tracker/event has been archived/deleted) is HIDDEN from the
// list; the record is retained.

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum PinAnalysisBuilder {

    // ── live preview ────────────────────────────────

    /// The sheet's Result preview for a complete draft; nil ⇒ the
    /// "Not enough overlapping data yet." state.
    public static func preview(draft: PinDraft,
                               stats: StatsSnapshot,
                               options: [InsightsInputBuilder.TrackerOption],
                               events: [StoredEvent]) -> PinPreviewData? {
        switch draft {
        case .impact(let eventID, let trackerID, let windowDays, let lagDays):
            guard let hit = impactHit(eventID: eventID, trackerID: trackerID,
                                      W: windowDays, lag: lagDays,
                                      stats: stats, options: options,
                                      events: events) else { return nil }
            return PinPreviewData(eventSpec: hit.spec,
                                  delta: hit.impact.delta,
                                  conf: hit.impact.conf,
                                  sigLabel: hit.impact.sig.rawValue,
                                  rawBefore: hit.impact.rawBefore,
                                  rawAfter: hit.impact.rawAfter)
        case .connection(let aID, let bID):
            guard let hit = connectionHit(aID: aID, bID: bID,
                                          stats: stats, options: options)
            else { return nil }
            return PinPreviewData(
                connectionRText: InsightsChartDerivation.rBadgeText(hit.conn.r),
                r: hit.conn.r,
                conf: hit.conn.conf,
                sigLabel: hit.conn.sig.rawValue)
        }
    }

    // ── Pinned by you ────────────────────────────

    /// Saved pins → re-evaluated cards, most recent first (new pins
    /// prepend; ties broken by id for determinism). Pins whose analysis
    /// returns nil or whose referents vanished are skipped (record
    /// retained, card hidden).
    public static func pinnedCards(pins: [PinnedLink],
                                   stats: StatsSnapshot,
                                   options: [InsightsInputBuilder.TrackerOption],
                                   events: [StoredEvent]) -> [PinnedCardData] {
        pins.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        .compactMap { pin -> PinnedCardData? in
            switch pin.mode {
            case .event:
                guard let eventID = pin.eventID,
                      let hit = impactHit(
                          eventID: eventID, trackerID: pin.trackerAID,
                          W: pin.windowDays ?? StatsConstants.eventWindow,
                          lag: pin.lagDays ?? StatsConstants.eventLagDefault,
                          stats: stats, options: options, events: events)
                else { return nil }
                let card = EventImpactCardData(
                    spec: hit.spec,
                    trackerAXKey: hit.trackerAX,
                    eventAXKey: hit.eventAX,
                    eventTitle: hit.event.title,
                    eventEmoji: hit.event.emoji,
                    eventNote: hit.event.note,
                    delta: hit.impact.delta,
                    conf: hit.impact.conf,
                    sigLabel: hit.impact.sig.rawValue,
                    p: hit.impact.p,
                    effectLabel: hit.impact.effect.rawValue,
                    W: hit.impact.W, lag: hit.impact.lag,
                    nB: hit.impact.nB, nA: hit.impact.nA,
                    rawBefore: hit.impact.rawBefore,
                    rawAfter: hit.impact.rawAfter)
                return PinnedCardData(pinID: pin.id,
                                      axKey: "\(hit.eventAX).\(hit.trackerAX)",
                                      card: .impact(card))
            case .connection:
                guard let bID = pin.trackerBID,
                      let hit = connectionHit(aID: pin.trackerAID, bID: bID,
                                              stats: stats, options: options)
                else { return nil }
                let card = ConnectionCardData(
                    aAXKey: hit.aAX, bAXKey: hit.bAX,
                    aEmoji: hit.aSpec.emoji, bEmoji: hit.bSpec.emoji,
                    aColorCSS: hit.aSpec.color, bColorCSS: hit.bSpec.color,
                    aName: hit.aSpec.name, bName: hit.bSpec.name,
                    rText: InsightsChartDerivation.rBadgeText(hit.conn.r),
                    r: hit.conn.r, n: hit.conn.n, p: hit.conn.p,
                    conf: hit.conn.conf, sigLabel: hit.conn.sig.rawValue)
                return PinnedCardData(pinID: pin.id,
                                      axKey: "\(hit.aAX).\(hit.bAX)",
                                      card: .connection(card))
            }
        }
    }

    // ── shared engine lookups ──────────────────────────────────

    private struct ImpactHit {
        let impact: EventImpact
        let spec: TrackerSpec
        let trackerAX: String
        let event: StoredEvent
        let eventAX: String
    }

    /// Manual override: `eventImpact(ev, t, W, lag)` direct — no minConf
    /// gate; nil only via the < 5-samples-per-side rule.
    private static func impactHit(eventID: UUID, trackerID: UUID,
                                  W: Int, lag: Int,
                                  stats: StatsSnapshot,
                                  options: [InsightsInputBuilder.TrackerOption],
                                  events: [StoredEvent]) -> ImpactHit? {
        guard let option = options.first(where: { $0.id == trackerID }),
              let stored = events.first(where: { $0.id == eventID }),
              let statsTracker = stats.trackers.first(where: {
                  $0.id == trackerID.uuidString
              }),
              let statsEvent = stats.events.first(where: {
                  $0.id == eventID.uuidString
              }),
              let impact = eventImpact(stats, event: statsEvent,
                                       tracker: statsTracker, W: W, lag: lag)
        else { return nil }
        return ImpactHit(impact: impact,
                         spec: option.spec,
                         trackerAX: option.axKey,
                         event: stored,
                         eventAX: SeedID.demoID(of: stored.id)
                             ?? stored.id.uuidString)
    }

    private struct ConnectionHit {
        let conn: Connection
        let aSpec: TrackerSpec
        let bSpec: TrackerSpec
        let aAX: String
        let bAX: String
    }

    /// Manual override: `connectionFor(a, b)` — no |r|/p thresholds; nil
    /// only via the n ≥ 20 overlap gate.
    private static func connectionHit(aID: UUID, bID: UUID,
                                      stats: StatsSnapshot,
                                      options: [InsightsInputBuilder.TrackerOption])
        -> ConnectionHit? {
        guard aID != bID,
              let a = options.first(where: { $0.id == aID }),
              let b = options.first(where: { $0.id == bID }),
              let conn = connectionFor(stats, aID.uuidString, bID.uuidString)
        else { return nil }
        return ConnectionHit(conn: conn, aSpec: a.spec, bSpec: b.spec,
                             aAX: a.axKey, bAX: b.axKey)
    }
}
