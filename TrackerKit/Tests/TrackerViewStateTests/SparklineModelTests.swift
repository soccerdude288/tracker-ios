// SparklineModelTests.swift — geometry. Mirrors the prototype Sparkline:
// filter(v != null) → slice(-22) → x = i/(n−1)·w, y = h − 3 − v·(h − 6).

import Testing
@testable import TrackerViewState

@Suite("SparklineModel")
struct SparklineModelTests {

    @Test("Fewer than 2 non-nil values → no points (empty spacer)")
    func emptyRules() {
        #expect(SparklineModel.points(normalizedValues: []) == [])
        #expect(SparklineModel.points(normalizedValues: [0.5]) == [])
        #expect(SparklineModel.points(normalizedValues: [nil, nil, nil]) == [])
        #expect(SparklineModel.points(normalizedValues: [nil, 0.4, nil]) == [])
        // exactly 2 → plots
        #expect(SparklineModel.points(normalizedValues: [0.0, 1.0]).count == 2)
    }

    @Test("A 30-value series plots only the last 22 points")
    func lastTwentyTwo() {
        let series: [Double?] = (0..<30).map { Double($0) / 29 }
        let pts = SparklineModel.points(normalizedValues: series)
        #expect(pts.count == 22)
        // first plotted value is series[8] (= 8/29), at x = 0
        #expect(pts[0].x == 0)
        #expect(abs(pts[0].y - (26 - 3 - (8.0 / 29) * 20)) < 1e-12)
        // last point at x = w with the final value
        #expect(pts[21].x == 64)
        #expect(abs(pts[21].y - (26 - 3 - 1.0 * 20)) < 1e-12)
    }

    @Test("nil-gap handling: nils are dropped BEFORE the 22-window is taken")
    func nilGaps() {
        // 30 values, every other nil → 15 non-nil; all 15 plot (gaps don't
        // consume window slots, exactly like filter-then-slice in the prototype)
        let series: [Double?] = (0..<30).map { $0.isMultiple(of: 2) ? Double($0) / 29 : nil }
        let pts = SparklineModel.points(normalizedValues: series)
        #expect(pts.count == 15)
        // x positions are uniform over the SURVIVING points
        for (i, p) in pts.enumerated() {
            #expect(abs(p.x - Double(i) / 14 * 64) < 1e-12)
        }
        // 44 values with leading nils: only the last 22 non-nil survive
        let padded: [Double?] = Array(repeating: nil, count: 14) + (0..<30).map { Double($0) / 29 }
        #expect(SparklineModel.points(normalizedValues: padded).count == 22)
    }

    @Test("y geometry: v=0 → h−3 (bottom inset), v=1 → 3 (top inset)")
    func yMapping() {
        let pts = SparklineModel.points(normalizedValues: [0.0, 1.0, 0.5])
        #expect(pts.count == 3)
        #expect(pts[0].y == 26 - 3)            // v = 0
        #expect(pts[1].y == 3)                 // v = 1: 26 − 3 − 20
        #expect(pts[2].y == 13)                // v = 0.5: 26 − 3 − 10
        // x spans the full width
        #expect(pts[0].x == 0)
        #expect(pts[1].x == 32)
        #expect(pts[2].x == 64)
    }

    @Test("custom canvas size uses the same formula")
    func customSize() {
        let pts = SparklineModel.points(normalizedValues: [0.0, 1.0], width: 100, height: 50)
        #expect(pts[0] == SparklinePoint(x: 0, y: 47))    // 50 − 3 − 0·44
        #expect(pts[1] == SparklinePoint(x: 100, y: 3))   // 50 − 3 − 44
    }

    @Test("constants: window 22, default canvas 64×26")
    func constants() {
        #expect(SparklineModel.window == 22)
        #expect(SparklineModel.defaultWidth == 64)
        #expect(SparklineModel.defaultHeight == 26)
    }
}
