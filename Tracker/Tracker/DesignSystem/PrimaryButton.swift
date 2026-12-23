// PrimaryButton.swift — H 54, radius 16, white 17/650 label, fill
// = accent (default teal), soft drop shadow of the same color. Disabled:
// bg-2 fill, ink-3 label, no shadow, hit-testing off.

import SwiftUI
import TrackerViewState

struct PrimaryButton: View {
    let title: String
    var color: Color = DS.teal
    var disabled: Bool = false
    var axid: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .dsStyle(DesignTokens.Typography.body, color: disabled ? DS.ink3 : .white)
                .frame(maxWidth: .infinity)
                .frame(height: DesignTokens.Metrics.primaryButtonHeight)
                .background(disabled ? DS.bg2 : color)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.button, style: .continuous))
                .shadow(color: disabled ? .clear : color.opacity(0.45),
                        radius: 9, x: 0, y: 6)
        }
        .buttonStyle(.press)
        .disabled(disabled)
        .allowsHitTesting(!disabled)
        .axid(axid)
    }
}
