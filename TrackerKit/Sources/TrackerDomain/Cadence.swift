// Cadence.swift — cadence enum, cue strings, default reminder times. Canonical
// value is `anytime`; the prototype's `'whenever'` string maps onto
// it.

public enum Cadence: String, Sendable, Hashable, CaseIterable, Codable {
    case daily
    case morning
    case afternoon
    case evening
    case weekly
    case anytime

    /// Map a prototype cadence string onto the canonical enum. The prototype uses
    /// `'whenever'` where the canonical enum says `anytime`.
    public init?(prototypeString: String) {
        if prototypeString == "whenever" {
            self = .anytime
        } else {
            self.init(rawValue: prototypeString)
        }
    }

    /// Derived display copy (prototype `cueFor`). daily → "Every day",
    /// weekly → "Every Sunday", anytime → "Anytime", fallback → "Every
    /// {cadence}".
    public var cue: String {
        switch self {
        case .daily: "Every day"
        case .weekly: "Every Sunday"
        case .anytime: "Anytime"
        default: "Every " + rawValue
        }
    }

    /// Default reminder time per cadence ("HH:mm"). morning → 08:00, weekly
    /// → 18:00, all others → 21:00.
    public var defaultReminderTime: String {
        switch self {
        case .morning: "08:00"
        case .weekly: "18:00"
        default: "21:00"
        }
    }
}

/// Free-function form matching the prototype's `cueFor(cadence)`.
public func cueFor(_ cadence: Cadence) -> String { cadence.cue }
