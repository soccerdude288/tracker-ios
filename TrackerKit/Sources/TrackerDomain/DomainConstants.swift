// DomainConstants.swift — tunable defaults, centralized so tests pin them.
// Treat as defaults, not product law.

public enum DomainConstants {
    // ── time model (fixtures; production uses Calendar day math) ──
    /// Prototype day length in ms (NEVER use for production day math).
    public static let prototypeDayMS = 86_400_000
    /// Demo fixture anchors (Y, M, D): START 2026-01-06, TODAY 2026-06-09.
    public static let demoStart = DayKey(year: 2026, month: 1, day: 6)
    public static let demoToday = DayKey(year: 2026, month: 6, day: 9)
    /// Demo TODAY's day index (155 days of history, d ∈ 0…154).
    public static let demoTotalDays = 154

    // ── cadence / reminders ──
    /// Weekly trackers default due weekday: Sunday = 0.
    public static let weeklyDefaultWeekday = 0
    /// Default reminder times by cadence (also see Cadence.defaultReminderTime).
    public static let morningReminderTime = "08:00"
    public static let weeklyReminderTime = "18:00"
    public static let defaultReminderTime = "21:00"
    /// remLabel display fallback when a reminder has no time.
    public static let reminderFallbackTime = "21:00"

    // ── stats gates (consumed by TrackerStats; pinned here) ──
    /// Event impact window W (days, 6 weeks) default.
    public static let eventImpactWindowDays = 42
    /// Event impact lag default + user-adjustable range (days).
    public static let eventImpactLagDefault = 0
    public static let eventImpactLagRange = 0...84
    /// Min samples per side: 5 for events, 6 for tags.
    public static let minSamplesPerSideEvents = 5
    public static let minSamplesPerSideTags = 6
    /// Tag factor gates: ≥ 10 tagged days total; confidence ≥ 85%.
    public static let tagFactorTotalGate = 10
    public static let tagFactorConfidenceGate = 85
    /// Pearson minimum overlapping days.
    public static let pearsonMinN = 20
    /// Connection surfacing: |r| ≥ 0.28 and p < 0.10.
    public static let connectionMinAbsR = 0.28
    public static let connectionMaxP = 0.10
    /// Weekday-pattern spread gate (normalized).
    public static let weekdayPatternMinSpread = 0.13
    /// Recent-trend delta gate (last 30 d vs prior 30 d).
    public static let trendPatternMinDelta = 0.12
    /// Auto-surface confidence floor (all auto cards; detail "Links" minConf).
    public static let autoSurfaceConfidenceFloor = 80

    // ── display ──
    /// Chart smoothing window: clamp(round(rangeDays/22), 3, 21) days.
    public static func smoothingWindow(rangeDays: Int) -> Int {
        Swift.min(21, Swift.max(3, Int((Double(rangeDays) / 22.0).rounded())))
    }
    /// Promote-tag (suggested-to-track) gates: ≥ 18 tagged days, top 3.
    public static let promoteTagThreshold = 18
    public static let promoteTagCap = 3
    /// Recent entries shown in tracker detail.
    public static let recentEntriesShown = 10
    /// Tracker-detail trend chart range (days).
    public static let detailTrendRangeDays = 183
    /// Confidence labels: p<0.01 Strong · <0.05 Likely · <0.10 Possible · else Weak.
    public static let confidenceLabelStrongP = 0.01
    public static let confidenceLabelLikelyP = 0.05
    public static let confidenceLabelPossibleP = 0.10
    /// Effect size (Cohen's d): ≥0.8 large · ≥0.5 medium · ≥0.2 small.
    public static let effectLargeD = 0.8
    public static let effectMediumD = 0.5
    public static let effectSmallD = 0.2

    // ── validation ──
    /// Sign-up / recovery email regex (UNANCHORED — faithful prototype port).
    public static let emailRegexPattern = #"\S+@\S+\.\S+"#
}
