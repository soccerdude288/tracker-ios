// StatsSmoothing.swift — trend-chart smoothing (display only, no inference).
// Ported from the prototype so charts are golden-testable.

/// A normalized chart point: day offset + normalized value.
public struct NormPoint: Codable, Sendable, Equatable {
    public let d: Int
    public let n: Double

    public init(d: Int, n: Double) {
        self.d = d
        self.n = n
    }
}

/// Smoothing window in DAYS for a displayed range: `clamp(roundHalfUp(rangeDays /
/// 22), 3, 21)` (JS `Math.max(3, Math.min(21,
/// Math.round(days/22)))`; e.g. 77 → round(3.5) = 4).
public func smoothingWindow(rangeDays: Int) -> Int {
    let r = jsRoundHalfUp(Double(rangeDays) / StatsConstants.smoothingDivisor)
    return Int(max(Double(StatsConstants.smoothingWindowMin),
                   min(Double(StatsConstants.smoothingWindowMax), r)))
}

/// Centered moving average over LOGGED points within ±window DAYS (not
/// samples); per-point rescan exactly like the JS: for each
/// point p, average the n-values of every q with |q.d − p.d| ≤ window
/// (left-to-right summation in input order). A point is always within its own
/// window → count ≥ 1, never divides by zero. Output has the same length and
/// order as the input; gaps make the sample count vary.
public func smoothed(_ pts: [NormPoint], window: Int) -> [NormPoint] {
    pts.map { p in
        var s = 0.0
        var c = 0.0
        for q in pts where abs(q.d - p.d) <= window {
            s += q.n
            c += 1
        }
        return NormPoint(d: p.d, n: s / c)
    }
}

/// The raw + smoothed series pair the trend chart draws (the JS `seriesFor`
/// closure inside TrendChart).
public struct TrendSeries: Sendable, Equatable {
    public let startD: Int
    public let endD: Int
    public let window: Int
    public let raw: [NormPoint]      // logged points in range, normalized
    public let sm: [NormPoint]       // centered MA of `raw` with `window`
}

/// `seriesFor`-equivalent over a trailing range of `days`:
/// `endD = totalDays`, `startD = max(0, totalDays − days)`,
/// `raw` = logged points with startD ≤ d ≤ endD mapped through `normVal`,
/// `sm` = `smoothed(raw, smoothingWindow(days))`.
///
/// (For a note tracker `normVal` is nil — JS would carry `n: null` into the
/// sums where `null` coerces to 0; charts never plot notes, so the Swift port
/// simply drops nil normVals, yielding an empty series.)
public func trendSeries(tracker: StatsTracker, series: [StatsSeriesPoint],
                        totalDays: Int, days: Int) -> TrendSeries {
    let endD = totalDays
    let startD = max(0, endD - days)
    let win = smoothingWindow(rangeDays: days)
    var raw: [NormPoint] = []
    for p in series {
        guard p.v != nil, p.d >= startD, p.d <= endD, let n = normVal(tracker, p.v) else { continue }
        raw.append(NormPoint(d: p.d, n: n))
    }
    return TrendSeries(startD: startD, endD: endD, window: win,
                       raw: raw, sm: smoothed(raw, window: win))
}
