// TodayFlowTests.swift — Tier-2 Today flows. Seeded mock launch, frozen
// 2026-06-09 14:00:
//   1. untouched state (ring 0/4, sections) → log one daily tracker through
//      the sheet → it moves to Logged today, ring 1/4 (interaction tier) →
//      "today-logged" XCTAttachment.
//   2. dismissing the sheet without saving persists nothing; avatar opens
//      the Settings sheet surface (placeholder).
//   3. logging the overdue weekly clears Needs attention without entering
//      Logged today and leaves the ring untouched.

import XCTest
import TrackerFixtures

final class TodayFlowTests: XCTestCase {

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
    private func ringValue(_ app: XCUIApplication) -> String {
        (app.otherElements[AXID.todayRing].firstMatch.value as? String) ?? ""
    }

    @MainActor
    private func waitForRing(_ app: XCUIApplication, _ expected: String,
                             timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if ringValue(app) == expected { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return ringValue(app) == expected
    }

    // ── 1. the canonical log flow ──────────────────────────────

    @MainActor
    func test_todayFlow_logImpatience_movesToLogged_ringReads1of4() throws {
        let app = launchSeededMock()

        // untouched fixture: ring 0/4
        XCTAssertTrue(app.otherElements[AXID.todayRing].waitForExistence(timeout: 10))
        XCTAssertTrue(waitForRing(app, "0/4"), "untouched ring read \(ringValue(app))")

        // greeting under the frozen 14:00 clock (UI tier)
        XCTAssertEqual(app.staticTexts[AXID.todayGreeting].label, "Good afternoon")

        // sections: attention (prod), pending ·4, health (sleep); no done
        XCTAssertTrue(app.otherElements[AXID.todaySectionAttention].exists)
        XCTAssertTrue(app.buttons[AXID.todayAttention("prod")].exists)
        XCTAssertTrue(app.otherElements[AXID.todaySectionPending].exists)
        for id in ["impat", "thirst", "head", "mood"] {
            XCTAssertTrue(app.buttons[AXID.todayPending(id)].exists, id)
        }
        XCTAssertFalse(app.otherElements[AXID.todaySectionDone].exists)
        XCTAssertTrue(app.otherElements[AXID.todaySectionHealth].exists)
        XCTAssertTrue(app.otherElements[AXID.todayHealth("sleep")].exists)

        // tap a daily tracker card → the log sheet appears
        app.buttons[AXID.todayPending("impat")].tap()
        XCTAssertTrue(app.buttons[AXID.logsheetSave].waitForExistence(timeout: 5))

        // fresh open: nothing selected, Save disabled
        XCTAssertFalse(app.buttons[AXID.logsheetSave].isEnabled)

        // pick value 3 → Save enables → save
        app.buttons[AXID.logsheetSegment(3)].tap()
        XCTAssertTrue(app.buttons[AXID.logsheetSave].isEnabled)
        app.buttons[AXID.logsheetSave].tap()

        // the card moves to LOGGED TODAY, ring animates to 1/4
        XCTAssertTrue(app.buttons[AXID.todayDone("impat")].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[AXID.todayPending("impat")].exists)
        XCTAssertTrue(waitForRing(app, "1/4"), "post-log ring read \(ringValue(app))")

        // evidence capture (exit criteria)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "today-logged"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // ── 2. dismissal persists nothing + avatar ─

    @MainActor
    func test_dismissWithoutSaving_persistsNothing_andAvatarOpensSettings() throws {
        let app = launchSeededMock()
        XCTAssertTrue(app.otherElements[AXID.todayRing].waitForExistence(timeout: 10))
        XCTAssertTrue(waitForRing(app, "0/4"))

        // open the Thirst sheet, select a value, then close WITHOUT saving
        app.buttons[AXID.todayPending("thirst")].tap()
        XCTAssertTrue(app.buttons[AXID.logsheetClose].waitForExistence(timeout: 5))
        app.buttons[AXID.logsheetSegment(2)].tap()
        app.buttons[AXID.logsheetClose].tap()

        // nothing persisted: still pending, ring still 0/4
        XCTAssertTrue(app.buttons[AXID.todayPending("thirst")].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements[AXID.todaySectionDone].exists)
        XCTAssertTrue(waitForRing(app, "0/4"))

        // ...and re-opening starts empty again (Save disabled)
        app.buttons[AXID.todayPending("thirst")].tap()
        XCTAssertTrue(app.buttons[AXID.logsheetSave].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AXID.logsheetSave].isEnabled)
        app.buttons[AXID.logsheetClose].tap()

        // avatar presents the Settings sheet surface (fills in)
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 5))
        app.buttons[AXID.todayAvatar].tap()
        XCTAssertTrue(app.otherElements["screen.settings"].waitForExistence(timeout: 5))
    }

    // ── 3. overdue weekly ──────────────────────────

    @MainActor
    func test_logOverdueWeekly_clearsAttention_withoutEnteringLoggedToday() throws {
        let app = launchSeededMock()
        XCTAssertTrue(app.otherElements[AXID.todayRing].waitForExistence(timeout: 10))
        XCTAssertTrue(waitForRing(app, "0/4"))
        XCTAssertTrue(app.buttons[AXID.todayAttention("prod")].exists)

        app.buttons[AXID.todayAttention("prod")].tap()
        XCTAssertTrue(app.buttons[AXID.logsheetSave].waitForExistence(timeout: 5))
        app.buttons[AXID.logsheetSegment(2)].tap()      // "Productive"
        app.buttons[AXID.logsheetSave].tap()

        // attention clears; prod does NOT enter Logged today; ring untouched
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.otherElements[AXID.todaySectionAttention])
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.buttons[AXID.todayDone("prod")].exists)
        XCTAssertFalse(app.otherElements[AXID.todaySectionDone].exists)
        XCTAssertTrue(waitForRing(app, "0/4"))
    }
}
