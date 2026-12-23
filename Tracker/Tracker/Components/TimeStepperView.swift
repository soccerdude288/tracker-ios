// TimeStepperView.swift — compact −/+ reminder-time stepper.
// 30-minute steps, wraps across midnight, displays 12-hour h:mm AM/PM,
// stores "HH:mm" (tested on the pure TimeStepperModel).

import SwiftUI
import TrackerViewState

struct TimeStepperView: View {
    @Binding var model: TimeStepperModel
    var axid: String?

    var body: some View {
        HStack(spacing: 2) {
            stepButton(icon: "minus") { model.decrement() }
            Text(model.display)
                .dsStyle(DesignTokens.Typography.rowBody)
                .monospacedDigit()
                .frame(minWidth: 78)
            stepButton(icon: "plus") { model.increment() }
        }
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .axid(axid)
    }

    private func stepButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DS.ink2)
                .frame(width: 36, height: 38)
        }
        .buttonStyle(.press)
    }
}
