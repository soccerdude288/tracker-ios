// InsightsCardsBuilder.swift — DomainSnapshot → the Insights card sections
// (the prototype ScreenInsights). Lives in TrackerSnapshot because the
// section lists CALL the engine's golden-tested rankers themselves (the
// placement rationale): computeEventImpacts at the auto-surface defaults
// (minConf 80, cap 6), computeConnections (cap 4), computeTagFactors
// (minConf 85, cap 6), computePatterns (cap 4) — so the rendered cards are
// the golden-verified outputs by construction. Adds the Suggested-to-track
// pass: `topTags` (TrackerDomain) over the snapshot's realized day tags,
// gated on existing ACTIVE tracker names + the persisted dismissals the
// caller passes in (SettingsStore.dismissedSuggestions).
//
// Also the source of the Today insight teaser: the "top insight" selection
// rule is the FIRST card in screen section order (impacts → connections →
// factors → patterns; the Suggested section is a call to action, not an
// insight headline) — for the seeded mock that reproduces the prototype's
// hardcoded teaser ("Thirst rose after “Started morning jog”").

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum InsightsCardsBuilder {

    /// The auto-surfaced ranked card lists + suggestions, screen order.
    public struct Sections: Sendable, Equatable {
        public let impacts: [EventImpactCardData]
        public let connections: [ConnectionCardData]
        /// Suggested to track (section omitted when empty). Sits between
        /// Connections and Factors.
        public let suggestions: [SuggestionCardData]
        /// Factors from your notes & tags.
        public let factors: [FactorCardData]
        public let patterns: [PatternCardData]

        public static let empty = Sections(impacts: [], connections: [],
                                           suggestions: [], factors: [],
                                           patterns: [])

        public init(impacts: [EventImpactCardData],
                    connections: [ConnectionCardData],
                    suggestions: [SuggestionCardData] = [],
                    factors: [FactorCardData] = [],
                    patterns: [PatternCardData]) {
            self.impacts = impacts
            self.connections = connections
            self.suggestions = suggestions
            self.factors = factors
            self.patterns = patterns
        }

        /// Today's teaser line: the top auto-surfaced card's headline in
        /// screen section order (suggestions are a call to action, not an
        /// insight), nil when empty.
        public var teaserHeadline: String? {
            impacts.first?.headline
                ?? connections.first?.headline
                ?? factors.first?.headline
                ?? patterns.first?.headline
        }
    }

    /// Build the sections for one snapshot (one engine pass). `dismissed`
    /// is the persisted suggestion-dismissal list — callers without one
    /// (the Today teaser) keep the default; dismissals can only ever REMOVE
    /// suggestion cards, which never feed the teaser.
    public static func build(from snapshot: DomainSnapshot,
                             today: DayKey,
                             calendar: Calendar,
                             dismissed: [String] = []) -> Sections {
        sections(built: StatsSnapshotBuilder.build(from: snapshot,
                                                   today: today,
                                                   calendar: calendar),
                 domain: snapshot,
                 dismissed: dismissed)
    }

    /// Today teaser hookup: top card headline or nil.
    public static func teaserHeadline(from snapshot: DomainSnapshot,
                                      today: DayKey,
                                      calendar: Calendar) -> String? {
        build(from: snapshot, today: today, calendar: calendar).teaserHeadline
    }

    /// Shared with InsightsInputBuilder so one StatsSnapshotBuilder pass
    /// feeds the chart surface AND the card sections.
    static func sections(built: StatsSnapshotBuilder.Output,
                         domain: DomainSnapshot,
                         dismissed: [String] = []) -> Sections {
        let snap = built.snapshot

        var specByID: [String: TrackerSpec] = [:]
        var trackerAX: [String: String] = [:]
        for tracker in domain.activeTrackers {
            let key = tracker.id.uuidString
            specByID[key] = tracker.spec
            trackerAX[key] = SeedID.demoID(of: tracker.id) ?? key
        }
        var eventByID: [String: StoredEvent] = [:]
        var eventAX: [String: String] = [:]
        for event in domain.activeEvents {
            let key = event.id.uuidString
            eventByID[key] = event
            eventAX[key] = SeedID.demoID(of: event.id) ?? key
        }

        // ── Event impact: auto-surface defaults minConf 80 / cap 6 ──
        let impacts = computeEventImpacts(snap, events: snap.events,
                                          trackers: snap.trackers)
            .compactMap { impact -> EventImpactCardData? in
                guard let spec = specByID[impact.tId],
                      let event = eventByID[impact.evId]
                else { return nil }
                return EventImpactCardData(
                    spec: spec,
                    trackerAXKey: trackerAX[impact.tId] ?? impact.tId,
                    eventAXKey: eventAX[impact.evId] ?? impact.evId,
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
                    rawAfter: impact.rawAfter)
            }

        // ── Connections: cap 4; rText via the single source ──
        let connections = computeConnections(snap, trackers: snap.trackers)
            .compactMap { conn -> ConnectionCardData? in
                guard let a = specByID[conn.aId], let b = specByID[conn.bId]
                else { return nil }
                return ConnectionCardData(
                    aAXKey: trackerAX[conn.aId] ?? conn.aId,
                    bAXKey: trackerAX[conn.bId] ?? conn.bId,
                    aEmoji: a.emoji, bEmoji: b.emoji,
                    aColorCSS: a.color, bColorCSS: b.color,
                    aName: a.name, bName: b.name,
                    rText: InsightsChartDerivation.rBadgeText(conn.r),
                    r: conn.r, n: conn.n, p: conn.p,
                    conf: conn.conf, sigLabel: conn.sig.rawValue)
            }

        // ── Factors: computeTagFactors at minConf 85 / cap 6;
        //    tag meta resolves against the store vocabulary (builtins +
        //    customs — tagMeta synthesizes 🏷️ fallbacks for unknowns) ──
        let vocabulary = domain.tags.isEmpty ? Tag.builtins : domain.tags
        let factors = computeTagFactors(snap, trackers: snap.trackers)
            .compactMap { factor -> FactorCardData? in
                guard let spec = specByID[factor.tId] else { return nil }
                return FactorCardData(
                    spec: spec,
                    trackerAXKey: trackerAX[factor.tId] ?? factor.tId,
                    tag: tagMeta(factor.tagId, vocabulary: vocabulary),
                    delta: factor.delta,
                    conf: factor.conf,
                    sigLabel: factor.sig.rawValue,
                    p: factor.p,
                    effectLabel: factor.effect.rawValue,
                    nW: factor.nW, nO: factor.nO,
                    rawWith: factor.rawWith,
                    rawWithout: factor.rawWithout)
            }

        // ── Suggested to track: topTags over the realized day tags
        //    (ascending day order — the first-appearance tie-break input),
        //    gated on ACTIVE tracker names + persisted dismissals ──
        let orderedDayTags = snap.dayTags.keys.sorted()
            .map { snap.dayTags[$0] ?? [] }
        let suggestions = topTags(
            dayTags: orderedDayTags,
            existingTrackerNames: domain.activeTrackers.map(\.spec.name),
            dismissed: dismissed,
            vocabulary: vocabulary)
            .map { suggestion in
                SuggestionCardData(tagID: suggestion.id,
                                   label: suggestion.label,
                                   emoji: suggestion.emoji,
                                   count: suggestion.count)
            }

        // ── Patterns: cap 4 shared across both subtypes ──
        let patterns = computePatterns(snap, trackers: snap.trackers)
            .compactMap { pattern -> PatternCardData? in
                guard let spec = specByID[pattern.tId] else { return nil }
                let ax = trackerAX[pattern.tId] ?? pattern.tId
                switch pattern {
                case .weekday(let w):
                    return PatternCardData(weekday: spec, trackerAXKey: ax,
                                           hi: w.hi, lo: w.lo, avgs: w.avgs)
                case .trend(let t):
                    return PatternCardData(trend: spec, trackerAXKey: ax,
                                           delta: t.delta,
                                           rawPrior: t.rawPrior,
                                           rawRecent: t.rawRecent)
                }
            }

        return Sections(impacts: impacts, connections: connections,
                        suggestions: suggestions, factors: factors,
                        patterns: patterns)
    }
}
