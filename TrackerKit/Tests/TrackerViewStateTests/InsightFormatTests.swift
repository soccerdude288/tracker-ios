// InsightFormatTests.swift — the shared insight-card formatters (strength
// thresholds), the exact-copy constants, the EventImpactCardData full-init
// label derivations, and the pure ConnectionCardData / PatternCardData
// payload derivations.

import Testing
import TrackerDomain
import TrackerViewState

// ── formatters ───────────────────────────────────────────────────────

@Suite("Insight formatters")
struct InsightFormatTests {

    @Test("P-value — '<0.001' below, toFixed(3) at/above")
    func pLabel() {
        #expect(InsightFormat.pLabel(0) == "<0.001")
        #expect(InsightFormat.pLabel(0.0009) == "<0.001")
        #expect(InsightFormat.pLabel(0.001) == "0.001")
        #expect(InsightFormat.pLabel(0.013167157973776433) == "0.013")
        #expect(InsightFormat.pLabel(0.0042668542423722755) == "0.004")
        #expect(InsightFormat.pLabel(0.530286680561298) == "0.530")
        #expect(InsightFormat.pLabel(1) == "1.000")
    }

    @Test("Tag slug — lowercased, ALL whitespace removed")
    func tagSlug() {
        #expect(InsightFormat.tagSlug("Poor sleep") == "poorsleep")     // multi-word
        #expect(InsightFormat.tagSlug("Screen time") == "screentime")
        #expect(InsightFormat.tagSlug("Caffeine") == "caffeine")        // single word
        #expect(InsightFormat.tagSlug("  Late  night snack ") == "latenightsnack")
        #expect(InsightFormat.tagSlug("Tab\there\nnewline") == "tabherenewline")
        #expect(InsightFormat.tagSlug("") == "")
    }

    @Test("Delta — '{↑|↓}{abs(round(delta·100))}%', JS half-up")
    func deltaLabel() {
        #expect(InsightFormat.deltaLabel(0.5604395604395604) == "↑56%")
        #expect(InsightFormat.deltaLabel(-0.18288245530770425) == "↓18%")
        #expect(InsightFormat.deltaLabel(0.235) == "↑24%")     // half-up
        // JS Math.round(-8.5) = -8 (half rounds toward +∞), abs → 8
        #expect(InsightFormat.deltaLabel(-0.085) == "↓8%")
        #expect(InsightFormat.deltaLabel(-0.086) == "↓9%")
        #expect(InsightFormat.deltaLabel(-0.2) == "↓20%")
    }

    private func spec(_ kind: TrackerKind, min: Int? = nil, max: Int? = nil,
                      unit: String? = nil, options: [String]? = nil) -> TrackerSpec {
        TrackerSpec(id: "t", name: "T", emoji: "🧪", color: "var(--teal)",
                    kind: kind, cadence: .daily, min: min, max: max,
                    unit: unit, options: options)
    }

