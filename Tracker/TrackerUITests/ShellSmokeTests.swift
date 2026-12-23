// ShellSmokeTests.swift — Tier-2 smoke item 1 ("app launches into seeded
// Today"). Launches with the seeded arguments, asserts all four tab-bar
// buttons exist by AXID, and switches every tab. Further smoke items land
// with their screens.

import XCTest
import TrackerFixtures

final class ShellSmokeTests: XCTestCase {
    @MainActor
    func test_smoke01_launchSeeded_tabBarExists_andEveryTabSwitches() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-seed=mock",
            "--uitest-today=2026-06-09",
            "--uitest-disable-animations",
        ]
        app.launch()

        // (tab button id, screen container id — `screen.<tab>` app convention)
        let tabs: [(button: String, screen: String)] = [
            (AXID.tabbarToday, "screen.today"),
            (AXID.tabbarTrackers, "screen.trackers"),
            (AXID.tabbarInsights, "screen.insights"),
            (AXID.tabbarEvents, "screen.events"),
        ]

        // All four tab-bar buttons exist.
        for tab in tabs {
            XCTAssertTrue(app.buttons[tab.button].waitForExistence(timeout: 10),
                          "missing tab button \(tab.button)")
        }

        // Launch lands on Today.
        XCTAssertTrue(app.otherElements["screen.today"].waitForExistence(timeout: 5),
                      "launch did not land on the Today screen")

        // Each tab switches: tap → its screen container exists.
        for tab in tabs.reversed() {
            app.buttons[tab.button].tap()
            XCTAssertTrue(app.otherElements[tab.screen].waitForExistence(timeout: 5),
                          "tapping \(tab.button) did not show \(tab.screen)")
        }
    }
}
