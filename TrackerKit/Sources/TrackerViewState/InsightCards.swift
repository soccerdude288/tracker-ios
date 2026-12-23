// InsightCards.swift — pure display formatters + card payloads for the
// Insights card sections (the prototype SigPill/StatGrid/EventImpactCard/
// ConnectionCard/FactorCard/PatternCard + the Suggested-to-track cards).
// VALUES come from the stats engine via InsightsCardsBuilder
// (TrackerSnapshot) — this file owns only the pure label derivations (the
// EventImpactCardData placement rule).

import TrackerDomain

// MARK: - Shared formatters

public enum InsightFormat {

    /// JS `Math.round` — half-up toward +∞ (Math.round(-8.5) = -8).
    static func jsRound(_ x: Double) -> Int {
        Int((x + 0.5).rounded(.down))
    }

    /// p-value formatting: `p < 0.001` → the string `"<0.001"`, otherwise
    /// `p.toFixed(3)`.
    public static func pLabel(_ p: Double) -> String {
        p < 0.001 ? "<0.001" : String(format: "%.3f", p)
    }

    /// Delta formatting: `"{↑|↓}{abs(round(delta·100))}%"`. Up is "worse"
    /// (coral), down "better" (green) on impact/factor cards.
    public static func deltaLabel(_ delta: Double) -> String {
        "\(delta > 0 ? "↑" : "↓")\(abs(jsRound(delta * 100)))%"
    }

    /// `fmtAvg(t, a)` — raw average per kind, all five branches: nil → "—";
    /// yesno → "{round(a·100)}% of days"; options → label at clamp(round(a),
    /// 0, n−1); number → toFixed(1)+unit; scale → toFixed(1). (JS falls
    /// through to toFixed(1) for anything else — mirrored.)
    public static func fmtAvg(_ t: TrackerSpec, _ a: Double?) -> String {
        guard let a else { return "—" }
        switch t.kind {
        case .yesno:
            return "\(jsRound(a * 100))% of days"
        case .options:
            guard let options = t.options, !options.isEmpty else { return "—" }
            return options[max(0, min(options.count - 1, jsRound(a)))]
        case .number:
            return String(format: "%.1f", a) + (t.unit ?? "")
        default:
            return String(format: "%.1f", a)
        }
    }

    /// `wkLabel(d)` → `"{max(1, round(d/7))} wks"`, nil → 42.
    public static func wkLabel(_ d: Int?) -> String {
        "\(max(1, jsRound(Double(d ?? 42) / 7))) wks"
    }

    /// Tag slug: label lowercased with ALL whitespace removed — JS
    /// `label.toLowerCase().replace(/\s+/g,'')` ("Poor sleep" →
    /// "poorsleep"). `\s` covers newlines/tabs/unicode spaces, mirrored via
    /// the whitespacesAndNewlines character set.
    public static func tagSlug(_ label: String) -> String {
        label.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }

    /// Connection strength buckets: |r| ≥ 0.5 strong, ≥ 0.3 moderate, else
    /// weak.
    public static func strengthLabel(_ r: Double) -> String {
        abs(r) >= 0.5 ? "strong" : abs(r) >= 0.3 ? "moderate" : "weak"
    }

    /// stats.js DOW_FULL — PLURAL weekday names ("Mondays"), Sun-first.
    public static let weekdayFull = [
        "Sundays", "Mondays", "Tuesdays", "Wednesdays",
        "Thursdays", "Fridays", "Saturdays",
    ]
    /// Single-letter weekday labels for the 7-bar mini chart.
    public static let weekdayLetters = ["S", "M", "T", "W", "T", "F", "S"]
}

// MARK: - Exact copy

