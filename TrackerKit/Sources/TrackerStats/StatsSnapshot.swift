// StatsSnapshot.swift — pre-resolved input types for the stats engine. The
// engine never touches Calendar/Date: day offsets (`d`) and weekday indices
// (`dow`, 0=Sun…6=Sat) arrive precomputed by the caller.

/// Tracker kinds as the engine sees them (mirrors data.js `type` strings).
public enum TrackerType: String, Codable, Sendable, Equatable {
    case scale, options, yesno, number, note
}

/// One logged (or skipped) day in a tracker's series.
///
/// Decoding mirrors the prototype's loose value typing: `v` may be a JSON
/// number (numeric kinds), a string (note trackers), or null/absent. String
/// values are non-numeric and decode as `nil` for `v`, but they still set
/// `logged = true` — JS gates on `p.v != null`, which a note STRING passes.
/// (originally assumed note text could be treated like an unlogged day; the
/// golden-mock fixtures disprove that: `eventImpact(ev_jog, mood)` has nB =
/// 12 and rawBefore = NaN, and `pearsonPair(impat, mood)` has n = 34 —
/// string-valued points count toward every n and coerce to 0 in sums.)
public struct StatsSeriesPoint: Codable, Sendable, Equatable {
    public let d: Int
    public let dow: Int
    public let v: Double?
    /// JS `p.v != null` — true when the day was logged at all, including
    /// note trackers whose value is text (then `v == nil`, `logged == true`).
    public let logged: Bool

    public init(d: Int, dow: Int, v: Double?, logged: Bool? = nil) {
        self.d = d
        self.dow = dow
        self.v = v
        self.logged = logged ?? (v != nil)
    }

    enum CodingKeys: String, CodingKey { case d, dow, v }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        d = try c.decode(Int.self, forKey: .d)
        dow = try c.decode(Int.self, forKey: .dow)
        // number → value; string (note text) / null / absent → nil
        v = (try? c.decodeIfPresent(Double.self, forKey: .v)) ?? nil
        if v != nil {
            logged = true
        } else {
            // logged iff the v key is present and not JSON null (note text)
            logged = c.contains(.v) && !((try? c.decodeNil(forKey: .v)) ?? true)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(d, forKey: .d)
        try c.encode(dow, forKey: .dow)
        if v == nil && logged {
            // The note text itself doesn't round-trip (the engine never reads
            // it); an empty string preserves logged-ness through encode/decode.
            try c.encode("", forKey: .v)
        } else {
            try c.encode(v, forKey: .v)
        }
    }
}

/// The slice of a tracker the engine needs.
///
/// Decoding accepts either an explicit `optionCount` or the prototype's
/// `options: [String]` array (in which case `optionCount = options.count`).
public struct StatsTracker: Codable, Sendable, Equatable {
    public let id: String
    public let type: TrackerType
    public let cadence: String       // "daily" | "afternoon" | "weekly" | …
    public let min: Double?          // scale & number
    public let max: Double?
    public let optionCount: Int?     // options

    public init(id: String, type: TrackerType, cadence: String,
                min: Double? = nil, max: Double? = nil, optionCount: Int? = nil) {
        self.id = id
        self.type = type
        self.cadence = cadence
        self.min = min
        self.max = max
        self.optionCount = optionCount
    }

    enum CodingKeys: String, CodingKey { case id, type, cadence, min, max, optionCount, options }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(TrackerType.self, forKey: .type)
        cadence = try c.decode(String.self, forKey: .cadence)
        min = try c.decodeIfPresent(Double.self, forKey: .min)
        max = try c.decodeIfPresent(Double.self, forKey: .max)
        if let explicit = try c.decodeIfPresent(Int.self, forKey: .optionCount) {
            optionCount = explicit
        } else {
            optionCount = try c.decodeIfPresent([String].self, forKey: .options)?.count
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(type, forKey: .type)
        try c.encode(cadence, forKey: .cadence)
        try c.encodeIfPresent(min, forKey: .min)
        try c.encodeIfPresent(max, forKey: .max)
        try c.encodeIfPresent(optionCount, forKey: .optionCount)
    }
}

/// An event, with its date already resolved to a day offset.
public struct StatsEvent: Codable, Sendable, Equatable {
    public let id: String
    public let day: Int

    public init(id: String, day: Int) {
        self.id = id
        self.day = day
    }
}

/// The full engine input: everything `stats.js` reads from module globals
/// (SERIES, DAY_TAGS, TAGS, TOTAL_DAYS), made explicit.
///
/// Decoding accepts `tags` as either an array of tag-id strings or the
/// prototype's array of tag objects (`{id, label, …}` → ids, in order).
public struct StatsSnapshot: Codable, Sendable, Equatable {
    public let totalDays: Int                        // TOTAL_DAYS (today's offset)
    public let trackers: [StatsTracker]
    public let events: [StatsEvent]
    public let series: [String: [StatsSeriesPoint]]  // tracker id → ascending by d, unique d
    public let dayTags: [Int: [String]]              // DAY_TAGS: day → tag ids
    public let tags: [String]                        // TAGS ids, declaration order

    public init(totalDays: Int, trackers: [StatsTracker], events: [StatsEvent],
                series: [String: [StatsSeriesPoint]], dayTags: [Int: [String]], tags: [String]) {
        self.totalDays = totalDays
        self.trackers = trackers
        self.events = events
        self.series = series
        self.dayTags = dayTags
        self.tags = tags
    }

    enum CodingKeys: String, CodingKey { case totalDays, trackers, events, series, dayTags, tags }

    private struct TagRef: Codable { let id: String }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalDays = try c.decode(Int.self, forKey: .totalDays)
        trackers = try c.decode([StatsTracker].self, forKey: .trackers)
        events = try c.decode([StatsEvent].self, forKey: .events)
        series = try c.decode([String: [StatsSeriesPoint]].self, forKey: .series)
        dayTags = try c.decode([Int: [String]].self, forKey: .dayTags)
        if let ids = try? c.decode([String].self, forKey: .tags) {
            tags = ids
        } else {
            tags = try c.decode([TagRef].self, forKey: .tags).map(\.id)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(totalDays, forKey: .totalDays)
        try c.encode(trackers, forKey: .trackers)
        try c.encode(events, forKey: .events)
        try c.encode(series, forKey: .series)
        try c.encode(dayTags, forKey: .dayTags)
        try c.encode(tags, forKey: .tags)
    }
}
