// StatsSnapshotBuilder.swift — the store → stats bridge.
//
// Maps a persisted `DomainSnapshot` (TrackerStore value types) onto the pure
// engine input `StatsSnapshot` (TrackerStats). This is the ONLY place where
// calendar dates become engine day indices: the engine itself never touches
// Calendar/Date, and screens never recompute day math.
//
// EPOCH POLICY (explicit + tested): the engine only cares about RELATIVE day
// offsets `d` and `totalDays` = today's offset. The epoch is therefore the
// EARLIEST relevant local day — min over (first entry day of every active
// tracker, every active event day, today) — so all indices are ≥ 0 and demo
// data reproduces the fixed prototype frame exactly: epoch = 2026-01-06
// (START, day 0) and totalDays = 154 (TODAY 2026-06-09), matching every
// golden vector. An empty store yields epoch = today, totalDays = 0.
//
// Weekday: `dow` is precomputed here per point with JS `Date.getDay()`
// semantics (Sun = 0) via DayMath.weekday0 — entry weekday = the user's local
// calendar at build time, settling the weekday-timezone question at the data
// layer.
//
// Archived trackers/events are EXCLUDED (default), including their entries' day
// tags.
//
// `logged` semantics: every persisted entry is a logged day. Numeric values map
// to `v`; a note tracker's text value maps to `v = nil` with `logged = true` —
// exactly the JS `p.v != null` string-passes behavior the golden fixtures pin.
// Days with no entry produce NO point (the engine filters on `logged`, so
// omitted points and `logged = false` points are equivalent).
//
// Tag order: `tags` reproduces the prototype TAGS declaration order — the
// built-in lexicon order first (Tag.builtins), then custom tags in the
// store's (alphabetical) order. Ranker generation-order tie-breaks iterate
// snapshot.tags, so this order is load-bearing for exact golden replay.

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore

public enum StatsSnapshotBuilder {
    /// The built engine input plus the epoch it was anchored to (screens need
    /// the epoch to translate engine day indices back into calendar days).
    public struct Output: Sendable {
        public let snapshot: StatsSnapshot
        /// Day 0 of the snapshot's index space (earliest relevant local day).
        public let epoch: DayKey

        /// Engine day index of `day` in this output's index space.
        public func dayIndex(of day: DayKey, calendar: Calendar) -> Int {
            DayMath.dayIndex(of: day.date(in: calendar),
                             since: epoch.date(in: calendar),
                             calendar: calendar)
        }

        /// The calendar day for engine day index `d`.
        public func dayKey(forDayIndex d: Int, calendar: Calendar) -> DayKey {
            DayKey(DayMath.date(forDayIndex: d, since: epoch.date(in: calendar),
                                calendar: calendar),
                   calendar: calendar)
        }
    }

    public static func build(from domain: DomainSnapshot,
                             today: DayKey,
                             calendar: Calendar) -> Output {
        let active = domain.activeTrackers
        let activeEvents = domain.activeEvents

        // ── epoch: earliest relevant day (see header policy) ──
        var epoch = today
        for tracker in active {
            if let first = domain.entries[tracker.id]?.first?.day, first < epoch {
                epoch = first
            }
        }
        for event in activeEvents where event.day < epoch {
            epoch = event.day
        }
        let epochDate = epoch.date(in: calendar)

        var indexCache: [DayKey: (d: Int, dow: Int)] = [:]
        func resolve(_ day: DayKey) -> (d: Int, dow: Int) {
            if let hit = indexCache[day] { return hit }
            let date = day.date(in: calendar)
            let entry = (d: DayMath.dayIndex(of: date, since: epochDate, calendar: calendar),
                         dow: DayMath.weekday0(of: date, calendar: calendar))
            indexCache[day] = entry
            return entry
        }

        // ── trackers (TrackerKind raw values == TrackerType raw values) ──
        let statsTrackers = active.map { stored in
            StatsTracker(
                id: stored.id.uuidString,
                type: TrackerType(rawValue: stored.spec.kind.rawValue) ?? .scale,
                cadence: stored.spec.cadence.rawValue,
                min: stored.spec.min.map(Double.init),
                max: stored.spec.max.map(Double.init),
                optionCount: stored.spec.options?.count
            )
        }

        let statsEvents = activeEvents.map {
            StatsEvent(id: $0.id.uuidString, day: resolve($0.day).d)
        }

        // ── series + day tags (entries arrive ascending by day per store
        //    contract; tracker-major iteration keeps per-day tag order
        //    deterministic: declaration-order tracker, then entry tag order,
        //    first appearance wins — matching the prototype's single-carrier
        //    realization of DAY_TAGS) ──
        var series: [String: [StatsSeriesPoint]] = [:]
        var dayTags: [Int: [String]] = [:]
        for stored in active {
            var points: [StatsSeriesPoint] = []
            for entry in domain.entries[stored.id] ?? [] {
                let (d, dow) = resolve(entry.day)
                points.append(StatsSeriesPoint(d: d, dow: dow,
                                               v: entry.value.numberValue,
                                               logged: true))
                if !entry.tags.isEmpty {
                    var list = dayTags[d] ?? []
                    for tag in entry.tags where !list.contains(tag) {
                        list.append(tag)
                    }
                    dayTags[d] = list
                }
            }
            series[stored.id.uuidString] = points
        }

        // ── tags: prototype declaration order (builtins first, customs after) ──
        let builtinOrder = Tag.builtins.map(\.id)
        let builtinSet = Set(builtinOrder)
        let present = domain.tags.map(\.id)
        let presentSet = Set(present)
        var tagIDs = builtinOrder.filter(presentSet.contains)
        tagIDs += present.filter { !builtinSet.contains($0) }

        let snapshot = StatsSnapshot(
            totalDays: resolve(today).d,
            trackers: statsTrackers,
            events: statsEvents,
            series: series,
            dayTags: dayTags,
            tags: tagIDs
        )
        return Output(snapshot: snapshot, epoch: epoch)
    }
}
