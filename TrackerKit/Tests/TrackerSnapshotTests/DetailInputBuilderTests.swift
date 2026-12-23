// DetailInputBuilderTests.swift — the store→detail bridge over the shared
// seeded mock: links counts (computeEventImpacts conf ≥ 80 cap 99, the
// prototype's TrackerDetail rel filter), entry mapping with note/tags,
// axKey resolution, and chart-input parity with the StatsSnapshotBuilder
// pass ChartModelTests pins.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

@Suite("DetailInputBuilder")
struct DetailInputBuilderTests {

    static func build(_ demoId: String) async throws -> DetailInputBuilder.DetailInput {
        let mock = try await SharedMock.get()
        return try #require(DetailInputBuilder.build(
            from: mock.domain,
            trackerID: StoreSeeder.mockTrackerIDs[demoId]!,
            today: DomainConstants.demoToday,
            calendar: testCalendar))
    }

    @Test("links counts match the golden impacts at conf ≥ 80",
          arguments: [
            // golden-app.json computeEventImpacts.ungated, conf ≥ 80:
            // ev_jog→thirst 99, ev_proj→{sleep 99, impat 99, head 99, prod 97},
            // ev_caf→{sleep 99, head 98}, ev_soccer→head 99↓… (9 total).
            ("impat", 1), ("thirst", 1), ("prod", 1),
            ("sleep", 3), ("head", 3), ("mood", 0),
          ])
    func linksCounts(demoId: String, expected: Int) async throws {
        let input = try await Self.build(demoId)
        #expect(input.linksCount == expected, "\(demoId)")
    }

    @Test("links wiring == direct engine call (minConf 80, cap 99)")
    func linksMatchEngine() async throws {
        let mock = try await SharedMock.get()
        let impacts = computeEventImpacts(mock.snap, events: mock.snap.events,
                                          trackers: mock.snap.trackers,
                                          minConf: 80, cap: 99)
        for (demoId, uuid) in StoreSeeder.mockTrackerIDs {
            let input = try await Self.build(demoId)
            let direct = impacts.filter { $0.tId == uuid.uuidString }.count
            #expect(input.linksCount == direct, "\(demoId)")
        }
        #expect(DetailInputBuilder.linksMinConf == 80)
        #expect(DetailInputBuilder.linksCap == 99)
    }

    @Test("entries: full series ascending, note/tags carried, axKey resolved")
    func entryMapping() async throws {
        let mock = try await SharedMock.get()
        let input = try await Self.build("impat")
        #expect(input.axKey == "impat")
        #expect(!input.isArchived)
        #expect(input.spec.name == "Impatience")

        let stored = mock.domain.entries[input.trackerID] ?? []
        #expect(input.entries.count == stored.count)
        #expect(input.entries.map(\.day) == stored.map(\.day))
        #expect(input.entries.map(\.day) == input.entries.map(\.day).sorted())
        // note/tags ride along (recent rows + edit prefill need them)
        for (mapped, source) in zip(input.entries, stored) {
            #expect(mapped.value == source.value)
            #expect(mapped.note == source.note)
            #expect(mapped.tags == source.tags)
        }
    }

    @Test("chart inputs: engine series + event day offsets + totalDays")
    func chartInputs() async throws {
        let mock = try await SharedMock.get()
        let input = try await Self.build("thirst")
        #expect(input.totalDays == mock.snap.totalDays)         // 154
        #expect(input.series
                == mock.snap.series[input.trackerID.uuidString])
        #expect(input.chartEvents.count == mock.domain.activeEvents.count)
        for (event, stored) in zip(input.chartEvents,
                                   mock.domain.activeEvents) {
            #expect(event.id == SeedID.demoID(of: stored.id))
            #expect(event.day == mock.built.dayIndex(of: stored.day,
                                                     calendar: testCalendar))
            #expect(event.emoji == stored.emoji)
            #expect(event.title == stored.title)
        }
        // the detail's 183-day ChartModel constructs from these directly
        let model = ChartModel(tracker: input.spec, series: input.series,
                               events: input.chartEvents,
                               totalDays: input.totalDays, rangeDays: 183)
        #expect(!model.smoothedPoints.isEmpty)
    }

    @Test("unknown tracker id → nil; derive() composes with the builder")
    func unknownAndCompose() async throws {
        let mock = try await SharedMock.get()
        #expect(DetailInputBuilder.build(from: mock.domain, trackerID: UUID(),
                                         today: DomainConstants.demoToday,
                                         calendar: testCalendar) == nil)

        let input = try await Self.build("impat")
        let state = DetailDerivation.derive(spec: input.spec,
                                            entries: input.entries,
                                            linksCount: input.linksCount)
        #expect(state.linksLabel == "1")
        #expect(state.loggedLabel == "\(input.entries.count)×")
        #expect(state.recentRows.count
                == min(10, input.entries.count))
        #expect(state.recentRows.first?.day == input.entries.last?.day)
    }
}
