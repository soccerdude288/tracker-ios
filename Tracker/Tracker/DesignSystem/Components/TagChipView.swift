// TagChipView.swift — `TagChip`.
// Emoji + label pill, radius 11.
//   selected: teal-soft fill, teal 30% border, teal-ink text, trailing ✕
//   suggest:  same chrome, label prefixed "+ ", tap adds
//   dim:      surface fill, hairline border, ink-2 text
// Static: tap/remove handlers are plain optional closures (no state).

import SwiftUI
import TrackerViewState

struct TagChip: View {
    enum Style {
        case selected
        case suggest
        case dim
    }

    let emoji: String
    let label: String
    var style: Style = .dim
    var axid: String?
    var onTap: (() -> Void)?
    var onRemove: (() -> Void)?

    private var textColor: Color { style == .dim ? DS.ink2 : DS.tealInk }

    var body: some View {
        Button(action: { onTap?() }) {
            HStack(spacing: 5) {
                Text(emoji).font(.system(size: 14))
                Text(style == .suggest ? "+ \(label)" : label)
                    .dsStyle(DesignTokens.Typography.caption, color: textColor)
                    .fontWeight(.semibold)
                if style == .selected, let onRemove {
                    Button(action: onRemove) {
                        Image(systemName: DS.symbol("close"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DS.tealInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, style == .selected ? 6 : 7)
            .padding(.leading, style == .selected ? 11 : 12)
            .padding(.trailing, style == .selected ? 8 : 12)
            .background(style == .dim ? DS.surface : DS.tealSoft)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.chip, style: .continuous)
                    .strokeBorder(style == .dim ? DS.hairline : DS.tagChipSelectedBorder,
                                  lineWidth: 1)
            }
        }
        .buttonStyle(.press)
        .allowsHitTesting(onTap != nil || onRemove != nil)
        .axid(axid)
    }
}