public enum InsightsCopy {
    /// Dashed-placeholder empty states — verbatim.
    public static let impactsEmpty = "No significant event impacts yet."
    public static let connectionsEmpty = "No strong connections found."
    public static let factorsEmpty =
        "Tag your check-ins (or mention things in notes) to surface factors."
    public static let patternsEmpty = "Keep logging to reveal patterns."
    /// Connection-card footnote — verbatim.
    public static let connectionFootnote =
        "Pearson correlation across days both were logged. Correlation isn’t causation."
    /// The screen-level caveat — verbatim.
    public static let caveat =
        "Associations are statistical and do not establish causation."
    /// Section titles (counts appended live; Suggested carries NO count
    /// per the section list).
    public static let impactsTitle = "Event impact"
    public static let connectionsTitle = "Connections between trackers"
    public static let factorsTitle = "Factors from your notes & tags"
    public static let suggestedTitle = "Suggested to track"
    public static let patternsTitle = "Patterns"
    /// Suggestion-card action labels.
    public static let makeTracker = "Make tracker"
    public static let logAsEvent = "Log as event"
    /// Pin-a-link copy, verbatim from the prototype.
    public static let pinnedTitle = "Pinned by you"
    public static let pinSheetTitle = "Pin a link"
    public static let pinIntro =
        "Force-check any pairing — even ones the engine didn’t surface."
    public static let pinPickBoth = "Pick both to preview the statistics."
    public static let pinInsufficient = "Not enough overlapping data yet."
    public static let pinButton = "Pin this link"
    public static let removePin = "Remove pin"
}

// MARK: - Connection card payload

/// One tracker↔tracker connection card. Engine values arrive pre-formatted
/// from the builder; this type stores display state only.
public struct ConnectionCardData: Sendable, Equatable, Identifiable {
    public let aAXKey: String
    public let bAXKey: String
    public let aEmoji: String
    public let bEmoji: String
    public let aColorCSS: String
    public let bColorCSS: String
    /// `"{a.name} & {b.name}"`.
    public let headline: String
    public let sigText: String        // "Strong"
    public let confText: String       // "99% conf."
    /// `"r {+|−}{r.toFixed(2)}"` — formatted by the builder (single source:
    /// InsightsChartDerivation.rBadgeText).
    public let rText: String
    public let isPositive: Bool
    /// |r| for the signed strength meter (fill = |r|·50% of track).
    public let absR: Double
    /// `"Higher {a} tends to go with {higher|lower} {b}."`.
    public let sentence: String
    public let strengthText: String   // strong/moderate/weak
    public let pText: String
    public let daysText: String       // n overlapping days

    public var id: String { "\(aAXKey).\(bAXKey)" }

    public init(aAXKey: String, bAXKey: String,
                aEmoji: String, bEmoji: String,
                aColorCSS: String, bColorCSS: String,
                aName: String, bName: String,
                rText: String, r: Double, n: Int, p: Double,
                conf: Int, sigLabel: String) {
        self.aAXKey = aAXKey
        self.bAXKey = bAXKey
        self.aEmoji = aEmoji
        self.bEmoji = bEmoji
        self.aColorCSS = aColorCSS
        self.bColorCSS = bColorCSS
        self.headline = "\(aName) & \(bName)"
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."
        self.rText = rText
        self.isPositive = r > 0
        self.absR = abs(r)
        self.sentence = "Higher \(aName.lowercased()) tends to go with "
            + "\(r > 0 ? "higher" : "lower") \(bName.lowercased())."
        self.strengthText = InsightFormat.strengthLabel(r)
        self.pText = InsightFormat.pLabel(p)
        self.daysText = "\(n)"
    }
}

// MARK: - Pattern card payload

/// One pattern card — weekday or recent-trend subtype, non-expandable.
public struct PatternCardData: Sendable, Equatable, Identifiable {
    public enum Detail: Sendable, Equatable {
        /// Weekday mini chart: per-weekday raw means (nil = no data → 2pt
        /// hairline stub) + the peak index (full-color bar, bold label).
        case weekday(avgs: [Double?], hiIndex: Int)
        /// Trend: delta % on the right (up coral / down green).
        case trend(deltaText: String, isUp: Bool)
    }

