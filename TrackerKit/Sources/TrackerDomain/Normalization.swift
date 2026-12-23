// Normalization.swift — normVal / valLabel ports. Normalization is
// intentionally NOT clamped (validation happens at write time).

/// Normalize a raw value to 0…1 for charting, given the tracker (prototype `normVal`).
/// `nil → nil` (missing days stay missing); `note` kind → nil (excluded from
/// numeric stats/charts).
public func normVal(_ t: TrackerSpec, _ v: EntryValue?) -> Double? {
    guard let v else { return nil }
    switch t.kind {
    case .scale, .number:
        guard let d = v.numberValue, let min = t.min, let max = t.max else { return nil }
        return (d - Double(min)) / Double(max - min)
    case .yesno:
        return v.numberValue
    case .options:
        guard let d = v.numberValue, let n = t.options?.count, n > 1 else { return nil }
        return d / Double(n - 1)
    case .note:
        return nil
    }
}

/// Y-axis scale caption for the trend chart header (ported from the
/// prototype): `scale` → "{min}–{max}",
/// `number` → "{min}–{max}{unit}" (unit may be empty), `options` → "{first} →
/// {last}", `yesno` → "No → Yes", `note` → "".
public func scaleCaption(_ t: TrackerSpec) -> String {
    switch t.kind {
    case .scale:
        return "\(t.min.map(String.init) ?? "")–\(t.max.map(String.init) ?? "")"
    case .number:
        return "\(t.min.map(String.init) ?? "")–\(t.max.map(String.init) ?? "")\(t.unit ?? "")"
    case .options:
        guard let options = t.options, let first = options.first, let last = options.last else {
            return ""
        }
        return "\(first) → \(last)"
    case .yesno:
        return "No → Yes"
    case .note:
        return ""
    }
}

/// Human label for a raw value (prototype `valLabel`). `nil → "—"`, options
/// → options[v], yesno → "Yes"/"No", number → "\(v)\(unit)" with NO space
/// ("7.5h"), scale/other → String(v).
public func valLabel(_ t: TrackerSpec, _ v: EntryValue?) -> String {
    guard let v else { return "—" }
    switch t.kind {
    case .options:
        guard let d = v.numberValue,
              let options = t.options,
              let i = Int(exactly: d.rounded()),
              options.indices.contains(i)
        else { return "—" }
        return options[i]
    case .yesno:
        return (v.numberValue ?? 0) != 0 ? "Yes" : "No"
    case .number:
        guard let d = v.numberValue else { return "—" }
        return jsNumberString(d) + (t.unit ?? "")
    default:
        switch v {
        case .number(let d): return jsNumberString(d)
        case .text(let s): return s
        }
    }
}
