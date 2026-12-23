// InsightsChartTests.swift — Tier-2 Insights chart-surface flow. Seeded
// mock launch, frozen 2026-06-09 14:00: Insights tab → selector chips
// (notes excluded) + chart by AXID → range switch 1M/3M/6M/All (chart
// re-renders under a stable AXID, legend tracks the visible range) → "+
// Compare another tracker" → pick Sleep (selected = impat default) →
// compare chip with the live Pearson r badge "r −0.56" (engine pearsonPair
// over ALL overlapping days) → "compare" XCTAttachment → ✕ clears the
// overlay.

import XCTest
import TrackerFixtures

final class InsightsChartTests: XCTestCase {

    @MainActor
    private func launchSeededMock() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=mock",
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

    @MainActor
    func test_chartCard_rangeSwitch_compareOverlay_rBadge() throws {
        let app = launchSeededMock()

        // Insights tab → chart surface
        XCTAssertTrue(app.buttons[AXID.tabbarInsights].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarInsights].tap()
        let chart = app.descendants(matching: .any)[AXID.insightsChart]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))

        // selector: every chartable demo tracker, NO note tracker
        for id in ["impat", "thirst", "prod", "sleep", "head"] {
            XCTAssertTrue(app.buttons[AXID.insightsChip(id)].exists, id)
        }
        XCTAssertFalse(app.buttons[AXID.insightsChip("mood")].exists)
        // default selection = first chartable (impat) → its scale caption
        XCTAssertTrue(app.staticTexts["0–5 · smoothed"].exists)

        // range switching: chart re-renders, AXID stays stable
        for key in ["1m", "3m", "all", "6m"] {
            let segment = app.buttons[AXID.insightsRange(key)]
            XCTAssertTrue(segment.exists, key)
            segment.tap()
            XCTAssertTrue(chart.waitForExistence(timeout: 5), "chart after \(key)")
        }
        // back at 6M: all four demo events in the legend
        XCTAssertTrue(app.staticTexts["Cut caffeine"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Weekly soccer started"].exists)

        // compare picker: excludes the selected tracker
        app.buttons[AXID.insightsCompareAdd].tap()
        XCTAssertTrue(app.buttons[AXID.insightsComparePick("sleep")]
            .waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AXID.insightsComparePick("impat")].exists)
        app.buttons[AXID.insightsComparePick("sleep")].tap()

        // live r badge: impat vs sleep == engine golden r −0.560789…
        let badge = app.descendants(matching: .any)[AXID.insightsCompareBadge]
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        XCTAssertTrue(badge.label.contains("Sleep"), badge.label)
        XCTAssertTrue(badge.label.contains("r −0.56"), badge.label)

        // evidence: compare overlay + "🌙 Sleep r −0.56" chip
        attach(app, name: "compare")

        // ✕ clears overlay and badge
        app.buttons[AXID.insightsCompareClear].tap()
        XCTAssertTrue(app.buttons[AXID.insightsCompareAdd].waitForExistence(timeout: 5))
        XCTAssertFalse(badge.exists)
        XCTAssertTrue(chart.exists)
    }
}
