// DesignTokens.swift — the LOCKED design-token value tables.
//
// Every hex below was computed OFFLINE by `tools/oklch2srgb.py` (Ottosson
// OKLab matrices / CSS Color 4 sRGB transfer + CSS gamut mapping; see the
// script header for the math source) and is LOCKED here with the original
// oklch() string alongside. There is NO runtime color-space math anywhere —
// the app target maps these values to SwiftUI Color/Font, and
// TrackerViewStateTests/DesignTokenGoldenTests pins every value.
//
// This file is pure Swift (no SwiftUI/UIKit/Foundation-UI imports) so the
// table is testable in Tier 0 via `swift test`.

/// Namespace for all locked design-token values.
public enum DesignTokens {

    // ────────────────────────────────────────────────────────── colors

    /// One themed color: sRGB hex (`#RRGGBB`) + alpha per color scheme.
    public struct ColorToken: Sendable, Equatable {
        public let name: String
        public let lightHex: String
        public let lightAlpha: Double
        public let darkHex: String
        public let darkAlpha: Double

        public init(name: String, lightHex: String, lightAlpha: Double = 1,
                    darkHex: String, darkAlpha: Double = 1) {
            self.name = name
            self.lightHex = lightHex
            self.lightAlpha = lightAlpha
            self.darkHex = darkHex
            self.darkAlpha = darkAlpha
        }
    }

    // Base palette — spec (light) / (dark overrides).
    /// light oklch(0.968 0.006 80) · dark oklch(0.205 0.012 70)
    public static let bg = ColorToken(name: "bg", lightHex: "#F7F4F0", darkHex: "#1B1611")
    /// light oklch(0.945 0.007 80) · dark oklch(0.255 0.012 70)
    public static let bg2 = ColorToken(name: "bg2", lightHex: "#EFECE8", darkHex: "#27221D")
    /// light oklch(0.995 0.003 90) · dark oklch(0.262 0.012 70)
    public static let surface = ColorToken(name: "surface", lightHex: "#FEFDFB", darkHex: "#28241E")
    /// light oklch(0.978 0.005 85) · dark oklch(0.310 0.012 70)
    public static let surface2 = ColorToken(name: "surface2", lightHex: "#F9F8F4", darkHex: "#342F2A")
    /// light oklch(0.255 0.012 70) · dark oklch(0.965 0.006 80)
    public static let ink = ColorToken(name: "ink", lightHex: "#27221D", darkHex: "#F6F3EF")
    /// light oklch(0.50 0.012 70) · dark oklch(0.785 0.010 80)
    public static let ink2 = ColorToken(name: "ink2", lightHex: "#68625C", darkHex: "#BCB8B2")
    /// light oklch(0.68 0.010 70) · dark oklch(0.605 0.010 80)
    public static let ink3 = ColorToken(name: "ink3", lightHex: "#9C9792", darkHex: "#85817B")
    /// oklch(0.62 0.11 192) — unchanged in dark (gamut-mapped: true sRGB
    /// chroma 0.10997)
    public static let teal = ColorToken(name: "teal", lightHex: "#009B97", darkHex: "#009B97")
    /// light oklch(0.46 0.09 192) (gamut-mapped) · dark oklch(0.74 0.10 192)
    public static let tealInk = ColorToken(name: "tealInk", lightHex: "#006765", darkHex: "#51BFBB")
    /// oklch(0.64 0.13 42) — unchanged in dark
    public static let coral = ColorToken(name: "coral", lightHex: "#CD6F49", darkHex: "#CD6F49")
    /// light oklch(0.50 0.12 42) · dark oklch(0.76 0.12 42)
    public static let coralInk = ColorToken(name: "coralInk", lightHex: "#9A4825", darkHex: "#F19773")
    /// oklch(0.66 0.11 155) — unchanged in dark
    public static let good = ColorToken(name: "good", lightHex: "#55A674", darkHex: "#55A674")
    /// oklch(0.74 0.12 75) — unchanged in dark
    public static let warn = ColorToken(name: "warn", lightHex: "#D79F4C", darkHex: "#D79F4C")

