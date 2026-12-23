// ProfileDerivationTests.swift —
// initials/first-name/email/account/greeting/remLabel.

import Foundation
import Testing
@testable import TrackerDomain

@Suite("profile & display derivations")
struct ProfileDerivationTests {

    @Test func test_initials_firstTwoNameParts() {
        #expect(initials(fromName: "Jordan Avery") == "JA")
        #expect(initials(fromName: "jordan") == "J")
        #expect(initials(fromName: "Mary Jane Watson") == "MJ")
        #expect(initials(fromName: "") == "?")  // prototype `(name||'?')` default
    }

    @Test func test_initials_matchDemoProfileFixture() {
        let p = Fixtures.snapshot.profile
        #expect(initials(fromName: p.name) == p.initials)  // "Jordan Avery" → "JA"
    }

    @Test func test_firstNameDerivation() {
        #expect(firstName(fromName: "Jordan Avery") == "Jordan")
        #expect(firstName(fromName: "Jordan") == "Jordan")
        #expect(firstName(fromName: "") == nil)
        #expect(firstName(fromName: "   ") == nil)
    }

    @Test func test_emailRegexIsUnanchored() {
        #expect(isValidEmail("a@b.c"))
        #expect(!isValidEmail("a@b"))
        #expect(!isValidEmail("@b.c"))
        // UNANCHORED: the substring "b@c.d" matches — faithful prototype port.
        #expect(isValidEmail("a b@c.d"))
        #expect(isValidEmail("jordan.avery@example.com"))
        #expect(!isValidEmail(""))
        #expect(!isValidEmail("plain text"))
    }

    @Test func test_accountDisplayDerivation() {
        #expect(accountDisplay(forUserInput: "jordan") == "jordan@icloud.com")
        #expect(accountDisplay(forUserInput: "a@b.co") == "a@b.co")
        #expect(accountDisplay(forUserInput: "") == "jordan.avery@icloud.com")
        #expect(accountDisplay(forUserInput: "  jordan  ") == "jordan@icloud.com")
        // Faithful quirk: the '@' membership test runs on the RAW input.
        #expect(accountDisplay(forUserInput: " @ ") == "@")
    }

    @Test func test_greetingBoundaries() {
        #expect(greeting(forHour: 9) == "Good morning")
        #expect(greeting(forHour: 11) == "Good morning")   // 11:59 → morning
        #expect(greeting(forHour: 12) == "Good afternoon") // 12:00 → afternoon
        #expect(greeting(forHour: 14) == "Good afternoon")
        #expect(greeting(forHour: 17) == "Good afternoon") // 17:59 → afternoon
        #expect(greeting(forHour: 18) == "Good evening")   // 18:00 → evening
        #expect(greeting(forHour: 19) == "Good evening")
        #expect(greeting(forHour: 0) == "Good morning")
        #expect(greeting(forHour: 23) == "Good evening")
    }

    @Test func test_greetingWithInjectedClock() {
        let cal = calendar("America/Los_Angeles")
        let twoPM = cal.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 14))!
        #expect(greeting(at: twoPM, calendar: cal) == "Good afternoon")
        let nineAM = cal.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 9))!
        #expect(greeting(at: nineAM, calendar: cal) == "Good morning")
    }

    @Test func test_remLabel_12HourFormatting() {
        #expect(remLabel("21:00") == "9:00 PM")
        #expect(remLabel("08:00") == "8:00 AM")
        #expect(remLabel("18:00") == "6:00 PM")
        #expect(remLabel("00:30") == "12:30 AM")  // h12 0 → 12
        #expect(remLabel("12:00") == "12:00 PM")
        #expect(remLabel("18:05") == "6:05 PM")   // minutes zero-padded
    }

    @Test func test_remLabel_fallback2100WhenTimeAbsent() {
        #expect(remLabel(nil) == "9:00 PM")  // fallback
    }
}
