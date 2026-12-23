#!/usr/bin/env python3
"""
tools/oklch2srgb.py — one-time OKLCH -> sRGB hex conversion for the design tokens
(colors, fonts and metrics in DesignTokens.swift).

Run:  python3 tools/oklch2srgb.py

The output hex values are LOCKED into
TrackerKit/Sources/TrackerViewState/DesignTokens.swift (and pinned by
TrackerViewStateTests/DesignTokenGoldenTests). There is NO runtime color math
in the app; re-run this script only if the spec palette changes, then update
both the constants and the golden test together.

Math source:
  - OKLab/OKLCH definition and the OKLab <-> linear-sRGB matrices are from
    Björn Ottosson, "A perceptual color space for image processing"
    (https://bottosson.github.io/posts/oklab/), the same reference the CSS
    Color 4 spec and colorjs.io use. The LMS->linear-sRGB matrix below is
    Ottosson's 2021-updated higher-precision version (identical to colorjs).
  - sRGB transfer function per IEC 61966-2-1 (CSS Color 4 §10.2):
    linear <= 0.0031308 ? 12.92*l : 1.055*l^(1/2.4) - 0.055.
  - color-mix(in oklch, A p%, B) per CSS Color 5: per-component linear
    interpolation in OKLCH with shorter-arc hue interpolation.
  - Out-of-sRGB-gamut colors (the saturated teal family at hue 192) are gamut
    mapped with the CSS Color 4 §13 "CSS gamut mapping" algorithm — binary
    search reducing OKLCH chroma, accepting a channel-clip when
    deltaEOK(clip, candidate) < JND 0.02 — i.e. exactly what browsers render
    for the prototype's oklch() values.

Self-check: every in-gamut converted color is round-tripped (hex -> linear
sRGB -> OKLab -> LCh) and asserted to land within hex-quantization distance
of the input (|dL|,|dC| < 4e-3; hue within 4deg, skipped at near-zero
chroma). Gamut-mapped colors instead assert deltaEOK(result, input) < 0.03
and are reported.
"""

import math

# ---- OKLab -> linear sRGB (Ottosson) ---------------------------------------

def oklch_to_oklab(L, C, H):
    hr = math.radians(H)
    return (L, C * math.cos(hr), C * math.sin(hr))

def oklab_to_linear_srgb(L, a, b):
    l_ = L + 0.3963377774 * a + 0.2158037573 * b
    m_ = L - 0.1055613458 * a - 0.0638541728 * b
    s_ = L - 0.0894841775 * a - 1.2914855480 * b
    l, m, s = l_ ** 3, m_ ** 3, s_ ** 3
    r = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    bl = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return (r, g, bl)

def linear_srgb_to_oklab(r, g, b):
    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l_, m_, s_ = l ** (1 / 3), m ** (1 / 3), s ** (1 / 3)
    return (
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_,
    )

def gamma(u):
    return 12.92 * u if u <= 0.0031308 else 1.055 * (u ** (1 / 2.4)) - 0.055

def degamma(u):
    return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4

def in_gamut(lin, eps=1e-6):
    return all(-eps <= u <= 1 + eps for u in lin)

def clip(lin):
    return [min(1.0, max(0.0, u)) for u in lin]

def delta_eok(lab1, lab2):
    return math.dist(lab1, lab2)

GAMUT_MAPPED = []

def gamut_map(name, L, C, H):
    """CSS Color 4 §13 gamut mapping: binary-search chroma reduction in OKLCH,
    accept channel clip when deltaEOK < JND (0.02). Returns linear sRGB."""
    lin = oklab_to_linear_srgb(*oklch_to_oklab(L, C, H))
    if in_gamut(lin):
        return lin, False
    if L >= 1:
        return [1.0, 1.0, 1.0], True
    if L <= 0:
        return [0.0, 0.0, 0.0], True
    JND, EPS = 0.02, 0.0001
    lo, hi = 0.0, C
    lo_in_gamut = True
    current = lin
    while hi - lo > EPS:
        c = (lo + hi) / 2
        cand_lab = oklch_to_oklab(L, c, H)
        cand_lin = oklab_to_linear_srgb(*cand_lab)
        if lo_in_gamut and in_gamut(cand_lin):
            lo = c
            current = cand_lin
        else:
            clipped = clip(cand_lin)
            E = delta_eok(linear_srgb_to_oklab(*clipped), cand_lab)
            if E < JND:
                if JND - E < EPS:
                    GAMUT_MAPPED.append((name, C, c))
                    return clipped, True
                lo_in_gamut = False
                lo = c
                current = clipped
            else:
                hi = c
    GAMUT_MAPPED.append((name, C, (lo + hi) / 2))
    return clip(current), True

