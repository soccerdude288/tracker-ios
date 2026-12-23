// StatsFactorsPatterns.swift — the remaining third of the stats engine: tag
// factors (tracker values on tagged vs untagged days) and the two heuristic
// patterns (weekday / recent trend), plus their rankers. Transcribed from
// tools/golden/reference/stats.js lines 100–171.
//
// JS quirks deliberately preserved (golden fixtures pin them):
//  - tagFactor's Welch math is identical to eventImpact's, including the `||
//    1e-9` falsy guards on se and pooledSd. rawWith/rawWithout are PLAIN
//    means of the raw arrays (not avgRaw) — the ≥6/side gate guarantees the
//    arrays are non-empty, so they're never the NaN-of-empty. On a note
//    tracker the raw array holds JS strings and `Σ` string-concats → NaN
//    (mirrored like the avgRawJS; reachable via tagFactorsForTracker, which —
//    unlike computeTagFactors — has NO note skip in the JS).
//  - The `tagCount(tag) < 10` gate lives in the RANKERS (computeTagFactors /
//    tagFactorsForTracker), not in tagFactor itself — a direct tagFactor call
//    on a 9-day tag still returns a full result (golden tag-gates-count9).
//  - weekdayPattern's hi/lo use `reduce` with strict >/<, so the FIRST
//    (lowest-weekday-index) extreme wins ties; spread < 0.13 rejects strictly
//    (exactly 0.13 passes).
//  - trendPattern's windows come from an if / else-if chain:
//    recent = d > totalDays−30, prior = ELSE d > totalDays−60 — i.e. a point
//    at exactly totalDays−30 is PRIOR, at exactly totalDays−60 is in neither.
//  - Sort comparators get the explicit (key desc, generation order asc)
//    tie-break, same rationale as (V8's sort is stable; Swift's isn't).

// ── tag factor — Welch's t over tagged vs untagged days (stats.) ──

/// The tag-factor card payload (field-for-field with the JS result object;
/// `tag`/`t` are flattened to ids).
public struct TagFactor: Sendable {
    public let tagId: String
    public let tId: String
    public let delta: Double         // mW − mO, normalized
    public let tStat: Double         // Welch t
    public let d: Double             // Cohen's d
    public let p: Double             // two-tailed, normal approx
    public let conf: Int             // 0…99
    public let sig: SigLabel
    public let effect: EffectLabel
    public let nW: Int               // logged days WITH the tag
    public let nO: Int               // logged days WITHOUT
    public let rawWith: Double       // plain mean of raw values (NaN for note
    public let rawWithout: Double    // text — JS string concat, see header)
}

/// Number of DAYS whose tag list contains `tagId` (data.js `tagCount`).
/// Used by the rankers' ≥10-tagged-days gate.
public func tagCount(_ snapshot: StatsSnapshot, _ tagId: String) -> Int {
    var n = 0
    for tags in snapshot.dayTags.values where tags.contains(tagId) { n += 1 }
    return n
}

/// `tagFactor(tagId, t)` — split the tracker's logged days by tag membership
/// (missing DAY_TAGS key ⇒ untagged); `< 6` on either side → nil; Welch
/// identical. NOTE: no tagCount gate here — that lives in the rankers.
public func tagFactor(_ snapshot: StatsSnapshot, tagId: String,
                      tracker: StatsTracker) -> TagFactor? {
    var wN: [Double] = []
    var oN: [Double] = []
    // Raw means, JS-style: Σ over an array containing a string concatenates
    // → NaN. Track the sum + whether any logged point lacked a numeric value.
    var wRawSum = 0.0, oRawSum = 0.0
    var wRawNonNumeric = false, oRawNonNumeric = false
    for p in snapshot.series[tracker.id] ?? [] {
        guard p.logged else { continue }                 // JS: if (p.v==null) continue
        let tagged = (snapshot.dayTags[p.d] ?? []).contains(tagId)
        let n = normVal(tracker, p.v) ?? 0               // note text: null → +0 in JS sums
        if tagged {
            wN.append(n)
            if let v = p.v { wRawSum += v } else { wRawNonNumeric = true }
        } else {
            oN.append(n)
            if let v = p.v { oRawSum += v } else { oRawNonNumeric = true }
        }
    }
    if wN.count < StatsConstants.tagMinSamplesPerSide
        || oN.count < StatsConstants.tagMinSamplesPerSide {
        return nil
    }
    let mW = mean(wN)
    let mO = mean(oN)
    let vW = variance(wN, mean: mW)
    let vO = variance(oN, mean: mO)
    let se = guardDenom((vW / Double(wN.count) + vO / Double(oN.count)).squareRoot())
    let tStat = (mW - mO) / se
    let pooled = guardDenom(((vW + vO) / 2).squareRoot())
    let cohenD = (mW - mO) / pooled
    let p = twoTailP(tStat)
    return TagFactor(
        tagId: tagId, tId: tracker.id,
        delta: mW - mO, tStat: tStat, d: cohenD, p: p,
        conf: conf(p), sig: sigLabel(p), effect: effectLabel(cohenD),
        nW: wN.count, nO: oN.count,
        rawWith: wRawNonNumeric ? .nan : wRawSum / Double(wN.count),
        rawWithout: oRawNonNumeric ? .nan : oRawSum / Double(oN.count))
}

