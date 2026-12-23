// SettingsInputBuilderTests.swift — store→Settings input mapping: archived
// rows carry stable axKeys (demo string id for seeded items), the archived
// round-trip flows through the builder + pure derivation, and the export
// counts are live store counts.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
@testable import TrackerSnapshot
import TrackerStore
import TrackerViewState

@Suite struct SettingsInputBuilderTests {

    @Test func mockSnapshot_mapsItemsWithDemoAXKeys_noneArchived() async throws {
        let mock = try await SharedMock.get()
        let trackers = SettingsInputBuilder.trackerItems(from: mock.domain)
        let events = SettingsInputBuilder.eventItems(from: mock.domain)

        #expect(trackers.map(\.axKey)
            == ["impat", "thirst", "prod", "sleep", "head", "mood"])
        #expect(events.map(\.axKey)
            == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
        #expect(trackers.allSatisfy { !$0.isArchived })
        #expect(events.allSatisfy { !$0.isArchived })

        // none archived → empty page state, "None" main-page detail
        let state = SettingsDerivation.deriveArchived(trackers: trackers,
                                                      events: events)
        #expect(state.isEmpty)
        #expect(SettingsDerivation.archivedDetail(count: state.totalCount) == "None")
    }

    /// Store round-trip: archive → appears in the derivation; restore →
    /// disappears again.
    @Test func archiveRestore_roundTripsThroughBuilderAndDerivation() async throws {
        let store = try makeStore()
        try await StoreSeeder.seed(.mock, into: store,
                                   today: DomainConstants.demoToday,
                                   calendar: testCalendar)
        let impat = try #require(
            SettingsInputBuilder.trackerItems(from: try await store.snapshot())
                .first { $0.axKey == "impat" })
        let evMed = try #require(
            SettingsInputBuilder.eventItems(from: try await store.snapshot())
                .first { $0.axKey == "ev_jog" })

        try await store.archive(.tracker(impat.id))
        try await store.archive(.event(evMed.id))
        var snapshot = try await store.snapshot()
        var state = SettingsDerivation.deriveArchived(
            trackers: SettingsInputBuilder.trackerItems(from: snapshot),
            events: SettingsInputBuilder.eventItems(from: snapshot))
        #expect(state.trackers.map(\.axKey) == ["impat"])
        #expect(state.events.map(\.axKey) == ["ev_jog"])
        #expect(state.totalCount == 2)
        #expect(SettingsDerivation.archivedDetail(count: state.totalCount) == "2")

        try await store.restore(.tracker(impat.id))
        try await store.restore(.event(evMed.id))
        snapshot = try await store.snapshot()
        state = SettingsDerivation.deriveArchived(
            trackers: SettingsInputBuilder.trackerItems(from: snapshot),
            events: SettingsInputBuilder.eventItems(from: snapshot))
        #expect(state.isEmpty)
    }

    @Test func exportCounts_areLiveStoreCounts() async throws {
        let mock = try await SharedMock.get()
        let counts = SettingsInputBuilder.exportCounts(from: mock.domain)
        let expectedEntries = mock.domain.entries.values.reduce(0) { $0 + $1.count }
        #expect(counts.entries == expectedEntries)
        #expect(counts.entries > 0)
        #expect(counts.events == 4)
    }
}
