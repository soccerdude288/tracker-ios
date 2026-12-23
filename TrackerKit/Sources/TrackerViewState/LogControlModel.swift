// LogControlModel.swift — pure interaction model behind the adaptive
// LogControl. The SwiftUI view in the app target switches on `kind` and
// binds to this state; every transition (segment select, chip select,
// stepper increment, note edit) is a mutating func testable without
// rendering.
//
// Prototype counterpart: `LogControl` + the prototype
// EntrySheet `ready = val !== undefined && val !== ''`.

import TrackerDomain

public struct LogControlModel: Sendable, Equatable {
    /// Option labels longer than this stack the chips vertically.
    public static let optionStackThreshold = 8
    /// Note-kind placeholder.
    public static let notePlaceholder = "A line about your day…"

    public let spec: TrackerSpec
    /// Current entry value; `nil` = nothing chosen yet (prototype `val ===
    /// undefined`). The number midpoint is a *display* default only — it
    /// never sets `value`.
    public private(set) var value: EntryValue?

    public init(spec: TrackerSpec, value: EntryValue? = nil) {
        self.spec = spec
        self.value = value
    }

    /// Save gating (prototype `ready = val !== undefined && val !== ''`):
    /// no value → disabled; note kind with empty text → disabled.
    public var canSave: Bool {
        guard let value else { return false }
        if case .text(let s) = value { return !s.isEmpty }
        return true
    }

    // ── scale ──────────────────────────────────────────────────
    // Row of equal-width segments labeled min…max.

    /// Segment numbers `min…max` (min 0 max 5 → 6 segments 0…5).
    public var scaleSegments: [Int] {
        let lo = spec.min ?? 0
        let hi = spec.max ?? lo
        guard hi >= lo else { return [] }
        return Array(lo...hi)
    }

    // ── options / yesno ────────────────────────────────────────
    // Choice chips; yesno is a 2-option list (index: No=0, Yes=1).

    /// Chip labels (yesno → ["No","Yes"], options → spec.options).
    public var optionLabels: [String] {
        switch spec.kind {
        case .yesno: ["No", "Yes"]
        case .options: spec.options ?? []
        default: []
        }
    }

    /// Vertical stack iff any label exceeds 8 characters.
    public var stacksVertically: Bool {
        optionLabels.contains { $0.count > Self.optionStackThreshold }
    }

    /// Select an integer value: the segment's own number for `scale`,
    /// the chip index for `options`/`yesno` (prototype `onChange(n)` /
    /// `onChange(i)`).
    public mutating func select(_ n: Int) {
        value = .number(Double(n))
    }

    /// Whether segment/chip `n` is the selected one (only one can be —
    /// selecting "3" marks only that segment).
    public func isSelected(_ n: Int) -> Bool {
        value?.numberValue == Double(n)
    }

    // ── number ─────────────────────────────────────────────────
    // −/+ stepper around a big mono value with unit.

    /// Step = 0.5 when unit == "h", else 1.
    public var step: Double {
        spec.unit == "h" ? 0.5 : 1
    }

    /// Display midpoint `(min+max)/2` when no value exists (a display
    /// default; `value` stays nil and Save stays disabled).
    public var numberMidpoint: Double {
        Double((spec.min ?? 0) + (spec.max ?? 0)) / 2
    }

    /// The number the big mono label shows.
    public var numberDisplayValue: Double {
        value?.numberValue ?? numberMidpoint
    }

    /// JS-faithful display text for the big value ("7.5", "10" — unit drawn
    /// separately, per the prototype's two spans).
    public var numberDisplayText: String {
        jsNumberString(numberDisplayValue)
    }

    /// Unit suffix text ("h", "×", "" when unset).
    public var unitText: String {
        spec.unit ?? ""
    }

    /// Stepper + (clamped to min…max, 1-decimal rounding).
    public mutating func increment() { stepNumber(by: step) }

    /// Stepper − (clamped to min…max, 1-decimal rounding).
    public mutating func decrement() { stepNumber(by: -step) }

    private mutating func stepNumber(by delta: Double) {
        // prototype: onChange(+(Math.max(min, Math.min(max, v+dv)).toFixed(1)))
        let lo = Double(spec.min ?? 0)
        let hi = Double(spec.max ?? 0)
        let next = min(hi, max(lo, numberDisplayValue + delta))
        value = .number((next * 10).rounded() / 10)
    }

    // ── note ───────────────────────────────────────────────────

    /// Text-area contents (note kind).
    public var noteText: String {
        value?.textValue ?? ""
    }

    /// Set the note text; mirrors the prototype where typing always assigns
    /// a string ("" keeps Save disabled via `canSave`).
    public mutating func setNote(_ text: String) {
        value = .text(text)
    }

    // ── shared display ─────────────────────────────────────────

    /// Human label for the current value via the domain `valLabel`
    /// ("7.5h", "Heavy", "Yes", "—").
    public var valueLabel: String {
        valLabel(spec, value)
    }
}
