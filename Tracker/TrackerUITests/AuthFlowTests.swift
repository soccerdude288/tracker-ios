// AuthFlowTests.swift — Tier-2 auth flows. All on FakeAuthService — UI-test
// boots always get the fake; --uitest-disable-animations also disables the
// prompt's auto-advance timers, so every outcome is an explicit tap
// (success = auth.prompt.confirm, cancel = auth.prompt.cancel) and the
// cancel path can never race an auto-success.
//
//   1. The main e2e: signedOut boot → sign-in screen → create account
//      (name/email; gating) → fake prompt → onboarding (skipped here;
//      OnboardingTests owns the picker flows) → Today with mock data →
//      Settings → Sign out → back at sign-in (data NOT wiped) → passkey
//      sign-in again → Today WITHOUT onboarding. Plus the no-SecureField
//      assertion on every auth screen.
//   2. Cancel + recovery: prompt cancel keeps the form intact and stays
//      signed out; recovery form → sent state.
//   3. Error outcome: --uitest-auth-outcome=error → error line, still
//      signed out, form intact.

import XCTest
import TrackerFixtures

final class AuthFlowTests: XCTestCase {

    @MainActor
    private func launchSignedOut(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=mock",
            "--uitest-today=2026-06-09",
            "--uitest-auth=signedOut",
            "--uitest-disable-animations",
        ] + extraArguments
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

    // ── 1. create → Today → sign out → sign in (pre-check) ─

    @MainActor
    func test_createAccount_signOut_thenReturningSignIn_skipsOnboarding() throws {
        let app = launchSignedOut()

        // Signed-out boot lands on the sign-in screen (anatomy).
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields[AXID.authUsername].exists)
        XCTAssertTrue(app.buttons[AXID.authPasskey].exists)
        XCTAssertTrue(app.buttons[AXID.authApple].exists)
        XCTAssertTrue(app.buttons[AXID.authGoogle].exists)
        XCTAssertTrue(app.buttons[AXID.authRecover].exists)
        XCTAssertEqual(app.secureTextFields.count, 0, "Passwordless")

        // → Create account.
        app.buttons[AXID.authCreate].tap()
        XCTAssertTrue(app.otherElements["screen.signup"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.secureTextFields.count, 0, "Passwordless")

        // Disabled until name + email valid.
        let createButton = app.buttons[AXID.authCreatePasskey]
        XCTAssertFalse(createButton.isEnabled)
        let nameField = app.textFields[AXID.authName]
        nameField.tap()
        nameField.typeText("Sam Rivera")
        let emailField = app.textFields[AXID.authEmail]
        emailField.tap()
        emailField.typeText("sam.rivera@example.com")
        XCTAssertTrue(createButton.isEnabled)

        // Create passkey → OUR fake prompt in create mode.
        scrollTo(createButton, in: app)              // keyboard may cover it
        createButton.tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Create a passkey"].exists)
        app.buttons[AXID.authPromptConfirm].tap()

        // Fresh sign-up → onboarding. This test owns the auth seams, so
        // skip through it ("Skip for now" creates nothing — the mock seed
        // must come out intact).
        XCTAssertTrue(app.buttons[AXID.onbGetstarted].waitForExistence(timeout: 10))
        app.buttons[AXID.onbGetstarted].tap()
        XCTAssertTrue(app.buttons[AXID.onbSkip].waitForExistence(timeout: 5))
        app.buttons[AXID.onbSkip].tap()

        // Lands on Today with the mock data intact.
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[AXID.todayGreeting].exists)

