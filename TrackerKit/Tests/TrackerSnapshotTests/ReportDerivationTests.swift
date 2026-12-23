// ReportDerivationTests.swift — section-content tests on the seeded mock
// store + the pure pieces (avgRaw incl. the empty-window nil,
// PaperSparkline geometry, the filename formatter). Findings are
// cross-checked against the engine's own golden-tested computeEventImpacts
// outputs, so the report's "Notable changes" section is golden-verified by
// construction.

import Foundation
import Testing
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState
@testable import TrackerSnapshot

@Suite struct ReportDerivationTests {

    static let today = DomainConstants.demoToday   // 2026-06-09, totalDays 154

    func report(_ range: ReportRange) async throws -> ReportData {
        let mock = try await SharedMock.get()
        return ReportDerivation.derive(from: mock.domain,
                                       profileName: "Jordan Avery",
                                       range: range,
                                       today: Self.today,
                                       calendar: testCalendar)
    }

    // ── range control ───────────────────────────────

    @Test func range_daysLabelsDefault() {
        #expect(ReportRange.thirtyDays.days == 31)
        #expect(ReportRange.ninetyDays.days == 92)
        #expect(ReportRange.sixMonths.days == 183)
        #expect(ReportRange.all.days == nil)        // entire history
        #expect(ReportRange.allCases.map(\.label) == ["30d", "90d", "6mo", "All"])
        #expect(ReportRange.allCases.map(\.axidKey) == ["30d", "90d", "6mo", "all"])
        #expect(ReportRange.default == .ninetyDays)
    }

    // ── letterhead + patient block ───────────────

    @Test func letterhead_rangeAndReportDate() async throws {
        // 90d: startD = 154 − 92 = 62 → Jan 6 + 62 d = Mar 9 2026.
        let r90 = try await report(.ninetyDays)
        #expect(r90.rangeLabel == "Mar 9, 2026 – Jun 9, 2026")
        #expect(r90.patientName == "Jordan Avery")
        #expect(r90.reportDateLabel == "Jun 9, 2026")

        // All: entire history — range starts at the epoch (Jan 6).
        let rAll = try await report(.all)
        #expect(rAll.rangeLabel == "Jan 6, 2026 – Jun 9, 2026")
    }

    // ── tracked measures ────────────────────────────