    @Test("fmtAvg — all five branches")
    func fmtAvg() {
        // nil → em dash
        #expect(InsightFormat.fmtAvg(spec(.scale, min: 0, max: 5), nil) == "—")
        // yesno → "{round(a·100)}% of days"
        #expect(InsightFormat.fmtAvg(spec(.yesno), 0.4) == "40% of days")
        #expect(InsightFormat.fmtAvg(spec(.yesno), 0.16279069767441862) == "16% of days")
        // options → label at clamp(round(a), 0, n−1)
        let opts = spec(.options, options: ["None", "Light", "Heavy"])
        #expect(InsightFormat.fmtAvg(opts, 0.3076923076923077) == "None")
        #expect(InsightFormat.fmtAvg(opts, 1.4285714285714286) == "Light")
        #expect(InsightFormat.fmtAvg(opts, 2.6) == "Heavy")    // clamps high
        #expect(InsightFormat.fmtAvg(opts, -0.4) == "None")    // clamps low
        // number → toFixed(1) + unit (empty unit allowed)
        #expect(InsightFormat.fmtAvg(spec(.number, min: 3, max: 10, unit: "h"),
                                     6.8869565217391315) == "6.9h")
        // empty unit; 6.05 is binary 6.04999…, so toFixed(1) = "6.0" in JS
        // and Swift alike (float-tie lesson)
        #expect(InsightFormat.fmtAvg(spec(.number, min: 0, max: 9), 6.05) == "6.0")
        // scale → toFixed(1)
        #expect(InsightFormat.fmtAvg(spec(.scale, min: 0, max: 5),
                                     3.282051282051282) == "3.3")
    }

    @Test("wkLabel — round(d/7), min 1, nil → 42")
    func wkLabel() {
        #expect(InsightFormat.wkLabel(nil) == "6 wks")     // default window
        #expect(InsightFormat.wkLabel(42) == "6 wks")
        #expect(InsightFormat.wkLabel(7) == "1 wks")
        #expect(InsightFormat.wkLabel(3) == "1 wks")       // round(3/7)=0 → max 1
        #expect(InsightFormat.wkLabel(14) == "2 wks")
        #expect(InsightFormat.wkLabel(84) == "12 wks")
    }

    @Test("Strength thresholds at 0.29/0.30/0.49/0.50 (sign-blind)")
    func strengthLabel() {
        #expect(InsightFormat.strengthLabel(0.29) == "weak")
        #expect(InsightFormat.strengthLabel(0.30) == "moderate")
        #expect(InsightFormat.strengthLabel(0.49) == "moderate")
        #expect(InsightFormat.strengthLabel(0.50) == "strong")
        #expect(InsightFormat.strengthLabel(-0.560789578494126) == "strong")
        #expect(InsightFormat.strengthLabel(-0.3882892080418085) == "moderate")
    }

    @Test("exact copy: empty states, footnote, caveat")
    func copyConstants() {
        #expect(InsightsCopy.impactsEmpty == "No significant event impacts yet.")
        #expect(InsightsCopy.connectionsEmpty == "No strong connections found.")
        #expect(InsightsCopy.patternsEmpty == "Keep logging to reveal patterns.")
        #expect(InsightsCopy.connectionFootnote
            == "Pearson correlation across days both were logged. Correlation isn’t causation.")
        #expect(InsightsCopy.caveat
            == "Associations are statistical and do not establish causation.")
    }
}

// ── EventImpactCardData full init ─────────────────────────────

@Suite("EventImpactCardData expanded detail")
struct EventImpactCardExpandedTests {

    private func card(lag: Int = 0, note: String? = "3 miles, before breakfast.",
                      rawBefore: Double? = 0.3076923076923077,
                      rawAfter: Double? = 1.4285714285714286) -> EventImpactCardData {
        EventImpactCardData(
            spec: TrackerSpec(id: "thirst", name: "Thirst", emoji: "💧",
                              color: "var(--teal)", kind: .options,
                              cadence: .afternoon, min: nil, max: nil,
                              unit: nil, options: ["None", "Light", "Heavy"]),
            trackerAXKey: "thirst", eventAXKey: "ev_jog",
            eventTitle: "Started morning jog", eventEmoji: "🏃", eventNote: note,
            delta: 0.5604395604395604, conf: 99, sigLabel: "Strong",
            p: 0, effectLabel: "large", W: 42, lag: lag, nB: 39, nA: 35,
            rawBefore: rawBefore, rawAfter: rawAfter)
    }

    @Test("header strings + id + sig pill split")
    func headerStrings() {
        let c = card()
        #expect(c.id == "ev_jog.thirst")
        #expect(c.headline == "Thirst rose after “Started morning jog”")
        #expect(c.deltaLabel == "↑56%")
        #expect(c.sigText == "Strong")
        #expect(c.confText == "99% conf.")
        #expect(c.eventEmoji == "🏃")
        #expect(c.isUp)
    }

    @Test("Bars + StatGrid values")
    func expandedDetail() throws {
        let x = try #require(card().expanded)
        #expect(x.beforeLabel == "6 wks before")
        #expect(x.afterLabel == "6 wks after")
        #expect(x.beforeValue == "None")                   // fmtAvg(options)
        #expect(x.afterValue == "Light")
        // bar fills are the NORMALIZED window means: raw / (optionCount − 1)
        #expect(x.beforeFrac == 0.3076923076923077 / 2)
        #expect(x.afterFrac == 1.4285714285714286 / 2)
        #expect(x.effectText == "large")
        #expect(x.pText == "<0.001")
        #expect(x.samplesText == "39 / 35")
    }