    public let trackerAXKey: String
    /// AXID kind segment — "weekday" | "trend".
    public let kind: String
    public let emoji: String
    public let name: String
    public let colorCSS: String
    public let headline: String
    public let subtitle: String
    public let detail: Detail

    public var id: String { "\(trackerAXKey).\(kind)" }

    /// Weekday pattern.
    public init(weekday spec: TrackerSpec, trackerAXKey: String,
                hi: Int, lo: Int, avgs: [Double?]) {
        self.trackerAXKey = trackerAXKey
        self.kind = "weekday"
        self.emoji = spec.emoji
        self.name = spec.name
        self.colorCSS = spec.color
        self.headline = "\(spec.name) peaks on \(InsightFormat.weekdayFull[hi])"
        self.subtitle = "Lowest on \(InsightFormat.weekdayFull[lo])"
        self.detail = .weekday(avgs: avgs, hiIndex: hi)
    }

    /// Recent-trend pattern.
    public init(trend spec: TrackerSpec, trackerAXKey: String,
                delta: Double, rawPrior: Double?, rawRecent: Double?) {
        self.trackerAXKey = trackerAXKey
        self.kind = "trend"
        self.emoji = spec.emoji
        self.name = spec.name
        self.colorCSS = spec.color
        self.headline = "\(spec.name) is trending \(delta > 0 ? "up" : "down") this month"
        self.subtitle = "\(InsightFormat.fmtAvg(spec, rawPrior)) → "
            + "\(InsightFormat.fmtAvg(spec, rawRecent)) vs. prior month"
        self.detail = .trend(deltaText: InsightFormat.deltaLabel(delta),
                             isUp: delta > 0)
    }
}

// MARK: - Factor card payload

/// One tag-factor card (prototype FactorCard) — expandable like the
/// connection card. Engine values arrive via InsightsCardsBuilder
/// (computeTagFactors at the auto-surface defaults minConf 85 / cap 6);
/// this type owns the pure label derivations.
public struct FactorCardData: Sendable, Equatable, Identifiable {
    /// `insights.factor.<tagAXKey>.<trackerAXKey>` itemIds (tag ids ARE the
    /// stable ax keys — "poorsleep", "stressed", …).
    public let tagAXKey: String
    public let trackerAXKey: String
    public let trackerEmoji: String
    public let trackerColorCSS: String
    /// Tag emoji badged on the tile corner.
    public let tagEmoji: String
    /// delta > 0 → "higher", coral ↑; else "lower", good ↓.
    public let isUp: Bool
    /// Headline split: `"{name} is {higher|lower} on "` + teal `"#{slug}"`
    /// + `" days"`.
    public let headlinePrefix: String
    public let headlineTag: String
    public let headlineSuffix: String
    public let deltaLabel: String
    public let sigText: String
    public let confText: String
    /// Expanded detail.
    public let expanded: Expanded

    /// The expandable body: other-vs-tagged bars + StatGrid + footnote.
    public struct Expanded: Sendable, Equatable {
        /// `"Other days"` / `"#{slug} days"` (tagged side strong).
        public let otherLabel: String
        public let taggedLabel: String
        /// `fmtAvg(t, rawWithout/rawWith)` under the bars.
        public let otherValue: String
        public let taggedValue: String
        /// Normalized means — bar fill fractions (min 4% at render).
        public let otherFrac: Double?
        public let taggedFrac: Double?
        /// StatGrid: Effect / p-value / Days `"{nW} / {nO}"`.
        public let effectText: String
        public let pText: String
        public let daysText: String
        /// `"Compares days tagged {emoji} {label} against all others. Tags
        /// are pulled from your check-in notes."`.
        public let footnote: String

