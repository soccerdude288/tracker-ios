// LogControlModelTests.swift — on the pure LogControlModel; display strings
// ride the domain valLabel.

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("LogControlModel")
struct LogControlModelTests {

    private func scaleSpec(min: Int = 0, max: Int = 5) -> TrackerSpec {
        TrackerSpec(id: "impat", name: "Impatience", emoji: "😤",
                    kind: .scale, cadence: .daily, min: min, max: max)
    }

    private func optionsSpec(_ options: [String]) -> TrackerSpec {
        TrackerSpec(id: "prod", name: "Productivity", emoji: "🎯",
                    kind: .options, cadence: .daily, options: options)
    }

    private var numberSpec: TrackerSpec {
        TrackerSpec(id: "sleep", name: "Sleep", emoji: "🌙",
                    kind: .number, cadence: .daily, min: 3, max: 10, unit: "h")
    }

    private var noteSpec: TrackerSpec {
        TrackerSpec(id: "mood", name: "Journal", emoji: "📓",
                    kind: .note, cadence: .daily)
    }

    @Test("Scale 0…5 shows exactly 6 segments; selecting 3 marks only that segment")
    func aLog1_scaleSegments() {
        var m = LogControlModel(spec: scaleSpec())
        #expect(m.scaleSegments == [0, 1, 2, 3, 4, 5])
        #expect(m.scaleSegments.count == 6)
        #expect(m.scaleSegments.allSatisfy { !m.isSelected($0) })

        m.select(3)
        #expect(m.isSelected(3))
        #expect(m.scaleSegments.filter { m.isSelected($0) } == [3])
        #expect(m.value == .number(3))
        #expect(m.canSave)

        // re-selecting another segment moves the single selection
        m.select(1)
        #expect(m.scaleSegments.filter { m.isSelected($0) } == [1])
    }

    @Test("Non-zero scale lower bound keeps min…max labels")
    func scaleNonZeroMin() {
        let m = LogControlModel(spec: scaleSpec(min: 1, max: 5))
        #expect(m.scaleSegments == [1, 2, 3, 4, 5])
    }

    @Test("Any option label > 8 chars stacks vertically; short labels stay in a row")
    func aLog2_optionStacking() {
        let long = LogControlModel(spec: optionsSpec(["Not productive", "Mixed", "Productive"]))
        #expect(long.stacksVertically)

        let short = LogControlModel(spec: optionsSpec(["None", "Light", "Heavy"]))
        #expect(!short.stacksVertically)
    }

    @Test("options select stores the chip index; valLabel resolves the label")
    func optionsSelection() {
        var m = LogControlModel(spec: optionsSpec(["None", "Light", "Heavy"]))
        m.select(2)
        #expect(m.value == .number(2))
        #expect(m.valueLabel == "Heavy")          // Reuse
        #expect(m.isSelected(2) && !m.isSelected(0))
    }

    @Test("yesno offers No/Yes chips (index No=0, Yes=1), lays out horizontally")
    func yesnoChips() {
        var m = LogControlModel(spec: TrackerSpec(
            id: "head", name: "Headache", emoji: "🤕", kind: .yesno, cadence: .daily))
        #expect(m.optionLabels == ["No", "Yes"])
        #expect(!m.stacksVertically)
        m.select(1)
        #expect(m.valueLabel == "Yes")
    }

    @Test("Number unit h steps by 0.5; + clamps at max, − from 10 gives 9.5")
    func aLog3_clampAndHalfStep() {
        var m = LogControlModel(spec: numberSpec, value: .number(10))
        #expect(m.step == 0.5)

        m.increment()
        #expect(m.value == .number(10))           // clamp at max

        m.decrement()
        #expect(m.value == .number(9.5))          // half steps for hours
        #expect(m.numberDisplayText == "9.5")
        #expect(m.valueLabel == "9.5h")

        // clamp at min too
        var lo = LogControlModel(spec: numberSpec, value: .number(3))
        lo.decrement()
        #expect(lo.value == .number(3))
    }

    @Test("non-h units step by 1")
    func wholeStepForOtherUnits() {
        var m = LogControlModel(spec: TrackerSpec(
            id: "coffee", name: "Coffee", emoji: "☕️", kind: .number,
            cadence: .daily, min: 0, max: 8, unit: "×"), value: .number(2))
        #expect(m.step == 1)
        m.increment()
        #expect(m.value == .number(3))
    }

    @Test("Nil number displays the midpoint but Save stays disabled until interaction")
    func aLog4_midpointDisplayNoSave() {
        var m = LogControlModel(spec: numberSpec)
        #expect(m.value == nil)
        #expect(m.numberDisplayValue == 6.5)      // (3+10)/2
        #expect(m.numberDisplayText == "6.5")
        #expect(m.unitText == "h")
        #expect(!m.canSave)                       // display default ≠ a value

        m.increment()                             // first interaction: midpoint + 0.5
        #expect(m.value == .number(7))
        #expect(m.numberDisplayText == "7")       // JS-faithful "7", not "7.0"
        #expect(m.canSave)
    }

    @Test("note kind: text transitions; empty text keeps Save disabled (ready = val !== '')")
    func noteTransitions() {
        var m = LogControlModel(spec: noteSpec)
        #expect(m.noteText.isEmpty)
        #expect(!m.canSave)

        m.setNote("rough day")
        #expect(m.noteText == "rough day")
        #expect(m.canSave)

        m.setNote("")                             // prototype: '' is not saveable
        #expect(!m.canSave)
        #expect(LogControlModel.notePlaceholder == "A line about your day…")
    }

    @Test("nil value labels as em-dash via valLabel")
    func nilLabel() {
        #expect(LogControlModel(spec: scaleSpec()).valueLabel == "—")
    }
}