/// Auto-surfacing: TAGS in declaration order (skip a tag entirely when it
/// appears on < 10 days), trackers inner (skip type note), keep `conf ≥
/// minConf`, sort |tStat| descending, take `cap`. Tie-break: explicit
/// generation order (tags outer × trackers inner), per rationale.
public func computeTagFactors(_ snapshot: StatsSnapshot, trackers: [StatsTracker],
                              minConf: Int = StatsConstants.tagFactorMinConf,
                              cap: Int = StatsConstants.tagFactorCap) -> [TagFactor] {
    var out: [(order: Int, factor: TagFactor)] = []
    var order = 0
    for tag in snapshot.tags {
        if tagCount(snapshot, tag) < StatsConstants.tagMinTaggedDays { continue }
        for t in trackers {
            order += 1
            if t.type == .note { continue }
            guard let r = tagFactor(snapshot, tagId: tag, tracker: t),
                  r.conf >= minConf else { continue }
            out.append((order, r))
        }
    }
    out.sort { a, b in
        let ka = abs(a.factor.tStat)
        let kb = abs(b.factor.tStat)
        if ka != kb { return ka > kb }
        return a.order < b.order
    }
    return out.prefix(cap).map(\.factor)
}

/// Per-tracker variant (tracker-detail screen): same gates restricted to one
/// tracker, cap 4. NOTE: the JS has no note-type skip here — a note tracker
/// flows into tagFactor and gets the null-coercion degenerates. Unknown
/// tracker id → empty (JS would crash on `SERIES[undefined.id]`; the data
/// layer never passes one).
public func tagFactorsForTracker(_ snapshot: StatsSnapshot, _ trackerId: String,
                                 minConf: Int = StatsConstants.tagFactorMinConf,
                                 cap: Int = StatsConstants.tagFactorPerTrackerCap) -> [TagFactor] {
    guard let t = snapshot.trackers.first(where: { $0.id == trackerId }) else { return [] }
    var out: [(order: Int, factor: TagFactor)] = []
    var order = 0
    for tag in snapshot.tags {
        order += 1
        if tagCount(snapshot, tag) < StatsConstants.tagMinTaggedDays { continue }
        guard let r = tagFactor(snapshot, tagId: tag, tracker: t),
              r.conf >= minConf else { continue }
        out.append((order, r))
    }
    out.sort { a, b in
        let ka = abs(a.factor.tStat)
        let kb = abs(b.factor.tStat)
        if ka != kb { return ka > kb }
        return a.order < b.order
    }
    return out.prefix(cap).map(\.factor)
}

// ── patterns — heuristic gates, no p-value (stats.) ──────────

/// `weekdayPattern(t)` result: hi/lo are weekday indices (0=Sun…6=Sat);
/// `avgs` always has 7 entries, nil where a bucket had < 4 samples.
public struct WeekdayPattern: Sendable {
    public let tId: String
    public let hi: Int
    public let lo: Int
    public let spread: Double
    public let avgs: [Double?]
}

