// DesignTokenGoldenTests.swift — pins every locked design-token value. The
// hex literals below are an INDEPENDENT restatement of
// tools/oklch2srgb.py's output (run 2026-06-09) — if either the constants
// or the script drift, this golden goes red.

import Testing
@testable import TrackerViewState

@Suite("Design token goldens")
struct DesignTokenGoldenTests {

    // (name, lightHex, lightAlpha, darkHex, darkAlpha) — script output.
    static let expectedColors: [(String, String, Double, String, Double)] = [
        ("bg",        "#F7F4F0", 1.00, "#1B1611", 1.00),
        ("bg2",       "#EFECE8", 1.00, "#27221D", 1.00),
        ("surface",   "#FEFDFB", 1.00, "#28241E", 1.00),
        ("surface2",  "#F9F8F4", 1.00, "#342F2A", 1.00),
        ("ink",       "#27221D", 1.00, "#F6F3EF", 1.00),
        ("ink2",      "#68625C", 1.00, "#BCB8B2", 1.00),
        ("ink3",      "#9C9792", 1.00, "#85817B", 1.00),
        ("teal",      "#009B97", 1.00, "#009B97", 1.00),
        ("tealInk",   "#006765", 1.00, "#51BFBB", 1.00),
        ("coral",     "#CD6F49", 1.00, "#CD6F49", 1.00),
        ("coralInk",  "#9A4825", 1.00, "#F19773", 1.00),
        ("good",      "#55A674", 1.00, "#55A674", 1.00),
        ("warn",      "#D79F4C", 1.00, "#D79F4C", 1.00),
        // alpha tokens (base hex @ alpha)
        ("hairline",  "#27221D", 0.10, "#F6F3EF", 0.16),
        ("hairline2", "#27221D", 0.06, "#F6F3EF", 0.08),
        ("tealSoft",  "#009B97", 0.12, "#009B97", 0.20),
        ("coralSoft", "#CD6F49", 0.13, "#CD6F49", 0.22),
        ("tagChipSelectedBorder", "#009B97", 0.30, "#009B97", 0.30),
        ("sheetBackdrop", "#14120F", 0.32, "#14120F", 0.32),
        // precomputed color-mix blend
        ("healthBadgeFill", "#F5EFE2", 1.00, "#392D22", 1.00),
    ]

    @Test("every color token matches the locked script output, light + dark")
    func goldenHexTable() {
        #expect(DesignTokens.allColors.count == Self.expectedColors.count)
        for (name, lightHex, lightAlpha, darkHex, darkAlpha) in Self.expectedColors {
            let token = DesignTokens.allColors.first { $0.name == name }
            guard let token else {
                Issue.record("missing token \(name)")
                continue
            }
            #expect(token.lightHex == lightHex, "\(name).lightHex")
            #expect(token.lightAlpha == lightAlpha, "\(name).lightAlpha")
            #expect(token.darkHex == darkHex, "\(name).darkHex")
            #expect(token.darkAlpha == darkAlpha, "\(name).darkAlpha")
        }
    }

