// StoreSeeder.swift — deterministic store seeding for the --uitest-seed
// scenarios (launch-argument contract).
//
// Scenarios:
//   mock        full DemoData port: 6 trackers, 4 events, series seeds 99/7,
//               19 built-in tags, profile Jordan Avery — the dataset behind
//               snapshot-mock.json / golden-mock.json. Signed-in, onboarded
//               (auth/onboarding flags are app-level, not store rows).
//   empty       signed-in, onboarded, ZERO trackers/events — profile + the
//               built-in tag vocabulary only (the vocabulary is app furniture
//               seeded at startup, not user data).
//   fresh       signed-out, nothing at all (auth/onboarding flows).
//   min         2 trackers, a few entries — edge/empty-section states.
//   stats-edge  small synthetic gate-boundary dataset (golden-synthetic-style
//               constructions: zero-variance event impact, pearson n == 20
//               boundary with r = −1, a below-all-gates sparse tracker, a
//               9-tagged-days tag under the 10-day ranker gate).
//
// DAY-TAG REALIZATION (mock — the decision left open): the prototype's
// DAY_TAGS map is entry-independent, but production day tags live ON entries
// (recompute rule). Each demo day's generated tag list is attached to ONE
// carrier entry: the day's mood entry when mood was logged, otherwise the
// first logged entry that day in tracker declaration order. Days with zero
// logged entries would DROP their tags (entries are never invented) — in this
// dataset that never happens, because sleep and head log all 155 days, so
// dropped-tag-day count = 0 and the store-derived DAY_TAGS reproduces the
// generator exactly (membership AND per-day order, since each day's list
// lives on a single carrier).
//
// todayLog: the prototype hardcodes UI state `todayLog = { sleep: 7.5 }`,
// which CONTRADICTS its own series (sleep at d = 154 is 6.8 — the value all
// golden vectors were computed from). Production derives todayLog from
// entries (never persisted separately), so the series value wins: today's
// sleep entry is 6.8, health-sourced. The literal 7.5 is a prototype-internal
// inconsistency.
//
// Sources: sleep entries are .health (health-bound tracker), everything else
// .manual — EXCEPT the mock's CURRENT-PERIOD rows: the demo generators emit
// series values ON the demo TODAY (d=154: impat/thirst/head) and on the
// current weekly period (prod d=152, Sunday), but the prototype's Today
// screen runs off session state `todayLog = {}` — it shows ring 0/4, "To log
// · 4" and Productivity overdue, the state every gate pins. Those rows must
// exist for stats (all golden vectors include d=154) yet must not satisfy
// today's check-ins, so they are seeded as `.health` = auto-filled:
// TodayDerivation counts only user-logged (non-health-sourced) entries toward
// due state. Stats ignore `source`, so golden-app is byte-identical.
//
// Determinism: tracker/event UUIDs come from SeedID (stable across launches);
// entry values/days/tags are pure functions of the demo generators. With an
// injected fixed `now`, seeding twice yields snapshots identical up to the
// store-minted random entry row UUIDs (entry identity is (trackerID, day)).

import Foundation
import TrackerDomain
import TrackerFixtures
import TrackerStats
import TrackerStore

/// The --uitest-seed scenario names (raw values are the launch-arg
/// strings).
public enum SeedScenario: String, CaseIterable, Sendable {
    case mock
    case empty
    case fresh
    case min
    case statsEdge = "stats-edge"
}

