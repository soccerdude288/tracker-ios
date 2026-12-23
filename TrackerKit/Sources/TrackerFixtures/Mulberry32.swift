// Mulberry32.swift — bit-exact Swift port of the prototype's seeded RNG.
// Source of truth: tools/golden/reference/data.js
//
//   function mulberry32(a){return function(){
//     a|=0; a=a+0x6D2B79F5|0;
//     let t=Math.imul(a^a>>>15,1|a);
//     t=t+Math.imul(t^t>>>7,61|t)^t;
//     return((t^t>>>14)>>>0)/4294967296;
//   };}
//
// JS keeps `a` as an Int32 (`|0`) and `t` flows through Math.imul (wrapping
// 32-bit multiply) and `>>>` (unsigned shift). Every operation is congruent
// mod 2^32, so representing the state as UInt32 with Swift's wrapping
// operators (&+, &*) and logical right shift (>> on UInt32) is bit-identical
// — signedness washes out under wrapping arithmetic; the final `>>>0`
// coercion is the identity on a UInt32. Proven by the exact-match golden
// tests and the pinned first-five-draws tests.

/// The prototype's seeded RNG. `next()` returns a Double in [0, 1) with
/// exactly the same draw sequence as the JS `mulberry32(seed)` closure.
public struct Mulberry32: Sendable {
    public private(set) var state: UInt32

    public init(seed: UInt32) {
        self.state = seed
    }

    /// One draw — mirrors one call of the JS closure.
    public mutating func next() -> Double {
        state &+= 0x6D2B79F5                       // a = a + 0x6D2B79F5 | 0
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)             // Math.imul(a ^ a>>>15, 1 | a)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))     // t = t + Math.imul(t ^ t>>>7, 61 | t) ^ t
        return Double(t ^ (t >> 14)) / 4294967296.0
    }
}
