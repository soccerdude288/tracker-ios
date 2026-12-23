// DemoCatalog.swift — the prototype's demo TRACKERS / EVENTS / PROFILE
// constants as TrackerDomain values. Source of truth:
// tools/golden/reference/data.js.
//
// Demo fixture data — NOT production seed data. These are the deterministic
// fixtures the golden-vector suite (and scenario seeding) is built on.

import Foundation
import TrackerDomain

/// A demo event (prototype EVENTS element). The prototype stores a concrete
/// `Date` (`addDays(START, offset)`); fixtures keep the day OFFSET from
/// `DomainConstants.demoStart` (the stats engine and golden vectors operate
/// on day indices) and derive dates through Calendar day math.
public struct DemoEvent: Sendable, Hashable {
    public var id: String
    public var title: String
    public var emoji: String
    public var note: String?
    /// Day index relative to demo START (2026-01-06).
    public var day: Int

    public init(id: String, title: String, emoji: String, note: String?, day: Int) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.note = note
        self.day = day
    }

    /// The event's calendar day (START + `day`), via DST-safe day math.
    public func dayKey(calendar: Calendar) -> DayKey {
        let start = DomainConstants.demoStart.date(in: calendar)
        return DayKey(DayMath.date(forDayIndex: day, since: start, calendar: calendar), calendar: calendar)
    }
}

/// The demo user (prototype PROFILE constant).
public struct DemoProfile: Sendable, Hashable {
    public var name: String
    public var email: String
    public var initials: String
    public var since: String
    public var appearance: String

    public init(name: String, email: String, initials: String, since: String, appearance: String) {
        self.name = name
        self.email = email
        self.initials = initials
        self.since = since
        self.appearance = appearance
    }
}

extension DemoData {
    /// The 6 demo trackers (prototype TRACKERS, declaration order preserved —
    /// the series generator depends on this order).
    public static let trackers: [TrackerSpec] = [
        TrackerSpec(
            id: "impat", name: "Impatience", emoji: "😤",
            color: "var(--teal)", hue: 192,
            kind: .scale, cadence: .daily, min: 0, max: 5,
            reminder: Reminder(on: true, time: "21:00"),
            desc: "How on-edge did you feel today?"
        ),
        TrackerSpec(
            id: "thirst", name: "Thirst", emoji: "💧",
            color: "oklch(0.62 0.11 230)", hue: 230,
            kind: .options, cadence: .afternoon,
            options: ["None", "Light", "Heavy"],
            desc: "Daytime thirst level."
        ),
        TrackerSpec(
            id: "prod", name: "Productivity", emoji: "⚡️",
            color: "oklch(0.64 0.12 95)", hue: 95,
            kind: .options, cadence: .weekly,
            options: ["Not productive", "Mixed", "Productive"],
            reminder: Reminder(on: true, time: "18:00"),
            desc: "Overall for the week."
        ),
        TrackerSpec(
            id: "sleep", name: "Sleep", emoji: "🌙",
            color: "oklch(0.55 0.10 285)", hue: 285,
            kind: .number, cadence: .daily, min: 3, max: 10, unit: "h",
            health: true, healthMetric: "Sleep Analysis",
            desc: "Hours slept last night."
        ),
        TrackerSpec(
            id: "head", name: "Headache", emoji: "🤕",
            color: "var(--coral)", hue: 42,
            kind: .yesno, cadence: .daily,
            desc: "Any headache today?"
        ),
        TrackerSpec(
            id: "mood", name: "Mood note", emoji: "📝",
            color: "oklch(0.60 0.08 330)", hue: 330,
            // NOTE: cadence is 'daily' in data.js — the "Whenever" copy is the
            // bespoke CUE string (trackerCues), not an 'anytime' cadence.
            kind: .note, cadence: .daily,
            desc: "A line about your day."
        ),
    ]

    /// The prototype's bespoke per-tracker cue strings. TrackerSpec has no
    /// `cue` field (it is derived from cadence in production) but the demo
    /// trackers carry hand-written cues that differ from `cueFor(cadence)`
    /// — e.g. impat (daily) shows "Every evening". Kept here verbatim for
    /// screens that render the demo dataset.
    public static let trackerCues: [String: String] = [
        "impat": "Every evening",
        "thirst": "Every afternoon",
        "prod": "Every Sunday",
        "sleep": "Every morning",
        "head": "Every evening",
        "mood": "Whenever",
    ]

    /// The 4 demo events (prototype EVENTS). Day offsets 12/56/95/132 from
    /// START 2026-01-06 → Jan 18 / Mar 3 / Apr 11 / May 18 2026.
    public static let events: [DemoEvent] = [
        DemoEvent(id: "ev_soccer", title: "Weekly soccer started", emoji: "⚽️",
                  note: "Sundays 6pm, rec league.", day: 12),
        DemoEvent(id: "ev_jog", title: "Started morning jog", emoji: "🏃",
                  note: "3 miles, before breakfast.", day: 56),
        DemoEvent(id: "ev_proj", title: "Started project XYZ", emoji: "🗂️",
                  note: "Big launch, lots of late nights.", day: 95),
        DemoEvent(id: "ev_caf", title: "Cut caffeine", emoji: "☕️",
                  note: "No coffee after noon.", day: 132),
    ]

    /// The demo user (prototype PROFILE).
    public static let profile = DemoProfile(
        name: "Jordan Avery",
        email: "jordan.avery@example.com",
        initials: "JA",
        since: "Jan 2026",
        appearance: "System"
    )

    /// Today's pre-logged demo state (`todayLog = { sleep: 7.5 }`):
    /// Health-synced sleep already present "today".
    public static let todayLog: [String: EntryValue] = ["sleep": .number(7.5)]
}
