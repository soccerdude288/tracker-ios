// EventsInputBuilderTests.swift — the store→Events bridge over the shared
// seeded mock: timeline mapping (axKeys, days, archived flag) feeding the
// newest-first derivation, and the event-detail impacts (the prototype
// EventDetail call `computeEventImpacts([event], TRACKERS, {minConf:60,
// cap:6})`) wired against a direct engine call.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

@Suite("EventsInputBuilder")
struct EventsInputBuilderTests {

    @Test("timeline mapping: 4 demo events, axKeys + days carried")
    func timelineMapping() async throws {
        let mock = try await SharedMock.get()
        let items = EventsInputBuilder.events(from: mock.domain)
        #expect(items.count == 4)
        // store order: ascending (day, uuidString)
        #expect(items.map(\.axKey) == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
        #expect(items.map(\.day) == [
            DayKey(year: 2026, month: 1, day: 18),
            DayKey(year: 2026, month: 3, day: 3),
            DayKey(year: 2026, month: 4, day: 11),
            DayKey(year: 2026, month: 5, day: 18),
        ])
        #expect(items.map(\.title) == [
            "Weekly soccer started", "Started morning jog",
            "Started project XYZ", "Cut caffeine",
        ])
        #expect(items.allSatisfy { !$0.isArchived })
        #expect(items.allSatisfy { $0.note?.isEmpty == false })
    }

    @Test("seeded path: derivation renders the demo timeline newest-first")
    func seededTimelineOrder() async throws {
        let mock = try await SharedMock.get()
        let state = EventsListDerivation.derive(
            events: EventsInputBuilder.events(from: mock.domain))
        #expect(state.rows.map(\.axKey) == ["ev_caf", "ev_proj", "ev_jog", "ev_soccer"])
        #expect(state.rows.map(\.dateLabel) == ["May 18", "Apr 11", "Mar 3", "Jan 18"])
    }

    @Test("detail impacts == direct engine call (minConf 60, cap 6)",
          arguments: ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
    func detailImpactsMatchEngine(demoId: String) async throws {
        let mock = try await SharedMock.get()
        let eventID = try #require(StoreSeeder.mockEventIDs[demoId])
        let cards = EventsInputBuilder.detailImpacts(
            from: mock.domain, eventID: eventID,
            today: DomainConstants.demoToday, calendar: testCalendar)

        let statsEvent = try #require(
            mock.snap.events.first { $0.id == eventID.uuidString })
        let direct = computeEventImpacts(mock.snap, events: [statsEvent],
                                         trackers: mock.snap.trackers,
                                         minConf: 60, cap: 6)
        #expect(cards.count == direct.count)
        #expect(cards.count <= 6)
        #expect(direct.allSatisfy { $0.conf >= 60 })
        // card order/identity/direction mirror the engine's ranking
        for (card, impact) in zip(cards, direct) {
            #expect(card.trackerAXKey == demoID(impact.tId))
            #expect(card.isUp == (impact.delta > 0))
        }
        #expect(EventsInputBuilder.detailMinConf == 60)
        #expect(EventsInputBuilder.detailCap == 6)
    }

    @Test("detail impacts carry tracker identity + event title in the headline")
    func detailCardContent() async throws {
        let mock = try await SharedMock.get()
        let eventID = try #require(StoreSeeder.mockEventIDs["ev_caf"])
        let cards = EventsInputBuilder.detailImpacts(
            from: mock.domain, eventID: eventID,
            today: DomainConstants.demoToday, calendar: testCalendar)
        #expect(!cards.isEmpty)     // golden-app: ev_caf has conf ≥ 60 impacts
        for card in cards {
            #expect(card.headline.contains("after “Cut caffeine”"))
            #expect(!card.trackerEmoji.isEmpty)
            #expect(!card.trackerName.isEmpty)
            #expect(card.confidenceLabel.hasSuffix("% conf."))
        }
    }

    @Test("unknown event id → no impacts (sheet-race guard)")
    func unknownEvent() async throws {
        let mock = try await SharedMock.get()
        let cards = EventsInputBuilder.detailImpacts(
            from: mock.domain, eventID: UUID(),
            today: DomainConstants.demoToday, calendar: testCalendar)
        #expect(cards.isEmpty)
    }
}
