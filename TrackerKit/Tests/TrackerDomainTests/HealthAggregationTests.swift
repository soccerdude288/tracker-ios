// HealthAggregationTests.swift — the per-metric day-aggregation rules. Each
// metric's rule is pinned against sample buckets — multiple samples on one
// local day must collapse to ONE value per the metric's aggregation — plus
// the auto-tracker defaults, the catalog↔rules co-maintenance, and the
// id-or-name binding resolution.

import Foundation
import Testing
import TrackerDomain

private let day1 = DayKey(year: 2026, month: 6, day: 8)
private let day2 = DayKey(year: 2026, month: 6, day: 9)

private func sample(_ day: DayKey, _ value: Double,
                    hour: Double = 8) -> HealthSample {
    HealthSample(day: day, value: value,
                 endDate: Date(timeIntervalSince1970: 1_780_000_000 + hour * 3600))
}

@Suite struct HealthAggregationTests {

    // ── the six rules, one by one ─────────────────────────

    /// Sleep duration: SUM of the samples bucketed to the local day (h) —
    /// a split night (1.2 h before a wake + 6.5 h after) is one 7.7 h day.
    @Test func sleep_sumsSameDaySamples() {
        let values = HealthAggregator.dailyValues(metricID: "sleep", samples: [
            sample(day1, 1.2, hour: 1), sample(day1, 6.5, hour: 7),
        ])
        #expect(values == [day1: 7.7])
    }

    /// Steps: SUM (intra-day HK step samples accumulate).
    @Test func steps_sumsSameDaySamples() {
        let values = HealthAggregator.dailyValues(metricID: "steps", samples: [
            sample(day1, 4200), sample(day1, 3100), sample(day1, 950),
        ])
        #expect(values == [day1: 8250])
    }

    /// Resting heart rate: daily value — MEAN when HK reports several (bpm).
    @Test func restingHR_meansSameDaySamples() {
        let values = HealthAggregator.dailyValues(metricID: "hr", samples: [
            sample(day1, 60), sample(day1, 63),
        ])
        #expect(values == [day1: 61.5])
    }

    /// Active energy: SUM (kcal).
    @Test func activeEnergy_sumsSameDaySamples() {
        let values = HealthAggregator.dailyValues(metricID: "energy", samples: [
            sample(day1, 320.4), sample(day1, 110.3),
        ])
        #expect(values == [day1: 430.7])
    }

    /// Mindful minutes: SUM (min).
    @Test func mindfulMinutes_sumsSameDaySamples() {
        let values = HealthAggregator.dailyValues(metricID: "mind", samples: [
            sample(day1, 10), sample(day1, 5), sample(day1, 12),
        ])
        #expect(values == [day1: 27])
    }

    /// Weight: LATEST sample of the day wins (kg) — by endDate, not order.
    @Test func weight_takesLatestSampleOfDay() {
        let values = HealthAggregator.dailyValues(metricID: "weight", samples: [
            sample(day1, 71.2, hour: 20),     // evening — latest
            sample(day1, 70.4, hour: 7),      // morning, listed later
        ])
        #expect(values == [day1: 71.2])
    }

    /// Exact endDate tie → the later array element wins (deterministic).
    @Test func weight_exactTie_laterElementWins() {
        let values = HealthAggregator.dailyValues(metricID: "weight", samples: [
            sample(day1, 70.0, hour: 8), sample(day1, 70.6, hour: 8),
        ])
        #expect(values == [day1: 70.6])
    }

    // ── cross-cutting behavior ─────────────────────────────────

    /// Days aggregate independently; days with no samples get NO key
    /// (the engine's no-backfill / "—" path).
    @Test func multipleDays_aggregateIndependently() {
        let values = HealthAggregator.dailyValues(metricID: "steps", samples: [
            sample(day1, 5000), sample(day2, 800), sample(day2, 1200),
        ])
        #expect(values == [day1: 5000, day2: 2000])
        #expect(values[DayKey(year: 2026, month: 6, day: 7)] == nil)
    }

