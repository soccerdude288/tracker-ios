// TrendChartSmokeTests.swift — thin construction smoke for the chart
// component + range switcher. All behavior/geometry assertions live in
// TrackerSnapshotTests/ChartModelTests (pure model); these only prove the
// views build their bodies for representative states without crashing.

import SwiftUI
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStats
import TrackerViewState
@testable import Tracker

@Suite("TrendChart + RangeSwitcher construct")
@MainActor
struct TrendChartSmokeTests {

    private let sleep = TrackerSpec(id: "sleep", name: "Sleep", emoji: "🌙",
                                    color: "oklch(0.62 0.11 230)", kind: .number,
                                    cadence: .daily, min: 3, max: 10, unit: "h")
    private let series: [StatsSeriesPoint] = (0...30).map {
        StatsSeriesPoint(d: $0, dow: $0 % 7, v: $0 % 5 == 0 ? nil : Double(4 + $0 % 4))
    }
    private let events = [ChartEvent(id: "ev_jog", day: 12, emoji: "🏃",
                                     title: "Started morning jog")]

    @Test func trendChartConstructs() {
        _ = TrendChartView(tracker: sleep, series: series, events: events,
                           totalDays: 30, rangeDays: ChartRange.sixMonths.days,
                           axid: "detail.chart").body

        // empty series + compare overlay variants
        _ = TrendChartView(tracker: sleep, series: [], events: [],
                           totalDays: 0, rangeDays: ChartRange.oneMonth.days).body
        _ = TrendChartView(tracker: sleep, series: series, events: events,
                           totalDays: 30, rangeDays: ChartRange.all.days,
                           compare: ChartCompare(tracker: sleep, series: series)).body
    }

    @Test func rangeSwitcherConstructs() {
        var selection = ChartRange.default
        #expect(selection == .sixMonths)
        _ = RangeSwitcher(selection: Binding(get: { selection },
                                             set: { selection = $0 })).body
    }
}
