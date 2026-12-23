// InsightCardsTests.swift — Tier-2 insight-card flows. Seeded mock launch,
// frozen 2026-06-09 14:00: Insights tab → scroll to "Event impact · 6" →
// first card (ev_jog→thirst) EXPANDED BY DEFAULT with bars + Welch footnote
// by AXID → "impact-expanded" XCTAttachment → header tap collapses (detail
// leaves the accessibility tree) → second card expands on tap → "Connections
// between trackers · 3" (impat↔sleep r −0.56 first, verbatim causation
// footnote) → "Patterns · 4" → caveat line. Plus: the Today teaser (top
// insight headline, tap → Insights tab) and the min-seed empty states
// (strings, teaser hidden).

import XCTest
import TrackerFixtures

final class InsightCardsTests: XCTestCase {

    @MainActor
    private func launch(seed: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=\(seed)",
            "--uitest-today=2026-06-09",
            "--uitest-disable-animations",
        ]
        app.launch()
        return app
    }

    @MainActor
    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Swipe up until `element` is hittable (the card sections live below
    /// the chart card).
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication,
                          maxSwipes: Int = 8) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.exists, "never found \(element)")
    }

    // ── card sections + expansion ──

    @MainActor
    func test_cardSections_firstImpactExpanded_toggle_connections_patterns() throws {
        let app = launch(seed: "mock")

        XCTAssertTrue(app.buttons[AXID.tabbarInsights].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarInsights].tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.insightsChart]
            .waitForExistence(timeout: 10))

        // section header with live count
        let impactHeader = app.staticTexts["Event impact · 6"]
        scrollTo(impactHeader, in: app)

        // first card = golden top impact ev_jog→thirst, EXPANDED by
        // default: bars + Welch footnote present by AXID
        let firstCard = app.buttons[AXID.insightsImpact("ev_jog", "thirst")]
        scrollTo(firstCard, in: app)
        XCTAssertTrue(firstCard.label.contains("Thirst rose after “Started morning jog”"),
                      firstCard.label)
        XCTAssertTrue(firstCard.label.contains("↑56%"), firstCard.label)
        let firstDetail = app.otherElements[AXID.insightsImpactDetail("ev_jog", "thirst")]
        XCTAssertTrue(firstDetail.waitForExistence(timeout: 5))
        XCTAssertTrue(firstDetail.staticTexts["6 wks before"].exists)
        XCTAssertTrue(firstDetail.staticTexts["6 wks after"].exists)
        XCTAssertTrue(firstDetail.staticTexts["None"].exists)           // fmtAvg before
        XCTAssertTrue(firstDetail.staticTexts["Light"].exists)          // fmtAvg after
        XCTAssertTrue(firstDetail.staticTexts["39 / 35"].exists)
        XCTAssertTrue(firstDetail.staticTexts[
            "Welch’s t-test, 6 wks each side. Note: “3 miles, before breakfast.”."
        ].exists)

        // evidence: first card expanded (bars + footnote)
        attach(app, name: "impact-expanded")

        // header tap collapses — the detail leaves the tree
        firstCard.tap()
        XCTAssertFalse(firstDetail.exists)

        // other cards start collapsed; tap expands (golden rank 2 =
        // ev_proj→sleep, "Sleep fell after “Started project XYZ”")
        let secondCard = app.buttons[AXID.insightsImpact("ev_proj", "sleep")]
        let secondDetail = app.otherElements[AXID.insightsImpactDetail("ev_proj", "sleep")]
        scrollTo(secondCard, in: app)
        XCTAssertTrue(secondCard.label.contains("Sleep fell after “Started project XYZ”"),
                      secondCard.label)
        XCTAssertFalse(secondDetail.exists)
        secondCard.tap()
        XCTAssertTrue(secondDetail.waitForExistence(timeout: 5))
        XCTAssertTrue(secondDetail.staticTexts["42 / 43"].exists)

        // connections: count 3, impat↔sleep first with r −0.56
        let connHeader = app.staticTexts["Connections between trackers · 3"]
        scrollTo(connHeader, in: app)
        let topConn = app.buttons[AXID.insightsConnection("impat", "sleep")]
        scrollTo(topConn, in: app)
        XCTAssertTrue(topConn.label.contains("Impatience & Sleep"), topConn.label)
        XCTAssertTrue(topConn.label.contains("r −0.56"), topConn.label)
        topConn.tap()      // expand → sentence + verbatim footnote
        XCTAssertTrue(app.staticTexts["Higher impatience tends to go with lower sleep."]
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[
            "Pearson correlation across days both were logged. Correlation isn’t causation."
        ].exists)

        // patterns: count 4, head weekday card first
        let patternsHeader = app.staticTexts["Patterns · 4"]
        scrollTo(patternsHeader, in: app)
        let topPattern = app.otherElements[AXID.insightsPattern("head", "weekday")]
        scrollTo(topPattern, in: app)
        XCTAssertTrue(topPattern.staticTexts["Headache peaks on Mondays"].exists)
        XCTAssertTrue(topPattern.staticTexts["Lowest on Wednesdays"].exists)

        // the caveat line, verbatim
        let caveat = app.staticTexts[AXID.insightsCaveat]
        scrollTo(caveat, in: app)
        XCTAssertEqual(caveat.label,
                       "Associations are statistical and do not establish causation.")
    }

    // ── Today teaser ─────────────────────────

    @MainActor
    func test_todayTeaser_showsTopInsight_andOpensInsightsTab() throws {
        let app = launch(seed: "mock")

        let teaser = app.buttons[AXID.todayTeaser]
        XCTAssertTrue(teaser.waitForExistence(timeout: 10))
        XCTAssertTrue(teaser.label.contains("New correlation found"), teaser.label)
        // top auto card headline (golden ev_jog→thirst) + trailing arrow
        XCTAssertTrue(teaser.label.contains("Thirst rose after “Started morning jog” →"),
                      teaser.label)

        teaser.tap()
        XCTAssertTrue(app.otherElements["screen.insights"].waitForExistence(timeout: 5))
    }

    // ── empty states (exact strings) ───────

    @MainActor
    func test_minSeed_emptySections_andTeaserHidden() throws {
        let app = launch(seed: "min")

        // Today first: no qualifying insight ⇒ teaser hidden
        XCTAssertTrue(app.otherElements[AXID.todayRing].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[AXID.todayTeaser].exists)

        app.buttons[AXID.tabbarInsights].tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.insightsChart]
            .waitForExistence(timeout: 10))

        // zero counts + the dashed placeholders' exact copy
        let impactHeader = app.staticTexts["Event impact · 0"]
        scrollTo(impactHeader, in: app)
        XCTAssertTrue(app.staticTexts["No significant event impacts yet."].exists)
        let connHeader = app.staticTexts["Connections between trackers · 0"]
        scrollTo(connHeader, in: app)
        XCTAssertTrue(app.staticTexts["No strong connections found."].exists)
        let patternsHeader = app.staticTexts["Patterns · 0"]
        scrollTo(patternsHeader, in: app)
        XCTAssertTrue(app.staticTexts["Keep logging to reveal patterns."].exists)
    }
}
