// HealthAggregation.swift — per-metric local-day aggregation + auto-tracker
// defaults, pinned by unit tests:
//
//   | metric | day aggregation                          | unit  | bounds   |
//   |--------|------------------------------------------|-------|----------|
//   | sleep  | sum of samples overlapping the local day | h     | 3–10     |
//   | steps  | sum                                      | steps | 0–20000  |
//   | hr     | daily value (mean if multiple)           | bpm   | 40–100   |
//   | energy | sum                                      | kcal  | 0–1500   |
//   | mind   | sum                                      | min   | 0–60     |
//   | weight | latest sample of the day                 | kg    | 40–150   |
//
// Day-splitting (a sleep interval crossing midnight) is the PROVIDER's job:
// it maps raw HK samples to `HealthSample` rows already bucketed to a local
// day (one row per overlapped day, carrying that day's portion). This module
// then applies the pure per-day rule, so fake and live providers share the
// exact same application.

import Foundation

/// How a metric's same-day samples collapse to the day's single value.
public enum HealthAggregationRule: String, Sendable, Hashable, Codable {
    case sum
    case mean
    case latest
}

/// One metric's row: aggregation rule + auto-tracker bounds.
public struct HealthMetricRule: Sendable, Hashable {
    public let aggregation: HealthAggregationRule
    /// Auto-tracker bounds (TrackerSpec min/max for the bound tracker).
    public let min: Int
    public let max: Int

    public init(aggregation: HealthAggregationRule, min: Int, max: Int) {
        self.aggregation = aggregation
        self.min = min
        self.max = max
    }
}

/// One provider-mapped sample: already bucketed to its local day, value in
/// the metric's catalog unit. `endDate` orders same-day samples (the
/// `latest` rule); ties keep the later array element.
public struct HealthSample: Sendable, Hashable {
    public var day: DayKey
    public var value: Double
    public var endDate: Date

    public init(day: DayKey, value: Double, endDate: Date) {
        self.day = day
        self.value = value
        self.endDate = endDate
    }
}

/// The pure application: samples → one value per local day.
public enum HealthAggregator {
    /// Values are rounded to 1 decimal (entry storage convention, — the
    /// prototype stores 1-decimal floats).
    public static func dailyValues(
        rule: HealthAggregationRule, samples: [HealthSample]
    ) -> [DayKey: Double] {
        var byDay: [DayKey: [HealthSample]] = [:]
        for sample in samples {
            byDay[sample.day, default: []].append(sample)
        }
        var result: [DayKey: Double] = [:]
        for (day, group) in byDay {
            let value: Double
            switch rule {
            case .sum:
                value = group.reduce(0) { $0 + $1.value }
            case .mean:
                value = group.reduce(0) { $0 + $1.value } / Double(group.count)
            case .latest:
                // Later array position wins an exact endDate tie.
                var latest = group[0]
                for sample in group.dropFirst() where sample.endDate >= latest.endDate {
                    latest = sample
                }
                value = latest.value
            }
            result[day] = (value * 10).rounded() / 10
        }
        return result
    }

    /// Catalog-id convenience (unknown metric ⇒ empty — never guess a rule).
    public static func dailyValues(
        metricID: String, samples: [HealthSample]
    ) -> [DayKey: Double] {
        guard let rule = HealthMetric.rules[metricID]?.aggregation else { return [:] }
        return dailyValues(rule: rule, samples: samples)
    }
}

public extension HealthMetric {
    /// The table, keyed by catalog id.
    static let rules: [String: HealthMetricRule] = [
        "sleep": HealthMetricRule(aggregation: .sum, min: 3, max: 10),
        "steps": HealthMetricRule(aggregation: .sum, min: 0, max: 20000),
        "hr": HealthMetricRule(aggregation: .mean, min: 40, max: 100),
        "energy": HealthMetricRule(aggregation: .sum, min: 0, max: 1500),
        "mind": HealthMetricRule(aggregation: .sum, min: 0, max: 60),
        "weight": HealthMetricRule(aggregation: .latest, min: 40, max: 150),
    ]

    /// This metric's row (the catalog and the table are co-maintained).
    var rule: HealthMetricRule { Self.rules[id]! }

    /// Resolve a tracker's `healthMetric` field to its catalog metric.
    /// Matches by catalog id ("sleep") OR display name ("Sleep Analysis") —
    /// the field could be an enum, but the prototype stores the
    /// display-name string (the mock Sleep tracker carries "Sleep
    /// Analysis"); both must bind.
    static func metric(forTrackerField field: String?) -> HealthMetric? {
        guard let field, !field.isEmpty else { return nil }
        return catalog.first { $0.id == field || $0.name == field }
    }

    /// True when a tracker spec is health-bound to THIS metric.
    func binds(_ spec: TrackerSpec) -> Bool {
        spec.health && Self.metric(forTrackerField: spec.healthMetric)?.id == id
    }

    /// The auto-tracker created when this metric is connected in Settings →
    /// Apple Health and no active tracker binds it yet (defaults): number
    /// kind, daily, catalog name/emoji/unit, table bounds, health-bound
    /// (never due, read-only), no reminder.
    var autoTrackerSpec: TrackerSpec {
        TrackerSpec(
            id: "hk_\(id)",
            name: name,
            emoji: emoji,
            color: Self.autoTrackerColors[id]?.css ?? "var(--teal)",
            hue: Self.autoTrackerColors[id]?.hue,
            kind: .number,
            cadence: .daily,
            min: rule.min,
            max: rule.max,
            unit: unit,
            health: true,
            healthMetric: id,
            desc: "Synced automatically from Apple Health."
        )
    }

    /// Create-flow palette assignments (swatches; sleep keeps the demo
    /// tracker's violet so a re-created binding looks identical).
    private static let autoTrackerColors: [String: (css: String, hue: Int)] = [
        "sleep": ("oklch(0.55 0.10 285)", 285),
        "steps": ("oklch(0.60 0.10 155)", 155),
        "hr": ("var(--coral)", 42),
        "energy": ("oklch(0.64 0.12 95)", 95),
        "mind": ("var(--teal)", 192),
        "weight": ("oklch(0.62 0.11 230)", 230),
    ]
}
