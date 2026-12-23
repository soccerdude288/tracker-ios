// DemoSeries.swift — faithful Swift port of the prototype's deterministic
// demo-data generators buildSeries() (seed 99) and buildDayTags() (seed 7).
// Source of truth: tools/golden/reference/data.js. Output must match
// snapshot-mock.json EXACTLY — every point's d / dow / v, doubles compared
// with `==` (bit-identical). The RNG draw order within each day is
// load-bearing: impat (2 draws) → thirst (2 draws) → sleep (1) → head (1) →
// mood (1 + conditional 1) → prod (1, Sundays only). Every draw is consumed
// even when the outcome is null.

import Foundation
import TrackerDomain

/// One generated series point: day index, weekday (Sun=0…Sat=6, JS
/// `Date.getDay()` convention), and the value (`nil` = missed day).
public struct SeriesPoint: Sendable, Hashable {
    public var d: Int
    public var dow: Int
    public var v: EntryValue?

    public init(d: Int, dow: Int, v: EntryValue?) {
        self.d = d
        self.dow = dow
        self.v = v
    }
}

/// The full demo dataset — series + dayTags + catalog — for golden tests and
/// scenario seeding.
public struct DemoSnapshot: Sendable {
    public var totalDays: Int
    public var trackers: [TrackerSpec]
    public var events: [DemoEvent]
    public var profile: DemoProfile
    public var series: [String: [SeriesPoint]]
    /// DAY_TAGS as an ordered per-day array, index = day 0…totalDays.
    public var dayTags: [[String]]
    public var todayLog: [String: EntryValue]
}

public enum DemoData {
    /// Demo TODAY's day index: d ∈ 0…154 (START Tue 2026-01-06, TODAY 2026-06-09).
    public static let totalDays = DomainConstants.demoTotalDays

    /// Weekday of demo day `d` with JS `Date.getDay()` semantics (Sun=0).
    /// START (2026-01-06) is a Tuesday → dow = (2 + d) % 7. Matches the
    /// snapshot's per-point `dow` (captured from JS dates under TZ=UTC) and
    /// `DayMath.weekday0` over Calendar-derived dates — pinned by tests.
    public static func dow(ofDay d: Int) -> Int { (2 + d) % 7 }

    /// JS `Math.round`: half-up toward +Infinity for .5
    /// (Math.round(-0.5) → -0 → 0; Math.round(0.5) → 1).
    @inline(__always)
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// JS `+(x).toFixed(1)`: format to 1 decimal, parse back. The C library's
    /// "%.1f" correctly rounds the true binary value, matching the toFixed
    /// spec algorithm for every value this generator produces (exact decimal
    /// ties n.x5 are unrepresentable in binary, so the toFixed "pick the
    /// larger n" tie rule never fires). Verified bit-identical against the
    /// snapshot by the golden test.
    @inline(__always)
    static func toFixed1(_ x: Double) -> Double {
        Double(String(format: "%.1f", x))!
    }

    /// The fixed 6-note pool for mood (verbatim, incl. the U+2019 apostrophe).
    static let moodNotes = [
        "Steady day.",
        "Felt foggy.",
        "Good energy.",
        "Snappy with people.",
        "Calm evening.",
        "Wired, couldn\u{2019}t wind down.",
    ]

