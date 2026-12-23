// InsightCardsDerivationTests.swift — the auto-surfaced card sections over
// the seeded mock store, pinned against the golden-verified engine outputs
// (golden-app.json == golden-mock for every block): Event impact (minConf
// 80, cap 6) — top card ev_jog→thirst conf 99 with exact
// headline/percent/bar/footnote strings; Connections (cap 4) — impat↔sleep
// r −0.56 first; Patterns (cap 4) — head weekday first per the
// computePatterns golden order. Plus the Today teaser rule (top card
// headline in section order) and the empty-store case.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

@Suite("Insights card sections")
struct InsightCardsDerivationTests {

    private func mockSections() async throws -> InsightsCardsBuilder.Sections {
        let mock = try await SharedMock.get()
        return InsightsCardsBuilder.build(from: mock.domain,
                                          today: DomainConstants.demoToday,
                                          calendar: testCalendar)
    }

    // ── wiring: sections == direct engine calls at spec gating ──────────────

    @Test("sections mirror the engine rankers at auto-surface defaults")
    func sectionsMatchEngine() async throws {
        let mock = try await SharedMock.get()
        let sections = try await mockSections()

        let impacts = computeEventImpacts(mock.snap, events: mock.snap.events,
                                          trackers: mock.snap.trackers)
        #expect(impacts.allSatisfy { $0.conf >= 80 })       // minConf 80
        #expect(sections.impacts.count == impacts.count)
        #expect(sections.impacts.map(\.id)
            == impacts.map { "\(demoID($0.evId)).\(demoID($0.tId))" })

