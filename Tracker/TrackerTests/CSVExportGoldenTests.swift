// CSVExportGoldenTests.swift — the app-bundle export gates (exit:
// -only-testing:TrackerTests/CSVExportGoldenTests).
//
//   1. Golden through the iOS runtime: seed the mock store (fixed clock,
//      identical to the package SharedMock construction) → CSVExportBuilder
//      → byte-identical vs the SAME committed golden-export.csv the package
//      suite pins (read via #filePath — simulator tests see the host FS;
//      recording lives package-side: RECORD_GOLDEN_CSV=1, see
//      TrackerKit/Tests/TrackerSnapshotTests/CSVExportGoldenTests.swift).
//   2. The FileExporting seam: TempDirExporter writes the bytes, the temp
//      URL exists, contents round-trip (spec temp-file-exists test).
//   3. Flow smoke: SettingsViewModel.exportCSV → success state populated
//      with the filename for the injected clock's today. No share-sheet
//      automation — the sheet is a thin shell over the URL.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore
@testable import Tracker

@Suite struct CSVExportGoldenTests {

    private static let demoToday = DomainConstants.demoToday
    private static let calendar = Calendar(identifier: .gregorian)
    /// Same fixed wall clock as the package suite — createdAt ties break on
    /// UUID, so tracker order (and the CSV bytes) match exactly.
    private static let fixedNow = Date(timeIntervalSince1970: 1_786_000_000)

    private static func seededMockSnapshot() async throws -> DomainSnapshot {
        let store = TrackerStore(
            container: try TrackerStoreFactory.inMemoryContainer(),
            today: { demoToday },
            now: { fixedNow }
        )
        try await StoreSeeder.seed(.mock, into: store, today: demoToday,
                                   calendar: calendar)
        return try await store.snapshot()
    }

    /// The committed golden, reached from this file's source location.
    private static var goldenURL: URL {
        URL(fileURLWithPath: #filePath)                  // …/Tracker/TrackerTests/…
            .deletingLastPathComponent()                 // TrackerTests
            .deletingLastPathComponent()                 // Tracker
            .deletingLastPathComponent()                 // repo root
            .appendingPathComponent(
                "TrackerKit/Tests/TrackerSnapshotTests/Fixtures/golden-export.csv")
    }

    /// Seeded store → CSV bytes == committed golden-export.csv, through the
    /// iOS-simulator runtime.
    @Test func export_matchesCommittedGolden() async throws {
        let snapshot = try await Self.seededMockSnapshot()
        let actual = CSVExportBuilder.exportData(from: snapshot,
                                                 today: Self.demoToday,
                                                 calendar: Self.calendar)
        let expected = try Data(contentsOf: Self.goldenURL)
        #expect(actual == expected,
                "app-path CSV (\(actual.count) bytes) ≠ golden (\(expected.count) bytes)")
    }

    /// TempDirExporter: the suggested name becomes the temp filename, the
    /// file exists at the returned URL, bytes round-trip.
    @Test func tempDirExporter_writesFileAtURL() async throws {
        let data = Data("Entries\ntracker,day\n".utf8)
        let url = try await TempDirExporter().write(
            data: data, suggestedName: "tracker-export-Jun-2026.csv")
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(url.lastPathComponent == "tracker-export-Jun-2026.csv")
        #expect(try Data(contentsOf: url) == data)
    }

    /// Export-flow construction smoke: the view model builds the file and
    /// surfaces the success state (URL exists, filename from the injected
    /// clock — no share-sheet automation).
    @Test @MainActor func settingsViewModel_exportFlow() async throws {
        let deps = AppDependencies()
        let model = SettingsViewModel()
        #expect(model.exportResult == nil)               // pre-export shell

        await model.exportCSV(deps: deps)

        let result = try #require(model.exportResult)
        let today = deps.clock.today()
        #expect(result.fileName == CSVFormat.exportFileName(for: today))
        #expect(FileManager.default.fileExists(atPath: result.url.path))

        // The written file is the export document shape (sections present).
        let text = try String(contentsOf: result.url, encoding: .utf8)
        #expect(text.hasPrefix("Entries\ntracker,day,value,value_label,note,tags,source\n"))
        #expect(text.contains("\nEvents\ntitle,day,note\n"))
        #expect(text.contains("\nCorrelations\npair,r,n,p,conf\n"))
        #expect(text.hasSuffix("\n"))
    }
}
