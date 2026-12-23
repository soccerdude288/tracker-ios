// SettingsTests.swift — Tier-2 Settings flows. Seeded mock launch, frozen
// 2026-06-09 14:00:
//   1. Today avatar → Settings opens with the structure: profile card,
//      row details, footer; appearance System → Dark
//      switches and persists on the main row (stable signal); health metric
//      toggle moves the syncing header + main-page count.
//   2. Archive a tracker from its detail → it appears under Settings →
//      Archived → Restore round-trips it back into the list (closing the
//      loop MainLoopEndToEndTests left open).
//   3. Delete all data: two-step confirm (cancel keeps data; confirm wipes)
//      → Today shows the empty state.

import XCTest
import TrackerFixtures

final class SettingsTests: XCTestCase {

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

    /// Avatar → Settings sheet on `main`.
    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 10))
        app.buttons[AXID.todayAvatar].tap()
        XCTAssertTrue(app.otherElements["screen.settings"].waitForExistence(timeout: 5))
    }

    // ── 1. main structure + appearance + health ─

    @MainActor
    func test_settingsMain_appearanceSwitch_andHealthToggles() throws {
        let app = launchSeededMock()
        openSettings(app)

        // Profile card strings + footer (member since Jan 2026 — the mock
        // profile is anchored to the demo start day)
        let profileCard = app.buttons[AXID.settingsRow("profile")]
        XCTAssertTrue(profileCard.waitForExistence(timeout: 5))
        XCTAssertTrue(profileCard.label.contains("Jordan Avery"), profileCard.label)
        XCTAssertTrue(profileCard.label.contains("jordan.avery@example.com"))
        XCTAssertTrue(app.staticTexts["Tracker v1.0 · member since Jan 2026"].exists
                      || app.staticTexts.matching(
                        NSPredicate(format: "label CONTAINS %@", "member since Jan 2026")
                      ).firstMatch.exists)

        // main grouping rows present (structure)
        for row in ["health", "widgets", "appearance", "report",
                    "archived", "export", "privacy"] {
            XCTAssertTrue(app.buttons[AXID.settingsRow(row)].exists, row)
        }
        XCTAssertTrue(app.switches[AXID.settingsToggle("icloud")].exists)
        XCTAssertTrue(app.switches[AXID.settingsToggle("reminders")].exists)
        XCTAssertTrue(app.buttons[AXID.settingsSignout].exists)

        // ── iCloud Sync flag: defaults OFF (sync is not set up yet —
        // the "On" stub is fixed); tapping flips it (persisted via the
        // shared SettingsKey.icloudSync; seeded launches reset it, so the
        // next test still boots Off). Local mode is unchanged either way —
        // this whole suite running green IS that regression proof. ──
        let icloudToggle = app.switches[AXID.settingsToggle("icloud")]
        XCTAssertEqual(icloudToggle.value as? String, "0", "Default Off")
        icloudToggle.tap()
        XCTAssertEqual(icloudToggle.value as? String, "1")

        // ── appearance System → Dark ─────────────
        let appearanceRow = app.buttons[AXID.settingsRow("appearance")]
        XCTAssertTrue(appearanceRow.label.contains("System"), appearanceRow.label)
        appearanceRow.tap()
        XCTAssertTrue(app.buttons[AXID.settingsAppearance("dark")]
            .waitForExistence(timeout: 5))
        app.buttons[AXID.settingsAppearance("dark")].tap()
        app.buttons[AXID.settingsBack].tap()
        // stable signal: the main-row detail now reads Dark (persisted —
        // the scheme flip itself is applied via preferredColorScheme)
        XCTAssertTrue(app.buttons[AXID.settingsRow("appearance")]
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[AXID.settingsRow("appearance")].label.contains("Dark"))

        // ── Apple Health connect flow (the toggle
        // now requests READ auth through the HealthStoreProviding seam;
        // the fake grants, so the row lands connected) ──────────
        let healthRow = app.buttons[AXID.settingsRow("health")]
        XCTAssertTrue(healthRow.label.contains("1 connected"), healthRow.label)
        healthRow.tap()
        XCTAssertTrue(app.staticTexts["1 of 6 metrics syncing"]
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches[AXID.settingsHealthToggle("sleep")].exists)
        app.switches[AXID.settingsHealthToggle("steps")].tap()
        XCTAssertTrue(app.staticTexts["2 of 6 metrics syncing"]
            .waitForExistence(timeout: 5))
        // the steps row itself shows connected (switch value on)
        let stepsToggle = app.switches[AXID.settingsHealthToggle("steps")]
        XCTAssertEqual(stepsToggle.value as? String, "1")
        app.buttons[AXID.settingsBack].tap()
        XCTAssertTrue(app.buttons[AXID.settingsRow("health")].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[AXID.settingsRow("health")].label.contains("2 connected"))

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "settings-main"
        shot.lifetime = .keepAlways
        add(shot)

        // close resets next presentation to main
        app.buttons[AXID.settingsClose].tap()
        XCTAssertTrue(app.buttons[AXID.todayAvatar].waitForExistence(timeout: 5))
    }

    // ── 2. archive → archived list → restore ─────

    @MainActor
    func test_archiveTracker_appearsInArchived_restoreRoundTrips() throws {
        let app = launchSeededMock()

        // archive Impatience from its detail (flow)
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 10))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 10))
        app.buttons[AXID.trackersRow("impat")].tap()
        let archive = app.buttons[AXID.detailArchive]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        scrollTo(archive, in: app)
        archive.tap()
        XCTAssertTrue(app.staticTexts["5 things tracked on their own schedule."]
            .waitForExistence(timeout: 10))

        // Settings → Archived: detail counts it, the row lists it
        app.buttons[AXID.tabbarToday].tap()
        openSettings(app)
        let archivedRow = app.buttons[AXID.settingsRow("archived")]
        scrollTo(archivedRow, in: app)
        XCTAssertTrue(archivedRow.label.contains("1"), archivedRow.label)
        archivedRow.tap()
        XCTAssertTrue(app.staticTexts["Impatience"].waitForExistence(timeout: 5))

        // Restore → empty state (verbatim copy), count back to None
        app.buttons[AXID.archivedRestore("impat")].tap()
        XCTAssertTrue(app.staticTexts[
            "Nothing archived. Archive a tracker or event to tuck it away without losing its history."
        ].waitForExistence(timeout: 5))
        app.buttons[AXID.settingsBack].tap()
        XCTAssertTrue(app.buttons[AXID.settingsRow("archived")].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[AXID.settingsRow("archived")].label.contains("None"))

        // the tracker is back in its home list (restore semantics)
        app.buttons[AXID.settingsClose].tap()
        XCTAssertTrue(app.buttons[AXID.tabbarTrackers].waitForExistence(timeout: 5))
        app.buttons[AXID.tabbarTrackers].tap()
        XCTAssertTrue(app.buttons[AXID.trackersRow("impat")].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["6 things tracked on their own schedule."].exists)
    }

    // ── 3. delete-all two-step → Today empty state ──

    @MainActor
    func test_deleteAllData_twoStepConfirm_wipesToTodayEmptyState() throws {
        let app = launchSeededMock()
        openSettings(app)

        let privacyRow = app.buttons[AXID.settingsRow("privacy")]
        scrollTo(privacyRow, in: app)
        privacyRow.tap()

        // step 1 arms the dialog; dismissing it (tap outside — the system
        // Cancel isn't exposed to the AX tree on this OS) keeps everything
        let deleteAll = app.buttons[AXID.settingsDeleteAll]
        XCTAssertTrue(deleteAll.waitForExistence(timeout: 5))
        scrollTo(deleteAll, in: app)
        deleteAll.tap()
        // the system dialog mirrors the action twice in the AX tree → firstMatch
        let confirm = app.buttons[AXID.settingsDeleteAllConfirm].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(app.buttons[AXID.settingsDeleteAll].waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.exists)   // dialog gone, nothing wiped

        // step 2 confirms → real wipe → sheet closes → Today empty state
        app.buttons[AXID.settingsDeleteAll].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(app.staticTexts["Your day starts here"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["screen.settings"].exists)

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "deleteall-empty"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
