// FactorsSuggestDerivationTests.swift — the Factors and Suggested-to-track
// sections over the seeded mock store, pinned against the golden-verified
// engine outputs: computeTagFactors at the auto-surface defaults (minConf
// 85, cap 6) — top card poorsleep→sleep (conf 99, ↓23%) with exact
// headline/bars/ StatGrid/footnote strings per (golden-mock.json
// computeTagFactors.default); topTags — caffeine 94 / work 82 / exercise 48
// (golden-domain.json topTags, which the day-tag realization reproduces
// exactly — the pinned counts are additionally cross-checked against a
// direct topTags call over THIS snapshot's realized day tags, per the
// note), with the existing-name and dismissal gates and the omission case.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

@Suite("Factors + Suggested-to-track sections")
struct FactorsSuggestDerivationTests {

    private func mockSections(dismissed: [String] = []) async throws
        -> InsightsCardsBuilder.Sections {
        let mock = try await SharedMock.get()
        return InsightsCardsBuilder.build(from: mock.domain,
                                          today: DomainConstants.demoToday,
                                          calendar: testCalendar,
                                          dismissed: dismissed)
    }

    // ── wiring: factors mirror the engine ranker at spec gating ─────────────

    @Test("factors mirror computeTagFactors at minConf 85 / cap 6")
    func factorsMatchEngine() async throws {
        let mock = try await SharedMock.get()
        let sections = try await mockSections()

        let factors = computeTagFactors(mock.snap, trackers: mock.snap.trackers)
        #expect(factors.allSatisfy { $0.conf >= 85 })       // minConf 85
        #expect(factors.count <= 6)                         // cap 6
        #expect(sections.factors.count == factors.count)
        #expect(sections.factors.map(\.id)
            == factors.map { "\($0.tagId).\(demoID($0.tId))" })

