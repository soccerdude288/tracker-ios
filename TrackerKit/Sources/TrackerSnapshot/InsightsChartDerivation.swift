// InsightsChartDerivation.swift — pure selection → chart-card state for the
// Insights screen (prototype Insights screen). Lives in TrackerSnapshot
// because the r badge CALLS the engine's `pearsonPair` itself (the
// golden-tested code path) — the ChartModel placement rationale exactly.
//
// The view model owns selection (selectedID/compareID/range) and re-derives
// this state from the latest InsightsInput on every change; the screen only
// renders it.

import Foundation
import TrackerDomain
import TrackerStats

public enum InsightsChartDerivation {

    /// The live Pearson r badge on the compare chip: present only when the
    /// engine's `pearsonPair` returns a result (≥ 20 overlapping logged
    /// days); tinted teal when r > 0, coral when r < 0.
    public struct RBadge: Sendable, Equatable {
        /// `"r {+|−}{r.toFixed(2)}"` — explicit `+` for positive, U+2212
        /// minus for negative (rendering); pinned display: pearson(sleep,
        /// impat) → "r −0.56".
        public let text: String
        public let isPositive: Bool
        /// Overlapping logged days (pearsonPair n) — ALL days.
        public let n: Int
    }

    /// A set compare tracker: dashed overlay source + chip content.
    public struct CompareState: Sendable, Equatable {
        public let option: InsightsInputBuilder.TrackerOption
        public let rBadge: RBadge?
    }

    /// One derived chart-card state for (selection, compare, range).
    public struct ChartState: Sendable, Equatable {
        /// The selected (main) tracker — selector fallback is the FIRST
        /// chartable tracker.
        public let selected: InsightsInputBuilder.TrackerOption
        /// `"{scaleCaption} · smoothed"`.
        public let caption: String
        /// `"Now {valLabel(latest)}"`, nil when never logged.
        public let nowLabel: String?
        /// Compare overlay + chip; nil when unset, unknown, or equal to the
        /// selected tracker (guard).
        public let compare: CompareState?
        /// Compare-picker rows: chartable trackers minus the selected one.
        public let compareOptions: [InsightsInputBuilder.TrackerOption]
        /// Event legend: exactly the events in the visible range, matching
        /// the chart markers (same startD/endD as trendSeries).
        public let legend: [ChartEvent]
    }

    /// Derive the chart-card state; nil when there is no chartable tracker
    /// (the screen shows its scaffold empty state instead).
    public static func derive(input: InsightsInputBuilder.InsightsInput,
                              selectedID: UUID?,
                              compareID: UUID?,
                              rangeDays: Int) -> ChartState? {
        guard let selected = input.options.first(where: { $0.id == selectedID })
                ?? input.options.first
        else { return nil }

        let compareOption = input.options.first {
            $0.id == compareID && $0.id != selected.id
        }
        let compare = compareOption.map { option in
            CompareState(
                option: option,
                rBadge: pearsonPair(input.stats,                    // ALL days
                                    selected.id.uuidString,
                                    option.id.uuidString)
                    .map { RBadge(text: rBadgeText($0.r),
                                  isPositive: $0.r > 0,
                                  n: $0.n) }
            )
        }

        // Marker-visible window — exactly trendSeries' clamp.
        let startD = max(0, input.totalDays - rangeDays)
        let endD = input.totalDays

        return ChartState(
            selected: selected,
            caption: "\(scaleCaption(selected.spec)) · smoothed",
            nowLabel: selected.latestValue.map {
                "Now \(valLabel(selected.spec, $0))"
            },
            compare: compare,
            compareOptions: input.options.filter { $0.id != selected.id },
            legend: input.chartEvents.filter { $0.day >= startD && $0.day <= endD }
        )
    }

    /// `r {+|−}{toFixed(2)}`. The prototype renders JS `r
    /// {r>0?'+':''}{r.toFixed(2)}`; this port normalizes the
    /// negative sign to U+2212 ("r −0.56") — pinned here, golden-tested
    /// against pearson(sleep, impat) r = −0.560789578494126.
    public static func rBadgeText(_ r: Double) -> String {
        let sign = r > 0 ? "+" : (r < 0 ? "−" : "")
        return "r \(sign)\(String(format: "%.2f", abs(r)))"
    }
}
