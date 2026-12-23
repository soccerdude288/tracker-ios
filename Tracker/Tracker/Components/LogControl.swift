// LogControl.swift — the single adaptive input used by all three
// logging sheets (Today log, backfill, edit entry). Thin view — every
// transition and display string lives in the pure LogControlModel (tested
// in TrackerViewStateTests).

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct LogControl: View {
    @Binding var model: LogControlModel

    private var accent: Color { DS.trackerColor(css: model.spec.color) }

    var body: some View {
        // VStack + .contain (NOT Group): a Group forwards modifiers onto its
        // children, so `.axid` would overwrite every segment's own
        // `logsheet.segment.<n>` identifier with `logsheet.control`.
        VStack(spacing: 0) {
            switch model.spec.kind {
            case .scale: scaleRow
            case .options, .yesno: optionChips
            case .number: numberStepper
            case .note: noteArea
            }
        }
        .accessibilityElement(children: .contain)
        .axid(AXID.logsheetControl)
    }

    // ── scale: equal-width number segments min…max ─────────────

    private var scaleRow: some View {
        HStack(spacing: 8) {
            ForEach(model.scaleSegments, id: \.self) { n in
                segment(label: "\(n)", n: n, height: 56,
                        style: DesignTokens.Typography.sheetTitle)
            }
        }
    }

    // ── options / yesno: choice chips, stacked if any label > 8 ──

    private var optionChips: some View {
        let labels = Array(model.optionLabels.enumerated())
        return Group {
            if model.stacksVertically {
                VStack(spacing: 8) {
                    ForEach(labels, id: \.offset) { i, label in
                        segment(label: label, n: i, height: 52,
                                style: DesignTokens.Typography.rowTitle)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(labels, id: \.offset) { i, label in
                        segment(label: label, n: i, height: 52,
                                style: DesignTokens.Typography.rowTitle)
                    }
                }
            }
        }
    }

    /// One selectable segment/chip (scale number or option label).
    private func segment(label: String, n: Int, height: Double,
                         style: DesignTokens.TypeStyle) -> some View {
        let on = model.isSelected(n)
        return Button {
            model.select(n)
        } label: {
            Text(label)
                .dsStyle(style, color: on ? .white : DS.ink)
                .frame(maxWidth: .infinity)
                .frame(minHeight: height)
                .background(on ? accent : DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                            style: .continuous))
                .overlay {
                    if !on {
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                         style: .continuous)
                            .strokeBorder(DS.hairline2, lineWidth: 1)
                    }
                }
                .shadow(color: on ? accent.opacity(0.45) : .clear,
                        radius: 8, x: 0, y: 6)
        }
        .buttonStyle(.press)
        .axid(AXID.logsheetSegment(n))
    }

    // ── number: −/+ stepper around a big mono value ────────────

    private var numberStepper: some View {
        HStack {
            stepButton(icon: "minus") { model.decrement() }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(model.numberDisplayText)
                    .dsStyle(DesignTokens.Typography.bigValue)
                Text(model.unitText)
                    .dsStyle(DesignTokens.Typography.sheetTitle, color: DS.ink2)
            }
            Spacer()
            stepButton(icon: "plus") { model.increment() }
        }
    }

    private func stepButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(DS.ink)
                .frame(width: 54, height: 54)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                                     style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: 1)
                }
        }
        .buttonStyle(.press)
    }

    // ── note: 3-row text area ──────────────────────────────────

    private var noteArea: some View {
        TextField(LogControlModel.notePlaceholder,
                  text: Binding(get: { model.noteText },
                                set: { model.setNote($0) }),
                  axis: .vertical)
            .lineLimit(3, reservesSpace: true)
            .font(DS.font(DesignTokens.Typography.body))
            .fontWeight(.regular)
            .foregroundStyle(DS.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                 style: .continuous)
                    .strokeBorder(DS.hairline, lineWidth: 1)
            }
    }
}
