// StoreSeederTests.swift — scenario seeder tests: mock counts vs the demo
// generators, day-tag realization (carrier rule, zero dropped tag-days),
// sources, determinism (seed twice ⇒ identical snapshots), SeedID round-trip,
// and the min / stats-edge / empty / fresh scenarios.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
@testable import TrackerSnapshot
import TrackerStats
import TrackerStore

// MARK: - SeedID

@Suite struct SeedIDTests {
    @Test func uuids_areDeterministicAndReversible() {
        for (i, spec) in DemoData.trackers.enumerated() {
            let a = SeedID.uuid(.tracker, ordinal: i, demoID: spec.id)
            let b = SeedID.uuid(.tracker, ordinal: i, demoID: spec.id)
            #expect(a == b)
            #expect(SeedID.demoID(of: a) == spec.id)
        }
        for (i, event) in DemoData.events.enumerated() {
            #expect(SeedID.demoID(of: SeedID.uuid(.event, ordinal: i, demoID: event.id))
                    == event.id)
        }
        #expect(SeedID.demoID(of: UUID()) == nil
                || SeedID.demoID(of: UUID()) != nil)   // never traps on random uuids
    }

    /// uuidString sort order == declaration order (the ordinal lives in the
    /// first byte) — the store's (createdAt, uuidString) tracker sort relies
    /// on this when an injected fixed `now` makes all createdAt equal.
    @Test func uuidStringOrder_followsOrdinal() {
        let strings = DemoData.trackers.enumerated().map {
            SeedID.uuid(.tracker, ordinal: $0.offset, demoID: $0.element.id).uuidString
        }
        #expect(strings == strings.sorted())
    }

    @Test func namespaces_disambiguateTrackerFromEvent() {
        let t = SeedID.uuid(.tracker, ordinal: 0, demoID: "x")
        let e = SeedID.uuid(.event, ordinal: 0, demoID: "x")
        #expect(t != e)
    }
}

// MARK: - mock

@Suite struct MockSeedTests {
    @Test func counts_matchDemoGenerators() async throws {
        let mock = try await SharedMock.get()
        #expect(mock.domain.trackers.count == 6)
        #expect(mock.domain.events.count == 4)
        #expect(mock.domain.tags.count == 19)

        // entry counts per tracker == logged counts of the generated series
        for spec in DemoData.trackers {
            let logged = DemoData.series[spec.id]!.filter { $0.v != nil }.count
            let stored = mock.domain.entries[StoreSeeder.mockTrackerIDs[spec.id]!]?.count ?? 0
            #expect(stored == logged, "\(spec.id)")
        }
        // pinned absolute counts (densities)
        let counts = DemoData.trackers.map { spec in
            mock.domain.entries[StoreSeeder.mockTrackerIDs[spec.id]!]?.count ?? 0
        }
        #expect(counts == [133, 139, 22, 155, 155, 40])
    }

