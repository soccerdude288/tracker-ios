// KindChipLabelTests.swift — TypeChip strings, incl. The {min}–{max}
// port fix.

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("KindChip label")
struct KindChipLabelTests {

    private func spec(kind: TrackerKind, min: Int? = nil, max: Int? = nil,
                      unit: String? = nil, options: [String]? = nil) -> TrackerSpec {
        TrackerSpec(id: "t", name: "T", emoji: "📊", kind: kind, cadence: .daily,
                    min: min, max: max, unit: unit, options: options)
    }

    @Test("scale reads {min}–{max} (en dash) — NOT the prototype's hardcoded 0")
    func scaleLabel() {
        #expect(KindChip.label(for: spec(kind: .scale, min: 0, max: 5)) == "0–5")
        #expect(KindChip.label(for: spec(kind: .scale, min: 1, max: 10)) == "1–10")  // Fix
    }

    @Test("options reads {n} options")
    func optionsLabel() {
        #expect(KindChip.label(for: spec(kind: .options, options: ["None", "Light", "Heavy"])) == "3 options")
        #expect(KindChip.label(for: spec(kind: .options, options: nil)) == "0 options")
    }

    @Test("yesno reads Yes / No")
    func yesnoLabel() {
        #expect(KindChip.label(for: spec(kind: .yesno)) == "Yes / No")
    }

    @Test("number: unit suffix only when set (JS falsy: empty string = unset)")
    func numberLabel() {
        #expect(KindChip.label(for: spec(kind: .number, unit: "h")) == "Number (h)")
        #expect(KindChip.label(for: spec(kind: .number, unit: nil)) == "Number")
        #expect(KindChip.label(for: spec(kind: .number, unit: "")) == "Number")
    }

    @Test("note reads Note")
    func noteLabel() {
        #expect(KindChip.label(for: spec(kind: .note)) == "Note")
    }
}
