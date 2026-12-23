// StatsEngine.swift — the inferential half of the stats engine: event impact
// (Welch's t-test + Cohen's d) and tracker↔tracker correlation (Pearson r),
// plus their auto-surfacing rankers. Transcribed from
// tools/golden/reference/stats.js lines 29–97.
//
// JS quirks deliberately preserved (golden fixtures pin them):
//  - "Logged" means JS `p.v != null` — a note tracker's TEXT value counts as
//    logged; its normVal is null, which coerces to +0 in JS arithmetic. The
//    Swift port mirrors that with `p.logged` + `normVal(...) ?? 0` (the mean
//    of an all-null JS array is 0, so the (x − m) variance terms are 0 too —
//    substituting 0 per element is exactly JS's null→0 coercion).
//  - Window asymmetry in eventImpact: before spans W days `[d−W, d−1]`, after
//    spans W+1 days `[d+lag, d+lag+W]` (both ends inclusive; event day itself
//    lands in the AFTER window when lag = 0). Port as written.
//  - `se` and `pooledSd` use the `|| 1e-9` falsy guard (guardDenom); the
//    Pearson t-statistic instead ADDS 1e-9 inside `(1 − r² + 1e-9)` — an
//    additive epsilon, NOT the falsy guard. Distinct on purpose.
//  - JS `Array.sort` comparators in the spec are not guaranteed stable, but
//    V8's implementation is; therefore require an EXPLICIT deterministic
//    tie-break: primary key descending, then stable by generation order
//    (events-outer × trackers-inner for impacts; (i, j) pair order over the
//    eligible list for connections).

// ── normMap — normalized value-by-day map (stats.) ──────────────

/// One entry of a tracker's normalized day map. `n` is nil exactly where JS
/// stores `null` (note trackers): the day still exists in the map — it counts
/// toward Pearson overlap n — and its value coerces to 0 in sums.
public struct NormMapEntry: Sendable, Equatable {
    public let d: Int
    public let n: Double?

    public init(d: Int, n: Double?) {
        self.d = d
        self.n = n
    }
}

/// `normMap(id)` — `{ d → normVal(t, p.v) }` over logged points, returned in
/// ascending-`d` order (JS objects iterate integer-like keys in ascending
/// numeric order, and downstream float summation order must match). Unknown
/// tracker id → empty map.
public func normMap(_ snapshot: StatsSnapshot, _ trackerId: String) -> [NormMapEntry] {
    guard let t = snapshot.trackers.first(where: { $0.id == trackerId }) else { return [] }
    var out: [NormMapEntry] = []
    for p in snapshot.series[trackerId] ?? [] where p.logged {
        out.append(NormMapEntry(d: p.d, n: normVal(t, p.v)))
    }
    // Series points are ascending/unique by contract; sorting is belt-and-
    // braces so iteration order is ascending-d even for unsorted callers.
    out.sort { $0.d < $1.d }
    return out
}

// ── event impact — Welch's t over before/after windows (stats.) ─

/// The event-impact card payload (field-for-field with the JS result object;
/// `ev`/`t` are flattened to ids).
public struct EventImpact: Sendable {
    public let evId: String
    public let tId: String
    public let delta: Double         // mA − mB, normalized
    public let tStat: Double         // Welch t
    public let d: Double             // Cohen's d
    public let p: Double             // two-tailed, normal approx
    public let conf: Int             // 0…99
    public let sig: SigLabel
    public let effect: EffectLabel
    public let W: Int
    public let lag: Int
    public let nB: Int
    public let nA: Int
    public let rawBefore: Double?    // raw-scale window averages; nil when the
    public let rawAfter: Double?     // window holds no logged points, NaN for
                                     // note text (JS string concat → NaN)
}

/// JS `avgRaw` exactly as the prototype executes it: the filter is `p.v !=
/// null` (note STRINGS pass), and `Σ` over a string is JS string
/// concatenation, so dividing by count yields NaN. The `avgRaw` (numeric
/// series) is unchanged; this variant exists for the note-text path.
private func avgRawJS(_ series: [StatsSeriesPoint], d0: Int, d1: Int) -> Double? {
    var s = 0.0
    var count = 0
    var sawNonNumeric = false
    for p in series where p.logged && p.d >= d0 && p.d <= d1 {
        count += 1
        if let v = p.v { s += v } else { sawNonNumeric = true }
    }
    if count == 0 { return nil }
    return sawNonNumeric ? .nan : s / Double(count)
}