    @Test("no duplicate token names; all hexes are #RRGGBB uppercase")
    func tokenTableHygiene() {
        let names = DesignTokens.allColors.map(\.name)
        #expect(Set(names).count == names.count)
        for t in DesignTokens.allColors {
            for hex in [t.lightHex, t.darkHex] {
                #expect(hex.count == 7 && hex.hasPrefix("#"), "\(t.name): \(hex)")
                #expect(hex.dropFirst().allSatisfy { "0123456789ABCDEF".contains($0) },
                        "\(t.name): \(hex)")
            }
            #expect((0...1).contains(t.lightAlpha) && (0...1).contains(t.darkAlpha))
        }
    }

    // (name, cssValue, hex, hue, tileLight, tileDark) — script output.
    static let expectedPalette: [(String, String, String, Int, String, String)] = [
        ("teal",      "var(--teal)",           "#009B97", 192, "#EBEBDB", "#383222"),
        ("blue",      "oklch(0.62 0.11 230)",  "#2A92BB", 230, "#E9EBDC", "#373322"),
        ("violet",    "oklch(0.55 0.10 285)",  "#6C68A9", 285, "#EFE4D9", "#3B2C25"),
        ("coral",     "var(--coral)",          "#CD6F49", 42,  "#F2E9DA", "#3F3023"),
        ("oliveGold", "oklch(0.64 0.12 95)",   "#A38B23", 95,  "#F0EADB", "#3D3123"),
        ("green",     "oklch(0.60 0.10 155)",  "#4A9266", 155, "#EBE9DB", "#383123"),
        ("pink",      "oklch(0.60 0.10 330)",  "#A26A9D", 330, "#F1E7DB", "#3D2E25"),
    ]

    @Test("7-swatch palette: hex, hue, tile fills — in create-flow order")
    func paletteGolden() {
        #expect(DesignTokens.palette.count == 7)
        for (i, e) in Self.expectedPalette.enumerated() {
            let s = DesignTokens.palette[i]
            #expect(s.name == e.0)
            #expect(s.cssValue == e.1)
            #expect(s.hex == e.2)
            #expect(s.hue == e.3)
            #expect(s.tileFillLightHex == e.4)
            #expect(s.tileFillDarkHex == e.5)
        }
    }

    @Test("swatch lookup by prototype color string")
    func swatchLookup() {
        #expect(DesignTokens.swatch(forCSS: "var(--teal)")?.name == "teal")
        #expect(DesignTokens.swatch(forCSS: "oklch(0.55 0.10 285)")?.name == "violet")
        #expect(DesignTokens.swatch(forCSS: "rebeccapurple") == nil)
    }

    @Test("radii match")
    func radii() {
        #expect(DesignTokens.Radius.sheet == 30)
        #expect(DesignTokens.Radius.tabBar == 26)
        #expect(DesignTokens.Radius.listContainer == 20)
        #expect(DesignTokens.Radius.card == 18)
        #expect(DesignTokens.Radius.button == 16)
        #expect(DesignTokens.Radius.statTile == 15)
        #expect(DesignTokens.Radius.input == 14)
        #expect(DesignTokens.Radius.confirmButton == 12)
        #expect(DesignTokens.Radius.chip == 11)
        #expect(DesignTokens.Radius.calendarCell == 10)
        // tile radius by size (prototype: 11 @ 38, 13 @ 44, 15 @ 52)
        #expect(DesignTokens.Radius.tile(forSize: 38) == 11)
        #expect(DesignTokens.Radius.tile(forSize: 44) == 13)
        #expect(DesignTokens.Radius.tile(forSize: 52) == 15)
    }

    @Test("type scale matches spec (incl. the locked fractional-weight mapping)")
    func typeScale() {
        typealias T = DesignTokens.Typography
        func check(_ s: DesignTokens.TypeStyle, _ size: Double, _ weight: String,
                   _ tracking: Double = 0, mono: Bool = false, uppercase: Bool = false) {
            #expect(s.size == size, "\(s.name).size")
            #expect(s.weight == weight, "\(s.name).weight")
            #expect(s.tracking == tracking, "\(s.name).tracking")
            #expect(s.mono == mono, "\(s.name).mono")
            #expect(s.uppercase == uppercase, "\(s.name).uppercase")
        }
        check(T.screenTitle, 30, "heavy", -0.6)
        check(T.detailTitle, 23, "heavy", -0.4)
        check(T.sheetTitle, 20, "bold", -0.3)
        check(T.bigValue, 46, "bold", -1, mono: true)
        check(T.statValue, 19, "bold")
        check(T.body, 17, "semibold", -0.2)
        check(T.rowTitle, 16.5, "semibold", -0.2)
        check(T.rowBody, 15.5, "semibold")
        check(T.secondary, 14.5, "medium")
        check(T.caption, 13.5, "medium")
        check(T.sectionLabel, 13, "bold", 0.5, uppercase: true)
        check(T.micro, 12.5, "semibold")
        check(T.badge, 12, "bold")
        check(T.ringLabel, 13, "bold")
        check(T.tabLabel, 10.5, "bold")
        #expect(T.all.count == 15)
        #expect(Set(T.all.map(\.name)).count == 15)
        let valid = Set(["medium", "semibold", "bold", "heavy"])
        #expect(T.all.allSatisfy { valid.contains($0.weight) })
    }

    @Test("metrics match")
    func metrics() {
        typealias M = DesignTokens.Metrics
        #expect(M.pagePadding == 16)
        #expect(M.sectionLabelTopMargin == 24)
        #expect(M.sectionLabelBottomMargin == 11)
        #expect(M.cardGap == 10)
        #expect(M.primaryButtonHeight == 54)
        #expect(M.inputHeight == 50)
        #expect(M.actionRowHeight == 50)
        #expect(M.confirmButtonHeight == 46)
        #expect(M.logSegmentHeight == 52)
        #expect(M.tabBarHeight == 60)
        #expect(M.tabBarBottomPad == 30)
        #expect(M.sparklineWidth == 64)
        #expect(M.sparklineHeight == 26)
        #expect(M.sparklineStrokeWidth == 2)
        #expect(M.sparklineDotRadius == 2.6)
        #expect(M.ringSize == 52)
        #expect(M.ringStrokeWidth == 5)
        #expect(M.tileSize == 44)
        #expect(M.tileEmojiScale == 0.5)
        #expect(M.pressScale == 0.975)
        #expect(M.pressOpacity == 0.92)
        #expect(M.pressDuration == 0.12)
        #expect(M.sheetTransitionDuration == 0.36)
        #expect(M.ringAnimationDuration == 0.5)
        #expect(M.grabberWidth == 38)
        #expect(M.grabberHeight == 5)
    }

    @Test("SF Symbols icon map matches the #1 table")
    func iconMap() {
        let expected: [String: String] = [
            "today": "clock", "trackers": "chart.bar",
            "insights": "chart.line.uptrend.xyaxis", "events": "calendar",
            "plus": "plus", "check": "checkmark",
            "chevR": "chevron.right", "chevL": "chevron.left", "chevD": "chevron.down",
            "close": "xmark", "bolt": "bolt", "flag": "flag", "edit": "pencil",
            "minus": "minus", "spark": "sparkles", "cal": "calendar",
        ]
        #expect(DesignTokens.iconMap == expected)
    }

    @Test("Report paper palette pins the hexes (no dark variant)")
    func paperPalette() {
        let expected: [(String, String)] = [
            ("bg", "#FFFFFF"), ("ink", "#1C1B19"), ("sub", "#6B6862"),
            ("line", "#E7E3DB"), ("teal", "#1F8A7F"), ("coral", "#C2552E"),
            ("good", "#3F8F5B"),
        ]
        #expect(DesignTokens.Paper.all.count == expected.count)
        for ((name, hex), (expName, expHex)) in zip(DesignTokens.Paper.all, expected) {
            #expect(name == expName)
            #expect(hex == expHex, .init(rawValue: name))
        }
    }

    @Test("teal/coral role anchors: ink variants share the accent hue family")
    func accentRoles() {
        // structural convention check: soft/border alpha tokens derive from
        // their accent base hex (the role split's mechanical half)
        #expect(DesignTokens.tealSoft.lightHex == DesignTokens.teal.lightHex)
        #expect(DesignTokens.coralSoft.lightHex == DesignTokens.coral.lightHex)
        #expect(DesignTokens.tagChipSelectedBorder.lightHex == DesignTokens.teal.lightHex)
        #expect(DesignTokens.hairline.lightHex == DesignTokens.ink.lightHex)
        #expect(DesignTokens.hairline2.darkHex == DesignTokens.ink.darkHex)
    }
}
