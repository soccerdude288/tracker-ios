// DetailAndEntryTests.swift — Tier-2 tracker-detail + EntrySheet flows.
// Seeded mock launch, frozen 2026-06-09 14:00:
//   1. Trackers → impat row → detail sheet: chart + Latest/Logged/Links
//      tiles by AXID (Links "1" — golden impacts conf ≥ 80) + recent
//      entries (≤10) → "Log a day" → backfill calendar (June 2026, Jun 9
//      coral/selected, future days disabled) → "backfill" XCTAttachment →
//      pick Jun 5 (prefills any existing entry) → set value 2 → Save → the
//      recent list shows Jun 5 with "2" → reopen Jun 5 row in EDIT mode →
//      "Delete this entry" removes the row.
//   2. Delete-confirm two-step (UI tier) + Archive removes the row and
//      decrements the subtitle count (list tier).

import XCTest
import TrackerFixtures

final class DetailAndEntryTests: XCTestCase {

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
    private func openImpatDetail(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 10))
        app.buttons[AXID.trackersRow("impat")].tap()
    }

    @MainActor
    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // ── 1. detail surface + backfill/edit/delete loop ──────────

    @MainActor
    func test_detailSurface_backfillCalendar_saveAndDeleteEntry() throws {
        let app = launchSeededMock()
        openImpatDetail(app)

        // detail sheet: header + chart + stat tiles by AXID
        XCTAssertTrue(app.staticTexts["Impatience"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.detailChart]
            .waitForExistence(timeout: 10))
        let latest = app.descendants(matching: .any)[AXID.detailStatLatest]
        let logged = app.descendants(matching: .any)[AXID.detailStatLogged]
        let links = app.descendants(matching: .any)[AXID.detailStatLinks]
        XCTAssertTrue(latest.exists && logged.exists && links.exists)
        XCTAssertTrue(logged.label.contains("×"), logged.label)
        XCTAssertTrue(links.label.contains("1"), links.label)          // golden: ev_proj→impat
        // recent entries: at most 10 rows, present for the seeded series
        let entryRows = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "detail.entry."))
        XCTAssertTrue(entryRows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(entryRows.count, 10)

        // "+ Log a day" → backfill EntrySheet with the month calendar
        scrollTo(app.buttons[AXID.detailLogday], in: app)
        app.buttons[AXID.detailLogday].tap()
        XCTAssertTrue(app.staticTexts["Log a past day"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.entrysheetCalendar]
            .waitForExistence(timeout: 5))

        // June 2026 shown; tomorrow exists but is disabled — tapping is
        // impossible; today defaults selected.
        XCTAssertTrue(app.staticTexts["June 2026"].exists)
        let tomorrow = app.buttons[AXID.calendarDay("2026-06-10")]
        XCTAssertTrue(tomorrow.exists)
        XCTAssertFalse(tomorrow.isEnabled)
        let lastOfJune = app.buttons[AXID.calendarDay("2026-06-30")]
        XCTAssertTrue(lastOfJune.exists)
        XCTAssertFalse(lastOfJune.isEnabled)
        XCTAssertTrue(app.buttons[AXID.calendarDay("2026-06-09")].isEnabled)
        // value unset on open → Save disabled (default state)
        XCTAssertFalse(app.buttons[AXID.entrysheetSave].isEnabled)

        // evidence: June 2026 calendar, post-Jun-9 dimmed, Jun 9 coral
        // (selected today)
        attach(app, name: "backfill")

        // pick Jun 5 → any existing entry prefills; then set value 2
        // explicitly (overwrite semantics either way)
        app.buttons[AXID.calendarDay("2026-06-05")].tap()
        scrollTo(app.buttons[AXID.logsheetSegment(2)], in: app)
        app.buttons[AXID.logsheetSegment(2)].tap()
        scrollTo(app.buttons[AXID.entrysheetSave], in: app)
        XCTAssertTrue(app.buttons[AXID.entrysheetSave].isEnabled)
        app.buttons[AXID.entrysheetSave].tap()

        // back on the detail: the recent list shows Jun 5 with value "2"
        let jun5Row = app.buttons[AXID.detailEntry("2026-06-05")]
        XCTAssertTrue(jun5Row.waitForExistence(timeout: 10))
        XCTAssertTrue(jun5Row.label.contains("Fri, Jun 5"), jun5Row.label)
        XCTAssertTrue(jun5Row.label.contains("2"), jun5Row.label)

        // row tap → EDIT mode: static date banner + delete
        scrollTo(jun5Row, in: app)
        jun5Row.tap()
        XCTAssertTrue(app.staticTexts["Edit entry"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Friday, June 5"].exists)
        XCTAssertTrue(app.buttons[AXID.entrysheetSave].isEnabled)      // seeded value
        scrollTo(app.buttons[AXID.entrysheetDelete], in: app)
        app.buttons[AXID.entrysheetDelete].tap()

        // the entry is gone from the recent list
        XCTAssertTrue(app.staticTexts["Impatience"].waitForExistence(timeout: 5))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: jun5Row)
        waitForExpectations(timeout: 10)
    }

    // ── 2. delete-confirm two-step + archive ───────

    @MainActor
    func test_deleteConfirmTwoStep_thenArchiveRemovesRow() throws {
        let app = launchSeededMock()
        openImpatDetail(app)
        XCTAssertTrue(app.staticTexts["Impatience"].waitForExistence(timeout: 10))

        // Delete → confirm panel appears, nothing deleted yet
        scrollTo(app.buttons[AXID.detailDelete], in: app)
        app.buttons[AXID.detailDelete].tap()
        XCTAssertTrue(app.buttons[AXID.detailDeleteConfirm].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[
            "Delete “Impatience” and all its entries? This can’t be undone."].exists)
        // Cancel restores the plain Delete button
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons[AXID.detailDelete].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AXID.detailDeleteConfirm].exists)

        // Archive → sheet dismisses, row leaves the list, count decrements
        scrollTo(app.buttons[AXID.detailArchive], in: app)
        app.buttons[AXID.detailArchive].tap()
        XCTAssertTrue(app.staticTexts["5 things tracked on their own schedule."]
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[AXID.trackersRow("impat")].exists)
    }
}
