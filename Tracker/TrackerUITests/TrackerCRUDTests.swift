// TrackerCRUDTests.swift — Tier-2 Trackers CRUD flows. Seeded mock launch,
// frozen 2026-06-09 14:00:
//   1. Trackers tab lists the 6 demo rows by AXID; create "Focus" (scale
//      1–5, Evening) through the sheet → the row appears with the count
//      subtitle updated → switching to Today shows the new tracker in TO
//      LOG → "created" XCTAttachment. Then edit the created tracker (row →
//      detail placeholder → Edit), rename it, save → the row updates in
//      place.
//   2. Both the header "+" and the dashed footer open the same create
//      sheet; options kind shows the 2…6 editor (visibility tier) →
//      "create" XCTAttachment (create-sheet-open state).

import XCTest
import TrackerFixtures

final class TrackerCRUDTests: XCTestCase {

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

    /// Buttons whose identifier starts with `prefix` (rows for user-created
    /// trackers interpolate their UUID, so they're found by prefix + label).
    @MainActor
    private func rows(_ app: XCUIApplication, prefix: String,
                      labelContains label: String? = nil) -> XCUIElementQuery {
        var query = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", prefix))
        if let label {
            query = query.matching(
                NSPredicate(format: "label CONTAINS %@", label))
        }
        return query
    }

    // ── 1. the canonical create → Today → edit flow ────────────

    @MainActor
    func test_createFocusTracker_appearsInListAndTodayToLog_thenEditRenames() throws {
        let app = launchSeededMock()

        // Trackers tab → the 6 demo rows by AXID (mock fixture order)
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 10))
        for id in ["impat", "thirst", "prod", "sleep", "head", "mood"] {
            XCTAssertTrue(app.buttons[AXID.trackersRow(id)].exists, id)
        }
        XCTAssertEqual(rows(app, prefix: "trackers.row.").count, 6)
        XCTAssertTrue(app.staticTexts["6 things tracked on their own schedule."].exists)

        // header "+" → create sheet
        app.buttons[AXID.trackersAdd].tap()
        XCTAssertTrue(app.textFields[AXID.createName].waitForExistence(timeout: 5))

        // Save disabled while the name is empty (UI tier)
        XCTAssertFalse(app.buttons[AXID.createSave].isEnabled)

        // name "Focus", cadence Evening, scale bounds 1–5 (min 0 → +1)
        app.textFields[AXID.createName].tap()
        app.textFields[AXID.createName].typeText("Focus")
        scrollTo(app.buttons[AXID.createCadence("evening")], in: app)
        app.buttons[AXID.createCadence("evening")].tap()
        scrollTo(app.buttons[AXID.createMinPlus], in: app)
        app.buttons[AXID.createMinPlus].tap()

        scrollTo(app.buttons[AXID.createSave], in: app)
        XCTAssertTrue(app.buttons[AXID.createSave].isEnabled)
        app.buttons[AXID.createSave].tap()

        // The new row appears; count subtitle updates
        let focusRow = rows(app, prefix: "trackers.row.", labelContains: "Focus").firstMatch
        XCTAssertTrue(focusRow.waitForExistence(timeout: 10))
        XCTAssertEqual(rows(app, prefix: "trackers.row.").count, 7)
        XCTAssertTrue(app.staticTexts["7 things tracked on their own schedule."]
            .waitForExistence(timeout: 5))
        // row subtitle: "Every evening · 1–5" (cue + kind chip) — the
        // button's accessibility label concatenates its child texts
        XCTAssertTrue(focusRow.label.contains("Every evening"), focusRow.label)
        XCTAssertTrue(focusRow.label.contains("1–5"), focusRow.label)

        // Today → the new tracker sits in TO LOG immediately
        app.buttons[AXID.tabbarToday].tap()
        XCTAssertTrue(app.otherElements[AXID.todaySectionPending]
            .waitForExistence(timeout: 10))
        let focusPending = rows(app, prefix: "today.pending.",
                                labelContains: "Focus").firstMatch
        XCTAssertTrue(focusPending.waitForExistence(timeout: 10))

        // evidence capture (exit criteria)
        let created = XCTAttachment(screenshot: app.screenshot())
        created.name = "created"
        created.lifetime = .keepAlways
        add(created)

        // ── edit flow: rename in place ───────────────
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(focusRow.waitForExistence(timeout: 10))
        scrollTo(focusRow, in: app)
        focusRow.tap()

        // Detail placeholder → Edit → prefilled sheet
        XCTAssertTrue(app.buttons[AXID.detailEdit].waitForExistence(timeout: 5))
        app.buttons[AXID.detailEdit].tap()
        let nameField = app.textFields[AXID.createName]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "Focus")
        XCTAssertTrue(app.staticTexts["Edit tracker"].exists)

        // select the word "Focus" and replace it
        nameField.doubleTap()
        nameField.typeText("Deep work")
        scrollTo(app.buttons[AXID.createSave], in: app)
        app.buttons[AXID.createSave].tap()

        // the row updates in place: renamed, same total count
        let renamedRow = rows(app, prefix: "trackers.row.",
                              labelContains: "Deep work").firstMatch
        XCTAssertTrue(renamedRow.waitForExistence(timeout: 10))
        XCTAssertEqual(rows(app, prefix: "trackers.row.").count, 7)
        XCTAssertEqual(rows(app, prefix: "trackers.row.",
                            labelContains: "Focus").count, 0)
    }

    // ── 2. + options-kind sheet state (create) ─────

    @MainActor
    func test_dashedFooterOpensSameSheet_optionsKindShowsEditor() throws {
        let app = launchSeededMock()
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 10))

        // dashed footer button opens the SAME create sheet
        scrollTo(app.buttons[AXID.trackersNewButton], in: app)
        app.buttons[AXID.trackersNewButton].tap()
        XCTAssertTrue(app.textFields[AXID.createName].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["New tracker"].exists)

        // options kind → the 2…6 editor with default 3 rows (tier)
        scrollTo(app.buttons[AXID.createKind("options")], in: app)
        app.buttons[AXID.createKind("options")].tap()
        XCTAssertTrue(app.textFields[AXID.createOption(0)].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[AXID.createOptionRemove(0)].exists)   // 3 > 2
        XCTAssertTrue(app.buttons[AXID.createOptionAdd].exists)         // 3 < 6

        // remove one → at the 2 floor the delete buttons disappear
        app.buttons[AXID.createOptionRemove(0)].tap()
        XCTAssertFalse(app.buttons[AXID.createOptionRemove(0)].exists)
        XCTAssertTrue(app.buttons[AXID.createOptionAdd].exists)

        // create-sheet-open evidence (options selected)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "create"
        attachment.lifetime = .keepAlways
        add(attachment)

        // close discards the draft — list unchanged
        app.buttons[AXID.createClose].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 5))
        XCTAssertEqual(rows(app, prefix: "trackers.row.").count, 6)
    }
}
