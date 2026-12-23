// PinLinkTests.swift — Tier-2 pin-a-link flow. Seeded mock launch, frozen
// 2026-06-09: Insights tab → Pin pill opens the sheet (default mode + "Pick
// both…" placeholder, W/lag defaults "6 wk"/"None") → pick Started morning
// jog × Thirst → live preview shows the golden result (Strong · 99% conf.,
// "Thirst rose 56% · None → Light") → Pin this link → "Pinned by you"
// section appears ABOVE Event impact with the re-evaluated card → expand →
// Remove pin deletes it and the section disappears.
//
// NOTE: the contract forces an in-memory store under any --uitest-seed, so
// the "pin → relaunch → present" step cannot be observed here; the
// persistence proof is the PACKAGE test
// TrackerSnapshotTests/PinPersistenceTests (two containers, one store file).

import XCTest
import TrackerFixtures

final class PinLinkTests: XCTestCase {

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

    @MainActor
    private func waitGone(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: timeout),
                       .completed, "\(element) never disappeared")
    }

    // ── pin → pinned-by-you at top → unpin ───────

    @MainActor
    func test_pinEventImpact_pinnedSectionAtTop_thenUnpin() throws {
        let app = launch(seed: "mock")

        XCTAssertTrue(app.buttons[AXID.tabbarInsights].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarInsights].tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.insightsChart]
            .waitForExistence(timeout: 10))

        // no pins yet → no section
        XCTAssertFalse(app.staticTexts["Pinned by you"].exists)

        // Pin pill opens the sheet
        app.buttons[AXID.insightsPin].tap()
        XCTAssertTrue(app.buttons[AXID.pinsheetClose].waitForExistence(timeout: 5))

        // defaults: event mode segments present, W 6 wk, lag None, the
        // incomplete-state placeholder copy
        XCTAssertTrue(app.buttons[AXID.pinsheetMode("event")].exists)
        XCTAssertTrue(app.buttons[AXID.pinsheetMode("pair")].exists)
        XCTAssertEqual(app.staticTexts[AXID.pinsheetWindow].label, "6 wk")
        XCTAssertEqual(app.staticTexts[AXID.pinsheetLag].label, "None")
        XCTAssertTrue(app.staticTexts["Pick both to preview the statistics."].exists)

        // pick Started morning jog × Thirst
        app.buttons[AXID.pinsheetEvent("ev_jog")].tap()
        app.buttons[AXID.pinsheetTracker("thirst")].tap()

        // live preview = the golden engine result
        let preview = app.otherElements[AXID.pinsheetPreview]
        scrollTo(preview, in: app, maxSwipes: 4)
        XCTAssertTrue(preview.staticTexts["Strong"].waitForExistence(timeout: 5))
        XCTAssertTrue(preview.staticTexts["99% conf."].exists)
        XCTAssertTrue(preview.staticTexts["Thirst rose 56% · None → Light"].exists)
        attach(app, name: "pin-preview")

        // pin it (button enabled only now)
        let save = app.buttons[AXID.pinsheetSave]
        scrollTo(save, in: app, maxSwipes: 4)
        XCTAssertTrue(save.isEnabled)
        save.tap()

        // sheet dismisses → "Pinned by you" renders ABOVE Event impact with
        // the re-evaluated card (section order)
        waitGone(app.buttons[AXID.pinsheetSave])
        let pinnedCard = app.buttons[AXID.insightsPinned("ev_jog.thirst")]
        scrollTo(pinnedCard, in: app)
        XCTAssertTrue(pinnedCard.label.contains("Thirst rose after “Started morning jog”"),
                      pinnedCard.label)
        XCTAssertTrue(pinnedCard.label.contains("↑56%"), pinnedCard.label)
        let pinnedHeader = app.staticTexts["Pinned by you"]
        XCTAssertTrue(pinnedHeader.exists)
        let impactsHeader = app.staticTexts["Event impact · 6"]
        if impactsHeader.exists {       // both visible → pinned sits above
            XCTAssertLessThan(pinnedHeader.frame.minY, impactsHeader.frame.minY)
        }
        attach(app, name: "pinned-section")

        // unpin: expand → Remove pin → card + section gone
        pinnedCard.tap()
        let unpin = app.buttons[AXID.insightsPinnedUnpin("ev_jog.thirst")]
        XCTAssertTrue(unpin.waitForExistence(timeout: 5))
        scrollTo(unpin, in: app, maxSwipes: 3)
        unpin.tap()
        waitGone(pinnedCard)
        XCTAssertFalse(app.staticTexts["Pinned by you"].exists)
    }
}