        // the InsightsInput carries the SAME sections (one build pass)
        let input = InsightsInputBuilder.build(from: mock.domain,
                                               today: DomainConstants.demoToday,
                                               calendar: testCalendar)
        #expect(input.cards == sections)
    }

    @Test("factors: golden ranking order, section count 6")
    func factorsOrder() async throws {
        let sections = try await mockSections()
        #expect(sections.factors.count == 6)    // "Factors from your notes & tags · 6"
        #expect(sections.factors.map(\.id) == [
            "poorsleep.sleep", "stressed.impat", "sad.impat",
            "stressed.sleep", "poorsleep.impat", "tired.sleep",
        ])
    }

    // ── top factor card (poorsleep→sleep): exact strings ──────

    @Test("top factor card (poorsleep→sleep, conf 99): exact strings")
    func topFactorCard() async throws {
        let card = try #require(try await mockSections().factors.first)
        // Slug + headline (delta < 0 → "lower"), teal #slug
        #expect(card.headline == "Sleep is lower on #poorsleep days")
        #expect(card.headlinePrefix == "Sleep is lower on ")
        #expect(card.headlineTag == "#poorsleep")
        #expect(card.headlineSuffix == " days")
        #expect(card.tagEmoji == "😴")
        #expect(card.trackerEmoji == "🌙")
        #expect(!card.isUp)
        #expect(card.deltaLabel == "↓23%")                  // |round(−0.2315·100)|
        #expect(card.sigText == "Strong")
        #expect(card.confText == "99% conf.")

        // Bars + StatGrid (golden rawWithout 7.3352 / rawWith 5.7148, sleep is
        // number unit "h" → fmtAvg toFixed(1)+unit; nW 27 / nO 128)
        #expect(card.expanded.otherLabel == "Other days")
        #expect(card.expanded.taggedLabel == "#poorsleep days")
        #expect(card.expanded.otherValue == "7.3h")
        #expect(card.expanded.taggedValue == "5.7h")
        #expect(card.expanded.effectText == "large")
        #expect(card.expanded.pText == "<0.001")
        #expect(card.expanded.daysText == "27 / 128")
        // bar fractions = normVal(sleep 3–10, raw mean)
        let other = try #require(card.expanded.otherFrac)
        let tagged = try #require(card.expanded.taggedFrac)
        #expect(abs(other - (7.335156249999996 - 3) / 7) < 1e-12)
        #expect(abs(tagged - (5.714814814814815 - 3) / 7) < 1e-12)

        // Footnote verbatim
        #expect(card.expanded.footnote == "Compares days tagged 😴 Poor sleep "
            + "against all others. Tags are pulled from your check-in notes.")
    }

    @Test("second factor card (stressed→impat) is 'higher' with ↑ delta")
    func secondFactorCardDirection() async throws {
        let sections = try await mockSections()
        let card = try #require(sections.factors.dropFirst().first)
        #expect(card.headline == "Impatience is higher on #stressed days")
        #expect(card.isUp)
        #expect(card.deltaLabel == "↑26%")                  // round(0.2581·100)
        #expect(card.expanded.daysText == "46 / 87")
    }

    // ── suggested to track ──────────────────────────────

    @Test("suggestions: golden topTags (caffeine 94 / work 82 / exercise 48)")
    func suggestionsGolden() async throws {
        let mock = try await SharedMock.get()
        let sections = try await mockSections()

        // store-derived cross-check (note): the section must equal a direct
        // topTags pass over THIS snapshot's realized day tags
        let orderedDayTags = mock.snap.dayTags.keys.sorted()
            .map { mock.snap.dayTags[$0] ?? [] }
        let direct = topTags(
            dayTags: orderedDayTags,
            existingTrackerNames: mock.domain.activeTrackers.map(\.spec.name),
            dismissed: [])
        #expect(sections.suggestions.map(\.id) == direct.map(\.id))
        #expect(sections.suggestions.map(\.subtitle)
            == direct.map { "\($0.count) days · track it for sharper insights" })

        // golden-domain pins (the realization reproduces DAY_TAGS exactly)
        #expect(sections.suggestions.count == 3)            // cap 3
        #expect(sections.suggestions.map(\.id) == ["caffeine", "work", "exercise"])
        let top = try #require(sections.suggestions.first)
        #expect(top.headline == "You tag #caffeine a lot")
        #expect(top.headlineTag == "#caffeine")
        #expect(top.subtitle == "94 days · track it for sharper insights")
        #expect(top.emoji == "☕️")
        #expect(top.label == "Caffeine")
        #expect(sections.suggestions[1].subtitle
            == "82 days · track it for sharper insights")
        #expect(sections.suggestions[2].subtitle
            == "48 days · track it for sharper insights")
    }

    @Test("dismissal filters a suggestion (input)")
    func suggestionsDismissalGate() async throws {
        let sections = try await mockSections(dismissed: ["caffeine"])
        // golden-domain vector 3: caffeine dismissed → work/exercise/stressed
        #expect(sections.suggestions.map(\.id) == ["work", "exercise", "stressed"])
    }

    @Test("existing tracker name excludes its tag case-insensitively")
    func suggestionsNameCollisionGate() async throws {
        let mock = try await SharedMock.get()
        var domain = mock.domain
        // graft an active tracker named "caffeine" (case-insensitive match)
        var trackers = domain.trackers
        trackers.append(StoredTracker(
            id: UUID(),
            spec: TrackerSpec(id: "usr_caf", name: "caffeine", emoji: "☕️",
                              color: "var(--teal)", kind: .yesno,
                              cadence: .daily),
            createdAt: Date()))
        domain = DomainSnapshot(trackers: trackers, entries: domain.entries,
                                events: domain.events, tags: domain.tags,
                                pins: domain.pins)
        let sections = InsightsCardsBuilder.build(from: domain,
                                                  today: DomainConstants.demoToday,
                                                  calendar: testCalendar)
        #expect(!sections.suggestions.map(\.id).contains("caffeine"))
    }

    // ── empty store: factors empty, suggestions omitted ──────────

    @Test("empty store yields no factors and no suggestions")
    func emptyStore() async throws {
        let store = try makeStore()
        let domain = try await store.snapshot()
        let sections = InsightsCardsBuilder.build(from: domain,
                                                  today: DomainConstants.demoToday,
                                                  calendar: testCalendar)
        #expect(sections.factors.isEmpty)
        #expect(sections.suggestions.isEmpty)
    }

    // ── teaser unchanged for the mock (still the top impact card) ───────────

    @Test("teaser stays the top impact card for the mock")
    func teaserUnchanged() async throws {
        let sections = try await mockSections()
        #expect(sections.teaserHeadline == "Thirst rose after “Started morning jog”")
    }
}
