// ReportPDFTests.swift — checks the exported PDF without a person
// looking at it:
//
//   1. Seeded mock store → ReportDerivation → ReportPDFRenderer → the bytes
//      start with the %PDF magic, PDFKit parses them with page count ≥ 1,
//      and the EXTRACTED TEXT contains the report title, the patient name,
//      a known measure line ("Sleep" + its average), and the verbatim
//      disclaimer.
//   2. Frozen clock + fixture store — two consecutive renders produce
//      identical extracted text (binary identity not required).
//   3. The paper view renders pixel-identical under light and dark color
//      schemes (fixed paper palette).
//   4. Filename formatter + ReportViewModel export-flow smoke through the
//      FileExporting seam (CSVExportGoldenTests precedent).
//
// Text extraction can re-break lines, so disclaimer/title matching runs
// over whitespace-NORMALIZED text (runs of whitespace/newlines → one
// space) — the words and their order stay verbatim.

import Foundation
import PDFKit
import SwiftUI
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState
@testable import Tracker

@Suite struct ReportPDFTests {

    private static let demoToday = DomainConstants.demoToday   // 2026-06-09
    private static let calendar = Calendar(identifier: .gregorian)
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

    private static func seededReport(
        range: ReportRange = .default
    ) async throws -> ReportData {
        let snapshot = try await seededMockSnapshot()
        return ReportDerivation.derive(from: snapshot,
                                       profileName: "Jordan Avery",
                                       range: range,
                                       today: demoToday,
                                       calendar: calendar)
    }

    /// Runs of whitespace/newlines → one space (PDF text layout re-breaks
    /// lines; the words and their order stay verbatim).
    private static func normalized(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    // ── magic bytes, page count, extracted text ──────

    @Test @MainActor func pdf_selfVerification() async throws {
        let report = try await Self.seededReport()
        let data = try #require(ReportPDFRenderer.pdfData(for: report))

        // (a) the file begins with the %PDF magic bytes
        #expect(data.count > 4)
        #expect(data.prefix(4) == Data("%PDF".utf8))

        // (b) PDFKit parses it; page count ≥ 1
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount >= 1)

        // (c) extracted text: title, patient name, a known measure line,
        //     the verbatim disclaimer
        let text = Self.normalized(try #require(document.string))
        #expect(text.contains(ReportCopy.title))            // "Tracking Summary"
        #expect(text.contains("Jordan Avery"))
        #expect(text.contains("Sleep"))
        let sleep = try #require(report.measures.first { $0.axKey == "sleep" })
        #expect(sleep.meta.contains("avg "))
        #expect(text.contains(Self.normalized(sleep.meta)), "\(sleep.meta)")
        #expect(text.contains(ReportCopy.disclaimer))       // Verbatim
        // section headers render uppercased on paper — assert the
        // uppercased forms made it into the text layer
        #expect(text.contains(ReportCopy.eventsHeader.uppercased()))
        #expect(text.contains(ReportCopy.findingsHeader.uppercased()))
        // the letterhead range for the default 90d window
        #expect(text.contains("Mar 9, 2026 – Jun 9, 2026"))
    }

    // ── deterministic extracted text ─────────────────

    @Test @MainActor func pdf_determinism_extractedTextIdentical() async throws {
        let report = try await Self.seededReport()
        let first = try #require(ReportPDFRenderer.pdfData(for: report))
        let second = try #require(ReportPDFRenderer.pdfData(for: report))
        let textA = try #require(PDFDocument(data: first)?.string)
        let textB = try #require(PDFDocument(data: second)?.string)
        #expect(textA == textB)
        #expect(textA.contains("Tracking Summary"))
    }

    // ── paper identical in dark mode ─────────────────

    @Test @MainActor func paper_pixelIdenticalLightAndDark() async throws {
        let report = try await Self.seededReport()
        func png(_ scheme: ColorScheme) throws -> Data {
            let renderer = ImageRenderer(
                content: ReportPaperView(report: report)
                    .frame(width: 360)
                    .background(PaperColor.bg)
                    .environment(\.colorScheme, scheme))
            renderer.proposedSize = ProposedViewSize(width: 360, height: nil)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            return try #require(image.pngData())
        }
        let light = try png(.light)
        let dark = try png(.dark)
        #expect(!light.isEmpty)
        #expect(light == dark, "paper region must not restyle in dark mode")
    }

    // ── filename + export flow through the seam ──────

    @Test func fileName_forJune2026() {
        #expect(ReportDerivation.fileName(for: Self.demoToday)
                == "tracker-report-Jun-2026.pdf")
    }

    /// Export-flow construction smoke: the view model renders the PDF,
    /// writes it through FileExporting, surfaces the success state (URL
    /// exists, filename from the injected clock). No share-sheet automation
    /// — the sheet is a thin shell over the URL.
    @Test @MainActor func reportViewModel_exportFlow() async throws {
        let deps = AppDependencies()
        let model = ReportViewModel()
        #expect(model.range == .ninetyDays)                 // Default
        #expect(model.exportResult == nil)

        await model.start(deps: deps)
        #expect(model.report != nil)

        await model.exportPDF(deps: deps)
        let result = try #require(model.exportResult)
        #expect(result.fileName ==
                ReportDerivation.fileName(for: deps.clock.today()))
        #expect(FileManager.default.fileExists(atPath: result.url.path))
        let written = try Data(contentsOf: result.url)
        #expect(written.prefix(4) == Data("%PDF".utf8))
    }
}
