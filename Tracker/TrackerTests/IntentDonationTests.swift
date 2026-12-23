// IntentDonationTests.swift — the donation gate: a successful MANUAL log
// donates exactly once through the IntentDonating seam;
// health/widget/siri-sourced entries NEVER donate; a failed upsert never
// donates a phantom habit. Drives the same EntryLogging choke point
// TodayViewModel.saveLog and TrackersViewModel.saveEntry call, with the
// recording fake AppDependencies installs under any --uitest-* launch.

import Foundation
import Testing
import TrackerDomain
import TrackerStore
@testable import Tracker

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)

@Suite struct IntentDonationTests {
    private struct Harness {
        let store: TrackerStore
        let fake = FakeIntentDonator()
        let trackerID: UUID

        init() async throws {
            store = TrackerStore(
                container: try TrackerStoreFactory.inMemoryContainer(),
                today: { fixedToday })
            trackerID = try await store.createTracker(TrackerSpec(
                id: "m29-mood", name: "Mood", emoji: "🙂",
                kind: .scale, cadence: .daily, min: 0, max: 5))
        }

        func log(_ value: EntryValue, source: EntrySource) async throws {
            try await EntryLogging.upsert(
                EntryUpsert(trackerID: trackerID, day: fixedToday,
                            value: value, source: source),
                trackerName: "Mood", store: store, donations: fake)
        }
    }

    @Test func manualLog_recordsExactlyOneDonation() async throws {
        let h = try await Harness()
        try await h.log(.number(4), source: .manual)

        #expect(h.fake.donations == [LoggedIntentDonation(
            trackerID: h.trackerID, trackerName: "Mood", value: .number(4))])

        // The entry really landed (donation follows a SUCCESSFUL upsert).
        let entry = try await h.store.entry(trackerID: h.trackerID,
                                            on: fixedToday)
        #expect(entry?.value == .number(4))
        #expect(entry?.source == .manual)
    }

    @Test func nonManualSources_neverDonate() async throws {
        let h = try await Harness()
        for source: EntrySource in [.health, .widget, .siri] {
            try await h.log(.number(2), source: source)
        }
        #expect(h.fake.donations.isEmpty)
    }

    @Test func failedUpsert_doesNotDonate() async throws {
        let h = try await Harness()
        // 9 is out of the 0…5 scale — the store throws, the seam stays quiet.
        await #expect(throws: StoreError.valueOutOfRange) {
            try await h.log(.number(9), source: .manual)
        }
        #expect(h.fake.donations.isEmpty)
    }

    /// Each manual log (including a relog) donates — prediction frequency
    /// mirrors actual habit frequency.
    @Test func relog_donatesAgain() async throws {
        let h = try await Harness()
        try await h.log(.number(1), source: .manual)
        try await h.log(.number(5), source: .manual)
        #expect(h.fake.donations.map(\.value) == [.number(1), .number(5)])
    }
}
