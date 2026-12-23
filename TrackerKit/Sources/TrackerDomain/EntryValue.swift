// EntryValue.swift — the variant value an entry stores, plus JS-faithful
// number→string formatting.

import Foundation

/// The value stored by an entry. Numeric kinds (scale/options/yesno/number)
/// store `.number`; `note` kind stores `.text`. "No entry" is represented by
/// `nil` at the use site (production has no row; prototype had `v == null`).
public enum EntryValue: Sendable, Hashable, Codable {
    case number(Double)
    case text(String)

    public var numberValue: Double? {
        if case .number(let d) = self { return d }
        return nil
    }

    public var textValue: String? {
        if case .text(let s) = self { return s }
        return nil
    }

    // Codable as a bare JSON scalar (number or string) — matches fixture shapes.
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) {
            self = .number(d)
        } else {
            self = .text(try c.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .number(let d): try c.encode(d)
        case .text(let s): try c.encode(s)
        }
    }
}

/// JS-faithful `String(v)` / template-literal rendering of a number:
/// integral doubles drop the fractional part ("3", not "3.0"); everything else
/// uses Swift's shortest round-trip description, which matches JS for the
/// magnitudes this app produces ("7.5", "0.6428571428571429").
public func jsNumberString(_ v: Double) -> String {
    if v.isFinite, v == v.rounded(), abs(v) < 1e15 {
        return String(Int64(v))
    }
    return String(v)
}