        public init(otherLabel: String, taggedLabel: String,
                    otherValue: String, taggedValue: String,
                    otherFrac: Double?, taggedFrac: Double?,
                    effectText: String, pText: String, daysText: String,
                    footnote: String) {
            self.otherLabel = otherLabel
            self.taggedLabel = taggedLabel
            self.otherValue = otherValue
            self.taggedValue = taggedValue
            self.otherFrac = otherFrac
            self.taggedFrac = taggedFrac
            self.effectText = effectText
            self.pText = pText
            self.daysText = daysText
            self.footnote = footnote
        }
    }

    public var id: String { "\(tagAXKey).\(trackerAXKey)" }

    /// The full headline string (tests / accessibility label).
    public var headline: String { headlinePrefix + headlineTag + headlineSuffix }

    /// Every engine field of one `tagFactor` result + the resolved tag meta;
    /// the bar fractions are `normVal(spec, raw side mean)` (prototype
    /// `normVal(t, f.rawWithout/rawWith)`). NaN raw means (note trackers —
    /// unreachable via computeTagFactors, which skips notes) format as the
    /// fmtAvg of NaN and a nil fraction.
    public init(spec: TrackerSpec, trackerAXKey: String, tag: Tag,
                delta: Double, conf: Int, sigLabel: String, p: Double,
                effectLabel: String, nW: Int, nO: Int,
                rawWith: Double, rawWithout: Double) {
        let slug = InsightFormat.tagSlug(tag.label)
        self.tagAXKey = tag.id
        self.trackerAXKey = trackerAXKey
        self.trackerEmoji = spec.emoji
        self.trackerColorCSS = spec.color
        self.tagEmoji = tag.emoji
        let up = delta > 0
        self.isUp = up
        self.headlinePrefix = "\(spec.name) is \(up ? "higher" : "lower") on "
        self.headlineTag = "#\(slug)"
        self.headlineSuffix = " days"
        self.deltaLabel = InsightFormat.deltaLabel(delta)
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."
        self.expanded = Expanded(
            otherLabel: "Other days",
            taggedLabel: "#\(slug) days",
            otherValue: InsightFormat.fmtAvg(spec, rawWithout),
            taggedValue: InsightFormat.fmtAvg(spec, rawWith),
            otherFrac: rawWithout.isFinite
                ? normVal(spec, .number(rawWithout)) : nil,
            taggedFrac: rawWith.isFinite
                ? normVal(spec, .number(rawWith)) : nil,
            effectText: effectLabel,
            pText: InsightFormat.pLabel(p),
            daysText: "\(nW) / \(nO)",
            footnote: "Compares days tagged \(tag.emoji) \(tag.label) "
                + "against all others. Tags are pulled from your check-in notes."
        )
    }
}

// MARK: - Suggested-to-track card payload

/// One promote-a-recurring-tag suggestion card (non-expandable). Values
/// come from `topTags` (TrackerDomain) via InsightsCardsBuilder; copy,
/// promotion prefills.
public struct SuggestionCardData: Sendable, Equatable, Identifiable {
    /// `insights.suggest.<tagId>` itemId AND the persisted dismissal key
    /// (SettingsStore.dismissedSuggestions).
    public let tagID: String
    /// Resolved tag meta — the promotion prefills (name/title = label,
    /// emoji = tag emoji).
    public let label: String
    public let emoji: String
    /// Headline split: `"You tag "` + teal `"#{slug}"` + `" a lot"`.
    public let headlinePrefix: String
    public let headlineTag: String
    public let headlineSuffix: String
    /// `"{count} days · track it for sharper insights"`.
    public let subtitle: String

    public var id: String { tagID }
    public var headline: String { headlinePrefix + headlineTag + headlineSuffix }

    public init(tagID: String, label: String, emoji: String, count: Int) {
        self.tagID = tagID
        self.label = label
        self.emoji = emoji
        self.headlinePrefix = "You tag "
        self.headlineTag = "#\(InsightFormat.tagSlug(label))"
        self.headlineSuffix = " a lot"
        self.subtitle = "\(count) days · track it for sharper insights"
    }
}
