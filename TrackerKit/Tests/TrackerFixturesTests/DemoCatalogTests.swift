// DemoCatalogTests.swift — demo TRACKERS / EVENTS / PROFILE spot checks
// against snapshot-mock.json.

import Foundation
import Testing
@testable import TrackerFixtures
import TrackerDomain

struct DemoCatalogTests {

    @Test func trackers_countAndIDs() {
        #expect(DemoData.trackers.count == 6)
        #expect(DemoData.trackers.map(\.id) == ["impat", "thirst", "prod", "sleep", "head", "mood"])
    }

    @Test func trackers_matchSnapshotSpecsExactly() {
        let expected = Fixtures.snapshot.trackers.map(\.spec)
        #expect(DemoData.trackers == expected)
    }

    @Test func trackers_keyFields() {
        let byID = Dictionary(uniqueKeysWithValues: DemoData.trackers.map { ($0.id, $0) })
        // Reminder times (only impat + prod have reminders).
        #expect(byID["impat"]?.reminder == Reminder(on: true, time: "21:00"))
        #expect(byID["prod"]?.reminder == Reminder(on: true, time: "18:00"))
        #expect(byID["thirst"]?.reminder == nil)
        #expect(byID["sleep"]?.reminder == nil)
        // Health flag lives on sleep only.
        #expect(byID["sleep"]?.health == true)
        #expect(byID["sleep"]?.healthMetric == "Sleep Analysis")
        #expect(DemoData.trackers.filter(\.health).map(\.id) == ["sleep"])
        // Kind/bounds/options spot checks.
        #expect(byID["impat"]?.kind == .scale)
        #expect(byID["impat"]?.min == 0)
        #expect(byID["impat"]?.max == 5)
        #expect(byID["thirst"]?.options == ["None", "Light", "Heavy"])
        #expect(byID["prod"]?.options == ["Not productive", "Mixed", "Productive"])
        #expect(byID["prod"]?.cadence == .weekly)
        #expect(byID["sleep"]?.unit == "h")
        // mood is cadence 'daily' in data.js; "Whenever" is only its cue copy.
        #expect(byID["mood"]?.cadence == .daily)
    }

    @Test func trackerCues_verbatim() {
        #expect(DemoData.trackerCues == [
            "impat": "Every evening",
            "thirst": "Every afternoon",
            "prod": "Every Sunday",
            "sleep": "Every morning",
            "head": "Every evening",
            "mood": "Whenever",
        ])
    }

    @Test func events_countIDsAndDays() {
        #expect(DemoData.events.count == 4)
        #expect(DemoData.events.map(\.id) == ["ev_soccer", "ev_jog", "ev_proj", "ev_caf"])
        #expect(DemoData.events.map(\.day) == [12, 56, 95, 132])
        // Match the snapshot's serialized events field-for-field.
        for (got, want) in zip(DemoData.events, Fixtures.snapshot.events) {
            #expect(got.id == want.id)
            #expect(got.title == want.title)
            #expect(got.emoji == want.emoji)
            #expect(got.note == want.note)
            #expect(got.day == want.day)
        }
    }

    @Test func events_dayOffsetsResolveToCalendarDates() {
        // START 2026-01-06 + 12/56/95/132 → Jan 18 / Mar 3 / Apr 11 / May 18 2026.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let expected = [
            DayKey(year: 2026, month: 1, day: 18),
            DayKey(year: 2026, month: 3, day: 3),
            DayKey(year: 2026, month: 4, day: 11),
            DayKey(year: 2026, month: 5, day: 18),
        ]
        #expect(DemoData.events.map { $0.dayKey(calendar: cal) } == expected)
    }

    @Test func profile_matchesSnapshot() {
        let p = DemoData.profile
        let want = Fixtures.snapshot.profile
        #expect(p.name == want.name)
        #expect(p.email == want.email)
        #expect(p.initials == want.initials)
        #expect(p.since == want.since)
        #expect(p.appearance == "System")
        // initials stay consistent with the domain derivation rule.
        #expect(initials(fromName: p.name) == p.initials)
    }

    @Test func todayLog_initialState() {
        #expect(DemoData.todayLog == ["sleep": .number(7.5)])
    }
}