    @Test("Footnote — base, +lag clause, +note sentence")
    func footnote() throws {
        #expect(try #require(card().expanded).footnote
            == "Welch’s t-test, 6 wks each side. Note: “3 miles, before breakfast.”.")
        #expect(try #require(card(note: nil).expanded).footnote
            == "Welch’s t-test, 6 wks each side.")
        #expect(try #require(card(lag: 14, note: nil).expanded).footnote
            == "Welch’s t-test, 6 wks each side, starting 2 wks after the event.")
    }

    @Test("empty windows: '—' values, nil fracs (bar renders the 4% floor)")
    func emptyWindows() throws {
        let x = try #require(card(rawBefore: nil, rawAfter: nil).expanded)
        #expect(x.beforeValue == "—")
        #expect(x.afterValue == "—")
        #expect(x.beforeFrac == nil)
        #expect(x.afterFrac == nil)
    }

    @Test("Short init keeps expanded nil and an event-less id")
    func shortInit() {
        let c = EventImpactCardData(trackerAXKey: "sleep", trackerEmoji: "😴",
                                    trackerName: "Sleep",
                                    trackerColorCSS: "var(--teal)",
                                    eventTitle: "Cut caffeine", delta: 0.2,
                                    conf: 94, sigLabel: "Likely")
        #expect(c.expanded == nil)
        #expect(c.id == "sleep")
        #expect(c.sigText == "Likely")
        #expect(c.confText == "94% conf.")
    }
}

// ── ConnectionCardData / PatternCardData payloads ───────────────────────────

@Suite("Connection + pattern card payloads")
struct ConnectionPatternCardTests {

    @Test("Headline, sentence direction, stat strings")
    func connectionCard() {
        let neg = ConnectionCardData(
            aAXKey: "impat", bAXKey: "sleep", aEmoji: "😤", bEmoji: "🌙",
            aColorCSS: "var(--coral)", bColorCSS: "var(--teal)",
            aName: "Impatience", bName: "Sleep",
            rText: "r −0.56", r: -0.560789578494126, n: 133,
            p: 9.103828801926284e-15, conf: 99, sigLabel: "Strong")
        #expect(neg.id == "impat.sleep")
        #expect(neg.headline == "Impatience & Sleep")
        #expect(neg.sentence == "Higher impatience tends to go with lower sleep.")
        #expect(neg.isPositive == false)
        #expect(neg.strengthText == "strong")
        #expect(neg.pText == "<0.001")
        #expect(neg.daysText == "133")
        #expect(neg.sigText == "Strong")
        #expect(neg.confText == "99% conf.")

        let pos = ConnectionCardData(
            aAXKey: "impat", bAXKey: "thirst", aEmoji: "😤", bEmoji: "💧",
            aColorCSS: "var(--coral)", bColorCSS: "var(--teal)",
            aName: "Impatience", bName: "Thirst",
            rText: "r +0.34", r: 0.33600315380090695, n: 119,
            p: 0.00011399891919694483, conf: 99, sigLabel: "Strong")
        #expect(pos.sentence == "Higher impatience tends to go with higher thirst.")
        #expect(pos.isPositive)
        #expect(pos.strengthText == "moderate")
    }

    private let headSpec = TrackerSpec(id: "head", name: "Headache",
                                       emoji: "🤕", color: "var(--coral)",
                                       kind: .yesno, cadence: .daily,
                                       min: nil, max: nil, unit: nil,
                                       options: nil)

    @Test("Weekday headline uses the PLURAL stats.js DOW_FULL")
    func weekdayCard() {
        let card = PatternCardData(weekday: headSpec, trackerAXKey: "head",
                                   hi: 1, lo: 3,
                                   avgs: [0.3, 0.36, 0.17, 0.09, 0.09, 0.18, 0.13])
        #expect(card.id == "head.weekday")
        #expect(card.kind == "weekday")
        #expect(card.headline == "Headache peaks on Mondays")
        #expect(card.subtitle == "Lowest on Wednesdays")
        #expect(card.detail == .weekday(avgs: [0.3, 0.36, 0.17, 0.09, 0.09, 0.18, 0.13],
                                        hiIndex: 1))
    }

    @Test("Trend headline/subtitle/delta")
    func trendCard() {
        let card = PatternCardData(trend: headSpec, trackerAXKey: "head",
                                   delta: -0.2, rawPrior: 0.4, rawRecent: 0.2)
        #expect(card.id == "head.trend")
        #expect(card.kind == "trend")
        #expect(card.headline == "Headache is trending down this month")
        #expect(card.subtitle == "40% of days → 20% of days vs. prior month")
        #expect(card.detail == .trend(deltaText: "↓20%", isUp: false))
    }
}
