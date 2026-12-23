// ConstantsCatalogTests.swift — DomainConstants pins, HEALTH_METRICS
// catalog, cadence reminder defaults.

import Testing
@testable import TrackerDomain

@Suite("constants & catalogs")
struct ConstantsCatalogTests {

    @Test func test_section9_constantsPinned() {
        #expect(DomainConstants.prototypeDayMS == 86_400_000)
        #expect(DomainConstants.demoStart == DayKey(year: 2026, month: 1, day: 6))
        #expect(DomainConstants.demoToday == DayKey(year: 2026, month: 6, day: 9))
        #expect(DomainConstants.demoTotalDays == 154)
        #expect(DomainConstants.weeklyDefaultWeekday == 0)
        #expect(DomainConstants.eventImpactWindowDays == 42)
        #expect(DomainConstants.eventImpactLagDefault == 0)
        #expect(DomainConstants.eventImpactLagRange == 0...84)
        #expect(DomainConstants.minSamplesPerSideEvents == 5)
        #expect(DomainConstants.minSamplesPerSideTags == 6)
        #expect(DomainConstants.tagFactorTotalGate == 10)
        #expect(DomainConstants.tagFactorConfidenceGate == 85)
        #expect(DomainConstants.pearsonMinN == 20)
        #expect(DomainConstants.connectionMinAbsR == 0.28)
        #expect(DomainConstants.connectionMaxP == 0.10)
        #expect(DomainConstants.weekdayPatternMinSpread == 0.13)
        #expect(DomainConstants.trendPatternMinDelta == 0.12)
        #expect(DomainConstants.autoSurfaceConfidenceFloor == 80)
        #expect(DomainConstants.promoteTagThreshold == 18)
        #expect(DomainConstants.promoteTagCap == 3)
        #expect(DomainConstants.recentEntriesShown == 10)
        #expect(DomainConstants.detailTrendRangeDays == 183)
        #expect(DomainConstants.confidenceLabelStrongP == 0.01)
        #expect(DomainConstants.confidenceLabelLikelyP == 0.05)
        #expect(DomainConstants.confidenceLabelPossibleP == 0.10)
        #expect(DomainConstants.effectLargeD == 0.8)
        #expect(DomainConstants.effectMediumD == 0.5)
        #expect(DomainConstants.effectSmallD == 0.2)
        #expect(DomainConstants.emailRegexPattern == #"\S+@\S+\.\S+"#)
    }

    @Test func test_smoothingWindow_clampRoundDiv22() {
        // clamp(round(rangeDays/22), 3, 21).
        #expect(DomainConstants.smoothingWindow(rangeDays: 31) == 3)    // round(1.4)=1 → clamp 3
        #expect(DomainConstants.smoothingWindow(rangeDays: 92) == 4)    // round(4.18)=4
        #expect(DomainConstants.smoothingWindow(rangeDays: 183) == 8)   // round(8.3)=8
        #expect(DomainConstants.smoothingWindow(rangeDays: 462) == 21)  // round(21)=21
        #expect(DomainConstants.smoothingWindow(rangeDays: 10_000) == 21)
    }

    @Test func test_reminderDefaults_byCadence() {
        // morning 08:00 / weekly 18:00 / all others 21:00.
        #expect(Cadence.morning.defaultReminderTime == "08:00")
        #expect(Cadence.weekly.defaultReminderTime == "18:00")
        #expect(Cadence.daily.defaultReminderTime == "21:00")
        #expect(Cadence.afternoon.defaultReminderTime == "21:00")
        #expect(Cadence.evening.defaultReminderTime == "21:00")
        #expect(Cadence.anytime.defaultReminderTime == "21:00")
        #expect(DomainConstants.reminderFallbackTime == "21:00")
    }

    @Test func test_healthMetricsCatalogMatchesSnapshot() {
        let snap = Fixtures.snapshot.healthMetrics
        #expect(HealthMetric.catalog.count == 6)
        #expect(snap.count == 6)
        for (m, s) in zip(HealthMetric.catalog, snap) {
            #expect(m.id == s.id)
            #expect(m.name == s.name)
            #expect(m.emoji == s.emoji)
            #expect(m.unit == s.unit)
            #expect(m.connectedByDefault == s.connected)  // demo: only Sleep Analysis
        }
        #expect(HealthMetric.catalog.filter(\.connectedByDefault).map(\.id) == ["sleep"])
    }

    @Test func test_cadencePrototypeStringMapping() {
        // Canonical 'anytime': prototype 'whenever' maps onto it.
        #expect(Cadence(prototypeString: "whenever") == .anytime)
        #expect(Cadence(prototypeString: "anytime") == .anytime)
        #expect(Cadence(prototypeString: "daily") == .daily)
        #expect(Cadence(prototypeString: "weekly") == .weekly)
        #expect(Cadence(prototypeString: "bogus") == nil)
        #expect(Cadence.anytime.cue == "Anytime")
    }
}
