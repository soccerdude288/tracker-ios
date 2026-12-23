// PressButtonStyle.swift — the standard press feedback: scale
// 0.975, opacity 0.92, 120 ms ease. Used by every tappable
// card/chip/button.

import SwiftUI
import TrackerViewState

struct PressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? DesignTokens.Metrics.pressScale : 1)
            .opacity(configuration.isPressed ? DesignTokens.Metrics.pressOpacity : 1)
            .animation(.easeInOut(duration: DesignTokens.Metrics.pressDuration),
                       value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressButtonStyle {
    /// `Button("…") {}.buttonStyle(.press)`
    static var press: PressButtonStyle { PressButtonStyle() }
}