public enum StoreSeeder {
    /// Wipes the store, then seeds `scenario`. `today` anchors the relative
    /// days of `min`/`stats-edge`; `mock` is anchored to the fixed demo frame
    /// (START 2026-01-06 … TODAY 2026-06-09), so the store's injected today
    /// must be ≥ 2026-06-09 or upserts throw `.futureDay` (the contract
    /// requires `--uitest-today=2026-06-09` with `mock`).
    public static func seed(_ scenario: SeedScenario,
                            into store: TrackerStore,
                            today: DayKey,
                            calendar: Calendar) async throws {
        try await store.deleteAllData()
        switch scenario {
        case .fresh:
            return
        case .empty:
            try await store.seedBuiltinTagsIfNeeded()
            try await saveDemoProfile(into: store, calendar: calendar)
        case .mock:
            try await seedMock(into: store, calendar: calendar)
        case .min:
            try await seedMinimal(into: store, today: today, calendar: calendar)
        case .statsEdge:
            try await seedStatsEdge(into: store, today: today, calendar: calendar)
        }
    }

    /// `wipe(store)`.
    public static func wipe(_ store: TrackerStore) async throws {
        try await store.deleteAllData()
    }

    // MARK: - mock (full DemoData)

    /// Stable UUIDs for the demo catalog, keyed by prototype string id.
    public static let mockTrackerIDs: [String: UUID] = {
        var map: [String: UUID] = [:]
        for (i, spec) in DemoData.trackers.enumerated() {
            map[spec.id] = SeedID.uuid(.tracker, ordinal: i, demoID: spec.id)
        }
        return map
    }()

    public static let mockEventIDs: [String: UUID] = {
        var map: [String: UUID] = [:]
        for (i, event) in DemoData.events.enumerated() {
            map[event.id] = SeedID.uuid(.event, ordinal: i, demoID: event.id)
        }
        return map
    }()

    static func seedMock(into store: TrackerStore, calendar: Calendar) async throws {
        try await store.seedBuiltinTagsIfNeeded()
        try await saveDemoProfile(into: store, calendar: calendar)

        let startDate = DomainConstants.demoStart.date(in: calendar)
        func key(_ d: Int) -> DayKey {
            DayKey(DayMath.date(forDayIndex: d, since: startDate, calendar: calendar),
                   calendar: calendar)
        }

        for spec in DemoData.trackers {
            try await store.createTracker(spec, id: mockTrackerIDs[spec.id]!)
        }
        for event in DemoData.events {
            try await store.saveEvent(StoredEvent(
                id: mockEventIDs[event.id]!,
                title: event.title,
                emoji: event.emoji,
                day: key(event.day),
                note: event.note
            ))
        }

        // Entries: every logged series point (missed days get no row).
        let series = DemoData.series
        var valueByDay: [String: [Int: EntryValue]] = [:]
        for spec in DemoData.trackers {
            var byDay: [Int: EntryValue] = [:]
            for point in series[spec.id] ?? [] {
                guard let value = point.v else { continue }
                byDay[point.d] = value
                try await store.upsertEntry(EntryUpsert(
                    trackerID: mockTrackerIDs[spec.id]!,
                    day: key(point.d),
                    value: value,
                    source: mockSource(spec, day: point.d, calendar: calendar)
                ))
            }
            valueByDay[spec.id] = byDay
        }

        // Day-tag realization onto carrier entries (see file header).
        for d in 0...DemoData.totalDays {
            let tags = DemoData.dayTags[d]
            guard !tags.isEmpty else { continue }
            let carrier: TrackerSpec?
            if valueByDay["mood"]?[d] != nil {
                carrier = DemoData.trackers.first { $0.id == "mood" }
            } else {
                carrier = DemoData.trackers.first { valueByDay[$0.id]?[d] != nil }
            }
            // No logged entry that day ⇒ the tags are dropped (never invent
            // entries). Unreachable for this dataset — sleep logs every day.
            guard let carrier, let value = valueByDay[carrier.id]?[d] else { continue }
            try await store.upsertEntry(EntryUpsert(
                trackerID: mockTrackerIDs[carrier.id]!,
                day: key(d),
                value: value,
                tags: .set(tags),
                source: mockSource(carrier, day: d, calendar: calendar)
            ))
        }
    }