        // Settings → Sign out → back at sign-in.
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 5))
        app.buttons[AXID.todayAvatar].tap()
        XCTAssertTrue(app.otherElements["screen.settings"].waitForExistence(timeout: 5))
        let signOut = app.buttons[AXID.settingsSignout]
        scrollTo(signOut, in: app)
        signOut.tap()
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))

        // Returning passkey sign-in (nil payload) → straight to the shell,
        // NO onboarding (pre-check) and the data still there.
        app.buttons[AXID.authPasskey].tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        app.buttons[AXID.authPromptConfirm].tap()
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[AXID.onbGetstarted].exists,
                       "Returning sign-in must never show onboarding")
        XCTAssertTrue(app.staticTexts[AXID.todayGreeting].exists,
                      "sign-out must not wipe data — Today renders the mock seed")
    }

    // ── 1b. local-only guest entry → onboarding → Today ────────────

    /// "Continue without an account" establishes a blank device-local
    /// profile (no backend) and routes through onboarding exactly like a
    /// fresh sign-up — the only way into the app until the WebAuthn RP
    /// backend exists. Skipping onboarding lands on Today.
    @MainActor
    func test_continueAsGuest_routesThroughOnboarding_toToday() throws {
        let app = launchSignedOut()
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))

        let guest = app.buttons[AXID.authGuest]
        scrollTo(guest, in: app)
        guest.tap()

        // Guest is a fresh local account → onboarding. Skip it.
        XCTAssertTrue(app.buttons[AXID.onbGetstarted].waitForExistence(timeout: 10))
        app.buttons[AXID.onbGetstarted].tap()
        XCTAssertTrue(app.buttons[AXID.onbSkip].waitForExistence(timeout: 5))
        app.buttons[AXID.onbSkip].tap()

        // Lands on Today.
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[AXID.todayGreeting].exists)
    }

    // ── 2. cancel keeps the form; recovery form → sent state ───────

    @MainActor
    func test_promptCancel_keepsFormIntact_andRecoveryFlow() throws {
        let app = launchSignedOut()
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))

        // Type a username, open the prompt, cancel during scanning — still
        // signed out, field unchanged.
        let username = app.textFields[AXID.authUsername]
        username.tap()
        username.typeText("jordan")
        app.buttons[AXID.authPasskey].tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        app.buttons[AXID.authPromptCancel].tap()
        XCTAssertFalse(app.otherElements[AXID.authPrompt].exists)
        XCTAssertTrue(app.otherElements["screen.signin"].exists)
        XCTAssertEqual(username.value as? String, "jordan",
                       "cancel must leave the form unchanged")

        // → Recovery.
        app.buttons[AXID.authRecover].tap()
        XCTAssertTrue(app.otherElements["screen.recovery"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.secureTextFields.count, 0, "Passwordless")
        let send = app.buttons[AXID.authRecoverSend]
        XCTAssertFalse(send.isEnabled)               // gated by the regex
        let email = app.textFields[AXID.authRecoverEmail]
        email.tap()
        email.typeText("jordan.avery@example.com")
        XCTAssertTrue(send.isEnabled)
        scrollTo(send, in: app)                      // keyboard may cover it
        send.tap()

        // Sent state, then back to sign-in.
        XCTAssertTrue(app.staticTexts["Check your email"].waitForExistence(timeout: 5))
        app.buttons[AXID.authRecoverDone].tap()
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 5))
    }

    // ── 3. scripted error → error line, still signed out ───────────

    @MainActor
    func test_errorOutcome_showsError_andStaysSignedOut() throws {
        let app = launchSignedOut(extraArguments: ["--uitest-auth-outcome=error"])
        XCTAssertTrue(app.otherElements["screen.signin"].waitForExistence(timeout: 10))

        app.buttons[AXID.authPasskey].tap()
        XCTAssertTrue(app.otherElements[AXID.authPrompt].waitForExistence(timeout: 5))
        app.buttons[AXID.authPromptConfirm].tap()

        // Error → still on the sign-in form with the error line.
        XCTAssertTrue(app.staticTexts[AXID.authError].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["screen.signin"].exists)
        XCTAssertTrue(app.buttons[AXID.authPasskey].exists)
        XCTAssertFalse(app.otherElements["screen.today"].exists)
    }
}
