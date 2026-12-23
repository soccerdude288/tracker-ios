// HealthBadgeView.swift — `HealthBadge`. "❤️ Health" pill; fill =
// precomputed color-mix(coral 12%, surface), coral-ink text, 11–12/680,
// radius 8.

import SwiftUI
import TrackerViewState

struct HealthBadge: View {
    var small: Bool = false
    var axid: String?

    var body: some View {
        HStack(spacing: 4) {
            Text("❤️").font(.system(size: small ? 10 : 11))
            Text("Health")
                .font(.system(size: small ? 11 : 12, weight: .bold))
                .foregroundStyle(DS.coralInk)
        }
        .padding(.vertical, small ? 2 : 3)
        .padding(.horizontal, small ? 7 : 9)
        .background(DS.healthBadgeFill)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .axid(axid)
        .accessibilityLabel("Synced from Apple Health")
    }
}
