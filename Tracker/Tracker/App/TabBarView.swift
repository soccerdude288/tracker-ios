// TabBarView.swift — the custom floating tab bar: floating capsule, radius
// 26 (Radius.tabBar), height 60 (Metrics.tabBarHeight), 14 pt side margins,
// ultra-thin-material blur over an 80% surface tint, hairline-2 border, soft
// drop shadow; 4 items Today/Trackers/Insights/Events. Active item = teal icon +
// 10.5/700 label; inactive = ink-3. A bottom gradient scrim fades the content
// into --bg underneath the bar.

import SwiftUI
import TrackerViewState

struct TabBarView: View {
    @Binding var selected: AppTab

    private let sideMargin: Double = 14

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                item(tab)
            }
        }
        .frame(height: DesignTokens.Metrics.tabBarHeight)
        .background {
            let shape = RoundedRectangle(cornerRadius: DesignTokens.Radius.tabBar,
                                         style: .continuous)
            shape.fill(.ultraThinMaterial)
            shape.fill(DS.surface.opacity(0.8))
        }
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.tabBar, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .shadow(color: Color(lightHex: "14120F", lightAlpha: 0.18,
                             darkHex: "000000", darkAlpha: 0.4),
                radius: 12, y: 6)
        .padding(.horizontal, sideMargin)
        .padding(.top, 8)
        .background {
            // Bottom scrim: linear-gradient(to top, var(--bg) 55%, transparent).
            LinearGradient(
                stops: [
                    .init(color: DS.bg.opacity(0), location: 0),
                    .init(color: DS.bg, location: 0.45),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabbar")
    }

    private func item(_ tab: AppTab) -> some View {
        let on = selected == tab
        return Button {
            selected = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: DS.symbol(tab.iconName))
                    .font(.system(size: 19, weight: on ? .semibold : .regular))
                Text(tab.title)
                    .font(.system(size: DesignTokens.Typography.tabLabel.size,
                                  weight: on ? .bold : .medium))
                    .tracking(0.1)
            }
            .foregroundStyle(on ? DS.teal : DS.ink3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .axid(tab.axid)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

#Preview {
    @Previewable @State var selected = AppTab.today
    ZStack(alignment: .bottom) {
        DS.bg.ignoresSafeArea()
        TabBarView(selected: $selected)
    }
}