    // Alpha tokens — translucent derivations of the base palette.
    /// ink @ 10% (light) / 16% (dark) — borders, dividers, grabber, ring track
    public static let hairline = ColorToken(
        name: "hairline", lightHex: ink.lightHex, lightAlpha: 0.10,
        darkHex: ink.darkHex, darkAlpha: 0.16)
    /// ink @ 6% (light) / 8% (dark) — subtle borders/dividers
    public static let hairline2 = ColorToken(
        name: "hairline2", lightHex: ink.lightHex, lightAlpha: 0.06,
        darkHex: ink.darkHex, darkAlpha: 0.08)
    /// teal @ 12% (light) / 20% (dark) — teal tint fills (selected tag chips)
    public static let tealSoft = ColorToken(
        name: "tealSoft", lightHex: teal.lightHex, lightAlpha: 0.12,
        darkHex: teal.darkHex, darkAlpha: 0.20)
    /// coral @ 13% (light) / 22% (dark) — coral tint fills
    public static let coralSoft = ColorToken(
        name: "coralSoft", lightHex: coral.lightHex, lightAlpha: 0.13,
        darkHex: coral.darkHex, darkAlpha: 0.22)
    /// color-mix(in oklch, teal 30%, transparent) — selected TagChip border
    public static let tagChipSelectedBorder = ColorToken(
        name: "tagChipSelectedBorder", lightHex: teal.lightHex, lightAlpha: 0.30,
        darkHex: teal.darkHex, darkAlpha: 0.30)
    /// rgba(20,18,15,0.32) — sheet backdrop (same both schemes)
    public static let sheetBackdrop = ColorToken(
        name: "sheetBackdrop", lightHex: "#14120F", lightAlpha: 0.32,
        darkHex: "#14120F", darkAlpha: 0.32)

    // Precomputed color-mix blends — iOS 17 has no color-mix().
    /// color-mix(in oklch, coral 12%, surface) — HealthBadge fill
    public static let healthBadgeFill = ColorToken(
        name: "healthBadgeFill", lightHex: "#F5EFE2", darkHex: "#392D22")

    /// Every ColorToken, for exhaustive golden / resolution tests.
    public static let allColors: [ColorToken] = [
        bg, bg2, surface, surface2, ink, ink2, ink3,
        teal, tealInk, coral, coralInk, good, warn,
        hairline, hairline2, tealSoft, coralSoft,
        tagChipSelectedBorder, sheetBackdrop, healthBadgeFill,
    ]

    // ───────────────────── doctor-report paper palette

    /// The report body's FIXED light "paper" palette — used regardless of
    /// the app's appearance setting, so the rendered report (and its PDF)
    /// is identical in dark mode. Hexes verbatim from the prototype
    /// PAPER constant; these are NOT ColorTokens because they have no dark
    /// variant by design.
    public enum Paper {
        public static let bg = "#FFFFFF"
        public static let ink = "#1C1B19"
        public static let sub = "#6B6862"
        public static let line = "#E7E3DB"
        public static let teal = "#1F8A7F"
        public static let coral = "#C2552E"
        public static let good = "#3F8F5B"

        /// name → hex, for exhaustive golden tests.
        public static let all: [(name: String, hex: String)] = [
            ("bg", bg), ("ink", ink), ("sub", sub), ("line", line),
            ("teal", teal), ("coral", coral), ("good", good),
        ]
    }

    // ─────────────────────────────────── 7-swatch tracker palette

    /// One create-flow palette swatch, with its precomputed Tile fill
    /// (color-mix(in oklch, swatch 16%, surface) per scheme — note: CSS
    /// oklch hue interpolation drags low-chroma blends toward the surface
    /// hue, so these fills are browser-faithful, not naive RGB blends).
    public struct PaletteSwatch: Sendable, Equatable {
        public let name: String
        /// The prototype color string (`var(--teal)` / `oklch(…)`) — the
        /// value demo trackers carry; use for swatch lookup.
        public let cssValue: String
        public let hex: String          // same in both schemes
        public let hue: Int             // Hue derivation (round(H))
        public let tileFillLightHex: String
        public let tileFillDarkHex: String

        public init(name: String, cssValue: String, hex: String, hue: Int,
                    tileFillLightHex: String, tileFillDarkHex: String) {
            self.name = name
            self.cssValue = cssValue
            self.hex = hex
            self.hue = hue
            self.tileFillLightHex = tileFillLightHex
            self.tileFillDarkHex = tileFillDarkHex
        }
    }

