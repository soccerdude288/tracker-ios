// TodaySeededDerivationTests.swift — the mock-seeded Today path:
// StoreSeeder(.mock) → DomainSnapshot → TodayInputBuilder → TodayDerivation.
// Pins the exit-criteria state the screenshots/UI tests assert (on the
// seeded store): untouched mock ⇒ ring 0/4, To log · 4 [impat, thirst, head,
// mood], Needs attention [prod], Synced from Health [sleep 6.8h], Logged
// today empty — and the upsert round-trip that moves a tracker to Logged
// today.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStore
import TrackerViewState

@Suite struct TodaySeededDerivationTests {
    private func derive(_ snapshot: DomainSnapshot) -> TodayState {
        TodayDerivation.derive(
            trackers: TodayInputBuilder.trackers(from: snapshot),
            today: DomainConstants.demoToday,
            hour: 14                                   // the frozen-clock hour
        )
    }

    @Test func untouchedMock_matchesTheExitCriteriaState() async throws {
        let mock = try await SharedMock.get()
        let state = derive(mock.domain)

        // header
        #expect(state.greeting == "Good afternoon")    // frozen 14:00
        #expect(state.dateHeader == "Tuesday, June 9")

        // ring: 0/4 on the untouched fixture (dueIds excludes health +
        // weekly; nothing is user-logged today)
        #expect(state.ring == RingModel(done: 0, total: 4))
        #expect(state.ring.label == "0/4")

        // exact section membership, in store (declaration) order
        #expect(state.needsAttention.map(\.axKey) == ["prod"])
        #expect(state.toLog.map(\.axKey) == ["impat", "thirst", "head", "mood"])
        #expect(state.loggedToday.isEmpty)
        #expect(state.syncedFromHealth.map(\.axKey) == ["sleep"])

        // headers/decoration
        #expect(state.sections.map(\.kind) == [.attention, .pending, .health])
        #expect(state.sections[0].badgeCount == 1)
        #expect(state.sections[1].title == "To log · 4")

        // attention card is amber with the subtitle
        #expect(state.needsAttention[0].isAmber)
        #expect(state.needsAttention[0].subtitle == "This week's check-in · due Sunday")

        // the health row shows what the store holds: the SERIES value 6.8h
        // (NOT the prototype's hardcoded todayLog 7.5)
        #expect(state.syncedFromHealth[0].valueLabel == "6.8h")

        // the seeded auto-filled today rows must not leak into prefill
        // (the prototype's log sheet opens empty on the untouched fixture)
        #expect(state.toLog.allSatisfy { $0.prefillValue == nil })

        // nil at the pure-derivation default — the view model injects the
        // teaser (InsightsCardsBuilder.teaserHeadline, pinned in
        // InsightCardsDerivationTests) at refresh time.
        #expect(state.teaserLine == nil)
    }

    /// Through the real store: upsert today's manual entry, re-derive, and
    /// the card moves with exactly ONE entry persisted; re-logging overwrites
    /// in place.
    @Test func loggingImpatience_movesCard_ring1of4_relogOverwrites() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        let impatID = StoreSeeder.mockTrackerIDs["impat"]!

        try await store.upsertEntry(EntryUpsert(
            trackerID: impatID, day: DomainConstants.demoToday,
            value: .number(4),
            note: .set("rough day at work"), tags: .set(["work"]),
            source: .manual
        ))

        var state = derive(try await store.snapshot())
        #expect(state.ring.label == "1/4")
        #expect(state.toLog.map(\.axKey) == ["thirst", "head", "mood"])
        #expect(state.loggedToday.map(\.axKey) == ["impat"])
        #expect(state.loggedToday[0].valueLabel == "4")
        #expect(state.loggedToday[0].prefillValue == .number(4))
        #expect(state.sections.map(\.kind) == [.attention, .pending, .done, .health])

        // exactly one entry for (impat, today), carrying value/note/tags
        let entry = try #require(try await store.entry(trackerID: impatID,
                                                       on: DomainConstants.demoToday))
        #expect(entry.value == .number(4))
        #expect(entry.note == "rough day at work")
        #expect(entry.tags == ["work"])

        // relog overwrites: still ONE entry, now value 2
        try await store.upsertEntry(EntryUpsert(
            trackerID: impatID, day: DomainConstants.demoToday,
            value: .number(2), source: .manual
        ))
        let all = try await store.snapshot()
        let todays = (all.entries[impatID] ?? []).filter { $0.day == DomainConstants.demoToday }
        #expect(todays.count == 1)
        #expect(todays[0].value == .number(2))

        state = derive(all)
        #expect(state.loggedToday[0].valueLabel == "2")
        #expect(state.ring.label == "1/4")
    }

    /// Through the store: logging the overdue weekly clears Needs attention
    /// without entering Logged today; the ring is untouched.
    @Test func loggingOverdueWeekly_clearsAttention_ringUntouched() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        try await store.upsertEntry(EntryUpsert(
            trackerID: StoreSeeder.mockTrackerIDs["prod"]!,
            day: DomainConstants.demoToday,
            value: .number(2), source: .manual
        ))
        let state = derive(try await store.snapshot())
        #expect(state.needsAttention.isEmpty)
        #expect(state.loggedToday.isEmpty)
        #expect(state.ring.label == "0/4")
        #expect(state.sections.map(\.kind) == [.pending, .health])
    }

    /// The other seed scenarios drive the screen's edge states.
    @Test func emptySeed_isEmptyState_minSeed_allPending() async throws {
        let today = DayKey(year: 2026, month: 6, day: 9)

        let empty = try makeStore(today: today)
        try await StoreSeeder.seed(.empty, into: empty, today: today,
                                   calendar: testCalendar)
        let emptyState = derive(try await empty.snapshot())
        #expect(emptyState.isEmpty)
        #expect(emptyState.ring.label == "0/0")

        let min = try makeStore(today: today)
        try await StoreSeeder.seed(.min, into: min, today: today,
                                   calendar: testCalendar)
        let minState = derive(try await min.snapshot())
        #expect(minState.toLog.count == 2)              // nothing logged today
        #expect(minState.loggedToday.isEmpty)
        #expect(minState.syncedFromHealth.isEmpty)
        #expect(minState.ring.label == "0/2")
        // user-created-shaped ids fall back to the uuidString axKey
        #expect(minState.toLog.allSatisfy { !$0.axKey.isEmpty })
    }
}
