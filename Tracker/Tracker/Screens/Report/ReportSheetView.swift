// ReportSheetView.swift — the doctor-report sheet. Chrome:
// title "Report", close, the 30d/90d/6mo/All range control (default 90d).
// Body: ReportPaperView on the FIXED light paper palette (identical in dark
// mode; the chrome itself follows the app appearance). Footer: pinned
// "Export PDF" → success state + ShareLink over the temp URL written
// through the FileExporting seam.
//
// ReportPaperView is also what ReportPDFRenderer feeds ImageRenderer, so
// the on-screen preview and the exported PDF are the same view tree.

import SwiftUI
import TrackerFixtures
import TrackerSnapshot
import TrackerStore
import TrackerViewState

// ── fixed paper palette (values pinned in DesignTokens.Paper) ─

enum PaperColor {
    static let bg = fixed(DesignTokens.Paper.bg)
    static let ink = fixed(DesignTokens.Paper.ink)
    static let sub = fixed(DesignTokens.Paper.sub)
    static let line = fixed(DesignTokens.Paper.line)
    static let teal = fixed(DesignTokens.Paper.teal)
    static let coral = fixed(DesignTokens.Paper.coral)
    static let good = fixed(DesignTokens.Paper.good)

    /// Same hex in BOTH schemes — the paper never restyles in dark mode.
    private static func fixed(_ hex: String) -> Color {
        Color(lightHex: hex, darkHex: hex)
    }
}

// ── sheet ───────────────────────────────────────────────────────

struct ReportSheetView: View {
    let deps: AppDependencies
    let dismiss: () -> Void