    /// Create-flow order (the prototype COLORS).
    public static let palette: [PaletteSwatch] = [
        PaletteSwatch(name: "teal", cssValue: "var(--teal)", hex: "#009B97", hue: 192,
                      tileFillLightHex: "#EBEBDB", tileFillDarkHex: "#383222"),
        PaletteSwatch(name: "blue", cssValue: "oklch(0.62 0.11 230)", hex: "#2A92BB", hue: 230,
                      tileFillLightHex: "#E9EBDC", tileFillDarkHex: "#373322"),
        PaletteSwatch(name: "violet", cssValue: "oklch(0.55 0.10 285)", hex: "#6C68A9", hue: 285,
                      tileFillLightHex: "#EFE4D9", tileFillDarkHex: "#3B2C25"),
        PaletteSwatch(name: "coral", cssValue: "var(--coral)", hex: "#CD6F49", hue: 42,
                      tileFillLightHex: "#F2E9DA", tileFillDarkHex: "#3F3023"),
        PaletteSwatch(name: "oliveGold", cssValue: "oklch(0.64 0.12 95)", hex: "#A38B23", hue: 95,
                      tileFillLightHex: "#F0EADB", tileFillDarkHex: "#3D3123"),
        PaletteSwatch(name: "green", cssValue: "oklch(0.60 0.10 155)", hex: "#4A9266", hue: 155,
                      tileFillLightHex: "#EBE9DB", tileFillDarkHex: "#383123"),
        PaletteSwatch(name: "pink", cssValue: "oklch(0.60 0.10 330)", hex: "#A26A9D", hue: 330,
                      tileFillLightHex: "#F1E7DB", tileFillDarkHex: "#3D2E25"),
    ]

    /// Resolve a prototype/tracker color string to its swatch (nil if custom —
    /// the create flow only ever produces the 7 above).
    public static func swatch(forCSS css: String) -> PaletteSwatch? {
        palette.first { $0.cssValue == css }
    }

    // ──────────────────────────────────────────────── radii

    public enum Radius {
        public static let sheet: Double = 30
        public static let tabBar: Double = 26
        public static let listContainer: Double = 20
        public static let card: Double = 18
        public static let button: Double = 16          // PrimaryButton, calendar container, timeline cards
        public static let statTile: Double = 15        // TrackerDetail stat tiles (the prototype)
        public static let input: Double = 14           // inputs, LogControl segments, action buttons, confirm panels
        public static let confirmButton: Double = 12
        public static let chip: Double = 11            // TagChip
        public static let calendarCell: Double = 10    // also emoji swatches, library-picker chips
        /// Tile corner radius by size (prototype: 11 @ 38, 13 @ 44, 15 @ 52 ≈
        /// 0.28×size)
        public static func tile(forSize size: Double) -> Double {
            switch size {
            case ..<41: 11
            case ..<48: 13
            default: 15
            }
        }
    }

    // ─────────────────────────────────────────── type scale

    /// Semantic weight names; the app maps them to Font.Weight. Fractional
    /// prototype weights map per the locked rule: 500–599 → medium · 600–679
    /// → semibold · 680–749 → bold · 750+ → heavy.
    public struct TypeStyle: Sendable, Equatable {
        public let name: String
        public let size: Double
        public let weight: String      // "medium" | "semibold" | "bold" | "heavy"
        public let tracking: Double
        public let mono: Bool
        public let uppercase: Bool

        public init(name: String, size: Double, weight: String, tracking: Double = 0,
                    mono: Bool = false, uppercase: Bool = false) {
            self.name = name
            self.size = size
            self.weight = weight
            self.tracking = tracking
            self.mono = mono
            self.uppercase = uppercase
        }
    }

