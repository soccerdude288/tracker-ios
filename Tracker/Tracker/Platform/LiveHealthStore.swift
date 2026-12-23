// LiveHealthStore.swift — the real HKHealthStore conformance. COMPILED but
// capability-gated:
//
// It needs the HealthKit entitlement (Tracker.entitlements), a signing team
// that allows it, and the NSHealthShareUsageDescription string in Info.plist.
// `isConfigured` checks the usage string. Without the entitlement, requests
// fail and the store degrades quietly: no authorization, no daily values, no
// changes. This path has not been tested against real Health data.
//
// Read-status opacity: HealthKit hides READ denial by design —
// `authorizationStatus(for:)` reports SHARE (write) status only, and a
// denied read silently returns zero samples. So once configured, a metric
// reads `.authorized` after a successful requestAuthorization round-trip;
// a user denial simply yields no data (the engine's "—"/no-entry path).
//
// Observation: one HKAnchoredObjectQuery per connected metric's sample type
// with an updateHandler (anchored-query semantics), each delta broadcast as
// HealthChange(metricID:days:nil) — the engine resyncs the recent window,
// which is idempotent over upserts. Background delivery
// (`enableBackgroundDelivery`) also needs the entitlement; it is requested
// best-effort after observation starts and failure is ignored.

import Foundation
import HealthKit
import TrackerDomain

final class LiveHealthStore: HealthStoreProviding, @unchecked Sendable {
    private let calendar: Calendar
    private let store = HKHealthStore()              // inert until queried
    private let broadcaster = HealthChangeBroadcaster()

    private let lock = NSLock()
    private var requested: Set<String> = []          // metrics granted a request round-trip
    private var observed: Set<String> = []           // metrics with a live anchored query

    init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// True when Health data exists on this device and the usage string is
    /// in Info.plist (requesting access without the string raises).
    static var isConfigured: Bool {
        HKHealthStore.isHealthDataAvailable()
            && Bundle.main.object(forInfoDictionaryKey: "NSHealthShareUsageDescription") != nil
    }

    // MARK: - HealthStoreProviding

