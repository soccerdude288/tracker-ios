// PinnedDerivationTests.swift — pinned-link re-evaluation (ungated manual
// overrides). Saved pins are PARAMETERS; the builder re-runs
// eventImpact/connectionFor per render, so a pin at the auto-surface
// defaults must reproduce the golden card EXACTLY, and the W42/lag14 pin
// must match the golden-mock eventImpact lag-14 entry.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

@Suite("Pinned-link derivation")
struct PinnedDerivationTests {

    private func mockInput() async throws -> InsightsInputBuilder.InsightsInput {
        let mock = try await SharedMock.get()
        return InsightsInputBuilder.build(from: mock.domain,
                                          today: DomainConstants.demoToday,
                                          calendar: testCalendar)
    }

    private func pin(event: String, tracker: String, W: Int = 42, lag: Int = 0,
                     createdAt: Date = fixedNow) -> PinnedLink {
        PinnedLink(mode: .event,
                   eventID: StoreSeeder.mockEventIDs[event]!,
                   trackerAID: StoreSeeder.mockTrackerIDs[tracker]!,
                   windowDays: W, lagDays: lag, createdAt: createdAt)
    }

    // ── defaults pin == the golden auto-surfaced card ──

    @Test func eventPin_atDefaults_equalsGoldenTopImpactCard() async throws {
        let input = try await mockInput()
        let cards = PinAnalysisBuilder.pinnedCards(
            pins: [pin(event: "ev_jog", tracker: "thirst")],
            stats: input.stats, options: input.options, events: input.pinEvents)

        #expect(cards.count == 1)
        #expect(cards.first?.axKey == "ev_jog.thirst")
        guard case .impact(let card) = cards.first?.card else {
            Issue.record("expected an impact card")
            return
        }
        // The golden top auto card IS ev_jog→thirst at W42/lag0 (pin); the
        // re-evaluated pinned card must be byte-equal payload-wise.
        let auto = try #require(input.cards.impacts.first)
        #expect(auto.id == "ev_jog.thirst")
        #expect(card == auto)
        #expect(card.headline == "Thirst rose after “Started morning jog”")
        #expect(card.deltaLabel == "↑56%")
        #expect(card.confidenceLabel == "Strong · 99% conf.")
    }

    // ── lag-14 pin matches the golden-mock eventImpact entry ───

