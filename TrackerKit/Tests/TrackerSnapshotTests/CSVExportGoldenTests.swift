// CSVExportGoldenTests.swift — the golden: seed the mock store →
// DomainSnapshot → CSVExportBuilder → BYTE-IDENTICAL compare against the
// committed Fixtures/golden-export.csv. No tolerance — the CSV is text
// built from pure formatters, so bytes either match or the format drifted.
//
// RECORD / VERIFY PROTOCOL (golden-app.json precedent):
//   - Default mode is ASSERT-ONLY: the test FAILS if golden-export.csv is
//     missing or differs — it never writes its own expectation.
//   - Recording: RECORD_GOLDEN_CSV=1 swift test --filter CSVExportGolden
//     rewrites Fixtures/golden-export.csv in the source tree. Review the
//     diff and commit.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStats
import TrackerStore
import TrackerViewState

extension FixturePaths {
    static var goldenExport: URL {
        testsDir.appendingPathComponent("Fixtures/golden-export.csv")
    }
}

@Suite struct CSVExportGoldenTests {

    /// Seeded mock store → CSV bytes vs committed golden-export.csv
    /// (or RECORD_GOLDEN_CSV=1 to (re)write it).
    @Test func export_matchesGoldenByteIdentical() async throws {
        let mock = try await SharedMock.get()
        let actual = CSVExportBuilder.exportData(
            from: mock.domain, today: DomainConstants.demoToday,
            calendar: testCalendar)

        if ProcessInfo.processInfo.environment["RECORD_GOLDEN_CSV"] == "1" {
            try FileManager.default.createDirectory(
                at: FixturePaths.goldenExport.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try actual.write(to: FixturePaths.goldenExport)
            Issue.record("RECORDED golden-export.csv (\(actual.count) bytes) — review the diff, commit, and re-run WITHOUT RECORD_GOLDEN_CSV")
            return
        }

        guard let expected = try? Data(contentsOf: FixturePaths.goldenExport) else {
            Issue.record("missing Fixtures/golden-export.csv — record it once with RECORD_GOLDEN_CSV=1 swift test --filter CSVExportGolden")
            return
        }
        #expect(actual == expected,
                "golden-export.csv drift: actual \(actual.count) bytes vs expected \(expected.count) — diff with RECORD_GOLDEN_CSV=1 + git diff")
    }

    /// Two builds over the same snapshot are byte-identical (determinism —
    /// no Date()/locale/dictionary-order leakage in the builder).
    @Test func export_isDeterministic() async throws {
        let mock = try await SharedMock.get()
        let a = CSVExportBuilder.exportData(from: mock.domain,
                                            today: DomainConstants.demoToday,
                                            calendar: testCalendar)
        let b = CSVExportBuilder.exportData(from: mock.domain,
                                            today: DomainConstants.demoToday,
                                            calendar: testCalendar)
        #expect(a == b)
    }

    /// Structure: section titles + headers in order, entry/event row counts
    /// equal the pre-export counts (the page's "{n} rows" labels must
    /// describe THIS file), correlations = the Insights default
    /// (computeConnections gated, cap 4) in |r|-descending order.
    @Test func export_structureAndCountsMatchExportPage() async throws {
        let mock = try await SharedMock.get()
        let text = CSVExportBuilder.export(from: mock.domain,
                                           today: DomainConstants.demoToday,
                                           calendar: testCalendar)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)

        let counts = SettingsInputBuilder.exportCounts(from: mock.domain)
        let entriesTitle = try #require(lines.firstIndex(of: "Entries"))
        let eventsTitle = try #require(lines.firstIndex(of: "Events"))
        let correlationsTitle = try #require(lines.firstIndex(of: "Correlations"))
        #expect(entriesTitle == 0)
        #expect(lines[entriesTitle + 1] == "tracker,day,value,value_label,note,tags,source")
        #expect(lines[eventsTitle + 1] == "title,day,note")
        #expect(lines[correlationsTitle + 1] == "pair,r,n,p,conf")

        // Section bodies: title + header + rows, then the blank separator.
        let entryRows = eventsTitle - entriesTitle - 3      // minus title/header/blank
        let eventRows = correlationsTitle - eventsTitle - 3
        #expect(entryRows == counts.entries, "entries section ≠ count")
        #expect(eventRows == counts.events, "events section ≠ count")

        // Correlations = engine defaults over the same snapshot (mock data:
        // 3 gated pairs, |r| descending — pinned in golden-app.json too).
        let conns = computeConnections(mock.snap, trackers: mock.snap.trackers)
        let connRows = lines.count - correlationsTitle - 3  // trailing "" after final \n
        #expect(connRows == conns.count)
        #expect(conns.count == 3)
        let firstPair = lines[correlationsTitle + 2].split(separator: ",")[0]
        #expect(firstPair == "Impatience ↔ Sleep")        // |r| = .56 leads
        for (i, conn) in conns.enumerated() {
            let fields = lines[correlationsTitle + 2 + i].split(separator: ",", omittingEmptySubsequences: false)
            #expect(String(fields[1]) == jsNumberString(conn.r))
            #expect(String(fields[2]) == String(conn.n))
            #expect(String(fields[3]) == jsNumberString(conn.p))
            #expect(String(fields[4]) == String(conn.conf))
        }
    }
}