/// `eventImpact(ev, t, W = 42, lag = 0)` — before window `[d−W, d−1]`
/// (W days), after window `[d+lag, d+lag+W]` (W+1 days, inclusive both ends —
/// the asymmetry is intentional-as-written). `< 5` logged points on either
/// side → nil. Zero variance ⇒ guardDenom(se) = 1e-9 ⇒ huge |t|, conf 99.
public func eventImpact(_ snapshot: StatsSnapshot, event: StatsEvent, tracker: StatsTracker,
                        W: Int = StatsConstants.eventWindow,
                        lag: Int = StatsConstants.eventLagDefault) -> EventImpact? {
    let d = event.day
    let series = snapshot.series[tracker.id] ?? []
    var before: [Double] = []
    var after: [Double] = []
    for p in series {
        guard p.logged else { continue }                 // JS: if (p.v==null) continue
        let n = normVal(tracker, p.v) ?? 0               // note text: null → +0 in JS sums
        if p.d >= d - W && p.d < d {
            before.append(n)
        } else if p.d >= d + lag && p.d <= d + lag + W {
            after.append(n)
        }
    }
    if before.count < StatsConstants.eventMinSamplesPerSide
        || after.count < StatsConstants.eventMinSamplesPerSide {
        return nil
    }
    let mB = mean(before)
    let mA = mean(after)
    let vB = variance(before, mean: mB)
    let vA = variance(after, mean: mA)
    let se = guardDenom((vB / Double(before.count) + vA / Double(after.count)).squareRoot())
    let tStat = (mA - mB) / se
    let pooledSd = guardDenom(((vB + vA) / 2).squareRoot())
    let cohenD = (mA - mB) / pooledSd
    let p = twoTailP(tStat)
    return EventImpact(
        evId: event.id, tId: tracker.id,
        delta: mA - mB, tStat: tStat, d: cohenD, p: p,
        conf: conf(p), sig: sigLabel(p), effect: effectLabel(cohenD),
        W: W, lag: lag, nB: before.count, nA: after.count,
        rawBefore: avgRawJS(series, d0: d - W, d1: d - 1),
        rawAfter: avgRawJS(series, d0: d + lag, d1: d + lag + W))
}

/// Auto-surfacing: every event × tracker (note trackers skipped; weekly
/// cadence IS included here, unlike connections), defaults W = 42 / lag = 0,
/// keep `conf ≥ minConf`, sort |tStat| descending, take `cap`.
///
/// Tie-break: JS relies on V8's stable Array.sort; Swift's `sort` is not
/// guaranteed stable, so ordering is made explicit — |tStat| descending,
/// then GENERATION ORDER ascending (events outer × trackers inner), which is
/// exactly what a stable sort over the JS loop produces.
public func computeEventImpacts(_ snapshot: StatsSnapshot,
                                events: [StatsEvent], trackers: [StatsTracker],
                                minConf: Int = StatsConstants.eventImpactMinConf,
                                cap: Int = StatsConstants.eventImpactCap) -> [EventImpact] {
    var out: [(order: Int, impact: EventImpact)] = []
    var order = 0
    for ev in events {
        for t in trackers {
            order += 1
            if t.type == .note { continue }
            guard let r = eventImpact(snapshot, event: ev, tracker: t),
                  r.conf >= minConf else { continue }
            out.append((order, r))
        }
    }
    out.sort { a, b in
        let ka = abs(a.impact.tStat)
        let kb = abs(b.impact.tStat)
        if ka != kb { return ka > kb }
        return a.order < b.order
    }
    return out.prefix(cap).map(\.impact)
}

// ── Pearson r (stats.) ──────────────────────────────────────────

/// `pearsonPair` result (the JS `{r, n, p, conf, sig}` object).
public struct PearsonResult: Sendable, Equatable {
    public let r: Double
    public let n: Int
    public let p: Double
    public let conf: Int
    public let sig: SigLabel
}

