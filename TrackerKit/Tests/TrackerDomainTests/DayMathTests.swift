// DayMathTests.swift — Calendar-based day bucketing incl. The DST divergence
// test and the demo time-model anchors.

import Foundation
import Testing
@testable import TrackerDomain

@Suite("day math & DayKey")
struct DayMathTests {
    let la = calendar("America/Los_Angeles")
    let utc = calendar("UTC")

    func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0, in cal: Calendar) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    @Test func test_dayIndexAcrossSpringForwardDST() {
        // US DST starts 2026-03-08 (America/Los_Angeles): Mar 8 is a 23-hour day.
        // Millisecond arithmetic (round((b−a)/86400000)) drifts; Calendar must not.
        let epoch = date(2026, 1, 6, in: la)
        let mar7 = DayMath.dayIndex(of: date(2026, 3, 7, in: la), since: epoch, calendar: la)
        let mar8 = DayMath.dayIndex(of: date(2026, 3, 8, in: la), since: epoch, calendar: la)
        let mar9 = DayMath.dayIndex(of: date(2026, 3, 9, in: la), since: epoch, calendar: la)
        #expect(mar8 == mar7 + 1)
        #expect(mar9 == mar8 + 1)
        // Same bucket regardless of time-of-day, including the post-jump hours.
        #expect(DayMath.dayIndex(of: date(2026, 3, 8, hour: 23, in: la), since: epoch, calendar: la) == mar8)
    }

    @Test func test_dayIndexAcrossFallBackDST() {
        // US DST ends 2026-11-01: a 25-hour day.
        let epoch = date(2026, 10, 30, in: la)
        let nov1 = DayMath.dayIndex(of: date(2026, 11, 1, in: la), since: epoch, calendar: la)
        let nov2 = DayMath.dayIndex(of: date(2026, 11, 2, in: la), since: epoch, calendar: la)
        #expect(nov1 == 2)
        #expect(nov2 == 3)
        #expect(DayMath.dayIndex(of: date(2026, 11, 1, hour: 23, in: la), since: epoch, calendar: la) == 2)
    }

    @Test func test_dateForDayIndexRoundTripsAcrossDST() {
        let epoch = date(2026, 1, 6, in: la)
        for idx in [0, 60, 61, 62, 100, 154] {  // 61 = Mar 8, the spring-forward day
            let d = DayMath.date(forDayIndex: idx, since: epoch, calendar: la)
            #expect(DayMath.dayIndex(of: d, since: epoch, calendar: la) == idx)
        }
    }

    @Test func test_demoAnchors_totalDays154() {
        // TODAY 2026-06-09 is day index 154 since START 2026-01-06 — in a
        // DST-observing zone (the range crosses the Mar 8 transition) AND UTC.
        for cal in [la, utc] {
            let start = DomainConstants.demoStart.date(in: cal)
            let today = DomainConstants.demoToday.date(in: cal)
            #expect(DayMath.dayIndex(of: today, since: start, calendar: cal)
                    == DomainConstants.demoTotalDays)
        }
    }

    @Test func test_weekdayMapping_sundayIsZero() {
        // 2026-06-09 is Tuesday → 2; 2026-01-11 is Sunday → 0; 2026-01-10 Saturday → 6.
        #expect(DayMath.weekday0(of: date(2026, 6, 9, in: la), calendar: la) == 2)
        #expect(DayMath.weekday0(of: date(2026, 1, 11, in: la), calendar: la) == 0)
        #expect(DayMath.weekday0(of: date(2026, 1, 10, in: la), calendar: la) == 6)
    }

    @Test func test_dayKey_comparesByYMD() {
        #expect(DayKey(year: 2026, month: 1, day: 31) < DayKey(year: 2026, month: 2, day: 1))
        #expect(DayKey(year: 2025, month: 12, day: 31) < DayKey(year: 2026, month: 1, day: 1))
        #expect(DayKey(year: 2026, month: 6, day: 9) == DayKey(year: 2026, month: 6, day: 9))
    }

    @Test func test_dayKey_bucketsByLocalDay() {
        // 2026-06-09 23:30 in LA is still Jun 9 locally (but Jun 10 UTC).
        let lateEvening = la.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 23, minute: 30))!
        #expect(DayKey(lateEvening, calendar: la) == DayKey(year: 2026, month: 6, day: 9))
        #expect(DayKey(lateEvening, calendar: utc) == DayKey(year: 2026, month: 6, day: 10))
    }

    @Test func test_dayKey_dateRoundTrip() {
        let key = DayKey(year: 2026, month: 3, day: 8)  // DST-transition day
        let d = key.date(in: la)
        #expect(DayKey(d, calendar: la) == key)
        #expect(d == la.startOfDay(for: d))
    }
}
