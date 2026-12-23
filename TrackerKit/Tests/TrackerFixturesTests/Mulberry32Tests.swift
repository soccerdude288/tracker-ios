// Mulberry32Tests.swift — pins the RNG port against JS-computed draws.

import Testing
@testable import TrackerFixtures

struct Mulberry32Tests {

    // Expected values computed with node v22.15.0 against the verbatim
    // data.js implementation: ~/.nvm/versions/node/v22.15.0/bin/node -e '
    // function mulberry32(a){return function(){a|=0;a=a+0x6D2B79F5|0; let
    // t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;
    // return((t^t>>>14)>>>0)/4294967296;};} const r=mulberry32(SEED);
    // for(let i=0;i<5;i++)console.log(r());' The decimal literals below are
    // JS shortest-round-trip output, so they parse back to the
    // bit-identical Double; compared with exact ==.

    @Test func firstFiveDraws_seed99() {
        var rng = Mulberry32(seed: 99)   // buildSeries seed
        let expected: [Double] = [
            0.2604658124037087,
            0.8048227655235678,
            0.5408715349622071,
            0.6902434257790446,
            0.001138708321377635,
        ]
        for (i, e) in expected.enumerated() {
            let got = rng.next()
            #expect(got == e, "seed 99 draw \(i)")
        }
    }

    @Test func firstFiveDraws_seed7() {
        var rng = Mulberry32(seed: 7)    // buildDayTags seed
        let expected: [Double] = [
            0.011704753153026104,
            0.06195825757458806,
            0.97690763277933,
            0.6990287057124078,
            0.5214452685322613,
        ]
        for (i, e) in expected.enumerated() {
            let got = rng.next()
            #expect(got == e, "seed 7 draw \(i)")
        }
    }

    @Test func drawsStayInUnitInterval() {
        var rng = Mulberry32(seed: 99)
        for _ in 0..<1000 {
            let v = rng.next()
            #expect(v >= 0 && v < 1)
        }
    }
}
