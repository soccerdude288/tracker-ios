// StatTile.swift — TrackerDetail stat tile. Surface, radius 15, hairline-2
// border; label 12.5/600 ink-3 over value 19/740 ink.

import SwiftUI
import TrackerViewState

struct StatTile: View {
    let label: String
    let value: String
    var axid: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .dsStyle(DesignTokens.Typography.micro, color: DS.ink3)
            Text(value)
                .dsStyle(DesignTokens.Typography.statValue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.statTile, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.statTile, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        // combine FIRST, then identify — the reverse order leaves the id on
        // both the combined element and its inner child, making AXID queries
        // ambiguous ("Multiple matching elements") in XCUITest.
        .accessibilityElement(children: .combine)
        .axid(axid)
    }
}