    @State private var model = ReportViewModel()
    /// Precedent: a sheet is its own presentation — re-apply the appearance
    /// preference so the CHROME follows the app setting (the paper region
    /// is fixed regardless).
    @AppStorage(SettingsKey.appearance) private var appearance = "System"

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                rangeControl
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                ScrollView {
                    VStack(spacing: 0) {
                        if let report = model.report {
                            paperCard(report)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 20)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .contain)
                    .axid("screen.report")
                }
                .scrollIndicators(.hidden)
                exportBar
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 14)
            }
            .padding(.top, 14)
        }
        .preferredColorScheme(colorScheme)
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
        .task { await model.start(deps: deps) }
    }

    private var colorScheme: ColorScheme? {
        switch Appearance(rawValue: appearance) {
        case .light: .light
        case .dark: .dark
        case .system, nil: nil
        }
    }

    // ── chrome ──────────────────────────────────────────

    private var header: some View {
        HStack(spacing: 10) {
            Text(ReportCopy.sheetTitle)
                .font(.system(size: 21, weight: .heavy))
                .tracking(-0.3)
                .foregroundStyle(DS.ink)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 32, height: 32)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.reportClose)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// 30d / 90d / 6mo / All (RangeSwitcher anatomy).
    private var rangeControl: some View {
        HStack(spacing: 6) {
            ForEach(ReportRange.allCases, id: \.self) { range in
                segment(range)
            }
        }
        .padding(3)
        .background(DS.bg2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                    style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func segment(_ range: ReportRange) -> some View {
        let on = range == model.range
        return Button {
            model.setRange(range, deps: deps)
        } label: {
            Text(range.label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? DS.ink : DS.ink3)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(on ? DS.surface : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .shadow(color: on ? Color(lightHex: "#14120F", lightAlpha: 0.1,
                                          darkHex: "#000000", darkAlpha: 0.1) : .clear,
                        radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.press)
        .axid(AXID.reportRange(range.axidKey))
    }

    // ── paper preview card (drop shadow around the fixed-palette body) ─

    private func paperCard(_ report: ReportData) -> some View {
        ReportPaperView(report: report)
            .padding(.vertical, 26)
            .padding(.horizontal, 24)
            .background(PaperColor.bg)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 11, x: 0, y: 6)
    }

    // ── export bar ──────────────────────────────────

    @ViewBuilder
    private var exportBar: some View {
        if let result = model.exportResult {
            HStack(spacing: 12) {
                Circle()
                    .fill(DS.teal)
                    .frame(width: 38, height: 38)
                    .overlay {
                        Image(systemName: DS.symbol("check"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(ReportCopy.readyTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text(result.fileName)
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink2)
                }
                Spacer(minLength: 0)
                ShareLink(item: result.url) {
                    Text("Share")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(DS.teal)
                        .clipShape(RoundedRectangle(cornerRadius: 12,
                                                    style: .continuous))
                }
                .axid(AXID.reportShare)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(DS.tealSoft)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .contain)
            .axid(AXID.reportReady)
        } else {
            PrimaryButton(title: ReportCopy.exportButton,
                          axid: AXID.reportExport) {
                Task { await model.exportPDF(deps: deps) }
            }
        }
    }
}

// ── the paper body (shared by preview AND PDF) ───────

struct ReportPaperView: View {
    let report: ReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            letterhead
            patient
            sectionHeader(ReportCopy.measuresHeader)
            measures
            sectionHeader(ReportCopy.eventsHeader)
            events
            sectionHeader(ReportCopy.findingsHeader)
            findings
            disclaimer
        }
        // the paper region never follows the app's scheme; every color
        // above is a fixed hex, this pins any system styling
        .environment(\.colorScheme, .light)
    }

    // ── letterhead ──────────────────────────────────

    private var letterhead: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ReportCopy.title)
                        .font(.system(size: 21, weight: .heavy))
                        .tracking(-0.4)
                        .foregroundStyle(PaperColor.ink)
                    Text(report.rangeLabel)
                        .font(.system(size: 12.5))
                        .foregroundStyle(PaperColor.sub)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 5) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(PaperColor.teal)
                        .frame(width: 30, height: 30)
                        .overlay { brandMark }
                    Text(ReportCopy.generatedBy)
                        .font(.system(size: 10.5))
                        .foregroundStyle(PaperColor.sub)
                }
            }
            .padding(.bottom, 14)
            Rectangle().fill(PaperColor.ink).frame(height: 2)
        }
    }

    /// The prototype's white up-trend polyline (64 L42 44 L56 56 L82 26 in
    /// a 100×100 viewBox), drawn at 18×18.
    private var brandMark: some View {
        Path { p in
            p.move(to: CGPoint(x: 0.20 * 18, y: 0.64 * 18))
            p.addLine(to: CGPoint(x: 0.42 * 18, y: 0.44 * 18))
            p.addLine(to: CGPoint(x: 0.56 * 18, y: 0.56 * 18))
            p.addLine(to: CGPoint(x: 0.82 * 18, y: 0.26 * 18))
        }
        .stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round,
                                           lineJoin: .round))
        .frame(width: 18, height: 18)
    }

    // ── patient block ───────────────────────────────

    private var patient: some View {
        HStack(alignment: .top, spacing: 24) {
            patientField(ReportCopy.nameLabel, report.patientName)
            patientField(ReportCopy.reportDateLabel, report.reportDateLabel)
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private func patientField(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(PaperColor.sub)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(PaperColor.ink)
        }
    }

    // ── section header (prototype H) ───────────────────────────

    private func sectionHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(PaperColor.sub)
                .padding(.bottom, 6)
            Rectangle().fill(PaperColor.line).frame(height: 1)
        }
        .padding(.bottom, 9)
    }

    // ── tracked measures ────────────────────────────

    private var measures: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(report.measures.enumerated()), id: \.element.id) { i, m in
                if i > 0 { Rectangle().fill(PaperColor.line).frame(height: 1) }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.title)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(PaperColor.ink)
                        Text(m.meta)
                            .font(.system(size: 11.5))
                            .foregroundStyle(PaperColor.sub)
                    }
                    Spacer(minLength: 0)
                    if !m.sparkline.isEmpty {
                        PaperSparklineView(points: m.sparkline)
                    }
                }
                .padding(.vertical, 9)
            }
        }
        .padding(.bottom, 20)
    }

    // ── events in period ────────────────────────────

    @ViewBuilder
    private var events: some View {
        VStack(alignment: .leading, spacing: 0) {
            if report.events.isEmpty {
                Text(ReportCopy.eventsEmpty)
                    .font(.system(size: 12.5))
                    .foregroundStyle(PaperColor.sub)
            } else {
                ForEach(Array(report.events.enumerated()), id: \.element.id) { i, e in
                    if i > 0 { Rectangle().fill(PaperColor.line).frame(height: 1) }
                    HStack(alignment: .top, spacing: 10) {
                        Text(e.dateLabel)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PaperColor.coral)
                            .frame(minWidth: 54, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(PaperColor.ink)
                            if let note = e.note {
                                Text(note)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(PaperColor.sub)
                            }
                        }
                    }
                    .padding(.vertical, 7)
                }
            }
        }
        .padding(.bottom, 20)
    }

    // ── notable changes ─────────────────────────────

    @ViewBuilder
    private var findings: some View {
        VStack(alignment: .leading, spacing: 0) {
            if report.findings.isEmpty {
                Text(ReportCopy.findingsEmpty)
                    .font(.system(size: 12.5))
                    .foregroundStyle(PaperColor.sub)
            } else {
                ForEach(Array(report.findings.enumerated()), id: \.element.id) { i, f in
                    if i > 0 { Rectangle().fill(PaperColor.line).frame(height: 1) }
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(f.isUp ? PaperColor.coral : PaperColor.good)
                            .frame(width: 6, height: 6)
                            .padding(.top, 6)
                        findingText(f)
                    }
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private func findingText(_ f: ReportData.Finding) -> some View {
        (Text(f.trackerName).fontWeight(.bold)
            + Text(f.change)
            + Text(f.eventTitle).fontWeight(.bold)
            + Text(f.dateSuffix)
            + Text(" " + f.detail).foregroundColor(PaperColor.sub))
            .font(.system(size: 12.5))
            .foregroundStyle(PaperColor.ink)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    // ── footer disclaimer (verbatim, non-negotiable) ─

    private var disclaimer: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(PaperColor.line).frame(height: 1)
                .padding(.bottom, 12)
            Text(ReportCopy.disclaimer)
                .font(.system(size: 10))
                .foregroundStyle(PaperColor.sub)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .axid(AXID.reportDisclaimer)
        }
        .padding(.top, 22)
    }
}

// ── paper sparkline (points computed in ReportDerivation) ─

struct PaperSparklineView: View {
    let points: [SparklinePoint]

    var body: some View {
        Path { p in
            guard let first = points.first else { return }
            p.move(to: CGPoint(x: first.x, y: first.y))
            for pt in points.dropFirst() {
                p.addLine(to: CGPoint(x: pt.x, y: pt.y))
            }
        }
        .stroke(PaperColor.teal,
                style: StrokeStyle(lineWidth: 1.6, lineCap: .round,
                                   lineJoin: .round))
        .frame(width: ReportDerivation.sparklineWidth,
               height: ReportDerivation.sparklineHeight)
    }
}
