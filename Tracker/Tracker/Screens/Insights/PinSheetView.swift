// PinSheetView.swift — the "Pin a link" manual-analysis sheet (the
// prototype ManualLink). Thin rendering over the pure PinFormModel:
// segmented mode switch (Event → Tracker | Tracker ↔ Tracker), chip pickers
// (coral event row, teal tracker rows; connection's second row excludes the
// first pick), the two ±7-day timing steppers with the explainer, the live
// three-state Result preview (engine numbers via the view model's
// PinAnalysisBuilder call), and the gated "Pin this link" button.

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct PinSheetView: View {
    @Bindable var model: InsightsViewModel
    let deps: AppDependencies

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                Text(InsightsCopy.pinIntro)
                    .font(.system(size: 14))
                    .foregroundStyle(DS.ink2)
                    .padding(.bottom, 14)

                modeSwitch

                if model.pinForm.mode == .event {
                    fieldLabel("Event")
                    chipRow(events: model.pinForm.events)
                    fieldLabel("Tracker")
                    chipRow(trackers: model.pinForm.trackers,
                            selected: model.pinForm.trackerID,
                            axid: AXID.pinsheetTracker) {
                        model.pinForm.selectTracker($0)
                    }
                    fieldLabel("Timing")
                    VStack(spacing: 8) {
                        stepRow(label: "Comparison window",
                                value: model.pinForm.windowLabel,
                                valueAXID: AXID.pinsheetWindow,
                                minusAXID: AXID.pinsheetWindowMinus,
                                plusAXID: AXID.pinsheetWindowPlus) { up in
                            model.pinForm.stepWindow(up: up)
                        }
                        stepRow(label: "Delay after event",
                                value: model.pinForm.lagLabel,
                                valueAXID: AXID.pinsheetLag,
                                minusAXID: AXID.pinsheetLagMinus,
                                plusAXID: AXID.pinsheetLagPlus) { up in
                            model.pinForm.stepLag(up: up)
                        }
                    }
                    Text(model.pinForm.explainer)
                        .font(.system(size: 12.5))
                        .foregroundStyle(DS.ink3)
                        .lineSpacing(2)
                        .padding(.top, 8)
                } else {
                    fieldLabel("First tracker")
                    chipRow(trackers: model.pinForm.trackers,
                            selected: model.pinForm.firstID,
                            axid: AXID.pinsheetFirst) {
                        model.pinForm.selectFirst($0)
                    }
                    fieldLabel("Second tracker")
                    chipRow(trackers: model.pinForm.secondOptions,
                            selected: model.pinForm.secondID,
                            axid: AXID.pinsheetSecond) {
                        model.pinForm.selectSecond($0)
                    }
                }

                fieldLabel("Result")
                preview

                PrimaryButton(title: InsightsCopy.pinButton,
                              disabled: !model.canPin,
                              axid: AXID.pinsheetSave) {
                    model.pinCurrent(deps)
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(DS.surface)
        .accessibilityElement(children: .contain)
        .axid("screen.pinsheet")
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
    }

    // ── header ─────────────────────────────────────────────────

    private var header: some View {
        HStack {
            Text(InsightsCopy.pinSheetTitle)
                .dsStyle(DesignTokens.Typography.sheetTitle)
            Spacer(minLength: 0)
            Button {
                model.pinSheetPresented = false
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 30)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.pinsheetClose)
        }
        .padding(.top, 18)
        .padding(.bottom, 6)
    }

    private func fieldLabel(_ text: String) -> some View {
        SectionLabel(text)
            .padding(.top, 20)
            .padding(.bottom, 10)
    }

    // ── mode switch ─────────────────────────────────

    private var modeSwitch: some View {
        HStack(spacing: 6) {
            ForEach(PinFormModel.Mode.allCases, id: \.self) { mode in
                segButton(mode)
            }
        }
        .padding(3)
        .background(DS.bg2)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func segButton(_ mode: PinFormModel.Mode) -> some View {
        let on = model.pinForm.mode == mode
        return Button {
            model.pinForm.selectMode(mode)
        } label: {
            Text(mode.label)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(on ? DS.ink : DS.ink3)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(on ? DS.surface : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .shadow(color: on ? Color(lightHex: "14120F", lightAlpha: 0.1,
                                          darkHex: "000000", darkAlpha: 0.3)
                                  : .clear,
                        radius: 1.5, x: 0, y: 1)
        }
        .buttonStyle(.press)
        .axid(AXID.pinsheetMode(mode.axKey))
    }

    // ── chip pickers (prototype ChipPick) ──────────────────────

    private func chipRow(events: [PinFormModel.EventOption]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(events) { option in
                chip(emoji: option.emoji, text: option.title,
                     on: model.pinForm.eventID == option.id,
                     accent: DS.coral, accentCSS: "var(--coral)",
                     axid: AXID.pinsheetEvent(option.axKey)) {
                    model.pinForm.selectEvent(option.id)
                }
            }
        }
    }

    private func chipRow(trackers: [PinFormModel.TrackerOption],
                         selected: UUID?,
                         axid: @escaping (String) -> String,
                         onPick: @escaping (UUID) -> Void) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(trackers) { option in
                chip(emoji: option.emoji, text: option.name,
                     on: selected == option.id,
                     accent: DS.teal, accentCSS: "var(--teal)",
                     axid: axid(option.axKey)) {
                    onPick(option.id)
                }
            }
        }
    }

    /// the prototype’s ChipPick: emoji + name, selected = 16% accent fill +
    /// 1.5pt accent border; unselected = surface-2 + hairline.
    private func chip(emoji: String, text: String, on: Bool,
                      accent: Color, accentCSS: String, axid: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(emoji).font(.system(size: 15))
                Text(text)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? DS.ink : DS.ink2)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(on ? DS.tileFill(css: accentCSS) : DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(on ? accent : DS.hairline2,
                                  lineWidth: on ? 1.5 : 1)
            }
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    // ── timing steppers ─────────────────────────────

    private func stepRow(label: String, value: String,
                         valueAXID: String, minusAXID: String,
                         plusAXID: String,
                         step: @escaping (Bool) -> Void) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(DS.ink)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                stepButton(symbol: "minus", axid: minusAXID) { step(false) }
                Text(value)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(DS.ink)
                    .frame(minWidth: 64)
                    .axid(valueAXID)
                stepButton(symbol: "plus", axid: plusAXID) { step(true) }
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    private func stepButton(symbol: String, axid: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(symbol))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(DS.ink2)
                .frame(width: 34, height: 34)
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: 1)
                }
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    // ── live Result preview (three states) ───────────

    @ViewBuilder
    private var preview: some View {
        Group {
            if !model.pinForm.isComplete {
                previewPlaceholder(InsightsCopy.pinPickBoth)
            } else if let data = model.pinPreview {
                VStack(alignment: .leading, spacing: 8) {
                    SigPill(sigText: data.sigText, confText: data.confText)
                    Text(data.line)
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                previewPlaceholder(InsightsCopy.pinInsufficient)
            }
        }
        .accessibilityElement(children: .contain)
        .axid(AXID.pinsheetPreview)
    }

    private func previewPlaceholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(DS.ink3)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(18)
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