    @Test func specs_surviveRoundTrip() async throws {
        let mock = try await SharedMock.get()
        for stored in mock.domain.trackers {
            let demo = try #require(DemoData.trackers.first {
                $0.id == SeedID.demoID(of: stored.id)
            })
            // spec.id mirrors the storage UUID (store contract); all other
            // fields must survive verbatim.
            var expected = demo
            expected.id = stored.id.uuidString
            #expect(stored.spec == expected, "\(demo.id)")
        }
    }

    /// Sources: health-bound sleep is all `.health`; everything else is
    /// `.manual` EXCEPT the current-period rows (see StoreSeeder header):
    /// impat/thirst/head ON the demo TODAY (d=154) and prod within the
    /// current weekly period (d=152, the most recent Sunday) seed as
    /// `.health` = auto-filled, so the untouched Today screen derives ring
    /// 0/4 / "To log · 4" / Productivity overdue.
    @Test func sources_healthForSleepAndCurrentPeriod_manualOtherwise() async throws {
        let mock = try await SharedMock.get()
        let start = DomainConstants.demoStart.date(in: testCalendar)
        func key(_ d: Int) -> DayKey {
            DayKey(DayMath.date(forDayIndex: d, since: start, calendar: testCalendar),
                   calendar: testCalendar)
        }
        // demo TODAY is a Tuesday; prod's week (due Sunday) started at d=152.
        let autoFilledDays: [String: Set<DayKey>] = [
            "impat": [key(154)], "thirst": [key(154)], "head": [key(154)],
            "mood": [key(154)], "prod": [key(152), key(153), key(154)],
        ]
        for spec in DemoData.trackers {
            let entries = mock.domain.entries[StoreSeeder.mockTrackerIDs[spec.id]!] ?? []
            for e in entries {
                let expected: EntrySource = spec.id == "sleep"
                    || autoFilledDays[spec.id]?.contains(e.day) == true
                    ? .health : .manual
                #expect(e.source == expected, "\(spec.id) \(e.day)")
            }
        }
        // …and the current-period auto-fills really exist for the trackers
        // whose series log those days (mood d=154 is null — no row).
        for (id, day) in [("impat", key(154)), ("thirst", key(154)),
                          ("head", key(154)), ("prod", key(152))] {
            let entries = mock.domain.entries[StoreSeeder.mockTrackerIDs[id]!] ?? []
            #expect(entries.contains { $0.day == day && $0.source == .health }, "\(id)")
        }
    }

    /// Day-tag realization: every generated tag-day has a carrier (sleep logs
    /// all 155 days ⇒ ZERO dropped tag-days), the carrier is the mood entry
    /// when mood logged, else the first logged tracker in declaration order,
    /// and the store's recomputed day-tag union equals the generator set.
    @Test func dayTagRealization_zeroDroppedDays_carrierRule() async throws {
        let mock = try await SharedMock.get()
        var entryByTrackerAndDay: [String: [DayKey: StoredEntry]] = [:]
        for spec in DemoData.trackers {
            var map: [DayKey: StoredEntry] = [:]
            for e in mock.domain.entries[StoreSeeder.mockTrackerIDs[spec.id]!] ?? [] {
                map[e.day] = e
            }
            entryByTrackerAndDay[spec.id] = map
        }
        let start = DomainConstants.demoStart.date(in: testCalendar)
        var droppedTagDays = 0
        var checkedDays = 0
        for (d, tags) in DemoData.dayTags.enumerated() where !tags.isEmpty {
            checkedDays += 1
            let day = DayKey(DayMath.date(forDayIndex: d, since: start, calendar: testCalendar),
                             calendar: testCalendar)
            let carrierID = entryByTrackerAndDay["mood"]?[day] != nil
                ? "mood"
                : DemoData.trackers.first { entryByTrackerAndDay[$0.id]?[day] != nil }?.id
            guard let carrierID else {
                droppedTagDays += 1
                continue
            }
            let carrier = try #require(entryByTrackerAndDay[carrierID]?[day])
            #expect(carrier.tags == tags, "day \(d)")
            // no other tracker's entry that day carries tags
            for spec in DemoData.trackers where spec.id != carrierID {
                #expect(entryByTrackerAndDay[spec.id]?[day]?.tags.isEmpty != false, "day \(d)")
            }
        }
        #expect(droppedTagDays == 0)        // pinned
        #expect(checkedDays == DemoData.dayTags.filter { !$0.isEmpty }.count)
    }

    @Test func profile_isJordanAvery() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday, calendar: testCalendar)
        let profile = try #require(try await store.profile())
        #expect(profile.name == "Jordan Avery")
        #expect(profile.email == "jordan.avery@example.com")
        #expect(DayKey(profile.since, calendar: testCalendar) == DomainConstants.demoStart)
    }

    /// The prototype's hardcoded `todayLog = { sleep: 7.5 }` contradicts its
    /// own series (sleep d=154 is 6.8 — the value all goldens use). Production
    /// derives todayLog from entries, so the series value wins: today's sleep
    /// entry is 6.8, health-sourced. Pinned here so the divergence is explicit.
    @Test func todaysSleepEntry_isSeriesValue_healthSourced() async throws {
        let mock = try await SharedMock.get()
        let sleep = mock.domain.entries[StoreSeeder.mockTrackerIDs["sleep"]!] ?? []
        let today = try #require(sleep.last)
        #expect(today.day == DomainConstants.demoToday)
        #expect(today.value == .number(6.8))
        #expect(today.source == .health)
    }

    /// Seeding twice (same injected clock) yields identical stores up to the
    /// store-minted random entry-row UUIDs — entry identity is (trackerID, day).
    @Test func determinism_seedTwiceIdenticalSnapshots() async throws {
        func seed() async throws -> (DomainSnapshot, StatsSnapshot) {
            let store = try makeStore()
            try await StoreSeeder.seed(.mock, into: store,
                                       today: DomainConstants.demoToday,
                                       calendar: testCalendar)
            let domain = try await store.snapshot()
            let built = StatsSnapshotBuilder.build(from: domain,
                                                   today: DomainConstants.demoToday,
                                                   calendar: testCalendar)
            return (domain, built.snapshot)
        }
        let (domainA, statsA) = try await seed()
        let (domainB, statsB) = try await seed()

        #expect(statsA == statsB)                       // engine input: fully identical
        #expect(domainA.trackers == domainB.trackers)   // deterministic tracker UUIDs
        #expect(domainA.events == domainB.events)       // deterministic event UUIDs
        #expect(domainA.tags == domainB.tags)

        // entries: identical after erasing the row UUID
        struct Erased: Hashable {
            let tracker: UUID, day: DayKey, value: EntryValue
            let note: String?, tags: [String], source: EntrySource, modifiedAt: Date
        }
        func erase(_ s: DomainSnapshot) -> Set<Erased> {
            var out: Set<Erased> = []
            for (_, entries) in s.entries {
                for e in entries {
                    out.insert(Erased(tracker: e.trackerID, day: e.day, value: e.value,
                                      note: e.note, tags: e.tags, source: e.source,
                                      modifiedAt: e.modifiedAt))
                }
            }
            return out
        }
        #expect(erase(domainA) == erase(domainB))
    }
}

