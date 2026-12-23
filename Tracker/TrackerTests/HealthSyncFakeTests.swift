// HealthSyncFakeTests.swift — the CI gate: the fake-driven HealthKit sync
// suite (the live HKHealthStore path needs the HealthKit entitlement and
// never runs in CI). Everything here drives FakeHealthStore through the
// SAME HealthSyncEngine AppDependencies spawns — harness mirrors
// ReminderReconciliationTests: in-memory TrackerStore + isolated-suite
// SettingsStore + FrozenDateProvider + the protocol fake.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore
@testable import Tracker

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)   // demo TODAY

private func day(_ daysAgo: Int) -> DayKey {
    let calendar = Calendar.current
    return DayKey(DayMath.date(forDayIndex: -daysAgo,
                               since: fixedToday.date(in: calendar),
                               calendar: calendar),
                  calendar: calendar)
}

private func sample(_ day: DayKey, _ value: Double,
                    hour: Double = 8) -> HealthSample {
    HealthSample(day: day, value: value,
                 endDate: Date(timeIntervalSince1970: 1_780_000_000 + hour * 3600))
}

private struct Harness {
    let store: TrackerStore
    let settings: SettingsStore
    let fake: FakeHealthStore
    let engine: HealthSyncEngine

    init(authorization: [String: HealthAuthorization] = [:],
         grantsRead: Bool = true,
         samples: [String: [HealthSample]] = [:],
         connected: [String] = ["sleep"]) throws {
        let clock = FrozenDateProvider(day: fixedToday, calendar: .current)
        store = TrackerStore(
            container: try TrackerStoreFactory.inMemoryContainer(),
            today: { fixedToday }
        )
        settings = SettingsStore(
            defaults: UserDefaults(suiteName: "m25-\(UUID().uuidString)")!)
        var map = settings.connectedHealthMetrics.mapValues { _ in false }
        for id in connected { map[id] = true }
        settings.connectedHealthMetrics = map
        fake = FakeHealthStore(authorization: authorization,
                               grantsRead: grantsRead, samples: samples)
        engine = HealthSyncEngine(store: store, settings: settings,
                                  health: fake, clock: clock)
    }

    /// A user-style health-bound sleep tracker (display-name binding like
    /// the mock's seeded Sleep tracker).
    @discardableResult
    func createBoundSleepTracker() async throws -> UUID {
        try await store.createTracker(TrackerSpec(
            id: "sleep", name: "Sleep", emoji: "🌙",
            kind: .number, cadence: .daily, min: 3, max: 10, unit: "h",
            health: true, healthMetric: "Sleep Analysis"
        ))
    }
}

@Suite struct HealthSyncFakeTests {

    /// Scripted fake data + bound tracker → boot pass upserts one `.health`
    /// entry per sampled day with the aggregate (a split night sums).
    @Test func bootSync_upsertsHealthEntriesForBoundTracker() async throws {
        let h = try Harness(
            authorization: ["sleep": .authorized],
            samples: ["sleep": [
                sample(day(1), 1.2, hour: 1), sample(day(1), 6.5, hour: 7),
                sample(day(0), 7.9),
            ]]
        )
        let id = try await h.createBoundSleepTracker()
        await h.engine.syncAll()

        let yesterday = try await h.store.entry(trackerID: id, on: day(1))
        #expect(yesterday?.value == .number(7.7))         // sum rule
        #expect(yesterday?.source == .health)
        let today = try await h.store.entry(trackerID: id, on: day(0))
        #expect(today?.value == .number(7.9))
        #expect(today?.source == .health)
        let count = try await h.store.loggedCount(trackerID: id)
        #expect(count == 2)
    }

    /// Out-of-bounds aggregates clamp to the tracker's bounds instead of
    /// tripping store validation (22 000-step real-world outlier rule).
    @Test func sync_clampsValuesToTrackerBounds() async throws {
        let h = try Harness(
            authorization: ["sleep": .authorized],
            samples: ["sleep": [sample(day(0), 12.5)]]    // > max 10 h
        )
        let id = try await h.createBoundSleepTracker()
        await h.engine.syncAll()
        let entry = try await h.store.entry(trackerID: id, on: day(0))
        #expect(entry?.value == .number(10))
    }

