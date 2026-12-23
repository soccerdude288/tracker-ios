// OnboardingTests.swift — Tier-2 flows. All on --uitest-seed=fresh
// (signed-out boot, empty store) + FakeAuthService:
//   1. The picker e2e: create account → welcome ("Welcome, Sam"; no skip on
//      step 0) → Get started → picker with the 3 defaults pre-checked and
//      CTA "Add 3 trackers" ("picker" XCTAttachment) → uncheck Mood ("Add 2
//      trackers") → check Caffeine + Exercise ("Add 4 trackers") → Add →
//      Today shows exactly those four in TO LOG.
//   2. Skip for now → coherent empty Today, no trackers.
//   3. End-to-end: complete onboarding → sign out → returning passkey
//      sign-in → straight to Today, NO onboarding, data intact.

import XCTest
import TrackerFixtures

final class OnboardingTests: XCTestCase {

    @MainActor
    private func launchFresh() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=fresh",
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
    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Drive the fake sign-UP: sign-in screen → Create account → name +
    /// email → Create passkey → prompt confirm.
    @MainActor
    private func createAccount(_ app: XCUIApplication, name: String) {
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))
        app.buttons[AXID.authCreate].tap()
        XCTAssertTrue(app.otherElements["screen.signup"].waitForExistence(timeout: 5))
        let nameField = app.textFields[AXID.authName]
        nameField.tap()
        nameField.typeText(name)
        let emailField = app.textFields[AXID.authEmail]
        emailField.tap()
        emailField.typeText("sam.rivera@example.com")
        let createButton = app.buttons[AXID.authCreatePasskey]
        scrollTo(createButton, in: app)              // keyboard may cover it
        createButton.tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        app.buttons[AXID.authPromptConfirm].tap()
    }

    // ── 1. picker e2e: defaults → retoggle → materialize ───────────

    @MainActor
    func test_freshSignup_templatePicker_materializesIntoToday() throws {
        let app = launchFresh()
        createAccount(app, name: "Sam Rivera")

        // Welcome step: first name only, no skip affordance.
        XCTAssertTrue(app.otherElements["screen.onboarding"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Welcome, Sam"].exists, "First name")
        XCTAssertFalse(app.buttons[AXID.onbSkip].exists, "No skip on step 0")
        app.buttons[AXID.onbGetstarted].tap()

        // Picker: header copy + the three defaults pre-checked.
        let cta = app.buttons[AXID.onbConfirm]
        XCTAssertTrue(cta.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["What do you want to track?"].exists)
        XCTAssertTrue(app.buttons[AXID.onbTemplate("mood")].isSelected)
        XCTAssertTrue(app.buttons[AXID.onbTemplate("sleep-quality")].isSelected)
        XCTAssertTrue(app.buttons[AXID.onbTemplate("medication")].isSelected)
        XCTAssertFalse(app.buttons[AXID.onbTemplate("anxiety")].isSelected)
        XCTAssertEqual(cta.label, "Add 3 trackers", "Counting CTA")
        attach(app, name: "picker")

        // Uncheck a default, check two others — CTA follows.
        app.buttons[AXID.onbTemplate("mood")].tap()
        XCTAssertFalse(app.buttons[AXID.onbTemplate("mood")].isSelected)
        XCTAssertEqual(cta.label, "Add 2 trackers")
        let caffeine = app.buttons[AXID.onbTemplate("caffeine")]
        scrollTo(caffeine, in: app)
        caffeine.tap()
        let exercise = app.buttons[AXID.onbTemplate("exercise")]
        scrollTo(exercise, in: app)
        exercise.tap()
        XCTAssertEqual(cta.label, "Add 4 trackers")

        // Add → Today shows exactly those four in TO LOG.
        cta.tap()
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        let pending = app.otherElements[AXID.todaySectionPending]
        XCTAssertTrue(pending.waitForExistence(timeout: 10))
        for name in ["Sleep quality", "Medication", "Caffeine", "Exercise"] {
            XCTAssertTrue(pending.staticTexts[name].exists, "\(name) due in TO LOG")
        }
        XCTAssertFalse(pending.staticTexts["Mood"].exists, "unchecked pick not created")
    }

    // ── 2. Skip for now → coherent empty Today ─────────────────────

    @MainActor
    func test_skipForNow_landsOnEmptyToday() throws {
        let app = launchFresh()
        createAccount(app, name: "Sam Rivera")

        XCTAssertTrue(app.buttons[AXID.onbGetstarted].waitForExistence(timeout: 10))
        app.buttons[AXID.onbGetstarted].tap()
        let skip = app.buttons[AXID.onbSkip]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        XCTAssertTrue(skip.isEnabled, "Skip always enabled")
        skip.tap()

        // No trackers created — Today renders its empty state.
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Your day starts here"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements[AXID.todaySectionPending].exists)
    }

    // ── 3. returning sign-in never sees onboarding ───────

    @MainActor
    func test_completedOnboarding_thenReturningSignIn_skipsOnboarding() throws {
        let app = launchFresh()
        createAccount(app, name: "Sam Rivera")

        // Complete with the default three.
        XCTAssertTrue(app.buttons[AXID.onbGetstarted].waitForExistence(timeout: 10))
        app.buttons[AXID.onbGetstarted].tap()
        XCTAssertTrue(app.buttons[AXID.onbConfirm].waitForExistence(timeout: 5))
        app.buttons[AXID.onbConfirm].tap()
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        let pending = app.otherElements[AXID.todaySectionPending]
        XCTAssertTrue(pending.waitForExistence(timeout: 10))
        XCTAssertTrue(pending.staticTexts["Mood"].exists)

        // Sign out from Settings.
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 5))
        app.buttons[AXID.todayAvatar].tap()
        XCTAssertTrue(app.otherElements["screen.settings"].waitForExistence(timeout: 5))
        let signOut = app.buttons[AXID.settingsSignout]
        scrollTo(signOut, in: app)
        signOut.tap()
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))

        // Returning passkey sign-in → straight to Today: NO onboarding,
        // materialized trackers intact (end-to-end).
        app.buttons[AXID.authPasskey].tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        app.buttons[AXID.authPromptConfirm].tap()
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["screen.onboarding"].exists,
                       "Returning sign-in must never show onboarding")
        XCTAssertFalse(app.buttons[AXID.onbGetstarted].exists)
        XCTAssertTrue(app.otherElements[AXID.todaySectionPending]
            .staticTexts["Mood"].waitForExistence(timeout: 5),
                      "sign-out must not wipe the materialized trackers")
    }
}