    /// Values are stored 1-decimal (entry storage convention).
    @Test func values_roundToOneDecimal() {
        let values = HealthAggregator.dailyValues(metricID: "sleep", samples: [
            sample(day1, 7.4333),
        ])
        #expect(values == [day1: 7.4])
        let mean = HealthAggregator.dailyValues(metricID: "hr", samples: [
            sample(day1, 60), sample(day1, 60), sample(day1, 61),
        ])
        #expect(mean == [day1: 60.3])
    }

    /// Unknown metric id ⇒ empty — a rule is never guessed.
    @Test func unknownMetric_yieldsEmpty() {
        #expect(HealthAggregator.dailyValues(metricID: "vo2max",
                                             samples: [sample(day1, 42)]).isEmpty)
        #expect(HealthAggregator.dailyValues(metricID: "steps", samples: []).isEmpty)
    }

    // ── table + auto-tracker defaults ─────────────────────

    /// Every catalog metric has a rule and vice versa (co-maintenance).
    @Test func rulesTable_coversExactlyTheCatalog() {
        #expect(Set(HealthMetric.rules.keys) == Set(HealthMetric.catalog.map(\.id)))
    }

    /// The bounds + aggregation per metric, verbatim from the table.
    @Test func rulesTable_matchesQ16() throws {
        let expected: [String: (HealthAggregationRule, Int, Int)] = [
            "sleep": (.sum, 3, 10),
            "steps": (.sum, 0, 20000),
            "hr": (.mean, 40, 100),
            "energy": (.sum, 0, 1500),
            "mind": (.sum, 0, 60),
            "weight": (.latest, 40, 150),
        ]
        for (id, (aggregation, min, max)) in expected {
            let rule = try #require(HealthMetric.rules[id])
            #expect(rule.aggregation == aggregation, "\(id)")
            #expect(rule.min == min, "\(id)")
            #expect(rule.max == max, "\(id)")
        }
    }

    /// The connect-flow auto-tracker: number/daily, catalog name/emoji/unit,
    /// bounds, health-bound to the catalog id, no reminder.
    @Test func autoTrackerSpec_carriesQ16Defaults() {
        let steps = HealthMetric.catalog.first { $0.id == "steps" }!
        let spec = steps.autoTrackerSpec
        #expect(spec.name == "Steps")
        #expect(spec.emoji == "👟")
        #expect(spec.kind == .number)
        #expect(spec.cadence == .daily)
        #expect(spec.min == 0)
        #expect(spec.max == 20000)
        #expect(spec.unit == "steps")
        #expect(spec.health)
        #expect(spec.healthMetric == "steps")
        #expect(spec.reminder == nil)
    }

    // ── binding resolution (id OR display name) ────────────────

    /// The mock Sleep tracker carries the display name "Sleep Analysis"
    /// (prototype form); auto-trackers carry the id.
    @Test func metricResolution_matchesIdAndDisplayName() {
        #expect(HealthMetric.metric(forTrackerField: "Sleep Analysis")?.id == "sleep")
        #expect(HealthMetric.metric(forTrackerField: "sleep")?.id == "sleep")
        #expect(HealthMetric.metric(forTrackerField: "steps")?.id == "steps")
        #expect(HealthMetric.metric(forTrackerField: "Stairs") == nil)
        #expect(HealthMetric.metric(forTrackerField: nil) == nil)
        #expect(HealthMetric.metric(forTrackerField: "") == nil)
    }

    @Test func binds_requiresHealthFlagAndMatchingMetric() {
        let sleep = HealthMetric.catalog[0]
        var spec = TrackerSpec(id: "sleep", name: "Sleep", emoji: "🌙",
                               kind: .number, cadence: .daily, min: 3, max: 10,
                               health: true, healthMetric: "Sleep Analysis")
        #expect(sleep.binds(spec))
        spec.health = false                      // flag off ⇒ no binding
        #expect(!sleep.binds(spec))
        spec.health = true
        spec.healthMetric = nil                  // unbound health tracker
        #expect(!sleep.binds(spec))
    }
}