// MARK: - min / stats-edge / empty / fresh

@Suite struct ScenarioSeedTests {
    private let today = DayKey(year: 2026, month: 6, day: 9)

    @Test func min_twoTrackersFewEntries() async throws {
        let store = try makeStore(today: today)
        try await StoreSeeder.seed(.min, into: store, today: today, calendar: testCalendar)
        let domain = try await store.snapshot()
        #expect(domain.trackers.count == 2)
        #expect(domain.events.isEmpty)
        #expect(domain.trackers.map { SeedID.demoID(of: $0.id) } == ["min_water", "min_calm"])
        #expect(domain.entries[StoreSeeder.minTrackerIDs["min_water"]!]?.count == 4)
        #expect(domain.entries[StoreSeeder.minTrackerIDs["min_calm"]!]?.count == 2)
        // nothing logged today (Today-tab due states)
        for (_, entries) in domain.entries {
            #expect(entries.allSatisfy { $0.day < today })
        }
        #expect(try await store.profile() != nil)
    }

    @Test func statsEdge_hitsGateBoundaries() async throws {
        let store = try makeStore(today: today)
        try await StoreSeeder.seed(.statsEdge, into: store, today: today, calendar: testCalendar)
        let domain = try await store.snapshot()
        #expect(domain.trackers.count == 3)
        #expect(domain.events.count == 1)

        let built = StatsSnapshotBuilder.build(from: domain, today: today,
                                               calendar: testCalendar)
        let snap = built.snapshot

        // zero-variance event impact: guardDenom path ⇒ conf 99, surfaced
        let impacts = computeEventImpacts(snap, events: snap.events, trackers: snap.trackers)
        let steady = try #require(impacts.first {
            demoID($0.tId) == "edge_steady"
        })
        #expect(steady.conf == 99)
        #expect(steady.nB == 10 && steady.nA == 10)
        #expect(tolerantEqual(steady.delta, 0.5))

        // pearson at the inclusive n == 20 gate boundary, r == −1 exactly
        let pearson = try #require(pearsonPair(
            snap,
            StoreSeeder.edgeTrackerIDs["edge_steady"]!.uuidString,
            StoreSeeder.edgeTrackerIDs["edge_mirror"]!.uuidString))
        #expect(pearson.n == 20)
        #expect(tolerantEqual(pearson.r, -1))
        let connections = computeConnections(snap, trackers: snap.trackers)
        #expect(connections.contains { demoID($0.aId) == "edge_steady" })

        // "work" tags exactly 9 days ⇒ under the 10-tagged-days ranker gate
        #expect(tagCount(snap, "work") == 9)
        #expect(computeTagFactors(snap, trackers: snap.trackers, minConf: 0, cap: 100).isEmpty)

        // sparse tracker: 4 entries — below every gate, no surfaced results
        let sparseID = StoreSeeder.edgeTrackerIDs["edge_sparse"]!.uuidString
        #expect(snap.series[sparseID]?.count == 4)
        #expect(!impacts.contains { $0.tId == sparseID })
    }

    @Test func empty_profileAndVocabularyOnly() async throws {
        let store = try makeStore(today: today)
        try await StoreSeeder.seed(.empty, into: store, today: today, calendar: testCalendar)
        let domain = try await store.snapshot()
        #expect(domain.trackers.isEmpty)
        #expect(domain.events.isEmpty)
        #expect(domain.entries.isEmpty)
        #expect(domain.tags.count == 19)            // vocabulary is app furniture
        #expect(try await store.profile() != nil)   // signed-in
    }

    @Test func fresh_nothingAtAll() async throws {
        let store = try makeStore(today: today)
        // seed something first to prove the wipe
        try await StoreSeeder.seed(.min, into: store, today: today, calendar: testCalendar)
        try await StoreSeeder.seed(.fresh, into: store, today: today, calendar: testCalendar)
        let domain = try await store.snapshot()
        #expect(domain.trackers.isEmpty)
        #expect(domain.events.isEmpty)
        #expect(domain.entries.isEmpty)
        #expect(domain.tags.isEmpty)
        #expect(try await store.profile() == nil)   // signed-out
    }

    @Test func scenarioRawValues_matchLaunchArgContract() {
        #expect(SeedScenario(rawValue: "mock") == .mock)
        #expect(SeedScenario(rawValue: "empty") == .empty)
        #expect(SeedScenario(rawValue: "fresh") == .fresh)
        #expect(SeedScenario(rawValue: "min") == .min)
        #expect(SeedScenario(rawValue: "stats-edge") == .statsEdge)
        #expect(SeedScenario.allCases.count == 5)
    }
}
