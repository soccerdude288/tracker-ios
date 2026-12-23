// FakeHealthStore.swift — deterministic HealthStoreProviding fake.
// Scriptable per-metric authorization states, scriptable sample data, and
// change injection — the whole fake-driven HealthSync suite (the SOLE CI
// gate; the live path needs the HealthKit entitlement) drives this type.
// Selected by AppDependencies whenever any --uitest-* launch argument is
// present.
//
// SEED RECONCILIATION: under --uitest-* seeds the fake boots
// DATA-EMPTY (no samples) with every metric .notDetermined, so
// HealthSyncEngine's boot pass upserts nothing and the seeded `.health`
// entries (the mock sleep series the golden vectors pin)
// remain exactly as seeded. Authorization is still scripted to GRANT, so the
// Settings connect flow works end to end — a granted metric with zero fake
// samples simply syncs zero days. Tests wanting data script it via
// init/setSamples/inject.

#if DEBUG

import Foundation
import TrackerDomain
import TrackerFixtures

actor FakeHealthStore: HealthStoreProviding {
    private var auth: [String: HealthAuthorization]
    /// Canned answer for requests on .notDetermined metrics.
    private let grantsRead: Bool
    private var samplesByMetric: [String: [HealthSample]]
    /// Every requestRead intent, recorded (assertable like the fake).
    private(set) var readRequests: [[String]] = []
    private let broadcaster = HealthChangeBroadcaster()

    init(authorization: [String: HealthAuthorization] = [:],
         grantsRead: Bool = true,
         samples: [String: [HealthSample]] = [:]) {
        self.auth = authorization
        self.grantsRead = grantsRead
        self.samplesByMetric = samples
    }

    // MARK: - HealthStoreProviding

    func authorization(for metricID: String) async -> HealthAuthorization {
        auth[metricID] ?? .notDetermined
    }

    @discardableResult
    func requestRead(metricIDs: [String]) async -> [String: HealthAuthorization] {
        readRequests.append(metricIDs)
        var result: [String: HealthAuthorization] = [:]
        for id in metricIDs {
            if (auth[id] ?? .notDetermined) == .notDetermined {
                auth[id] = grantsRead ? .authorized : .denied
            }
            result[id] = auth[id]
        }
        return result
    }

    func dailyValues(metricID: String, from: DayKey, to: DayKey) async -> [DayKey: Double] {
        guard auth[metricID] == .authorized else { return [:] }   // degrade silently
        let inRange = (samplesByMetric[metricID] ?? [])
            .filter { $0.day >= from && $0.day <= to }
        return HealthAggregator.dailyValues(metricID: metricID, samples: inRange)
    }

    nonisolated func changes() -> AsyncStream<HealthChange> {
        broadcaster.makeStream()
    }

    // MARK: - Test scripting

    func setAuthorization(_ state: HealthAuthorization, metricID: String) {
        auth[metricID] = state
    }

    func setSamples(_ samples: [HealthSample], metricID: String) {
        samplesByMetric[metricID] = samples
    }

    /// Append samples AND announce them — the anchored-query "new samples
    /// arrived" path the engine's change loop reacts to.
    func inject(_ samples: [HealthSample], metricID: String) {
        samplesByMetric[metricID, default: []].append(contentsOf: samples)
        broadcaster.broadcast(
            HealthChange(metricID: metricID,
                         days: samples.map(\.day))
        )
    }

    // MARK: - Deterministic sample data

    /// Seeded per-metric daily samples (Mulberry32 — the fixture RNG), one
    /// sample per day over `days` days ending at `endDay`, values in a
    /// plausible per-metric range inside the bounds. Pure function of
    /// (metricID, endDay, days, seed) — stable across launches.
    static func deterministicSamples(
        metricID: String, endDay: DayKey, days: Int,
        seed: UInt32 = 99, calendar: Calendar
    ) -> [HealthSample] {
        guard let range = sampleRanges[metricID], days > 0 else { return [] }
        var rng = Mulberry32(seed: seed &+ UInt32(metricID.utf8.reduce(0) {
            ($0 &* 31 &+ Int($1)) & 0xFFFF
        }))
        let end = endDay.date(in: calendar)
        return (0..<days).map { offset in
            let date = DayMath.date(forDayIndex: offset - (days - 1),
                                    since: end, calendar: calendar)
            let raw = range.lo + (range.hi - range.lo) * rng.next()
            return HealthSample(
                day: DayKey(date, calendar: calendar),
                value: (raw * 10).rounded() / 10,
                endDate: date.addingTimeInterval(8 * 3600)   // 08:00 local
            )
        }
    }

    private static let sampleRanges: [String: (lo: Double, hi: Double)] = [
        "sleep": (5.5, 9.0),
        "steps": (2000, 16000),
        "hr": (50, 74),
        "energy": (150, 900),
        "mind": (0, 30),
        "weight": (68, 74),
    ]
}

#endif
