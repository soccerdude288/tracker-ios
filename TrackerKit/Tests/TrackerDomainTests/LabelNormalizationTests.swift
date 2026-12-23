// LabelNormalizationTests.swift — normVal/valLabel exactness beyond the golden
// vectors (table).

import Testing
@testable import TrackerDomain

@Suite("normalization & labels")
struct LabelNormalizationTests {
    let scale05 = TrackerSpec(id: "s", name: "S", emoji: "🧪", kind: .scale, cadence: .daily, min: 0, max: 5)
    let options3 = TrackerSpec(id: "o", name: "O", emoji: "🧪", kind: .options, cadence: .daily,
                               options: ["None", "Light", "Heavy"])
    let yesno = TrackerSpec(id: "y", name: "Y", emoji: "🧪", kind: .yesno, cadence: .daily)
    let sleepNum = TrackerSpec(id: "n", name: "N", emoji: "🧪", kind: .number, cadence: .daily,
                               min: 3, max: 10, unit: "h")
    let noteKind = TrackerSpec(id: "m", name: "M", emoji: "🧪", kind: .note, cadence: .daily)
    let unitless = TrackerSpec(id: "u", name: "U", emoji: "🧪", kind: .number, cadence: .daily,
                               min: 0, max: 10)

    @Test func test_normalizationTable() {
        #expect(normVal(scale05, .number(5)) == 1.0)
        #expect(normVal(options3, .number(1)) == 0.5)
        #expect(normVal(sleepNum, .number(6.5)) == 0.5)
        #expect(normVal(yesno, .number(1)) == 1.0)
        #expect(normVal(noteKind, .text("Steady day.")) == nil)
    }

    @Test func test_nilNeverImputed_andNoteExcluded() {
        for t in [scale05, options3, yesno, sleepNum, noteKind] {
            #expect(normVal(t, nil) == nil)
        }
    }

    @Test func test_normalizationIsNotClamped() {
        // Out-of-range historical data must surface, not be squashed.
        #expect(normVal(scale05, .number(7)) == 1.4)
        #expect(normVal(scale05, .number(-1)) == -0.2)
        #expect(normVal(sleepNum, .number(2.3))! < 0)   // below-range stays below 0
    }

    @Test func test_labelTable() {
        #expect(valLabel(sleepNum, .number(7.5)) == "7.5h")
        #expect(valLabel(yesno, .number(1)) == "Yes")
        #expect(valLabel(yesno, .number(0)) == "No")
        #expect(valLabel(options3, .number(2)) == "Heavy")
        #expect(valLabel(scale05, nil) == "—")
        #expect(valLabel(noteKind, nil) == "—")
    }

    @Test func test_numberUnitConcatenation_noSpace_integralDropsDecimal() {
        #expect(valLabel(sleepNum, .number(3)) == "3h")       // not "3.0h", no space
        #expect(valLabel(sleepNum, .number(10)) == "10h")
        #expect(valLabel(unitless, .number(7.5)) == "7.5")    // nil unit → bare number
    }

    @Test func test_scaleAndNoteLabels() {
        #expect(valLabel(scale05, .number(3)) == "3")         // String(v) semantics
        #expect(valLabel(noteKind, .text("A line.")) == "A line.")
    }

    @Test(arguments: [
        (3.0, "3"), (7.5, "7.5"), (10.0, "10"), (0.0, "0"),
        (-2.0, "-2"), (0.6428571428571429, "0.6428571428571429"),
    ] as [(Double, String)])
    func test_jsNumberString(_ pair: (Double, String)) {
        #expect(jsNumberString(pair.0) == pair.1)
    }

    @Test func test_optionsLabelIndexesIntoOptions() {
        #expect(valLabel(options3, .number(0)) == "None")
        #expect(valLabel(options3, .number(1)) == "Light")
    }

    @Test func test_kindCatalogStrings() {
        // Prototype TYPES table.
        #expect(TrackerKind.scale.label == "Scale")
        #expect(TrackerKind.options.label == "Pick one")
        #expect(TrackerKind.yesno.label == "Yes / No")
        #expect(TrackerKind.number.label == "Number")
        #expect(TrackerKind.note.label == "Note")
        #expect(TrackerKind.scale.hint == "Rate on a number scale")
        #expect(TrackerKind.options.hint == "Choose from labels")
        #expect(TrackerKind.yesno.hint == "Did it happen?")
        #expect(TrackerKind.number.hint == "Enter a measured value")
        #expect(TrackerKind.note.hint == "Short written entry")
    }
}
