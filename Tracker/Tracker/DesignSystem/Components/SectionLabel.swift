// SectionLabel.swift — `SectionLabel` / `FieldLabel`. 13/680
// uppercase ink-3, +0.5 tracking; margins 24 top / 11 bottom are the
// caller's job (section spacing varies by screen).

import SwiftUI
import TrackerViewState

struct SectionLabel: View {
    let text: String
    var axid: String?

    init(_ text: String, axid: String? = nil) {
        self.text = text
        self.axid = axid
    }

    var body: some View {
        Text(text)
            .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .axid(axid)
    }
}
