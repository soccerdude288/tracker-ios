// StatsSnapshotBuilderTests.swift — adapter unit tests: epoch policy, dow
// correctness vs snapshot-mock, normVal input parity (min/max/optionCount/
// type/cadence mapping), `logged` semantics for note text, archived exclusion,
// and full series/dayTags parity with the snapshot-mock fixture.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
@testable import TrackerSnapshot
import TrackerStats
import TrackerStore

@Suite struct EpochPolicyTests {
    /// Demo data must reproduce the fixed prototype frame exactly:
    /// epoch = START 2026-01-06 (day 0), totalDays = TODAY's index 154.
    @Test func mock_epochIsDemoStart_totalDays154() async throws {
        let mock = try await SharedMock.get()
        #expect(mock.built.epoch == DomainConstants.demoStart)
        #expect(mock.snap.totalDays == 154)
        for (_, points) in mock.snap.series {
            #expect(points.allSatisfy { (0...154).contains($0.d) })
        }
        // round-trip of the index helpers
        #expect(mock.built.dayIndex(of: DomainConstants.demoToday, calendar: testCalendar) == 154)
        #expect(mock.built.dayKey(forDayIndex: 0, calendar: testCalendar) == DomainConstants.demoStart)
    }

    @Test func epoch_isEarliestEntryDay_whenNoEarlierEvent() async throws {
        let today = DayKey(year: 2026, month: 6, day: 9)
        let store = try makeStore(today: today)
        let id = try await store.createTracker(TrackerSpec(
            id: "t", name: "T", emoji: "x", kind: .scale, cadence: .daily, min: 0, max: 5))
        let first = DayKey(year: 2026, month: 5, day: 30)
        try await store.upsertEntry(EntryUpsert(trackerID: id, day: first, value: .number(2)))
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: DayKey(year: 2026, month: 6, day: 2), value: .number(3)))
        let built = StatsSnapshotBuilder.build(
            from: try await store.snapshot(), today: today, calendar: testCalendar)
        #expect(built.epoch == first)
        #expect(built.snapshot.totalDays == 10)             // May 30 → Jun 9
        #expect(built.snapshot.series[id.uuidString]?.map(\.d) == [0, 3])
    }

    @Test func epoch_isEventDay_whenEventPrecedesEntries() async throws {
        let today = DayKey(year: 2026, month: 6, day: 9)
        let store = try makeStore(today: today)
        let id = try await store.createTracker(TrackerSpec(
            id: "t", name: "T", emoji: "x", kind: .yesno, cadence: .daily))
        try await store.upsertEntry(EntryUpsert(
            trackerID: id, day: DayKey(year: 2026, month: 6, day: 1), value: .number(1)))
        try await store.saveEvent(StoredEvent(
            title: "E", emoji: "e", day: DayKey(year: 2026, month: 5, day: 20)))
        let built = StatsSnapshotBuilder.build(
            from: try await store.snapshot(), today: today, calendar: testCalendar)
        #expect(built.epoch == DayKey(year: 2026, month: 5, day: 20))
        #expect(built.snapshot.events.first?.day == 0)
        #expect(built.snapshot.series[id.uuidString]?.map(\.d) == [12])
        #expect(built.snapshot.totalDays == 20)
    }

    @Test func epoch_isToday_forEmptyStore() async throws {
        let today = DayKey(year: 2026, month: 6, day: 9)
        let store = try makeStore(today: today)
        let built = StatsSnapshotBuilder.build(
            from: try await store.snapshot(), today: today, calendar: testCalendar)
        #expect(built.epoch == today)
        #expect(built.snapshot.totalDays == 0)
        #expect(built.snapshot.trackers.isEmpty)
        #expect(built.snapshot.series.isEmpty)
        #expect(built.snapshot.dayTags.isEmpty)
    }
}

@Suite struct AdapterMappingTests {
    /// dow per point must match both the closed-form demo rule (START is a
    /// Tuesday ⇒ dow = (2+d)%7) and the snapshot-mock fixture's captured dow.
    @Test func dow_matchesDemoRule_everyPoint() async throws {
        let mock = try await SharedMock.get()
        for (_, points) in mock.snap.series {
            for p in points {
                #expect(p.dow == (2 + p.d) % 7, "d=\(p.d)")
            }
        }
    }

    /// Full series parity with snapshot-mock: the adapter's logged points are
    /// exactly the fixture's logged points — same d, dow, v (bit-identical),
    /// logged (note text ⇒ v nil, logged true). Unlogged fixture points (v
    /// null) have no store row and therefore no adapter point — equivalent to
    /// the engine, which filters on `logged` everywhere.
    @Test func series_matchSnapshotMockLoggedPoints() async throws {
        let mock = try await SharedMock.get()
        let fixture = try JSONDecoder().decode(
            StatsSnapshot.self, from: FixturePaths.statsFixture("snapshot-mock"))
        for spec in DemoData.trackers {
            let expected = try #require(fixture.series[spec.id]).filter(\.logged)
            let uuid = StoreSeeder.mockTrackerIDs[spec.id]!.uuidString
            let actual = try #require(mock.snap.series[uuid])
            #expect(actual == expected, "series \(spec.id)")
        }
    }