    /// Entry source for a mock series point (see the file-header note):
    /// `.health` for health-bound trackers AND for the demo's current-period
    /// rows (day == TODAY for daily-ish; day within the current weekly period
    /// for weekly) — auto-filled, so the untouched Today screen matches the
    /// prototype's empty session `todayLog` (ring 0/4, prod overdue).
    /// Everything else is `.manual`.
    static func mockSource(_ spec: TrackerSpec, day d: Int,
                           calendar: Calendar) -> EntrySource {
        if spec.health { return .health }
        let todayIndex = DemoData.totalDays                  // d=154 == demo TODAY
        if spec.cadence == .weekly {
            let todayDate = DayMath.date(
                forDayIndex: todayIndex,
                since: DomainConstants.demoStart.date(in: calendar),
                calendar: calendar)
            let todayWeekday = DayMath.weekday0(of: todayDate, calendar: calendar)
            let daysSinceDueWeekday = (todayWeekday - spec.weeklyWeekday + 7) % 7
            return d >= todayIndex - daysSinceDueWeekday ? .health : .manual
        }
        return d == todayIndex ? .health : .manual
    }

    static func saveDemoProfile(into store: TrackerStore, calendar: Calendar) async throws {
        // "since: Jan 2026" — anchored to the demo START day.
        try await store.saveProfile(StoredProfile(
            name: DemoData.profile.name,
            email: DemoData.profile.email,
            since: DomainConstants.demoStart.date(in: calendar)
        ))
    }

    // MARK: - min (2 trackers, few entries)

    public static let minTrackerIDs: [String: UUID] = [
        "min_water": SeedID.uuid(.tracker, ordinal: 0, demoID: "min_water"),
        "min_calm": SeedID.uuid(.tracker, ordinal: 1, demoID: "min_calm"),
    ]

    static func seedMinimal(into store: TrackerStore,
                            today: DayKey,
                            calendar: Calendar) async throws {
        try await store.seedBuiltinTagsIfNeeded()
        try await saveDemoProfile(into: store, calendar: calendar)
        func key(_ daysAgo: Int) -> DayKey { day(today, minus: daysAgo, calendar: calendar) }

        let water = TrackerSpec(
            id: "min_water", name: "Water", emoji: "💧", color: "var(--teal)", hue: 192,
            kind: .number, cadence: .daily, min: 0, max: 12, unit: "glasses",
            desc: "Glasses of water."
        )
        let calm = TrackerSpec(
            id: "min_calm", name: "Calm", emoji: "😌", color: "var(--coral)", hue: 42,
            kind: .scale, cadence: .daily, min: 0, max: 5,
            desc: "How calm did you feel?"
        )
        try await store.createTracker(water, id: minTrackerIDs["min_water"]!)
        try await store.createTracker(calm, id: minTrackerIDs["min_calm"]!)

        let waterID = minTrackerIDs["min_water"]!
        for (daysAgo, glasses) in [(1, 6.0), (2, 5.0), (3, 7.0), (5, 4.0)] {
            try await store.upsertEntry(EntryUpsert(
                trackerID: waterID, day: key(daysAgo), value: .number(glasses)
            ))
        }
        let calmID = minTrackerIDs["min_calm"]!
        try await store.upsertEntry(EntryUpsert(
            trackerID: calmID, day: key(1), value: .number(3),
            note: .set("Quiet evening."), tags: .set(["home"])
        ))
        try await store.upsertEntry(EntryUpsert(
            trackerID: calmID, day: key(4), value: .number(2)
        ))
        // Nothing logged TODAY — Today-tab due states stay exercised.
    }

    // MARK: - stats-edge (synthetic gate boundaries)

    public static let edgeTrackerIDs: [String: UUID] = [
        "edge_steady": SeedID.uuid(.tracker, ordinal: 0, demoID: "edge_steady"),
        "edge_mirror": SeedID.uuid(.tracker, ordinal: 1, demoID: "edge_mirror"),
        "edge_sparse": SeedID.uuid(.tracker, ordinal: 2, demoID: "edge_sparse"),
    ]

    public static let edgeEventID = SeedID.uuid(.event, ordinal: 0, demoID: "edge_event")

