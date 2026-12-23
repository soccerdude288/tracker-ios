// TimeStepperModel.swift — pure model behind TimeStepperView. Compact
// −/+ stepper over a 24-hour "HH:mm" stored string: 30-minute steps, wraps
// across midnight, displays 12-hour "h:mm AM/PM". Default 21:00.
//
// Prototype counterpart: `TimePicker`.

import Foundation

public struct TimeStepperModel: Sendable, Equatable {
    public static let stepMinutes = 30
    public static let defaultTime = "21:00"

    /// Stored 24-hour "HH:mm" string (the persisted reminder format).
    public private(set) var time: String

    /// Unparseable/missing input falls back to the 21:00 default
    /// (prototype `value || '21:00'`).
    public init(time: String? = nil) {
        let t = time ?? Self.defaultTime
        self.time = Self.parse(t) == nil ? Self.defaultTime : t
    }

    /// Minutes since midnight (0…1439).
    public var totalMinutes: Int {
        Self.parse(time) ?? 0
    }

    /// 12-hour display, "8:30 PM"; midnight hour shows as 12.
    public var display: String {
        Self.display(minutes: totalMinutes)
    }

    /// +30 min, wrapping past midnight (23:30 + → 00:00).
    public mutating func increment() { step(Self.stepMinutes) }

    /// −30 min, wrapping across midnight (00:00 − → 23:30).
    public mutating func decrement() { step(-Self.stepMinutes) }

    private mutating func step(_ delta: Int) {
        // prototype: t = (total + d + 1440) % 1440
        let t = (totalMinutes + delta + 1440) % 1440
        time = Self.format(minutes: t)
    }

    // ── pure helpers ───────────────────────────────────────────

    /// "HH:mm" → minutes since midnight; nil when unparseable.
    public static func parse(_ s: String) -> Int? {
        let parts = s.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), let m = Int(parts[1]),
              (0..<24).contains(h), (0..<60).contains(m)
        else { return nil }
        return h * 60 + m
    }

    /// Minutes since midnight → zero-padded 24-hour "HH:mm".
    public static func format(minutes: Int) -> String {
        let t = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", t / 60, t % 60)
    }

    /// Minutes since midnight → 12-hour "h:mm AM/PM" (0:xx → 12:xx AM).
    public static func display(minutes: Int) -> String {
        let t = ((minutes % 1440) + 1440) % 1440
        let hh = t / 60, mm = t % 60
        let ap = hh < 12 ? "AM" : "PM"
        var h12 = hh % 12
        if h12 == 0 { h12 = 12 }
        return String(format: "%d:%02d %@", h12, mm, ap)
    }
}
