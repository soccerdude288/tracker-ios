// TrackerKind.swift — the five tracker kinds (prototype `type` / TYPES catalog).

/// The five tracker input kinds (prototype field name: `type`).
public enum TrackerKind: String, Sendable, Hashable, CaseIterable, Codable {
    case scale
    case options
    case yesno
    case number
    case note

    /// Picker / detail-header display string (prototype `TYPES[kind].label`).
    public var label: String {
        switch self {
        case .scale: "Scale"
        case .options: "Pick one"
        case .yesno: "Yes / No"
        case .number: "Number"
        case .note: "Note"
        }
    }

    /// Picker hint string (prototype `TYPES[kind].hint`).
    public var hint: String {
        switch self {
        case .scale: "Rate on a number scale"
        case .options: "Choose from labels"
        case .yesno: "Did it happen?"
        case .number: "Enter a measured value"
        case .note: "Short written entry"
        }
    }
}
