// StatsConstants.swift — the constants table, centralized so
// product/clinical review can tune in one place and golden tests assert
// against the same source the engine reads. These mirror the prototype and
// are tunable defaults, not product law.

public enum StatsConstants {
    // Event impact (Welch's t over before/after windows)
    public static let eventWindow = 42              // W, days each side (6 wk)
    public static let eventLagDefault = 0           // L
    public static let eventLagMax = 84              // pin-UI adjustable range 0…84 d
    public static let eventMinSamplesPerSide = 5    // nB/nA hard gate
    public static let eventImpactMinConf = 80       // auto-surface floor
    public static let eventImpactCap = 6

    // Tracker↔tracker correlation (Pearson r)
    public static let pearsonMinN = 20              // overlapping logged days
    public static let connectionMinAbsR = 0.28      // |r| ≥, inclusive
    public static let connectionMaxP = 0.10         // p <, strict
    public static let connectionCap = 4

    // Tag factors (tagged vs untagged days)
    public static let tagMinTaggedDays = 10         // tagCount < 10 → skip tag
    public static let tagMinSamplesPerSide = 6      // nW/nO hard gate
    public static let tagFactorMinConf = 85
    public static let tagFactorCap = 6
    public static let tagFactorPerTrackerCap = 4

    // Patterns (heuristic, no p-value)
    public static let weekdayBucketMinSamples = 4   // per weekday bucket
    public static let weekdayMinValidDays = 5       // weekdays represented
    public static let weekdaySpreadThreshold = 0.13 // spread <, strict (0.13 passes)
    public static let trendMinSamplesPerWindow = 8  // per 30-day window
    public static let trendWindowDays = 30
    public static let trendDeltaThreshold = 0.12    // |Δ| <, strict (0.12 passes)
    public static let patternCap = 4

    // Smoothing (display only): win = clamp(roundHalfUp(days/22), 3, 21)
    public static let smoothingDivisor = 22.0
    public static let smoothingWindowMin = 3
    public static let smoothingWindowMax = 21

    // Division guards (se, pooled SD, Pearson denominator; the Pearson t uses
    // an ADDITIVE +1e-9 epsilon, not the ||-guard)
    public static let divisionGuard = 1e-9
}
