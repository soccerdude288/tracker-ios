// ChartRange.swift — the trend-chart range switcher's pure selection state
// (reused by Insights and anywhere else a TrendChart gets a range control).
// Prototype: `RANGES = [['1M',31],['3M',92],['6M',183],['All',9999]]`.
//
// NOTE the day counts are 31/92/183, NOT 30/90/180, and `All` is the
// prototype's 9999 sentinel rather than `totalDays`: trendSeries clamps `startD
// = max(0, totalDays − days)` to 0 either way, but the SMOOTHING WINDOW is
// computed from the requested rangeDays, so All → win 21 (round(9999/22)
// clamped), not round(totalDays/22).

public enum ChartRange: String, CaseIterable, Sendable, Equatable {
    case oneMonth = "1M"
    case threeMonths = "3M"
    case sixMonths = "6M"
    case all = "All"

    /// Segment label, exactly the prototype strings.
    public var label: String { rawValue }

    /// Day count passed to the chart/engine (`trendSeries(days:)`).
    public var days: Int {
        switch self {
        case .oneMonth: 31
        case .threeMonths: 92
        case .sixMonths: 183
        case .all: 9999          // sentinel — clamped to history by trendSeries
        }
    }

    /// itemId for `insights.range.<1m|3m|6m|all>`.
    public var axidKey: String { rawValue.lowercased() }

    /// Default selection = 6M.
    public static let `default`: ChartRange = .sixMonths
}
