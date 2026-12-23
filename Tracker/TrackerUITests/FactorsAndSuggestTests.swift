// FactorsAndSuggestTests.swift — Tier-2 flows. Seeded mock launch, frozen
// 2026-06-09 14:00: Suggested to track: caffeine 94 / work 82 / exercise 48
// cards → ✕ dismisses caffeine in-session → relaunch with
// --uitest-keep-dismissals → still absent (persisted dismissal; plain
// seeded launches RESET dismissals for isolation — boot rule) → "Make
// tracker" on work → prefilled create sheet → save → tracker in Trackers
// AND the work suggestion gone (name-collision gate). Factors: "Factors
// from your notes & tags · 6", top card poorsleep→sleep headline/delta →
// tap expands bars/ StatGrid/footnote → tap collapses. "Log as event":
// prefilled event editor → save → Events row.

import XCTest
import TrackerFixtures

final class FactorsAndSuggestTests: XCTestCase {

    @MainActor
    private func launch(extraArgs: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=mock",
            "--uitest-today=2026-06-09",
            "--uitest-disable-animations",
        ] + extraArgs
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

    /// Swipe up until `element` is hittable (the sections live well below
    /// the chart card, past Event impact + Connections).
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication,
                          maxSwipes: Int = 12) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.exists, "never found \(element)")
    }

    /// Wait until `element` leaves the tree (sheet dismissal).
    @MainActor
    private func waitGone(_ element: XCUIElement,
                          timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return true }
            usleep(200_000)
        }
        return !element.exists
    }

    @MainActor
    private func openInsights(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons[AXID.tabbarInsights].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarInsights].tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.insightsChart]
            .waitForExistence(timeout: 10))
    }

    // ── suggested: dismiss persists, Make tracker promotes ──

    @MainActor
    func test_suggested_dismiss_persists_and_makeTracker_promotes() throws {
        var app = launch()
        openInsights(app)

        // section header (no count — list) + the three golden cards
        scrollTo(app.staticTexts["Suggested to track"], in: app)
        let caffeine = app.otherElements[AXID.insightsSuggest("caffeine")]
        scrollTo(caffeine, in: app)
        XCTAssertTrue(caffeine.staticTexts["You tag #caffeine a lot"].exists)
        XCTAssertTrue(caffeine.staticTexts["94 days · track it for sharper insights"].exists)
        XCTAssertTrue(app.otherElements[AXID.insightsSuggest("work")].exists)
        attach(app, name: "suggested-section")

        // ✕ dismiss caffeine → card gone in-session
        app.buttons[AXID.insightsSuggestDismiss("caffeine")].tap()
        XCTAssertFalse(caffeine.waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements[AXID.insightsSuggest("work")].exists)

        // relaunch KEEPING dismissals → still absent (persisted)
        app.terminate()
        app = launch(extraArgs: ["--uitest-keep-dismissals"])
        openInsights(app)
        scrollTo(app.staticTexts["Suggested to track"], in: app)
        let work = app.otherElements[AXID.insightsSuggest("work")]
        scrollTo(work, in: app)
        XCTAssertFalse(app.otherElements[AXID.insightsSuggest("caffeine")].exists)
        XCTAssertTrue(work.staticTexts["You tag #work a lot"].exists)

        // "Make tracker" on work → prefilled create sheet
        app.buttons[AXID.insightsSuggestTrack("work")].tap()
        let nameField = app.textFields[AXID.createName]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["New tracker"].exists)        // CREATE mode
        XCTAssertEqual(nameField.value as? String, "Work")          // prefill
        attach(app, name: "promote-prefilled")

        // save → sheet closes, suggestion gone (existing-name gate)
        app.buttons[AXID.createSave].tap()
        XCTAssertTrue(waitGone(nameField))
        XCTAssertFalse(app.otherElements[AXID.insightsSuggest("work")].exists)
        XCTAssertTrue(app.otherElements[AXID.insightsSuggest("exercise")]
            .waitForExistence(timeout: 5))

        // the promoted tracker appears in the Trackers list
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.staticTexts["Work"].waitForExistence(timeout: 5))
    }

    // ── factors: section count, top-card strings, expand/collapse ──

    @MainActor
    func test_factors_section_topCard_expands() throws {
        let app = launch()
        openInsights(app)

        // section header with live count
        scrollTo(app.staticTexts["Factors from your notes & tags · 6"], in: app)

        // top card = golden poorsleep→sleep
        let card = app.buttons[AXID.insightsFactor("poorsleep", "sleep")]
        scrollTo(card, in: app)
        XCTAssertTrue(card.label.contains("Sleep is lower on #poorsleep days"),
                      card.label)
        XCTAssertTrue(card.label.contains("↓23%"), card.label)
        XCTAssertTrue(card.label.contains("Strong"), card.label)

        // collapsed: detail out of the accessibility tree
        let detail = app.otherElements[AXID.insightsFactorDetail("poorsleep", "sleep")]
        XCTAssertFalse(detail.exists)

        // expand → bars + StatGrid + footnote
        card.tap()
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        scrollTo(detail, in: app, maxSwipes: 3)
        XCTAssertTrue(detail.staticTexts["Other days"].exists)
        XCTAssertTrue(detail.staticTexts["#poorsleep days"].exists)
        XCTAssertTrue(detail.staticTexts["7.3h"].exists)             // fmtAvg without
        XCTAssertTrue(detail.staticTexts["5.7h"].exists)             // fmtAvg with
        XCTAssertTrue(detail.staticTexts["27 / 128"].exists)         // Days
        XCTAssertTrue(detail.staticTexts[
            "Compares days tagged 😴 Poor sleep against all others. Tags are pulled from your check-in notes."
        ].exists)
        attach(app, name: "factor-expanded")

        // collapse
        card.tap()
        XCTAssertFalse(detail.exists)
    }

    // ── "Log as event": prefilled editor → save → Events row ──

    @MainActor
    func test_logAsEvent_prefilled_and_saves() throws {
        let app = launch()
        openInsights(app)

        scrollTo(app.staticTexts["Suggested to track"], in: app)
        let exerciseEvent = app.buttons[AXID.insightsSuggestEvent("exercise")]
        scrollTo(exerciseEvent, in: app)
        exerciseEvent.tap()

        let titleField = app.textFields[AXID.eventeditorTitle]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Add event"].exists)           // ADD mode
        XCTAssertEqual(titleField.value as? String, "Exercise")      // prefill

        app.buttons[AXID.eventeditorSave].tap()
        XCTAssertTrue(waitGone(titleField))

        // saved (dated today) → newest row on the Events timeline
        app.buttons[AXID.tabbarEvents].tap()
        XCTAssertTrue(app.staticTexts["Exercise"].waitForExistence(timeout: 5))
    }
}
