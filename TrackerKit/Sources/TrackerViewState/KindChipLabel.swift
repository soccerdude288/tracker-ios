// KindChipLabel.swift — the TypeChip text map, with the port fix:
// scale reads "{min}–{max}", not the prototype's hardcoded "0–{max}".

import TrackerDomain

public enum KindChip {
    /// Row-subtitle kind label (TrackerKindLabel view content).
    public static func label(for spec: TrackerSpec) -> String {
        switch spec.kind {
        case .scale:
            "\(spec.min ?? 0)–\(spec.max ?? 0)"            // en dash; {min}–{max}
        case .options:
            "\(spec.options?.count ?? 0) options"
        case .yesno:
            "Yes / No"
        case .number:
            // JS `t.unit ? 'Number (unit)' : 'Number'` — empty string is falsy
            spec.unit.flatMap { $0.isEmpty ? nil : "Number (\($0))" } ?? "Number"
        case .note:
            "Note"
        }
    }
}