    /// Change injection while the engine's run() loop is live → the new
    /// sample lands as an updated entry (anchored-query semantics).
    @Test func changeInjection_updatesEntry() async throws {
        let h = try Harness(
            authorization: ["sleep": .authorized],
            samples: ["sleep": [sample(day(0), 6.0, hour: 6)]]
        )
        let id = try await h.createBoundSleepTracker()
        let runner = Task { await h.engine.run() }
        defer { runner.cancel() }

        // Wait for the boot pass…
        try await poll {
            try await h.store.entry(trackerID: id, on: day(0))?.value == .number(6.0)
        }
        // …then a nap after a wake arrives: same local day, sum rises.
        await h.fake.inject([sample(day(0), 1.5, hour: 14)], metricID: "sleep")
        try await poll {
            try await h.store.entry(trackerID: id, on: day(0))?.value == .number(7.5)
        }
        let entry = try await h.store.entry(trackerID: id, on: day(0))
        #expect(entry?.source == .health)
        let count = try await h.store.loggedCount(trackerID: id)
        #expect(count == 1)                                // upsert, not append
    }

    /// Authorization denied → no entries, no crash; the request log shows
    /// nothing was fetched into the store.
    @Test func deniedMetric_writesNothing() async throws {
        let h = try Harness(
            authorization: ["sleep": .denied],
            samples: ["sleep": [sample(day(0), 7.0)]]
        )
        let id = try await h.createBoundSleepTracker()
        await h.engine.syncAll()
        let count = try await h.store.loggedCount(trackerID: id)
        #expect(count == 0)
    }

    /// Disconnected metric (settings map false) → skipped even when
    /// authorized and sampled.
    @Test func disconnectedMetric_isSkipped() async throws {
        let h = try Harness(
            authorization: ["sleep": .authorized],
            samples: ["sleep": [sample(day(0), 7.0)]],
            connected: []                                  // nothing connected
        )
        let id = try await h.createBoundSleepTracker()
        await h.engine.syncAll()
        let count = try await h.store.loggedCount(trackerID: id)
        #expect(count == 0)
    }

    /// SEED RECONCILIATION: mock seed + the data-empty fake AppDependencies
    /// boots under --uitest-* → a full engine pass changes NOTHING —
    /// today's seeded sleep entry stays 6.8/.health and the series row
    /// count is untouched.
    @Test func mockSeed_emptyFake_engineNeverClobbersSeededEntries() async throws {
        let h = try Harness()                              // fake: no samples
        try await StoreSeeder.seed(.mock, into: h.store, today: fixedToday,
                                   calendar: .current)
        let sleepID = StoreSeeder.mockTrackerIDs["sleep"]!
        let before = try await h.store.loggedCount(trackerID: sleepID)

        // Even with sleep connected AND granted, zero fake samples ⇒ no-op.
        await h.fake.requestRead(metricIDs: ["sleep"])
        await h.engine.syncAll()

        let today = try await h.store.entry(trackerID: sleepID, on: fixedToday)
        #expect(today?.value == .number(6.8))              // the golden value
        #expect(today?.source == .health)
        let after = try await h.store.loggedCount(trackerID: sleepID)
        #expect(after == before)
    }

    /// Settings connect flow: no bound tracker yet → metricConnected creates
    /// the auto-tracker and fills it from the fake's samples.
    @Test func metricConnected_createsAutoTrackerAndSyncs() async throws {
        let h = try Harness(
            authorization: ["steps": .authorized],
            samples: ["steps": [sample(day(0), 4200), sample(day(0), 3100)]],
            connected: ["steps"]
        )
        await h.engine.metricConnected("steps")

        let snapshot = try await h.store.snapshot()
        let auto = try #require(snapshot.trackers.first { $0.spec.healthMetric == "steps" })
        #expect(auto.spec.name == "Steps")
        #expect(auto.spec.health)
        #expect(auto.spec.min == 0)
        #expect(auto.spec.max == 20000)
        #expect(auto.spec.unit == "steps")
        let entry = try await h.store.entry(trackerID: auto.id, on: day(0))
        #expect(entry?.value == .number(7300))             // sum rule
        #expect(entry?.source == .health)
    }

    /// …but an existing ACTIVE binding is reused — the mock's seeded Sleep
    /// tracker is never duplicated by re-connecting sleep.
    @Test func metricConnected_reusesExistingBinding() async throws {
        let h = try Harness(authorization: ["sleep": .authorized])
        try await h.createBoundSleepTracker()
        await h.engine.metricConnected("sleep")
        let snapshot = try await h.store.snapshot()
        #expect(snapshot.trackers.count == 1)              // no auto-duplicate
        #expect(snapshot.trackers[0].spec.name == "Sleep")
    }
}

/// Poll until `condition` is true (the engine's change loop is async with
/// no completion signal) — 5 s budget, 20 ms ticks.
private func poll(_ condition: () async throws -> Bool) async throws {
    for _ in 0..<250 {
        if try await condition() { return }
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    Issue.record("poll timed out")
}
