// RangeSwitcher.swift — the 1M/3M/6M/All segmented range control under the
// trend chart (prototype Insights screen). Pure selection state =
// ChartRange (TrackerViewState); reused by Insights. AXIDs:
// insights.range.<1m|3m|6m|all>.

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct RangeSwitcher: View {
    @Binding var selection: ChartRange

    var body: some View {
        HStack(spacing: 6) {
            ForEach(ChartRange.allCases, id: \.self) { range in
                segment(range)
            }
        }
        .padding(3)
        .background(DS.bg2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                    style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func segment(_ range: ChartRange) -> some View {
        let on = range == selection
        return Button {
            selection = range
        } label: {
            Text(range.label)
                .font(.system(size: DesignTokens.Typography.caption.size,
                              weight: .semibold))
                .foregroundStyle(on ? DS.ink : DS.ink3)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(on ? DS.surface : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .shadow(color: on ? Color(lightHex: "#14120F", lightAlpha: 0.1,
                                          darkHex: "#000000", darkAlpha: 0.1) : .clear,
                        radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.press)
        .axid(AXID.insightsRange(range.axidKey))
    }
}
