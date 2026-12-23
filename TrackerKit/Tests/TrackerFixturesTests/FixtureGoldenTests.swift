// FixtureGoldenTests.swift — invariant the Swift generator port must
// reproduce the JS-produced snapshot EXACTLY (every point's d / dow / v;
// doubles compared with ==, i.e. bit-identical; strings and nils exact).

import Foundation
import Testing
@testable import TrackerFixtures
import TrackerDomain

struct FixtureGoldenTests {

    // ── series (seed 99) ──────────────────────────────────────────────

    @Test func test_seriesGeneratorGolden() {
        let generated = DemoData.series
        let expected = Fixtures.snapshot.series

        #expect(Set(generated.keys) == Set(expected.keys))

        for (id, expectedPoints) in expected.sorted(by: { $0.key < $1.key }) {
            let gen = generated[id] ?? []
            #expect(gen.count == expectedPoints.count, "tracker \(id): point count")
            guard gen.count == expectedPoints.count else { continue }

            var mismatches: [String] = []
            for (g, e) in zip(gen, expectedPoints) {
                // Exact equality: Int fields ==; v compared via EntryValue ==
                // (Double bitwise-equal under ==, String exact, nil exact).
                if g.d != e.d || g.dow != e.dow || g.v != e.v {
                    mismatches.append(
                        "d=\(e.d): got (d:\(g.d) dow:\(g.dow) v:\(String(describing: g.v))) "
                        + "want (d:\(e.d) dow:\(e.dow) v:\(String(describing: e.v)))"
                    )
                }
            }
            #expect(
                mismatches.isEmpty,
                "tracker \(id): \(mismatches.count) mismatched point(s); first: \(mismatches.prefix(3).joined(separator: " · "))"
            )
        }
    }

    // ── dayTags (seed 7) ──────────────────────────────────────────────

    @Test func test_dayTagsGolden() {
        let generated = DemoData.dayTags
        let expected = Fixtures.dayTagsOrdered

        #expect(generated.count == 155)
        #expect(generated.count == expected.count)
        guard generated.count == expected.count else { return }

        var mismatches: [String] = []
        for d in generated.indices where generated[d] != expected[d] {
            // Array order matters — JS [...new Set(tags)] preserves insertion order.
            mismatches.append("d=\(d): got \(generated[d]) want \(expected[d])")
        }
        #expect(
            mismatches.isEmpty,
            "\(mismatches.count) mismatched day(s); first: \(mismatches.prefix(3).joined(separator: " · "))"
        )
    }

    // ── sanity: snapshot accessor is internally consistent ──────────────────

    @Test func snapshotAccessor_exposesFullDataset() {
        let snap = DemoData.snapshot
        #expect(snap.totalDays == 154)
        #expect(snap.trackers.count == 6)
        #expect(snap.events.count == 4)
        #expect(snap.profile.name == "Jordan Avery")
        #expect(snap.series["impat"]?.count == 155)
        #expect(snap.dayTags.count == 155)
        #expect(snap.todayLog == ["sleep": .number(7.5)])
    }

    // ── dow derivation matches both the snapshot and Calendar day math ──────

    @Test func dowDerivation_matchesCalendar() {
        // START 2026-01-06 is a Tuesday: dow(d) == (2 + d) % 7 must agree with
        // Calendar-derived weekday0 over the whole range (no DST drift in UTC;
        // also true in any fixed-offset sense since dow is purely day-counted).
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let start = DomainConstants.demoStart.date(in: cal)
        for d in 0...DomainConstants.demoTotalDays {
            let date = DayMath.date(forDayIndex: d, since: start, calendar: cal)
            #expect(DemoData.dow(ofDay: d) == DayMath.weekday0(of: date, calendar: cal))
        }
    }
}