/// `weekdayPattern(t)` — nil for weekly cadence or note type. Buckets keyed
/// by the precomputed `p.dow` (the engine never touches Calendar);
/// per-bucket average requires ≥ 4 samples, ≥ 5 weekdays must qualify,
/// spread < 0.13 rejects (strict — exactly 0.13 passes). hi/lo replicate the
/// JS `reduce` with strict >/<: the FIRST (lowest-index) extreme wins ties.
public func weekdayPattern(_ snapshot: StatsSnapshot, _ tracker: StatsTracker) -> WeekdayPattern? {
    if tracker.cadence == "weekly" || tracker.type == .note { return nil }
    var buckets: [[Double]] = Array(repeating: [], count: 7)
    for p in snapshot.series[tracker.id] ?? [] where p.logged {
        buckets[p.dow].append(normVal(tracker, p.v) ?? 0)
    }
    let avgs: [Double?] = buckets.map {
        $0.count >= StatsConstants.weekdayBucketMinSamples ? mean($0) : nil
    }
    var validCount = 0
    var hi = -1, lo = -1
    var hiV = 0.0, loV = 0.0
    for (i, avg) in avgs.enumerated() {          // ascending i ⇒ first index wins
        guard let v = avg else { continue }
        validCount += 1
        if hi < 0 || v > hiV { hi = i; hiV = v } // strict >: ties keep the earlier
        if lo < 0 || v < loV { lo = i; loV = v } // strict <: likewise
    }
    if validCount < StatsConstants.weekdayMinValidDays { return nil }
    let spread = hiV - loV
    if spread < StatsConstants.weekdaySpreadThreshold { return nil }
    return WeekdayPattern(tId: tracker.id, hi: hi, lo: lo, spread: spread, avgs: avgs)
}

/// `trendPattern(t)` result. rawRecent/rawPrior are avgRaw over the same
/// 30-day windows (optional in type, though the ≥8 gate means the windows
/// always contain logged points here).
public struct TrendPattern: Sendable {
    public let tId: String
    public let delta: Double
    public let rawRecent: Double?
    public let rawPrior: Double?
}

/// `trendPattern(t)` — nil for weekly cadence or note type. Window split is
/// the JS if / else-if chain: recent ⟺ d > totalDays−30 (i.e. the 30 days
/// [totalDays−29, totalDays]); prior ⟺ ELSE d > totalDays−60 (the 30 days
/// [totalDays−59, totalDays−30] — note d == totalDays−30 lands HERE). < 8
/// logged points in either window → nil; |delta| < 0.12 rejects (strict —
/// exactly 0.12 passes).
public func trendPattern(_ snapshot: StatsSnapshot, _ tracker: StatsTracker) -> TrendPattern? {
    if tracker.cadence == "weekly" || tracker.type == .note { return nil }
    let total = snapshot.totalDays
    let w = StatsConstants.trendWindowDays                  // 30
    let series = snapshot.series[tracker.id] ?? []
    var recent: [Double] = []
    var prior: [Double] = []
    for p in series where p.logged {
        let n = normVal(tracker, p.v) ?? 0
        if p.d > total - w {
            recent.append(n)
        } else if p.d > total - 2 * w {                     // ELSE-if: exclusive split
            prior.append(n)
        }
    }
    if recent.count < StatsConstants.trendMinSamplesPerWindow
        || prior.count < StatsConstants.trendMinSamplesPerWindow {
        return nil
    }
    let delta = mean(recent) - mean(prior)
    if abs(delta) < StatsConstants.trendDeltaThreshold { return nil }
    return TrendPattern(
        tId: tracker.id, delta: delta,
        rawRecent: avgRaw(series, d0: total - (w - 1), d1: total),
        rawPrior: avgRaw(series, d0: total - (2 * w - 1), d1: total - w))
}

// ── pattern ranking (stats.) ───────────────────────────────

/// A surfaced pattern card: weekday (score = spread) or trend (score = |Δ|).
public enum Pattern: Sendable {
    case weekday(WeekdayPattern)
    case trend(TrendPattern)

    public var score: Double {
        switch self {
        case .weekday(let w): w.spread
        case .trend(let t): abs(t.delta)
        }
    }

    public var tId: String {
        switch self {
        case .weekday(let w): w.tId
        case .trend(let t): t.tId
        }
    }
}

/// `computePatterns(trackers, cap = 4)` — per tracker in declaration order,
/// append the weekday pattern then the trend pattern (when non-nil), sort
/// score descending with the explicit generation-order tie-break, take `cap`.
public func computePatterns(_ snapshot: StatsSnapshot, trackers: [StatsTracker],
                            cap: Int = StatsConstants.patternCap) -> [Pattern] {
    var out: [(order: Int, pattern: Pattern)] = []
    var order = 0
    for t in trackers {
        if let w = weekdayPattern(snapshot, t) {
            order += 1
            out.append((order, .weekday(w)))
        }
        if let tr = trendPattern(snapshot, t) {
            order += 1
            out.append((order, .trend(tr)))
        }
    }
    out.sort { a, b in
        if a.pattern.score != b.pattern.score { return a.pattern.score > b.pattern.score }
        return a.order < b.order
    }
    return out.prefix(cap).map(\.pattern)
}
