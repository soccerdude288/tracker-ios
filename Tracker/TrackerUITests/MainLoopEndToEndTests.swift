// MainLoopEndToEndTests.swift — one deterministic
// flow over an EMPTY seeded store (frozen 2026-06-09 14:00) exercising the
// whole MVP loop across all three built tabs: create tracker "Focus"
// (Trackers) → log it today (Today) → the entry shows in the tracker detail
// (Trackers) → add event "Started journaling" dated today (Events) → it
// tops the timeline → its detail opens with header, empty-impacts copy and
// actions.

import XCTest
import TrackerFixtures

final class MainLoopEndToEndTests: XCTestCase {

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !(element.exists && element.isHittable), attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
    }

    @MainActor
    private func rows(_ app: XCUIApplication, prefix: String,
                      labelContains label: String) -> XCUIElementQuery {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .matching(NSPredicate(format: "label CONTAINS %@", label))
    }

    @MainActor
    func test_mainLoop_createTracker_log_detail_event() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=empty",
            "--uitest-today=2026-06-09",
            "--uitest-disable-animations",
        ]
        app.launch()

        // ── 1. Trackers: create "Focus" (defaults: scale 0–5, daily) ──
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersAdd].waitForExistence(timeout: 10))
        app.buttons[AXID.trackersAdd].tap()
        let nameField = app.textFields[AXID.createName]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("Focus")
        scrollTo(app.buttons[AXID.createSave], in: app)
        app.buttons[AXID.createSave].tap()

        let focusRow = rows(app, prefix: "trackers.row.",
                            labelContains: "Focus").firstMatch
        XCTAssertTrue(focusRow.waitForExistence(timeout: 10))

        // ── 2. Today: log Focus (value 3) ──────────────────────
        app.buttons[AXID.tabbarToday].tap()
        let focusPending = rows(app, prefix: "today.pending.",
                                labelContains: "Focus").firstMatch
        XCTAssertTrue(focusPending.waitForExistence(timeout: 10))
        focusPending.tap()
        XCTAssertTrue(app.buttons[AXID.logsheetSave].waitForExistence(timeout: 5))
        app.buttons[AXID.logsheetSegment(3)].tap()
        app.buttons[AXID.logsheetSave].tap()

        // the card moves to LOGGED TODAY (first half)
        let focusDone = rows(app, prefix: "today.done.",
                             labelContains: "Focus").firstMatch
        XCTAssertTrue(focusDone.waitForExistence(timeout: 10))

        // ── 3. Trackers: the detail shows today's entry ────────
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(focusRow.waitForExistence(timeout: 10))
        focusRow.tap()
        let todayEntry = app.buttons[AXID.detailEntry("2026-06-09")]
        XCTAssertTrue(todayEntry.waitForExistence(timeout: 10))
        XCTAssertTrue(todayEntry.label.contains("3"), todayEntry.label)
        app.buttons[AXID.detailClose].tap()

        // ── 4. Events: add "Started journaling" dated today ────
        app.buttons[AXID.tabbarEvents].tap()
        XCTAssertTrue(app.buttons[AXID.eventsAdd].waitForExistence(timeout: 10))
        app.buttons[AXID.eventsAdd].tap()
        let titleField = app.textFields[AXID.eventeditorTitle]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AXID.eventeditorSave].isEnabled)
        titleField.tap()
        titleField.typeText("Started journaling")
        scrollTo(app.buttons[AXID.eventeditorSave], in: app)
        XCTAssertTrue(app.buttons[AXID.eventeditorSave].isEnabled)
        app.buttons[AXID.eventeditorSave].tap()

        // ── 5. the event tops the timeline (sole event, Jun 9) ──
        let eventRow = rows(app, prefix: "events.row.",
                            labelContains: "Started journaling").firstMatch
        XCTAssertTrue(eventRow.waitForExistence(timeout: 10))
        XCTAssertTrue(eventRow.label.contains("Jun 9"), eventRow.label)

        // ── 6. its detail opens: header, empty impacts, actions ──
        eventRow.tap()
        XCTAssertTrue(app.buttons[AXID.eventdetailEdit].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Started journaling"].exists)
        XCTAssertTrue(app.staticTexts["Tuesday, June 9, 2026"].exists)
        // empty store → no impacts → the exact empty-state copy
        XCTAssertTrue(app.staticTexts["No clear shifts in your trackers near this date."]
            .exists)
        XCTAssertTrue(app.buttons[AXID.eventdetailArchive].exists)

        // screenshot for the test report
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "main-loop"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
