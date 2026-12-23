// StatsPrimitives.swift — math primitives + labels, transcribed from
// tools/golden/reference/stats.js lines 8–26. Every formula is a literal
// port; golden parity (golden-primitives.json) depends on the exact
// coefficients and operation order.

#if canImport(Darwin)
import func Darwin.exp
#elseif canImport(Glibc)
import func Glibc.exp
#endif

// ── JS semantics helpers ──────────────────────────────

/// JS `x || 1e-9` denominator guard: falls back when `x` is `0`, `-0`, or `NaN`.
public func guardDenom(_ x: Double) -> Double {
    (x == 0 || x.isNaN) ? 1e-9 : x
}

/// JS `Math.round(x)` for the non-negative inputs used here: half-up,
/// `floor(x + 0.5)`. NOT `.toNearestOrEven`.
public func jsRoundHalfUp(_ x: Double) -> Double {
    (x + 0.5).rounded(.down)
}

// ── basic math (stats.) ─────────────────────────────────────────────

/// `mean(a) = Σ a[i] / a.length` — empty input → `0/0 = NaN`, exactly like JS
/// (callers gate on n; the primitive itself must mirror JS for golden tests).
/// Left-to-right summation, same as `a.reduce((s,x)=>s+x,0)`.
public func mean(_ a: [Double]) -> Double {
    var s = 0.0
    for x in a { s += x }
    return s / Double(a.count)
}

/// Sample variance (n−1). `a.count < 2` → 0 (explicit JS guard, not NaN).
/// `m` optionally precomputed, like the JS `m = m ?? mean(a)`.
public func variance(_ a: [Double], mean m: Double? = nil) -> Double {
    if a.count < 2 { return 0 }
    let mm = m ?? mean(a)
    var s = 0.0
    for x in a { s += (x - mm) * (x - mm) }
    return s / Double(a.count - 1)
}

/// Error function, Abramowitz & Stegun 7.1.26 (max abs error 1.5e-7).
/// Transcribed verbatim from stats.— NEVER substitute libm `erf`; the
/// approximation IS the spec (e.g. `erfAS(0) ≈ 9.99999972e-10`, not 0).
public func erfAS(_ x: Double) -> Double {
    let s: Double = x < 0 ? -1 : 1
    let ax = abs(x)
    let t = 1 / (1 + 0.3275911 * ax)
    let y = 1 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-ax * ax)
    return s * y
}

/// `Φ(z) = 0.5 · (1 + erf(z / √2))` — stats. `Double(2).squareRoot()`
/// equals JS `Math.SQRT2` bit-for-bit (both correctly rounded).
public func normalCdf(_ z: Double) -> Double {
    0.5 * (1 + erfAS(z / 2.0.squareRoot()))
}

/// Two-tailed p from a t/z statistic (normal approximation), clamped 0…1.
/// stats.
public func twoTailP(_ t: Double) -> Double {
    max(0, min(1, 2 * (1 - normalCdf(abs(t)))))
}

// ── labels (stats.) ────────────────────────────────────────────────

/// Significance label from p — strict `<`, evaluated in order; NaN p → Weak.
public enum SigLabel: String, Codable, Sendable, Equatable {
    case strong = "Strong", likely = "Likely", possible = "Possible", weak = "Weak"
}

public func sigLabel(_ p: Double) -> SigLabel {
    p < 0.01 ? .strong
        : p < 0.05 ? .likely
        : p < 0.10 ? .possible
        : .weak
}

/// Effect-size label (Cohen's d buckets on |d|) — inclusive `≥`, in order;
/// NaN d → tiny (all comparisons false, like JS).
public enum EffectLabel: String, Codable, Sendable, Equatable {
    case large, medium, small, tiny
}

public func effectLabel(_ d: Double) -> EffectLabel {
    let a = abs(d)
    return a >= 0.8 ? .large
        : a >= 0.5 ? .medium
        : a >= 0.2 ? .small
        : .tiny
}

/// Confidence percent: `clamp(roundHalfUp((1−p)·100), 0, 99)` — Int in 0…99;
/// never 100 (p ≤ 0.005 caps at 99). stats.
public func conf(_ p: Double) -> Int {
    Int(max(0, min(99, jsRoundHalfUp((1 - p) * 100))))
}
