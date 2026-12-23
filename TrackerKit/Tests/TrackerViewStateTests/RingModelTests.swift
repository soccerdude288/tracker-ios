// RingModelTests.swift — completion-ring math.

import Testing
@testable import TrackerViewState

@Suite("RingModel")
struct RingModelTests {

    @Test("0/0 renders 0% progress — no divide-by-zero")
    func zeroOverZero() {
        let m = RingModel(done: 0, total: 0)
        #expect(m.fraction == 0)
        #expect(m.trimFraction == 0)
        #expect(m.sweepDegrees == 0)
        #expect(m.label == "0/0")
    }

    @Test("fraction → sweep angle from 12 o'clock")
    func fractionToAngle() {
        #expect(RingModel(done: 1, total: 4).fraction == 0.25)
        #expect(RingModel(done: 1, total: 4).sweepDegrees == 90)
        #expect(RingModel(done: 2, total: 4).sweepDegrees == 180)
        #expect(RingModel(done: 3, total: 4).sweepDegrees == 270)
        #expect(RingModel(done: 4, total: 4).sweepDegrees == 360)
    }

    @Test("the untouched-mock Today case: 0/4")
    func zeroOfFour() {
        let m = RingModel(done: 0, total: 4)
        #expect(m.fraction == 0)
        #expect(m.sweepDegrees == 0)
        #expect(m.label == "0/4")
    }

    @Test("overfull/negative input clamps for drawing but keeps the raw label")
    func clamping() {
        let over = RingModel(done: 5, total: 4)
        #expect(over.fraction == 1.25)
        #expect(over.trimFraction == 1)
        #expect(over.sweepDegrees == 360)
        #expect(over.label == "5/4")
        let negative = RingModel(done: -1, total: 4)
        #expect(negative.trimFraction == 0)
    }
}