    @Test func loggedSemantics_noteTextIsLoggedWithNilV() async throws {
        let mock = try await SharedMock.get()
        let moodUUID = StoreSeeder.mockTrackerIDs["mood"]!.uuidString
        let mood = try #require(mock.snap.series[moodUUID])
        #expect(mood.count == 40)                       // mood density
        #expect(mood.allSatisfy { $0.logged && $0.v == nil })
    }

    /// normVal inputs: kind→type, cadence string, bounds, optionCount.
    @Test func trackerMapping_feedsNormValCorrectly() async throws {
        let mock = try await SharedMock.get()
        var byID: [String: StatsTracker] = [:]
        for t in mock.snap.trackers { byID[demoID(t.id)] = t }

        let impat = try #require(byID["impat"])
        #expect(impat.type == .scale && impat.min == 0 && impat.max == 5)
        #expect(impat.cadence == "daily")
        #expect(normVal(impat, 4) == 0.8)

        let thirst = try #require(byID["thirst"])
        #expect(thirst.type == .options && thirst.optionCount == 3)
        #expect(thirst.cadence == "afternoon")
        #expect(normVal(thirst, 1) == 0.5)

        let prod = try #require(byID["prod"])
        #expect(prod.cadence == "weekly")               // connections-eligibility gate

        let sleep = try #require(byID["sleep"])
        #expect(sleep.type == .number && sleep.min == 3 && sleep.max == 10)
        #expect(normVal(sleep, 6.5) == 0.5)

        let head = try #require(byID["head"])
        #expect(head.type == .yesno && head.min == nil && head.max == nil)
        #expect(normVal(head, 1) == 1)

        let mood = try #require(byID["mood"])
        #expect(mood.type == .note)
        #expect(normVal(mood, nil) == nil)
    }

    /// Declaration order must survive the store round-trip — the engine's
    /// generation-order tie-breaks depend on it.
    @Test func trackerAndEventOrder_isDeclarationOrder() async throws {
        let mock = try await SharedMock.get()
        #expect(mock.snap.trackers.map { demoID($0.id) }
                == ["impat", "thirst", "prod", "sleep", "head", "mood"])
        #expect(mock.snap.events.map { demoID($0.id) }
                == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
        #expect(mock.snap.events.map(\.day) == [12, 56, 95, 132])
    }

    /// dayTags through entries == the generator's DAY_TAGS exactly (membership
    /// AND per-day order — single-carrier realization, see StoreSeeder header).
    @Test func dayTags_matchGeneratorExactly() async throws {
        let mock = try await SharedMock.get()
        var expected: [Int: [String]] = [:]
        for (d, tags) in DemoData.dayTags.enumerated() where !tags.isEmpty {
            expected[d] = tags
        }
        #expect(mock.snap.dayTags == expected)
    }

    /// tags = prototype TAGS declaration order (builtins), matching the
    /// fixture; custom tags would append after.
    @Test func tagOrder_isBuiltinDeclarationOrder() async throws {
        let mock = try await SharedMock.get()
        #expect(mock.snap.tags == Tag.builtins.map(\.id))
    }

    /// Archived trackers (and their entries/day tags) and archived events
    /// never reach the engine.
    @Test func archived_areExcluded() async throws {
        let today = DayKey(year: 2026, month: 6, day: 9)
        let store = try makeStore(today: today)
        let keep = try await store.createTracker(TrackerSpec(
            id: "keep", name: "Keep", emoji: "k", kind: .yesno, cadence: .daily))
        let gone = try await store.createTracker(TrackerSpec(
            id: "gone", name: "Gone", emoji: "g", kind: .yesno, cadence: .daily))
        let day = DayKey(year: 2026, month: 6, day: 1)
        try await store.upsertEntry(EntryUpsert(trackerID: keep, day: day, value: .number(1)))
        try await store.upsertEntry(EntryUpsert(
            trackerID: gone, day: day, value: .number(0), tags: .set(["work"])))
        let event = StoredEvent(title: "Gone event", emoji: "e",
                                day: DayKey(year: 2026, month: 5, day: 1))
        try await store.saveEvent(event)
        try await store.archive(.tracker(gone))
        try await store.archive(.event(event.id))

        let built = StatsSnapshotBuilder.build(
            from: try await store.snapshot(), today: today, calendar: testCalendar)
        #expect(built.snapshot.trackers.map(\.id) == [keep.uuidString])
        #expect(built.snapshot.events.isEmpty)
        #expect(built.snapshot.series[gone.uuidString] == nil)
        // the archived tracker's tags don't leak into dayTags, and the
        // archived event doesn't drag the epoch back to May 1
        #expect(built.snapshot.dayTags.isEmpty)
        #expect(built.epoch == day)
    }
}