    /// Port of data.js `buildSeries()` — seed 99, regime shifts baked in at
    /// jogDay=56 / projDay=95 / cafDay=132 (the EVENTS day offsets).
    public static func buildSeries() -> [String: [SeriesPoint]] {
        var rnd = Mulberry32(seed: 99)
        let jogDay = events[1].day     // 56  — thirst + impatience jump after
        let projDay = events[2].day    // 95  — sleep drops, impatience up
        let cafDay = events[3].day     // 132 — sleep recovers, headaches drop

        var series: [String: [SeriesPoint]] = [:]
        for t in trackers { series[t.id] = [] }

        for d in 0...totalDays {
            let dow = dow(ofDay: d)
            let wob = sin(Double(d) / 9.0) * 0.5           // gentle wobble

            // Impatience 0..5 — draws: value, then null-check (both always consumed).
            do {
                var base = 1.7 + wob * 0.6
                base += (dow >= 1 && dow <= 5) ? 0.55 : -0.35   // weekday tension
                if d >= projDay { base += 1.3 }
                if d >= cafDay { base -= 0.5 }
                var v: Double? = jsRound(max(0, min(5, base + (rnd.next() - 0.5) * 1.8)))
                if rnd.next() > 0.86 { v = nil }                // some missed days
                series["impat"]!.append(SeriesPoint(d: d, dow: dow, v: v.map(EntryValue.number)))
            }
            // Thirst None/Light/Heavy (0,1,2) — draws: value, then null-check.
            do {
                var base = d < jogDay ? 0.35 : 1.45
                base += wob * 0.3
                var idx: Double? = jsRound(max(0, min(2, base + (rnd.next() - 0.5) * 1.2)))
                if rnd.next() > 0.9 { idx = nil }
                series["thirst"]!.append(SeriesPoint(d: d, dow: dow, v: idx.map(EntryValue.number)))
            }
            // Sleep hours — 1 draw; +(x).toFixed(1) THEN clamp 3.5…9.5.
            do {
                var base = 7.2 + sin(Double(d) / 6.0) * 0.5
                if dow == 6 || dow == 0 { base += 0.8 }         // weekend lie-ins
                if d >= projDay { base -= 1.4 }
                if d >= cafDay { base += 1.1 }
                var v = toFixed1(base + (rnd.next() - 0.5) * 1.1)
                v = max(3.5, min(9.5, v))
                series["sleep"]!.append(SeriesPoint(d: d, dow: dow, v: .number(v)))
            }
            // Headache yes/no (1/0) — 1 draw.
            do {
                var p = 0.16
                if d >= projDay { p = 0.42 }
                if d >= cafDay { p = 0.12 }
                let v: Double = rnd.next() < p ? 1 : 0
                series["head"]!.append(SeriesPoint(d: d, dow: dow, v: .number(v)))
            }
            // Mood note (sparse text) — 1 draw; second draw ONLY when emitting.
            do {
                var v: String?
                if rnd.next() > 0.7 {
                    v = moodNotes[Int((rnd.next() * Double(moodNotes.count)).rounded(.down))]
                }
                series["mood"]!.append(SeriesPoint(d: d, dow: dow, v: v.map(EntryValue.text)))
            }
            // Productivity is weekly — 1 draw, Sundays ONLY (no draw otherwise).
            if dow == 0 {
                var base = 1.4 + wob * 0.5
                if d >= projDay { base += 0.4 }                 // busier = more "productive"
                if d >= jogDay && d < projDay { base -= 0.3 }
                let v = jsRound(max(0, min(2, base + (rnd.next() - 0.5) * 1.4)))
                series["prod"]!.append(SeriesPoint(d: d, dow: dow, v: .number(v)))
            }
        }
        return series
    }

    /// Port of data.js `buildDayTags()` — seed 7. Reads the ALREADY-BUILT
    /// sleep/impat series. The `add(id, prob)` closure draws rnd() on EVERY
    /// call; `poorsleep` (sleep < 6.3) and Sunday `exercise` (d >= socDay)
    /// push WITHOUT a draw. Output dedupes preserving insertion order (JS
    /// `[...new Set(tags)]`).
    public static func buildDayTags(series: [String: [SeriesPoint]]) -> [[String]] {
        var rnd = Mulberry32(seed: 7)
        let socDay = events[0].day     // 12
        let projDay = events[2].day    // 95
        let cafDay = events[3].day     // 132

        var impat: [Int: Double] = [:]
        var sleep: [Int: Double] = [:]
        for p in series["impat"] ?? [] { impat[p.d] = p.v?.numberValue }
        for p in series["sleep"] ?? [] { sleep[p.d] = p.v?.numberValue }

        var map: [[String]] = []
        map.reserveCapacity(totalDays + 1)
        for d in 0...totalDays {
            let dow = dow(ofDay: d)
            let weekday = dow >= 1 && dow <= 5
            var tags: [String] = []
            func add(_ id: String, _ prob: Double) {
                if rnd.next() < prob { tags.append(id) }
            }
            if weekday { add("work", d >= projDay ? 0.9 : 0.7) }
            if weekday && d >= projDay { add("stressed", 0.6) }
            let sl = sleep[d]
            if let sl {
                if sl < 6.3 { tags.append("poorsleep") }        // deterministic, no draw
                else if sl < 6.9 { add("tired", 0.55) }
            }
            let ir = impat[d]
            if let ir, ir >= 3 {
                add("stressed", 0.5)
                add("sad", 0.4)
            }
            if let ir, ir <= 1, let sl, sl >= 7.5 { add("happy", 0.55) }
            if !weekday {
                add("social", 0.5)
                add("alcohol", 0.3)
                add("outdoors", 0.4)
            }
            if dow == 0 && d >= socDay { tags.append("exercise") }  // deterministic, no draw
            else { add("exercise", 0.2) }
            add("caffeine", d < cafDay ? 0.7 : 0.12)
            // [...new Set(tags)] — dedupe, insertion order preserved.
            var seen = Set<String>()
            map.append(tags.filter { seen.insert($0).inserted })
        }
        return map
    }

    /// SERIES — built once (seed 99), shared.
    public static let series: [String: [SeriesPoint]] = buildSeries()

    /// DAY_TAGS — built once (seed 7) from the shared series, ordered per day.
    public static let dayTags: [[String]] = buildDayTags(series: series)

    /// The complete demo dataset (scenario seeding entry point).
    public static let snapshot = DemoSnapshot(
        totalDays: totalDays,
        trackers: trackers,
        events: events,
        profile: profile,
        series: series,
        dayTags: dayTags,
        todayLog: todayLog
    )
}
