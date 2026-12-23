// ReportFlowTests.swift — Tier-2 doctor-report flow. Seeded mock launch,
// frozen 2026-06-09: Settings → Doctor report row → Settings CLOSES, then
// the Report sheet presents (sequenced, not stacked) → paper preview
// renders (range control on the 90d default, disclaimer present) → "report"
// screenshot → Export PDF → success state with the June-2026 filename. PDF
// byte/extracted-text verification is ReportPDFTests (Tier 1) — this flow
// only proves the surface.

import XCTest
import TrackerFixtures

final class ReportFlowTests: XCTestCase {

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

    /// XCUITest never auto-scrolls — swipe until the element is hittable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !(element.exists && element.isHittable), attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
    }

    @MainActor
    func test_settingsReportRow_presentsReport_previewAndExport() throws {
        let app = launchSeededMock()

        // Today avatar → Settings
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 10))
        app.buttons[AXID.todayAvatar].tap()
        XCTAssertTrue(app.otherElements["screen.settings"].waitForExistence(timeout: 5))

        // Doctor report row → Settings closes, Report presents
        let reportRow = app.buttons[AXID.settingsRow("report")]
        scrollTo(reportRow, in: app)
        reportRow.tap()
        XCTAssertTrue(app.otherElements["screen.report"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["screen.settings"].exists,
                       "sequenced, not stacked")

        // chrome: range control on the 90d default
        for key in ["30d", "90d", "6mo", "all"] {
            XCTAssertTrue(app.buttons[AXID.reportRange(key)].exists, key)
        }
        XCTAssertTrue(app.buttons[AXID.reportExport].exists)

        // paper content: letterhead + the verbatim disclaimer
        XCTAssertTrue(app.staticTexts["Tracking Summary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Mar 9, 2026 – Jun 9, 2026"].exists)
        XCTAssertTrue(app.staticTexts["Jordan Avery"].exists)
        let disclaimer = app.staticTexts[AXID.reportDisclaimer]
        XCTAssertTrue(disclaimer.exists)
        XCTAssertEqual(disclaimer.label,
            "Self-reported data. Associations are statistical and do not establish causation. For clinical discussion only.")

        // screenshot of the report
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "report"
        shot.lifetime = .keepAlways
        add(shot)

        // range switch re-derives the letterhead window
        app.buttons[AXID.reportRange("30d")].tap()
        XCTAssertTrue(app.staticTexts["May 9, 2026 – Jun 9, 2026"]
            .waitForExistence(timeout: 5))
        app.buttons[AXID.reportRange("90d")].tap()
        XCTAssertTrue(app.staticTexts["Mar 9, 2026 – Jun 9, 2026"]
            .waitForExistence(timeout: 5))

        // Export PDF → success state replaces the button
        app.buttons[AXID.reportExport].tap()
        XCTAssertTrue(app.otherElements[AXID.reportReady].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["PDF ready to share"].exists)
        XCTAssertTrue(app.staticTexts["tracker-report-Jun-2026.pdf"].exists)
        XCTAssertFalse(app.buttons[AXID.reportExport].exists)

        // close → back on Today
        app.buttons[AXID.reportClose].tap()
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 5))
    }
}
