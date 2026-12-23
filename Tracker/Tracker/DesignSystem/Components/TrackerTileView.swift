// TrackerTileView.swift — `Tile`. Rounded square; fill = tracker
// color mixed 16% into surface (precomputed per-swatch blends — iOS 17 has
// no color-mix); centered emoji at 50% of size; radius ≈ 11/13/15 by size
// (DesignTokens.Radius.tile(forSize:)).

import SwiftUI
import TrackerViewState

struct TrackerTile: View {
    let emoji: String
    /// Prototype color string ("var(--teal)", "oklch(0.62 0.11 230)", …).
    let colorCSS: String
    var size: Double = DesignTokens.Metrics.tileSize
    var axid: String?

    var body: some View {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.tile(forSize: size),
                         style: .continuous)
            .fill(DS.tileFill(css: colorCSS))
            .frame(width: size, height: size)
            .overlay {
                Text(emoji)
                    .font(.system(size: size * DesignTokens.Metrics.tileEmojiScale))
            }
            .accessibilityHidden(true)
            .axid(axid)
    }
}
