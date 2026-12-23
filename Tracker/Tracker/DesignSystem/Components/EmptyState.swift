// EmptyState.swift — minimal empty-state placeholder (the prototype has none
// because it always ships seeded data). Centered emoji + title (rowTitle,
// ink-2) + message (secondary, ink-3).

import SwiftUI
import TrackerViewState

struct EmptyState: View {
    let emoji: String
    let title: String
    var message: String?
    var axid: String?

    var body: some View {
        VStack(spacing: 8) {
            Text(emoji).font(.system(size: 34))
            Text(title)
                .dsStyle(DesignTokens.Typography.rowTitle, color: DS.ink2)
            if let message {
                Text(message)
                    .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, DesignTokens.Metrics.pagePadding)
        .axid(axid)
        .accessibilityElement(children: .combine)
    }
}