    @Test func eventPin_lag14_matchesGoldenLag14Entry() async throws {
        let input = try await mockInput()
        let cards = PinAnalysisBuilder.pinnedCards(
            pins: [pin(event: "ev_jog", tracker: "thirst", W: 42, lag: 14)],
            stats: input.stats, options: input.options, events: input.pinEvents)

        guard case .impact(let card) = cards.first?.card else {
            Issue.record("expected an impact card")
            return
        }

        // golden-mock.json eventImpact {ev_jog, thirst, W42, lag14} — read
        // straight from the committed fixture (tolerance on doubles).
        let golden = try JSONDecoder().decode(JSONValue.self,
                                              from: FixturePaths.statsFixture("golden-mock"))
        func str(_ v: JSONValue?) -> String? {
            if case .string(let s)? = v { return s } else { return nil }
        }
        let entry = try #require(golden["eventImpact"]?.arrayValue?.first {
            str($0["ev"]) == "ev_jog" && str($0["t"]) == "thirst"
                && $0["W"]?.doubleValue == 42 && $0["lag"]?.doubleValue == 14
        })
        let result = try #require(entry["result"])
        let delta = try #require(result["delta"]?.doubleValue)
        let conf = try #require(result["conf"]?.doubleValue)
        let nB = try #require(result["nB"]?.doubleValue)
        let nA = try #require(result["nA"]?.doubleValue)

        // delta 0.5083… → "↑51%"; conf 99 Strong; samples 39/37
        #expect(tolerantEqual(delta, 0.5083160083160083))
        #expect(card.deltaLabel == "↑\(Int((delta * 100 + 0.5).rounded(.down)))%")
        #expect(card.deltaLabel == "↑51%")
        #expect(card.confText == "\(Int(conf))% conf.")
        #expect(card.sigText == "Strong")
        let expanded = try #require(card.expanded)
        #expect(expanded.samplesText == "\(Int(nB)) / \(Int(nA))")
        #expect(expanded.samplesText == "39 / 37")
        // Footnote gains the lag clause when lag > 0
        #expect(expanded.footnote == "Welch’s t-test, 6 wks each side, "
                + "starting 2 wks after the event. "
                + "Note: “3 miles, before breakfast.”.")
        #expect(expanded.afterValue == "Light")     // fmtAvg(1.3243…) → opt 1
    }

    // ── connection pin == golden pearson (ungated) ───────

    @Test func connectionPin_impatSleep_matchesGoldenPearson() async throws {
        let input = try await mockInput()
        let pin = PinnedLink(mode: .connection,
                             trackerAID: StoreSeeder.mockTrackerIDs["impat"]!,
                             trackerBID: StoreSeeder.mockTrackerIDs["sleep"]!,
                             createdAt: fixedNow)
        let cards = PinAnalysisBuilder.pinnedCards(
            pins: [pin], stats: input.stats,
            options: input.options, events: input.pinEvents)

        #expect(cards.first?.axKey == "impat.sleep")
        guard case .connection(let card) = cards.first?.card else {
            Issue.record("expected a connection card")
            return
        }
        // Golden checksum: r −0.560789578494126, n 133 (r-badge format).
        #expect(card.rText == "r −0.56")
        #expect(card.daysText == "133")
        #expect(card.strengthText == "strong")
        #expect(card.headline == "Impatience & Sleep")
        // matches the auto-surfaced connection card payload exactly
        let auto = try #require(input.cards.connections.first {
            $0.id == "impat.sleep"
        })
        #expect(card == auto)
    }

    // ── preview == the same engine numbers ──────────

    @Test func preview_eventDraft_matchesGoldenLine() async throws {
        let input = try await mockInput()
        let draft = PinDraft.impact(
            eventID: StoreSeeder.mockEventIDs["ev_jog"]!,
            trackerID: StoreSeeder.mockTrackerIDs["thirst"]!,
            windowDays: 42, lagDays: 0)
        let preview = try #require(PinAnalysisBuilder.preview(
            draft: draft, stats: input.stats,
            options: input.options, events: input.pinEvents))
        #expect(preview.sigText == "Strong")
        #expect(preview.confText == "99% conf.")
        #expect(preview.line == "Thirst rose 56% · None → Light")
    }

    @Test func preview_connectionDraft_matchesGoldenLine() async throws {
        let input = try await mockInput()
        let draft = PinDraft.connection(
            aID: StoreSeeder.mockTrackerIDs["impat"]!,
            bID: StoreSeeder.mockTrackerIDs["sleep"]!)
        let preview = try #require(PinAnalysisBuilder.preview(
            draft: draft, stats: input.stats,
            options: input.options, events: input.pinEvents))
        #expect(preview.line == "r −0.56 · strong negative link")
    }

    // ── ordering: most recent first ─────────────────

    @Test func pinnedCards_orderMostRecentFirst() async throws {
        let input = try await mockInput()
        let older = pin(event: "ev_jog", tracker: "thirst",
                        createdAt: fixedNow)
        let newer = PinnedLink(mode: .connection,
                               trackerAID: StoreSeeder.mockTrackerIDs["impat"]!,
                               trackerBID: StoreSeeder.mockTrackerIDs["sleep"]!,
                               createdAt: fixedNow.addingTimeInterval(60))
        let cards = PinAnalysisBuilder.pinnedCards(
            pins: [older, newer],          // storage order ≠ display order
            stats: input.stats, options: input.options, events: input.pinEvents)
        #expect(cards.map(\.axKey) == ["impat.sleep", "ev_jog.thirst"])
    }

    // ── nil analysis / vanished referents are hidden ──

    @Test func pin_withVanishedEvent_isHidden() async throws {
        let input = try await mockInput()
        let ghost = PinnedLink(mode: .event,
                               eventID: UUID(),    // not in the store
                               trackerAID: StoreSeeder.mockTrackerIDs["thirst"]!,
                               windowDays: 42, lagDays: 0, createdAt: fixedNow)
        let cards = PinAnalysisBuilder.pinnedCards(
            pins: [ghost], stats: input.stats,
            options: input.options, events: input.pinEvents)
        #expect(cards.isEmpty)
    }

    @Test func connectionPin_withInsufficientOverlap_isHidden() async throws {
        // Two trackers with only 3 overlapping days — connectionFor's
        // n ≥ 20 gate returns nil ⇒ the card is hidden, the pin retained.
        let today = DayKey(year: 2026, month: 6, day: 9)
        let store = try makeStore(today: today)
        let aID = try await store.createTracker(
            TrackerSpec(id: "a", name: "Water", emoji: "💧", kind: .number,
                        cadence: .daily, min: 0, max: 12))
        let bID = try await store.createTracker(
            TrackerSpec(id: "b", name: "Calm", emoji: "🧘", kind: .scale,
                        cadence: .daily, min: 0, max: 5))
        for day in 6...8 {
            for id in [aID, bID] {
                try await store.upsertEntry(EntryUpsert(
                    trackerID: id,
                    day: DayKey(year: 2026, month: 6, day: day),
                    value: .number(3)))
            }
        }
        let pin = PinnedLink(mode: .connection, trackerAID: aID,
                             trackerBID: bID, createdAt: fixedNow)
        try await store.savePin(pin)

        let snapshot = try await store.snapshot()
        #expect(snapshot.pins.count == 1)            // record retained
        let input = InsightsInputBuilder.build(from: snapshot, today: today,
                                               calendar: testCalendar)
        #expect(input.pinned.isEmpty)                // card hidden
    }

    // ── build() integration: snapshot pins flow into input.pinned ──

    @Test func build_rendersStorePins_inPinnedSection() async throws {
        // Fresh store (SharedMock is shared/read-only): seed mock, save a
        // pin through the store API, assert the built input renders it.
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        try await store.savePin(pin(event: "ev_jog", tracker: "thirst"))

        let snapshot = try await store.snapshot()
        #expect(snapshot.pins.count == 1)
        let input = InsightsInputBuilder.build(from: snapshot,
                                               today: DomainConstants.demoToday,
                                               calendar: testCalendar)
        #expect(input.pinned.count == 1)
        #expect(input.pinned.first?.axKey == "ev_jog.thirst")
        guard case .impact(let card) = input.pinned.first?.card else {
            Issue.record("expected an impact card")
            return
        }
        #expect(card.headline == "Thirst rose after “Started morning jog”")
    }
}
