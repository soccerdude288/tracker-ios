// Checks that the app shell builds, and covers the DEBUG launch-argument
// parser.

import Testing
import TrackerDomain
import TrackerSnapshot
@testable import Tracker

@Test @MainActor func appSpine_shellViewsConstruct() {
    _ = TabBarView(selected: .constant(.today))
    #expect(AppTab.allCases.count == 4)
}

@Test func launchOverrides_parsesTheCanonicalContract() {
    let parsed = LaunchOverrides.parse([
        "/path/to/Tracker.app/Tracker",
        "--uitest-seed=stats-edge",
        "--uitest-today=2026-06-09",
        "--uitest-screen=insights",
        "--uitest-auth=signedOut",
        "--uitest-disable-animations",
    ])
    #expect(parsed.seed == .statsEdge)
    #expect(parsed.today == DayKey(year: 2026, month: 6, day: 9))
    #expect(parsed.screen == .tab(.insights))
    #expect(parsed.auth == .signedOut)
    #expect(parsed.disableAnimations)
}

@Test func launchOverrides_parsesDetailDeepLink_andRejectsMalformed() {
    #expect(LaunchOverrides.screenTarget("detail:impat") == .detail(trackerID: "impat"))
    #expect(LaunchOverrides.screenTarget("settings") == .settings)
    #expect(LaunchOverrides.screenTarget("bogus") == nil)
    #expect(LaunchOverrides.dayKey("2026-13-01") == nil)
    let empty = LaunchOverrides.parse(["/path/Tracker"])
    #expect(empty == LaunchOverrides())
}

@Test @MainActor func frozenClock_isTwoPMLocal_onTheGivenDay() {
    let live = LiveDateProvider()
    let frozen = FrozenDateProvider(day: DayKey(year: 2026, month: 6, day: 9),
                                    calendar: live.calendar)
    #expect(frozen.today() == DayKey(year: 2026, month: 6, day: 9))
    #expect(live.calendar.component(.hour, from: frozen.now()) == 14)
    #expect(greeting(at: frozen.now(), calendar: frozen.calendar) == "Good afternoon")
}