/// `pearsonPair(a, b)` — overlap days of the two norm maps in ascending-d
/// order; `n < 20` → nil. Constant series ⇒ sxx·syy = 0 ⇒ guardDenom ⇒ r = 0.
///
/// NOTE the epsilon: `tStat = r·√((n−2)/(1 − r² + 1e-9))` — the 1e-9 is
/// ADDED to the denominator (so r = ±1 gives a huge-but-finite t). This is
/// distinct from the `|| 1e-9` falsy guard used on r's own denominator.
public func pearsonPair(_ snapshot: StatsSnapshot, _ aId: String, _ bId: String) -> PearsonResult? {
    let ma = normMap(snapshot, aId)
    let mbEntries = normMap(snapshot, bId)
    var mb: [Int: Double?] = Dictionary(minimumCapacity: mbEntries.count)
    for e in mbEntries { mb[e.d] = e.n }
    var xs: [Double] = []
    var ys: [Double] = []
    for e in ma {                                    // ascending d (JS key order)
        guard let y = mb[e.d] else { continue }      // day present in both maps
        xs.append(e.n ?? 0)                          // null → +0 coercion (notes)
        ys.append(y ?? 0)
    }
    let n = xs.count
    if n < StatsConstants.pearsonMinN { return nil }
    let mx = mean(xs)
    let my = mean(ys)
    var sxy = 0.0
    var sxx = 0.0
    var syy = 0.0
    for i in 0..<n {
        let dx = xs[i] - mx
        let dy = ys[i] - my
        sxy += dx * dy
        sxx += dx * dx
        syy += dy * dy
    }
    let r = sxy / guardDenom((sxx * syy).squareRoot())
    let tStat = r * ((Double(n) - 2) / (1 - r * r + 1e-9)).squareRoot()
    let p = twoTailP(tStat)
    return PearsonResult(r: r, n: n, p: p, conf: conf(p), sig: sigLabel(p))
}

/// A surfaced connection card (the JS `{kind:'conn', a, b, ...r}` object,
/// with `a`/`b` flattened to ids).
public struct Connection: Sendable, Equatable {
    public let aId: String
    public let bId: String
    public let r: Double
    public let n: Int
    public let p: Double
    public let conf: Int
    public let sig: SigLabel

    public init(aId: String, bId: String, result: PearsonResult) {
        self.aId = aId
        self.bId = bId
        self.r = result.r
        self.n = result.n
        self.p = result.p
        self.conf = result.conf
        self.sig = result.sig
    }
}

/// Auto-surfacing: eligibility is STRICTER than event impacts — `type !=
/// note AND cadence != weekly`. Unordered pairs (i < j) over the eligible
/// list in declaration order; keep `|r| ≥ 0.28 && p < 0.1` (inclusive /
/// strict); sort |r| descending with the explicit generation-order
/// tie-break (pair (i, j) enumeration order); take `cap`.
public func computeConnections(_ snapshot: StatsSnapshot, trackers: [StatsTracker],
                               cap: Int = StatsConstants.connectionCap) -> [Connection] {
    let elig = trackers.filter { $0.type != .note && $0.cadence != "weekly" }
    var out: [(order: Int, conn: Connection)] = []
    var order = 0
    for i in 0..<elig.count {
        for j in (i + 1)..<elig.count {
            order += 1
            guard let r = pearsonPair(snapshot, elig[i].id, elig[j].id),
                  abs(r.r) >= StatsConstants.connectionMinAbsR,
                  r.p < StatsConstants.connectionMaxP else { continue }
            out.append((order, Connection(aId: elig[i].id, bId: elig[j].id, result: r)))
        }
    }
    out.sort { a, b in
        let ka = abs(a.conn.r)
        let kb = abs(b.conn.r)
        if ka != kb { return ka > kb }
        return a.order < b.order
    }
    return out.prefix(cap).map(\.conn)
}

/// Manual pin — same computation, NO |r|/p thresholds; nil only via the n ≥
/// 20 gate ("not enough data yet").
public func connectionFor(_ snapshot: StatsSnapshot, _ aId: String, _ bId: String) -> Connection? {
    guard let r = pearsonPair(snapshot, aId, bId) else { return nil }
    return Connection(aId: aId, bId: bId, result: r)
}
