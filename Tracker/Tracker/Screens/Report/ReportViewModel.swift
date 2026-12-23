// ReportViewModel.swift — the Report sheet's @MainActor @Observable view
// model. Created fresh per presentation (@State in the presenting screen),
// so closing resets the range to the 90d default and clears the
// export-success state for free (like SettingsViewModel).
//
// All section content is the pure, package-tested ReportDerivation; this
// class only moves snapshots and runs the export pipeline (render via
// ReportPDFRenderer → write through the FileExporting seam).

import Foundation
import Observation
import TrackerDomain
import TrackerSnapshot
import TrackerStore

@MainActor
@Observable
final class ReportViewModel {
    /// Default 90d; changing it re-derives every section.
    private(set) var range: ReportRange = .default
    /// The derived paper payload (nil until the first snapshot lands).
    private(set) var report: ReportData?

    /// Success state: the written PDF's temp URL + filename.
    struct ExportResult: Equatable {
        let url: URL
        let fileName: String
    }
    private(set) var exportResult: ExportResult?

    private var snapshot: DomainSnapshot?
    private var profileName = ""

    /// Awaits scenario boot, snapshots once, derives. The report is a modal
    /// preview of a moment in time — no change-feed subscription needed
    /// (reopening re-snapshots).
    func start(deps: AppDependencies) async {
        await deps.bootTask.value
        snapshot = try? await deps.store.snapshot()
        profileName = (try? await deps.store.profile())?.name ?? ""
        rederive(deps: deps)
    }

    /// Range segment tap — re-derives every section.
    func setRange(_ newRange: ReportRange, deps: AppDependencies) {
        guard newRange != range else { return }
        range = newRange
        rederive(deps: deps)
    }

    private func rederive(deps: AppDependencies) {
        guard let snapshot else { return }
        report = ReportDerivation.derive(
            from: snapshot,
            profileName: profileName,
            range: range,
            today: deps.clock.today(),
            calendar: deps.clock.calendar
        )
    }

    /// Render the paper view to a real PDF (ImageRenderer), write it
    /// through the FileExporting seam, surface the success state. The PDF
    /// bytes are self-verified by ReportPDFTests.
    func exportPDF(deps: AppDependencies) async {
        guard let report,
              let data = ReportPDFRenderer.pdfData(for: report)
        else { return }
        let name = ReportDerivation.fileName(for: deps.clock.today())
        guard let url = try? await deps.exporter.write(data: data,
                                                       suggestedName: name)
        else { return }
        exportResult = ExportResult(url: url, fileName: name)
    }
}
