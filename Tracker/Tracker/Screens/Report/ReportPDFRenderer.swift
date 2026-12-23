// ReportPDFRenderer.swift — ReportData → real PDF bytes. SwiftUI
// ImageRenderer drawn into a CGContext PDF consumer: Text renders as REAL
// text operations (Core Text), so PDFKit's PDFDocument.string can extract
// the title/name/measures/disclaimer — the self-verification contract.
//
// PAGINATION DECISION: ONE page sized to the content — the prototype's
// report is a single continuous "paper" sheet, so there is no US-Letter
// pagination. The page is letter-WIDTH (612 pt) with height following the
// content.

import CoreGraphics
import SwiftUI
import TrackerSnapshot

@MainActor
enum ReportPDFRenderer {

    /// US-Letter width in points; height follows the content (single page).
    static let pageWidth: CGFloat = 612
    static let pageMargin: CGFloat = 36

    /// Render the paper view to PDF bytes (nil only if CoreGraphics fails
    /// to open a context — never expected in practice).
    static func pdfData(for report: ReportData) -> Data? {
        let content = ReportPaperView(report: report)
            .padding(pageMargin)
            .frame(width: pageWidth)
            .background(PaperColor.bg)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: pageWidth, height: nil)

        let data = NSMutableData()
        var rendered = false
        renderer.render { size, draw in
            var mediaBox = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let context = CGContext(consumer: consumer,
                                          mediaBox: &mediaBox, nil)
            else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            rendered = true
        }
        return rendered && data.length > 0 ? data as Data : nil
    }
}