    @Test func measures_nonNoteTrackersInOrder() async throws {
        let r = try await report(.ninetyDays)
        // 5 of the 6 demo trackers — the note tracker (mood) renders no row.
        #expect(r.measures.map(\.axKey) == ["impat", "thirst", "prod", "sleep", "head"])
        #expect(r.measures.map(\.title) == [
            "😤 Impatience", "💧 Thirst", "⚡️ Productivity",
            "🌙 Sleep", "🤕 Headache",
        ])
    }

    @Test func measures_metaIsCueAvgAndNow() async throws {
        let mock = try await SharedMock.get()
        let r = try await report(.ninetyDays)
        let sleep = try #require(r.measures.first { $0.axKey == "sleep" })

        // avg cross-check: the same avgRaw window the spec defines.
        let sleepID = try #require(mock.domain.activeTrackers
            .first { SeedID.demoID(of: $0.id) == "sleep" })
        let series = mock.snap.series[sleepID.id.uuidString] ?? []
        let avg = try #require(ReportDerivation.avgRaw(series, from: 62, to: 154))
        let avgLabel = InsightFormat.fmtAvg(sleepID.spec, avg)
        // "now" = the latest logged value overall (prototype `latest(t.id)`)
        let latest = try #require(mock.domain.entries[sleepID.id]?.last?.value)
        // sleep is number+unit → fmtAvg/valLabel render "x.xh"
        #expect(sleep.meta == "Every day · avg \(avgLabel) · now \(valLabel(sleepID.spec, latest))")
        #expect(sleep.meta.hasSuffix("h"))
        #expect(sleep.meta.contains(" · avg "))

        // every measure leads with its cadence cue
        let impat = try #require(r.measures.first { $0.axKey == "impat" })
        #expect(impat.meta.hasPrefix("Every day · avg "))
        let prod = try #require(r.measures.first { $0.axKey == "prod" })
        #expect(prod.meta.hasPrefix("Every Sunday · avg "))
    }

    @Test func measures_sparklineCapAndGeometry() async throws {
        let r = try await report(.ninetyDays)
        for m in r.measures {
            #expect(m.sparkline.count <= ReportDerivation.sparklineWindow,
                    "\(m.axKey): \(m.sparkline.count)")
            guard m.sparkline.count >= 2 else { continue }
            // x spans 0…120; y inside the 2-inset band of the 30pt canvas
            #expect(m.sparkline.first?.x == 0)
            #expect(abs((m.sparkline.last?.x ?? 0) - 120) < 1e-9)
            for p in m.sparkline {
                #expect(p.y >= 2 - 1e-9 && p.y <= 28 + 1e-9)
            }
        }
        // the daily trackers have ≥ 40 in-range points → exactly the cap
        let sleep = try #require(r.measures.first { $0.axKey == "sleep" })
        #expect(sleep.sparkline.count == 40)
    }

    // ── avgRaw (unit contract) ────────────────────────

    @Test func avgRaw_meanOfRawValuesInclusiveWindow() {
        let series = [
            StatsSeriesPoint(d: 0, dow: 0, v: 2),
            StatsSeriesPoint(d: 1, dow: 1, v: nil, logged: true),  // note text
            StatsSeriesPoint(d: 2, dow: 2, v: 4),
            StatsSeriesPoint(d: 5, dow: 5, v: 9),
        ]
        // inclusive both ends; nil values don't count
        #expect(ReportDerivation.avgRaw(series, from: 0, to: 5) == 5)
        #expect(ReportDerivation.avgRaw(series, from: 0, to: 2) == 3)
        #expect(ReportDerivation.avgRaw(series, from: 2, to: 2) == 4)
        // empty window → nil (no points / only-nil points)
        #expect(ReportDerivation.avgRaw(series, from: 3, to: 4) == nil)
        #expect(ReportDerivation.avgRaw(series, from: 1, to: 1) == nil)
        #expect(ReportDerivation.avgRaw([], from: 0, to: 100) == nil)
    }

    @Test func sparkline_fewerThanTwoPointsRendersNone() {
        let spec = TrackerSpec(id: "t", name: "T", emoji: "✳️",
                               color: "var(--teal)", hue: 192,
                               kind: .scale, cadence: .daily, min: 0, max: 5)
        let one = [StatsSeriesPoint(d: 3, dow: 0, v: 2)]
        #expect(ReportDerivation.sparklinePoints(one, spec: spec, startD: 0) == [])
        // two points below the range start → still none
        let early = [StatsSeriesPoint(d: 1, dow: 0, v: 2),
                     StatsSeriesPoint(d: 2, dow: 1, v: 3)]
        #expect(ReportDerivation.sparklinePoints(early, spec: spec, startD: 10) == [])
    }

    // ── events in period ────────────────────────────

    @Test func events_inRangeAscending() async throws {
        // 90d window starts at d 62 → ev_proj (d 95) + ev_caf (d 132).
        let r90 = try await report(.ninetyDays)
        #expect(r90.events.map(\.axKey) == ["ev_proj", "ev_caf"])
        #expect(r90.events.map(\.dateLabel) == ["Apr 11", "May 18"])
        #expect(r90.events.map(\.title) == ["🗂️ Started project XYZ", "☕️ Cut caffeine"])
        #expect(r90.events[0].note == "Big launch, lots of late nights.")

        // 30d window starts at d 123 → ev_caf only.
        let r30 = try await report(.thirtyDays)
        #expect(r30.events.map(\.axKey) == ["ev_caf"])

        // All → every demo event, ascending by date.
        let rAll = try await report(.all)
        #expect(rAll.events.map(\.axKey) == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
    }

    // ── notable changes — engine cross-check ────────

    @Test func findings_matchEngineGatedAndFiltered() async throws {
        let mock = try await SharedMock.get()
        let snap = mock.snap

        for range in ReportRange.allCases {
            let startD = range.days.map { max(0, snap.totalDays - $0) } ?? 0
            // the engine's own auto-surface outputs (golden-tested), with
            // the report's startD − 42 event filter applied
            let eventDay = Dictionary(uniqueKeysWithValues:
                snap.events.map { ($0.id, $0.day) })
            let expected = computeEventImpacts(snap, events: snap.events,
                                               trackers: snap.trackers,
                                               minConf: 80, cap: 6)
                .filter { (eventDay[$0.evId] ?? 0) >= startD - 42 }

            let r = try await report(range)
            #expect(r.findings.count == expected.count, "\(range)")
            #expect(r.findings.count <= 6)
            for (finding, impact) in zip(r.findings, expected) {
                #expect(finding.isUp == (impact.delta > 0))
                #expect(finding.id == "\(demoID(impact.evId)).\(demoID(impact.tId))")
                let pct = abs(Int((impact.delta * 100 + 0.5).rounded(.down)))
                #expect(finding.change ==
                        " \(impact.delta > 0 ? "increased" : "decreased") \(pct)% after ")
                #expect(finding.detail ==
                        "\(impact.sig.rawValue.lowercased()) association, "
                        + "\(impact.conf)% confidence "
                        + "(p \(InsightFormat.pLabel(impact.p))).")
            }
        }
    }

    @Test func findings_sentenceAssembly() async throws {
        let r = try await report(.all)
        let f = try #require(r.findings.first)
        #expect(f.sentence == f.trackerName + f.change + f.eventTitle
                + f.dateSuffix + " " + f.detail)
        // the seeded mock's top impact (golden: ev_jog × thirst)
        #expect(f.trackerName == "Thirst")
        #expect(f.eventTitle == "Started morning jog")
        #expect(f.dateSuffix == " (Mar 3).")
    }

    // ── verbatim copy (strings) ────────────────

    @Test func copy_verbatim() {
        #expect(ReportCopy.disclaimer ==
            "Self-reported data. Associations are statistical and do not establish causation. For clinical discussion only.")
        // the in-app counterpart stays the short caveat
        #expect(InsightsCopy.caveat ==
            "Associations are statistical and do not establish causation.")
        #expect(ReportCopy.title == "Tracking Summary")
        #expect(ReportCopy.generatedBy == "Generated by Tracker")
        #expect(ReportCopy.eventsEmpty == "No events recorded in this period.")
        #expect(ReportCopy.findingsEmpty == "No statistically notable changes detected.")
    }

    // ── filename ────────────────────────────────────

    @Test func fileName_formatter() {
        #expect(ReportDerivation.fileName(month: 6, year: 2026)
                == "tracker-report-Jun-2026.pdf")
        #expect(ReportDerivation.fileName(for: DayKey(year: 2026, month: 6, day: 9))
                == "tracker-report-Jun-2026.pdf")
        #expect(ReportDerivation.fileName(month: 12, year: 2025)
                == "tracker-report-Dec-2025.pdf")
    }

    @Test func mediumDateLabel_format() {
        #expect(ReportDerivation.mediumDateLabel(DayKey(year: 2026, month: 3, day: 9))
                == "Mar 9, 2026")
    }
}