    func authorization(for metricID: String) async -> HealthAuthorization {
        guard Self.isConfigured, let type = Self.sampleType(for: metricID) else {
            return .denied                           // graceful degradation
        }
        if lock.withLock({ requested.contains(metricID) }) { return .authorized }
        // `requested` is empty after a relaunch, so ask HealthKit whether the
        // person has already answered the prompt for this metric.
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: [type])
        guard status == .unnecessary else { return .notDetermined }
        lock.withLock { _ = requested.insert(metricID) }
        startObservingIfNeeded(metricID: metricID)
        return .authorized
    }

    @discardableResult
    func requestRead(metricIDs: [String]) async -> [String: HealthAuthorization] {
        var result: [String: HealthAuthorization] = [:]
        guard Self.isConfigured else {
            for id in metricIDs { result[id] = .denied }
            return result
        }
        let types = Set(metricIDs.compactMap(Self.sampleType))
        do {
            try await store.requestAuthorization(toShare: [], read: types)
            for id in metricIDs {
                let known = Self.sampleType(for: id) != nil
                result[id] = known ? .authorized : .denied
                if known {
                    lock.withLock { _ = requested.insert(id) }
                    startObservingIfNeeded(metricID: id)
                }
            }
        } catch {
            // Entitlement/availability failure — degrade, never crash.
            for id in metricIDs { result[id] = .denied }
        }
        return result
    }

    func dailyValues(metricID: String, from: DayKey, to: DayKey) async -> [DayKey: Double] {
        guard Self.isConfigured, let type = Self.sampleType(for: metricID) else { return [:] }
        let start = from.date(in: calendar)
        // End of the inclusive `to` day = start of the next local day.
        let end = DayMath.date(forDayIndex: 1, since: to.date(in: calendar),
                               calendar: calendar)
        let predicate = HKQuery.predicateForSamples(
            withStart: start, end: end, options: .strictStartDate)
        let calendar = self.calendar
        // HKSample isn't Sendable — map to HealthSample rows INSIDE the
        // results handler so only Sendable values cross the continuation.
        let mapped: [HealthSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, _ in
                let rows = (samples ?? []).flatMap {
                    Self.healthSamples(from: $0, metricID: metricID, calendar: calendar)
                }
                continuation.resume(returning: rows)
            }
            store.execute(query)
        }
        return HealthAggregator.dailyValues(metricID: metricID, samples: mapped)
    }

    func changes() -> AsyncStream<HealthChange> {
        broadcaster.makeStream()
    }

    // MARK: - Observation (HKAnchoredObjectQuery + background delivery)

    private func startObservingIfNeeded(metricID: String) {
        guard Self.isConfigured, let type = Self.sampleType(for: metricID) else { return }
        lock.lock()
        guard !observed.contains(metricID) else { lock.unlock(); return }
        observed.insert(metricID)
        lock.unlock()

        let broadcaster = self.broadcaster
        let query = HKAnchoredObjectQuery(
            type: type, predicate: nil, anchor: nil, limit: HKObjectQueryNoLimit,
            resultsHandler: { _, _, _, _, _ in }     // initial dump ignored — boot sync covers it
        )
        query.updateHandler = { _, samples, deleted, _, _ in
            guard (samples?.isEmpty == false) || (deleted?.isEmpty == false) else { return }
            // Anchored deltas aren't pre-bucketed — days: nil means "resync
            // the recent window" (idempotent upserts make that safe).
            broadcaster.broadcast(HealthChange(metricID: metricID, days: nil))
        }
        store.execute(query)
        // Background delivery needs the entitlement; best-effort.
        store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
    }

    // MARK: - Metric id → HK type mapping (catalog)

    static func sampleType(for metricID: String) -> HKSampleType? {
        switch metricID {
        case "sleep": HKObjectType.categoryType(forIdentifier: .sleepAnalysis)
        case "steps": HKObjectType.quantityType(forIdentifier: .stepCount)
        case "hr": HKObjectType.quantityType(forIdentifier: .restingHeartRate)
        case "energy": HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)
        case "mind": HKObjectType.categoryType(forIdentifier: .mindfulSession)
        case "weight": HKObjectType.quantityType(forIdentifier: .bodyMass)
        default: nil
        }
    }

    /// Map one HKSample to day-bucketed HealthSample rows in the catalog
    /// unit. Interval metrics (sleep h, mindful min) are SPLIT across the
    /// local days they overlap ("sum of samples overlapping the local
    /// day"); point/quantity metrics bucket to their end date's local day.
    static func healthSamples(from sample: HKSample, metricID: String,
                              calendar: Calendar) -> [HealthSample] {
        switch metricID {
        case "sleep":
            guard let category = sample as? HKCategorySample,
                  Self.isAsleep(category) else { return [] }
            return split(interval: sample.startDate...sample.endDate,
                         unitsPerSecond: 1.0 / 3600.0, calendar: calendar)
        case "mind":
            guard sample is HKCategorySample else { return [] }
            return split(interval: sample.startDate...sample.endDate,
                         unitsPerSecond: 1.0 / 60.0, calendar: calendar)
        default:
            guard let quantity = sample as? HKQuantitySample,
                  let unit = Self.hkUnit(for: metricID) else { return [] }
            return [HealthSample(
                day: DayKey(sample.endDate, calendar: calendar),
                value: quantity.quantity.doubleValue(for: unit),
                endDate: sample.endDate
            )]
        }
    }

    static func hkUnit(for metricID: String) -> HKUnit? {
        switch metricID {
        case "steps": .count()
        case "hr": HKUnit.count().unitDivided(by: .minute())
        case "energy": .kilocalorie()
        case "weight": .gramUnit(with: .kilo)
        default: nil
        }
    }

    private static func isAsleep(_ sample: HKCategorySample) -> Bool {
        guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value) else {
            return false
        }
        return HKCategoryValueSleepAnalysis.allAsleepValues.contains(value)
    }

    /// Split a duration sample across the local days it overlaps; each day
    /// gets its overlapped seconds × unitsPerSecond.
    private static func split(interval: ClosedRange<Date>, unitsPerSecond: Double,
                              calendar: Calendar) -> [HealthSample] {
        var result: [HealthSample] = []
        var cursor = interval.lowerBound
        // Bounded walk (a sleep sample never spans more than a few days).
        for _ in 0..<14 where cursor < interval.upperBound {
            let day = DayKey(cursor, calendar: calendar)
            let nextDayStart = DayMath.date(forDayIndex: 1, since: cursor,
                                            calendar: calendar)
            let sliceEnd = min(nextDayStart, interval.upperBound)
            let seconds = sliceEnd.timeIntervalSince(cursor)
            if seconds > 0 {
                result.append(HealthSample(day: day,
                                           value: seconds * unitsPerSecond,
                                           endDate: sliceEnd))
            }
            cursor = nextDayStart
        }
        return result
    }
}
