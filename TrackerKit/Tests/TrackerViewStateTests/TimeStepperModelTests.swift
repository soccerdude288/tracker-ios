// TimeStepperModelTests.swift — on the pure TimeStepperModel:
// 30-minute steps, midnight wrap, 12-hour display over a stored 24-hour
// "HH:mm" string.

import Testing
@testable import TrackerViewState

@Suite("TimeStepperModel")
struct TimeStepperModelTests {

    @Test("21:00 minus → 20:30 displayed 8:30 PM; 00:00 minus wraps to 23:30")
    func aUi4_stepAndWrap() {
        var m = TimeStepperModel(time: "21:00")
        m.decrement()
        #expect(m.time == "20:30")
        #expect(m.display == "8:30 PM")

        var midnight = TimeStepperModel(time: "00:00")
        midnight.decrement()
        #expect(midnight.time == "23:30")
        #expect(midnight.display == "11:30 PM")
    }

    @Test("increment wraps forward across midnight: 23:30 + → 00:00 (12:00 AM)")
    func wrapForward() {
        var m = TimeStepperModel(time: "23:30")
        m.increment()
        #expect(m.time == "00:00")
        #expect(m.display == "12:00 AM")
    }

    @Test("12-hour display edges: midnight 12 AM, noon 12 PM, AM/PM boundary")
    func displayEdges() {
        #expect(TimeStepperModel(time: "00:00").display == "12:00 AM")
        #expect(TimeStepperModel(time: "12:00").display == "12:00 PM")
        #expect(TimeStepperModel(time: "11:30").display == "11:30 AM")
        #expect(TimeStepperModel(time: "12:30").display == "12:30 PM")
        #expect(TimeStepperModel(time: "09:05").display == "9:05 AM")
    }

    @Test("stored format stays zero-padded 24-hour HH:mm")
    func storedFormat() {
        var m = TimeStepperModel(time: "09:00")
        m.increment()
        #expect(m.time == "09:30")
        m.increment()
        #expect(m.time == "10:00")
        #expect(TimeStepperModel.format(minutes: 5) == "00:05")
    }

    @Test("default and fallback are 21:00 (prototype value || '21:00')")
    func defaultsAndFallback() {
        #expect(TimeStepperModel().time == "21:00")
        #expect(TimeStepperModel(time: nil).time == "21:00")
        #expect(TimeStepperModel(time: "garbage").time == "21:00")
        #expect(TimeStepperModel(time: "25:99").time == "21:00")
        #expect(TimeStepperModel().display == "9:00 PM")
    }

    @Test("parse round-trips valid times and rejects malformed ones")
    func parsing() {
        #expect(TimeStepperModel.parse("21:00") == 1260)
        #expect(TimeStepperModel.parse("00:00") == 0)
        #expect(TimeStepperModel.parse("23:59") == 1439)
        #expect(TimeStepperModel.parse("24:00") == nil)
        #expect(TimeStepperModel.parse("7") == nil)
        #expect(TimeStepperModel.parse("ab:cd") == nil)
    }
}
