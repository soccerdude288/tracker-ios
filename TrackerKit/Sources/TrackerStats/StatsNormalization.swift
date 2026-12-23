// StatsNormalization.swift — engine-side normalization + raw averaging.
// Both are ported from the prototype.

/// Normalize a raw value to ~0…1 for cross-tracker comparability.
///
/// Mirrors the raw JS formula: NO clamping, NO division guard — `min == max`
/// yields ±Infinity/NaN and a 1-option tracker yields v/0; the data layer
/// forbids constructing those (validation lives outside the engine). Values
/// outside [min, max] normalize outside [0, 1] — allowed.
public func normVal(_ t: StatsTracker, _ v: Double?) -> Double? {
    guard let v else { return nil }
    switch t.type {
    case .scale, .number:
        // JS `(v - t.min) / (t.max - t.min)`; a missing bound is `undefined`
        // and arithmetic on it yields NaN — mirror with .nan fallbacks.
        let lo = t.min ?? .nan
        let hi = t.max ?? .nan
        return (v - lo) / (hi - lo)
    case .yesno:
        return v                                  // already 0 or 1
    case .options:
        // JS `v / (t.options.length - 1)`; a missing count mirrors to NaN
        // (the prototype never constructs one — validation is upstream).
        guard let count = t.optionCount else { return v / .nan }
        return v / Double(count - 1)
    case .note:
        return nil
    }
}

/// Average RAW value over the inclusive day-offset window [d0, d1].
/// Logged points only; empty window → nil.
/// Left-to-right reduce summation, like the JS.
public func avgRaw(_ series: [StatsSeriesPoint], d0: Int, d1: Int) -> Double? {
    var s = 0.0
    var count = 0
    for p in series {
        guard let v = p.v, p.d >= d0, p.d <= d1 else { continue }
        s += v
        count += 1
    }
    return count == 0 ? nil : s / Double(count)
}