def oklch_to_hex(name, L, C, H):
    lin, mapped = gamut_map(name, L, C, H)
    rgb255 = [round(gamma(min(1.0, max(0.0, u))) * 255) for u in lin]
    hexv = "#%02X%02X%02X" % tuple(rgb255)
    # self-check
    lin2 = [degamma(c / 255) for c in rgb255]
    L2, a2, b2 = linear_srgb_to_oklab(*lin2)
    if mapped:
        E = delta_eok((L2, a2, b2), oklch_to_oklab(L, C, H))
        assert E < 0.03, (name, "gamut-mapped deltaEOK", E)
    else:
        C2 = math.hypot(a2, b2)
        assert abs(L2 - L) < 4e-3, (name, L, L2)
        assert abs(C2 - C) < 4e-3, (name, C, C2)
        if C > 0.02:  # hue meaningless at near-zero chroma
            H2 = math.degrees(math.atan2(b2, a2)) % 360
            dh = min(abs(H2 - H), 360 - abs(H2 - H))
            assert dh < 4.0, (name, H, H2)
    return hexv

def mix_oklch(name, c1, p, c2):
    """color-mix(in oklch, c1 p%, c2 (1-p)%) -> hex. c = (L, C, H)."""
    L = c1[0] * p + c2[0] * (1 - p)
    C = c1[1] * p + c2[1] * (1 - p)
    h1, h2 = c1[2], c2[2]
    d = ((h2 - h1 + 180) % 360) - 180  # shorter arc
    H = (h1 + d * (1 - p)) % 360
    return oklch_to_hex(name, L, C, H)

# ---- the spec palette -------------------

LIGHT = {
    "bg":        (0.968, 0.006, 80),
    "bg2":       (0.945, 0.007, 80),
    "surface":   (0.995, 0.003, 90),
    "surface2":  (0.978, 0.005, 85),
    "ink":       (0.255, 0.012, 70),
    "ink2":      (0.50,  0.012, 70),
    "ink3":      (0.68,  0.010, 70),
    "teal":      (0.62,  0.11, 192),
    "tealInk":   (0.46,  0.09, 192),
    "coral":     (0.64,  0.13, 42),
    "coralInk":  (0.50,  0.12, 42),
    "good":      (0.66,  0.11, 155),
    "warn":      (0.74,  0.12, 75),
}
DARK = {
    "bg":        (0.205, 0.012, 70),
    "bg2":       (0.255, 0.012, 70),
    "surface":   (0.262, 0.012, 70),
    "surface2":  (0.310, 0.012, 70),
    "ink":       (0.965, 0.006, 80),
    "ink2":      (0.785, 0.010, 80),
    "ink3":      (0.605, 0.010, 80),
    "tealInk":   (0.74,  0.10, 192),
    "coralInk":  (0.76,  0.12, 42),
    # teal / coral / good / warn unchanged in dark mode
}
for k in ("teal", "coral", "good", "warn"):
    DARK[k] = LIGHT[k]

# 7-swatch per-tracker palette — same in both schemes
PALETTE = {
    "teal":      LIGHT["teal"],
    "blue":      (0.62, 0.11, 230),
    "violet":    (0.55, 0.10, 285),
    "coral":     LIGHT["coral"],
    "oliveGold": (0.64, 0.12, 95),
    "green":     (0.60, 0.10, 155),
    "pink":      (0.60, 0.10, 330),
}

def main():
    print("== base tokens (light / dark) ==")
    for name in LIGHT:
        lh = oklch_to_hex(f"{name}.light", *LIGHT[name])
        dh = oklch_to_hex(f"{name}.dark", *DARK[name])
        print(f'  {name:10s} light {lh}  dark {dh}')

    print("\n== 7-swatch tracker palette ==")
    for name, c in PALETTE.items():
        print(f'  {name:10s} {oklch_to_hex("palette." + name, *c)}')

    print("\n== precomputed color-mix blends (iOS 17 has no color-mix) ==")
    print("  tile fill = color-mix(in oklch, trackerColor 16%, surface):")
    for name, c in PALETTE.items():
        lt = mix_oklch(f"tile.{name}.light", c, 0.16, LIGHT["surface"])
        dk = mix_oklch(f"tile.{name}.dark", c, 0.16, DARK["surface"])
        print(f'    {name:10s} light {lt}  dark {dk}')
    print("  health badge fill = color-mix(in oklch, coral 12%, surface):")
    hb_l = mix_oklch("healthBadge.light", LIGHT["coral"], 0.12, LIGHT["surface"])
    hb_d = mix_oklch("healthBadge.dark", LIGHT["coral"], 0.12, DARK["surface"])
    print(f'    {"":10s} light {hb_l}  dark {hb_d}')

    if GAMUT_MAPPED:
        print("\nGamut-mapped (CSS Color 4 chroma reduction, deltaEOK < 0.03 verified):")
        for name, c0, c1 in GAMUT_MAPPED:
            print(f"  {name}: chroma {c0} -> {c1:.5f}")
    print("All self-checks passed.")

if __name__ == "__main__":
    main()
