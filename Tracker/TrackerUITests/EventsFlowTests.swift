// EventsFlowTests.swift — Tier-2 Events-tab flows. Seeded mock launch,
// frozen 2026-06-09 14:00:
//   1. The timeline lists the 4 demo events by AXID newest-first: Cut
//      caffeine (May 18) → Started project XYZ (Apr 11) → Started morning jog
//      (Mar 3) → Weekly soccer started (Jan 18), asserted by frame order.
//   2. Adding "Started morning jog" dated yesterday (quick chip) inserts
//      one event that lands at the TOP of the timeline (Jun 8 > May 18) —
//      plus's disabled-save gate and the editor's yesterday caption on the
//      way through.
//   3. Detail semantics: open a demo event's detail (header + actions),
//      delete requires the inline confirm; cancel keeps the event, confirm
//      removes it from the timeline.

import XCTest
import TrackerFixtures

final class EventsFlowTests: XCTestCase {

    @MainActor
    private func launchSeededEvents() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=mock",
            "--uitest-today=2026-06-09",
            "--uitest-screen=events",
            "--uitest-disable-animations",
        ]
        app.launch()
        return app
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !(element.exists && element.isHittable), attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
    }

    @MainActor
    private func rows(_ app: XCUIApplication,
                      labelContains label: String? = nil) -> XCUIElementQuery {
        var query = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "events.row."))
        if let label {
            query = query.matching(NSPredicate(format: "label CONTAINS %@", label))
        }
        return query
    }

    // ── 1. demo timeline newest-first ──────────────────

    @MainActor
    func test_timeline_demoEventsNewestFirst() throws {
        let app = launchSeededEvents()

        let caf = app.buttons[AXID.eventsRow("ev_caf")]
        XCTAssertTrue(caf.waitForExistence(timeout: 10))
        let proj = app.buttons[AXID.eventsRow("ev_proj")]
        let med = app.buttons[AXID.eventsRow("ev_jog")]
        let soccer = app.buttons[AXID.eventsRow("ev_soccer")]
        for row in [proj, med, soccer] {
            XCTAssertTrue(row.exists)
        }
        XCTAssertEqual(rows(app).count, 4)

        // top-to-bottom: May 18 → Apr 11 → Mar 3 → Jan 18
        XCTAssertLessThan(caf.frame.minY, proj.frame.minY)
        XCTAssertLessThan(proj.frame.minY, med.frame.minY)
        XCTAssertLessThan(med.frame.minY, soccer.frame.minY)

        // card anatomy: title + "MMM d" date + note line (positive)
        XCTAssertTrue(caf.label.contains("Cut caffeine"), caf.label)
        XCTAssertTrue(caf.label.contains("May 18"), caf.label)
        XCTAssertTrue(caf.label.contains("No coffee after noon."), caf.label)
        XCTAssertTrue(soccer.label.contains("Jan 18"), soccer.label)
    }

    // ── 2. add event dated yesterday → correct position ───

    @MainActor
    func test_addEvent_yesterday_landsTopOfTimeline() throws {
        let app = launchSeededEvents()
        XCTAssertTrue(app.buttons[AXID.eventsRow("ev_caf")].waitForExistence(timeout: 10))

        app.buttons[AXID.eventsAdd].tap()
        let titleField = app.textFields[AXID.eventeditorTitle]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))

        // (UI tier): save disabled while the title is blank
        XCTAssertFalse(app.buttons[AXID.eventeditorSave].isEnabled)

        titleField.tap()
        titleField.typeText("Started morning jog")

        // quick chip "Yesterday" (offset 1) → the date display reads June 8
        // (the relative caption is asserted at the model tier — the chip
        // button also carries a "Yesterday" label, so staticText matching
        // on the caption would be ambiguous here)
        app.buttons[AXID.eventeditorQuick(1)].tap()
        XCTAssertTrue(app.staticTexts["June 8"].waitForExistence(timeout: 5))

        scrollTo(app.buttons[AXID.eventeditorSave], in: app)
        XCTAssertTrue(app.buttons[AXID.eventeditorSave].isEnabled)
        app.buttons[AXID.eventeditorSave].tap()

        // the created event (UUID axKey ≠ ev_jog) appears…
        let created = rows(app, labelContains: "Started morning jog")
            .matching(NSPredicate(format: "NOT identifier == %@",
                                  AXID.eventsRow("ev_jog"))).firstMatch
        XCTAssertTrue(created.waitForExistence(timeout: 10))
        XCTAssertEqual(rows(app).count, 5)
        XCTAssertTrue(created.label.contains("Jun 8"), created.label)

        // …ABOVE the May 18 demo event: correct date position
        let caf = app.buttons[AXID.eventsRow("ev_caf")]
        XCTAssertLessThan(created.frame.minY, caf.frame.minY)

        // evidence capture
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "event-added"
        shot.lifetime = .keepAlways
        add(shot)
    }

    // ── 3. detail delete needs the inline confirm ─────

    @MainActor
    func test_eventDetail_deleteConfirmFlow() throws {
        let app = launchSeededEvents()
        let soccer = app.buttons[AXID.eventsRow("ev_soccer")]
        XCTAssertTrue(soccer.waitForExistence(timeout: 10))
        scrollTo(soccer, in: app)
        soccer.tap()

        // Header + actions
        XCTAssertTrue(app.buttons[AXID.eventdetailEdit].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Weekly soccer started"].exists)
        XCTAssertTrue(app.staticTexts["Sunday, January 18, 2026"].exists)
        XCTAssertTrue(app.buttons[AXID.eventdetailArchive].exists)

        // delete → inline confirm appears; CANCEL keeps the event
        scrollTo(app.buttons[AXID.eventdetailDelete], in: app)
        app.buttons[AXID.eventdetailDelete].tap()
        XCTAssertTrue(app.buttons[AXID.eventdetailDeleteConfirm].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons[AXID.eventdetailDeleteConfirm].exists)

        // delete → CONFIRM removes it from the timeline
        app.buttons[AXID.eventdetailDelete].tap()
        XCTAssertTrue(app.buttons[AXID.eventdetailDeleteConfirm].waitForExistence(timeout: 5))
        app.buttons[AXID.eventdetailDeleteConfirm].tap()
        XCTAssertTrue(app.buttons[AXID.eventsRow("ev_caf")].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[AXID.eventsRow("ev_soccer")].exists)
        XCTAssertEqual(rows(app).count, 3)
    }
}
