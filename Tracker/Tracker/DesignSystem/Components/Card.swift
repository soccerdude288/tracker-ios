// Card.swift — the standard card container (cards radius 18, surface fill,
// hairline-2 border; list containers pass radius 20).

import SwiftUI
import TrackerViewState

struct Card<Content: View>: View {
    var radius: Double = DesignTokens.Radius.card
    var fill: Color = DS.surface
    var axid: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
            .axid(axid)
    }
}