        let conns = computeConnections(mock.snap, trackers: mock.snap.trackers)
        #expect(sections.connections.count == conns.count)
        #expect(sections.connections.map(\.id)
            == conns.map { "\(demoID($0.aId)).\(demoID($0.bId))" })

        let patterns = computePatterns(mock.snap, trackers: mock.snap.trackers)
        #expect(sections.patterns.count == patterns.count)

        // the InsightsInput carries the SAME sections (one build pass)
        let input = InsightsInputBuilder.build(from: mock.domain,
                                               today: DomainConstants.demoToday,
                                               calendar: testCalendar)
        #expect(input.cards == sections)
    }

    // ── Event impact (golden order + exact display strings) ─────────────────

    @Test("impacts: golden ranking order, section count 6")
    func impactsOrder() async throws {
        let sections = try await mockSections()
        #expect(sections.impacts.count == 6)                // "Event impact · 6"
        #expect(sections.impacts.map(\.id) == [
            "ev_jog.thirst", "ev_proj.sleep", "ev_proj.impat",
            "ev_caf.sleep", "ev_soccer.head", "ev_proj.head",
        ])
    }

    @Test("top impact card (ev_jog→thirst, conf 99): exact strings")
    func topImpactCard() async throws {
        let card = try #require(try await mockSections().impacts.first)
        #expect(card.headline == "Thirst rose after “Started morning jog”")
        #expect(card.deltaLabel == "↑56%")
        #expect(card.sigText == "Strong")
        #expect(card.confText == "99% conf.")
        #expect(card.confidenceLabel == "Strong · 99% conf.")
        #expect(card.eventEmoji == "🏃")
        #expect(card.trackerEmoji == "💧")
        #expect(card.isUp)

        let x = try #require(card.expanded)
        #expect(x.beforeLabel == "6 wks before")            // W = 42
        #expect(x.afterLabel == "6 wks after")
        #expect(x.beforeValue == "None")                    // fmtAvg 0.3077
        #expect(x.afterValue == "Light")                    // fmtAvg 1.4286
        let bf = try #require(x.beforeFrac)                 // raw / (n−1)
        let af = try #require(x.afterFrac)
        #expect(tolerantEqual(bf, 0.3076923076923077 / 2))
        #expect(tolerantEqual(af, 1.4285714285714286 / 2))
        #expect(x.effectText == "large")
        #expect(x.pText == "<0.001")                        // golden p = 0
        #expect(x.samplesText == "39 / 35")
        #expect(x.footnote
            == "Welch’s t-test, 6 wks each side. Note: “3 miles, before breakfast.”.")
    }

    @Test("a fell-direction card: ev_proj→sleep ↓18%, number fmtAvg")
    func fellImpactCard() async throws {
        let sections = try await mockSections()
        let card = sections.impacts[1]                      // golden rank 2
        #expect(card.headline == "Sleep fell after “Started project XYZ”")
        #expect(card.deltaLabel == "↓18%")                  // |round(−18.29)|
        #expect(card.isUp == false)
        let x = try #require(card.expanded)
        #expect(x.beforeValue == "7.4h")                    // 7.4476 toFixed(1)+unit
        #expect(x.afterValue == "6.2h")                     // 6.1674
        #expect(x.samplesText == "42 / 43")
    }

    // ── Connections (golden order + strings) ────────────────────────────────

    @Test("connections: impat↔sleep r −0.56 first; count 3")
    func connectionsSection() async throws {
        let sections = try await mockSections()
        #expect(sections.connections.count == 3)    // "Connections … · 3"
        #expect(sections.connections.map(\.id)
            == ["impat.sleep", "thirst.sleep", "impat.thirst"])

        let top = try #require(sections.connections.first)
        #expect(top.headline == "Impatience & Sleep")
        #expect(top.rText == "r −0.56")                     // U+2212, source
        #expect(top.isPositive == false)
        #expect(top.sentence == "Higher impatience tends to go with lower sleep.")
        #expect(top.strengthText == "strong")               // |−0.56| ≥ 0.5
        #expect(top.pText == "<0.001")
        #expect(top.daysText == "133")                      // golden n
        #expect(top.sigText == "Strong")
        #expect(top.confText == "99% conf.")

        // signs/strengths down the list (golden r = −0.3883, +0.3360)
        #expect(sections.connections[1].rText == "r −0.39")
        #expect(sections.connections[1].strengthText == "moderate")
        #expect(sections.connections[2].rText == "r +0.34")
        #expect(sections.connections[2].isPositive)
    }

    // ── Patterns (golden order + strings) ───────────────────────────────────

    @Test("patterns: golden order head-weekday/head-trend/thirst/impat; count 4")
    func patternsSection() async throws {
        let sections = try await mockSections()
        #expect(sections.patterns.count == 4)               // "Patterns · 4"
        #expect(sections.patterns.map(\.id)
            == ["head.weekday", "head.trend", "thirst.weekday", "impat.weekday"])

        let top = try #require(sections.patterns.first)     // hi 1, lo 3
        #expect(top.headline == "Headache peaks on Mondays")
        #expect(top.subtitle == "Lowest on Wednesdays")
        guard case .weekday(let avgs, let hi) = top.detail else {
            Issue.record("expected weekday detail")
            return
        }
        #expect(hi == 1)
        #expect(avgs.count == 7)

        let trend = sections.patterns[1]                    // delta −0.2
        #expect(trend.headline == "Headache is trending down this month")
        #expect(trend.subtitle == "40% of days → 20% of days vs. prior month")
        #expect(trend.detail == .trend(deltaText: "↓20%", isUp: false))

        #expect(sections.patterns[2].headline == "Thirst peaks on Wednesdays")
        #expect(sections.patterns[2].subtitle == "Lowest on Saturdays")
        #expect(sections.patterns[3].headline == "Impatience peaks on Fridays")
        #expect(sections.patterns[3].subtitle == "Lowest on Saturdays")
    }

    // ── Today teaser rule ───────────────────────────────

    @Test("teaser = top impact headline on the seeded mock")
    func teaserHeadline() async throws {
        let mock = try await SharedMock.get()
        let line = InsightsCardsBuilder.teaserHeadline(
            from: mock.domain, today: DomainConstants.demoToday,
            calendar: testCalendar)
        // reproduces the prototype's hardcoded teaser
        #expect(line == "Thirst rose after “Started morning jog”")
    }

    @Test("teaser falls through section order when impacts are empty")
    func teaserFallback() {
        let conn = ConnectionCardData(
            aAXKey: "a", bAXKey: "b", aEmoji: "🅰️", bEmoji: "🅱️",
            aColorCSS: "var(--teal)", bColorCSS: "var(--coral)",
            aName: "A", bName: "B", rText: "r +0.50", r: 0.5, n: 30,
            p: 0.004, conf: 99, sigLabel: "Strong")
        let sections = InsightsCardsBuilder.Sections(
            impacts: [], connections: [conn], patterns: [])
        #expect(sections.teaserHeadline == "A & B")
        #expect(InsightsCardsBuilder.Sections.empty.teaserHeadline == nil)
    }

    // ── empty store → empty sections (placeholders) ────────────────

    @Test("empty store: every section empty, teaser nil")
    func emptyStore() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.empty, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        let domain = try await store.snapshot()
        let sections = InsightsCardsBuilder.build(from: domain,
                                                  today: DomainConstants.demoToday,
                                                  calendar: testCalendar)
        #expect(sections == .empty)
        #expect(sections.teaserHeadline == nil)
    }
}
