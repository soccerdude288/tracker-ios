// StatsPrimitivesGoldenTests.swift — replay of EVERY vector in
// golden-primitives.json against the TrackerStats port. The vectors were
// produced by executing the real stats.js under Node
// (tools/golden/gen-stats-vectors.mjs); equality here proves JS parity.

import Testing
import TrackerStats

@Suite("golden-primitives replay")
struct StatsPrimitivesGoldenTests {

    @Test(arguments: StatsFixtures.primitives.erf)
    func erf_goldenReplay(_ c: GoldenPrimitives.XYCase) {
        assertGoldenEqual(erfAS(c.x.value), c.y.value)
    }

    @Test(arguments: StatsFixtures.primitives.normalCdf)
    func normalCdf_goldenReplay(_ c: GoldenPrimitives.XYCase) {
        assertGoldenEqual(normalCdf(c.x.value), c.y.value)
    }

    @Test(arguments: StatsFixtures.primitives.twoTailP)
    func twoTailP_goldenReplay(_ c: GoldenPrimitives.XYCase) {
        assertGoldenEqual(twoTailP(c.x.value), c.y.value)
    }

    @Test(arguments: StatsFixtures.primitives.mean)
    func mean_goldenReplay(_ c: GoldenPrimitives.ArrayCase) {
        assertGoldenEqual(mean(c.input), c.y.value)   // [] → NaN == NaN
    }

    @Test(arguments: StatsFixtures.primitives.variance)
    func variance_goldenReplay(_ c: GoldenPrimitives.ArrayCase) {
        assertGoldenEqual(variance(c.input), c.y.value)
        // The optional precomputed-mean path (JS `m = m ?? mean(a)`) must be
        // indistinguishable from the self-computed one.
        assertGoldenEqual(variance(c.input, mean: mean(c.input)), c.y.value)
    }

    @Test(arguments: StatsFixtures.primitives.conf)
    func conf_goldenReplay(_ c: GoldenPrimitives.ConfCase) {
        #expect(conf(c.p) == c.y)   // integer: exact rule
    }

    @Test(arguments: StatsFixtures.primitives.sigLabel)
    func sigLabel_goldenReplay(_ c: GoldenPrimitives.PLabelCase) {
        #expect(sigLabel(c.p.value).rawValue == c.y)   // label: exact rule
    }

    @Test(arguments: StatsFixtures.primitives.effectLabel)
    func effectLabel_goldenReplay(_ c: GoldenPrimitives.DLabelCase) {
        #expect(effectLabel(c.d.value).rawValue == c.y)
    }

    @Test(arguments: StatsFixtures.primitives.smoothingWindow)
    func smoothingWindow_goldenReplay(_ c: GoldenPrimitives.WindowCase) {
        #expect(smoothingWindow(rangeDays: c.days) == c.y)
    }
}