    public enum Typography {
        /// 30 / 780 / −0.6 — "Good afternoon", "Trackers", "Events"
        public static let screenTitle = TypeStyle(name: "screenTitle", size: 30, weight: "heavy", tracking: -0.6)
        /// 23 / 760 / −0.4 — detail sheet headers
        public static let detailTitle = TypeStyle(name: "detailTitle", size: 23, weight: "heavy", tracking: -0.4)
        /// 20 / 700 / −0.3 — Sheet title row
        public static let sheetTitle = TypeStyle(name: "sheetTitle", size: 20, weight: "bold", tracking: -0.3)
        /// 46 / 720 mono / −1 — number LogControl value
        public static let bigValue = TypeStyle(name: "bigValue", size: 46, weight: "bold", tracking: -1, mono: true)
        /// 19 / 740 — stat tile value
        public static let statValue = TypeStyle(name: "statValue", size: 19, weight: "bold")
        /// 17 / 650 — text fields, PrimaryButton
        public static let body = TypeStyle(name: "body", size: 17, weight: "semibold", tracking: -0.2)
        /// 16.5 / 620 / −0.2 — card & list-row titles
        public static let rowTitle = TypeStyle(name: "rowTitle", size: 16.5, weight: "semibold", tracking: -0.2)
        /// 15.5 / 640 — values, action buttons
        public static let rowBody = TypeStyle(name: "rowBody", size: 15.5, weight: "semibold")
        /// 14.5 / 500 — descriptions, subtitles
        public static let secondary = TypeStyle(name: "secondary", size: 14.5, weight: "medium")
        /// 13.5 — cues, timeline notes, chips
        public static let caption = TypeStyle(name: "caption", size: 13.5, weight: "medium")
        /// 13 / 680 UPPERCASE / +0.5 — SectionLabel, FieldLabel
        public static let sectionLabel = TypeStyle(name: "sectionLabel", size: 13, weight: "bold", tracking: 0.5, uppercase: true)
        /// 12.5 / 640 — sparkline value label, stat tile label
        public static let micro = TypeStyle(name: "micro", size: 12.5, weight: "semibold")
        /// 12 / 680 — badges (HealthBadge)
        public static let badge = TypeStyle(name: "badge", size: 12, weight: "bold")
        /// 13 / 740 — progress-ring center text
        public static let ringLabel = TypeStyle(name: "ringLabel", size: 13, weight: "bold")
        /// 10.5 / 700 — tab labels
        public static let tabLabel = TypeStyle(name: "tabLabel", size: 10.5, weight: "bold")

        public static let all: [TypeStyle] = [
            screenTitle, detailTitle, sheetTitle, bigValue, statValue, body,
            rowTitle, rowBody, secondary, caption, sectionLabel, micro, badge,
            ringLabel, tabLabel,
        ]
    }

    // ─────────────────────────────────────────── metrics

    public enum Metrics {
        public static let pagePadding: Double = 16
        public static let sectionLabelTopMargin: Double = 24
        public static let sectionLabelBottomMargin: Double = 11
        public static let cardGap: Double = 10
        public static let primaryButtonHeight: Double = 54
        public static let inputHeight: Double = 50
        public static let actionRowHeight: Double = 50
        public static let confirmButtonHeight: Double = 46
        public static let logSegmentHeight: Double = 52
        public static let tabBarHeight: Double = 60
        public static let tabBarBottomPad: Double = 30
        public static let sparklineWidth: Double = 64
        public static let sparklineHeight: Double = 26
        public static let sparklineStrokeWidth: Double = 2
        public static let sparklineDotRadius: Double = 2.6
        public static let ringSize: Double = 52
        public static let ringStrokeWidth: Double = 5
        public static let tileSize: Double = 44
        public static let tileEmojiScale: Double = 0.5  // emoji font = 0.5 × tile size
        public static let pressScale: Double = 0.975
        public static let pressOpacity: Double = 0.92
        public static let pressDuration: Double = 0.12
        public static let sheetTransitionDuration: Double = 0.36
        public static let ringAnimationDuration: Double = 0.5
        public static let grabberWidth: Double = 38
        public static let grabberHeight: Double = 5
    }

    // ────────────────────────────────── SF Symbols icon map

    /// Prototype `Icon` name → SF Symbol.
    public static let iconMap: [String: String] = [
        "today": "clock",
        "trackers": "chart.bar",
        "insights": "chart.line.uptrend.xyaxis",
        "events": "calendar",
        "plus": "plus",
        "check": "checkmark",
        "chevR": "chevron.right",
        "chevL": "chevron.left",
        "chevD": "chevron.down",
        "close": "xmark",
        "bolt": "bolt",
        "flag": "flag",
        "edit": "pencil",
        "minus": "minus",
        "spark": "sparkles",
        "cal": "calendar",
    ]
}
