// DS.swift — SwiftUI mapping of the locked design tokens. The VALUES live
// in TrackerViewState/DesignTokens.swift (pure, Tier-0 tested); this file
// only adapts them to SwiftUI Color/Font. No color-space math happens here
// — hexes were converted offline by tools/oklch2srgb.py.

import SwiftUI
import TrackerViewState

// MARK: - hex parsing (string → components; not color-space math)

private func rgb255(_ hex: String) -> (CGFloat, CGFloat, CGFloat) {
    var s = Substring(hex)
    if s.hasPrefix("#") { s = s.dropFirst() }
    guard s.count == 6, let v = UInt32(s, radix: 16) else { return (0, 0, 0) }
    return (
        CGFloat((v >> 16) & 0xFF) / 255,
        CGFloat((v >> 8) & 0xFF) / 255,
        CGFloat(v & 0xFF) / 255
    )
}

extension UIColor {
    convenience init(dsHex hex: String, alpha: Double) {
        let (r, g, b) = rgb255(hex)
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension Color {
    /// Dynamic light/dark color from a locked token.
    init(token: DesignTokens.ColorToken) {
        self.init(lightHex: token.lightHex, lightAlpha: token.lightAlpha,
                  darkHex: token.darkHex, darkAlpha: token.darkAlpha)
    }

    init(lightHex: String, lightAlpha: Double = 1, darkHex: String, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(dsHex: darkHex, alpha: darkAlpha)
                : UIColor(dsHex: lightHex, alpha: lightAlpha)
        })
    }
}

// MARK: - DS namespace

enum DS {
    // colors
    static let bg = Color(token: DesignTokens.bg)
    static let bg2 = Color(token: DesignTokens.bg2)
    static let surface = Color(token: DesignTokens.surface)
    static let surface2 = Color(token: DesignTokens.surface2)
    static let ink = Color(token: DesignTokens.ink)
    static let ink2 = Color(token: DesignTokens.ink2)
    static let ink3 = Color(token: DesignTokens.ink3)
    static let hairline = Color(token: DesignTokens.hairline)
    static let hairline2 = Color(token: DesignTokens.hairline2)
    static let teal = Color(token: DesignTokens.teal)
    static let tealSoft = Color(token: DesignTokens.tealSoft)
    static let tealInk = Color(token: DesignTokens.tealInk)
    static let coral = Color(token: DesignTokens.coral)
    static let coralSoft = Color(token: DesignTokens.coralSoft)
    static let coralInk = Color(token: DesignTokens.coralInk)
    static let good = Color(token: DesignTokens.good)
    static let warn = Color(token: DesignTokens.warn)
    static let tagChipSelectedBorder = Color(token: DesignTokens.tagChipSelectedBorder)
    static let sheetBackdrop = Color(token: DesignTokens.sheetBackdrop)
    static let healthBadgeFill = Color(token: DesignTokens.healthBadgeFill)

    /// Tracker accent color for a prototype color string (7-swatch palette);
    /// falls back to teal for unknown strings.
    static func trackerColor(css: String) -> Color {
        guard let s = DesignTokens.swatch(forCSS: css) else { return teal }
        return Color(lightHex: s.hex, darkHex: s.hex)
    }

    /// Precomputed Tile fill — color-mix(in oklch, trackerColor 16%, surface).
    static func tileFill(css: String) -> Color {
        guard let s = DesignTokens.swatch(forCSS: css) else {
            return tileFill(swatch: DesignTokens.palette[0])
        }
        return tileFill(swatch: s)
    }

    static func tileFill(swatch: DesignTokens.PaletteSwatch) -> Color {
        Color(lightHex: swatch.tileFillLightHex, darkHex: swatch.tileFillDarkHex)
    }

    /// Font for a locked type style (weight names map per DesignTokens).
    static func font(_ style: DesignTokens.TypeStyle) -> Font {
        let weight: Font.Weight = switch style.weight {
        case "medium": .medium
        case "semibold": .semibold
        case "bold": .bold
        case "heavy": .heavy
        default: .regular
        }
        return Font.system(size: style.size, weight: weight,
                           design: style.mono ? .monospaced : .default)
    }

    /// SF Symbol name for a prototype icon name (spec #1 map).
    static func symbol(_ iconName: String) -> String {
        DesignTokens.iconMap[iconName] ?? "questionmark"
    }
}

// MARK: - accessibility identifier helper

extension View {
    /// Apply an AXID constant when present (primitives take optional ids;
    /// screens pass the constants).
    @ViewBuilder
    func axid(_ id: String?) -> some View {
        if let id {
            self.accessibilityIdentifier(id)
        } else {
            self
        }
    }
}

// MARK: - text style helper

extension Text {
    /// Apply a locked type style: font + tracking + uppercase.
    func dsStyle(_ style: DesignTokens.TypeStyle, color: Color = DS.ink) -> some View {
        self.textCase(style.uppercase ? .uppercase : nil)
            .font(DS.font(style))
            .tracking(style.tracking)
            .foregroundStyle(color)
    }
}