    /// Constructions (binary-exact 0.25/0.75 per the float lesson):
    ///  - event at today−21; edge_steady logs 0.25 on the 10 days before and
    ///    0.75 on the 10 days from the event on ⇒ both impact windows pass the
    ///    ≥5 gate with ZERO variance each side ⇒ guardDenom path, conf 99.
    ///  - edge_mirror logs 1−steady on the SAME 20 days ⇒ pearson overlap is
    ///    exactly n = 20 (the inclusive gate boundary) with r = −1 (the
    ///    additive-epsilon t path) ⇒ surfaced connection.
    ///  - "work" tags exactly 9 days ⇒ tagCount 9 < 10, ranker skips the tag.
    ///  - edge_sparse has 4 entries ⇒ below every engine gate.
    static func seedStatsEdge(into store: TrackerStore,
                              today: DayKey,
                              calendar: Calendar) async throws {
        try await store.seedBuiltinTagsIfNeeded()
        try await saveDemoProfile(into: store, calendar: calendar)
        func key(_ daysAgo: Int) -> DayKey { day(today, minus: daysAgo, calendar: calendar) }
        let eventDaysAgo = 21

        let steady = TrackerSpec(
            id: "edge_steady", name: "Edge steady", emoji: "🧪", kind: .number,
            cadence: .daily, min: 0, max: 1, desc: "Zero-variance impact construction."
        )
        let mirror = TrackerSpec(
            id: "edge_mirror", name: "Edge mirror", emoji: "🪞", kind: .number,
            cadence: .daily, min: 0, max: 1, desc: "Pearson n=20 / r=−1 construction."
        )
        let sparse = TrackerSpec(
            id: "edge_sparse", name: "Edge sparse", emoji: "🌵", kind: .scale,
            cadence: .daily, min: 0, max: 5, desc: "Below every gate."
        )
        try await store.createTracker(steady, id: edgeTrackerIDs["edge_steady"]!)
        try await store.createTracker(mirror, id: edgeTrackerIDs["edge_mirror"]!)
        try await store.createTracker(sparse, id: edgeTrackerIDs["edge_sparse"]!)

        try await store.saveEvent(StoredEvent(
            id: edgeEventID, title: "Edge shift", emoji: "🧪",
            day: key(eventDaysAgo), note: "Synthetic gate-boundary event."
        ))

        let steadyID = edgeTrackerIDs["edge_steady"]!
        let mirrorID = edgeTrackerIDs["edge_mirror"]!
        // 10 days before the event (offsets −10…−1) + the 10 days from the
        // event on (offsets 0…9) — 20 entries per tracker, same 20 days.
        for offset in -10...9 {
            let entryDay = key(eventDaysAgo - offset)      // event day + offset
            let steadyValue = offset >= 0 ? 0.75 : 0.25
            // "work" on the 9 pre-event days closest to the event (−9…−1).
            let tagged = (-9...(-1)).contains(offset)
            try await store.upsertEntry(EntryUpsert(
                trackerID: steadyID, day: entryDay, value: .number(steadyValue),
                tags: tagged ? .set(["work"]) : .keep
            ))
            try await store.upsertEntry(EntryUpsert(
                trackerID: mirrorID, day: entryDay, value: .number(1 - steadyValue)
            ))
        }

        let sparseID = edgeTrackerIDs["edge_sparse"]!
        for (daysAgo, value) in [(0, 1.0), (1, 2.0), (2, 3.0), (3, 1.0)] {
            try await store.upsertEntry(EntryUpsert(
                trackerID: sparseID, day: key(daysAgo), value: .number(value)
            ))
        }
    }

    // MARK: - day math helper

    static func day(_ anchor: DayKey, minus n: Int, calendar: Calendar) -> DayKey {
        DayKey(DayMath.date(forDayIndex: -n, since: anchor.date(in: calendar),
                            calendar: calendar),
               calendar: calendar)
    }
}
