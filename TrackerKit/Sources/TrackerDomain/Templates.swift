// Templates.swift — the 12 starter templates + materialization. The prototype's
// materializeTemplate hardcodes hue:192 for every template; production derives
// hue from the template color instead (fixed here).

/// A starter template (onboarding picker), transcribed verbatim from data.js.
public struct TrackerTemplate: Sendable, Hashable, Codable {
    public var name: String
    public var emoji: String
    /// CSS color token verbatim from the prototype.
    public var color: String
    public var kind: TrackerKind
    public var cadence: Cadence
    public var min: Int?
    public var max: Int?
    public var unit: String?
    public var options: [String]?
    public var group: String
    public var desc: String

    public init(
        name: String, emoji: String, color: String, kind: TrackerKind, cadence: Cadence,
        min: Int? = nil, max: Int? = nil, unit: String? = nil, options: [String]? = nil,
        group: String, desc: String
    ) {
        self.name = name
        self.emoji = emoji
        self.color = color
        self.kind = kind
        self.cadence = cadence
        self.min = min
        self.max = max
        self.unit = unit
        self.options = options
        self.group = group
        self.desc = desc
    }

    /// The 12-template catalog (prototype TEMPLATES, declaration order preserved —
    /// groups render in this order: Mental health, Health, Habits, Work).
    public static let catalog: [TrackerTemplate] = [
        TrackerTemplate(name: "Mood", emoji: "🙂", color: "var(--teal)", kind: .scale, cadence: .evening, min: 1, max: 5, group: "Mental health", desc: "How was your mood today?"),
        TrackerTemplate(name: "Anxiety", emoji: "😰", color: "oklch(0.62 0.11 230)", kind: .scale, cadence: .evening, min: 0, max: 5, group: "Mental health", desc: "Anxiety level today."),
        TrackerTemplate(name: "Energy", emoji: "⚡️", color: "oklch(0.64 0.12 95)", kind: .scale, cadence: .evening, min: 1, max: 5, group: "Mental health", desc: "Overall energy."),
        TrackerTemplate(name: "Medication", emoji: "💊", color: "var(--coral)", kind: .yesno, cadence: .morning, group: "Health", desc: "Did you take it today?"),
        TrackerTemplate(name: "Sleep quality", emoji: "🌙", color: "oklch(0.55 0.10 285)", kind: .options, cadence: .morning, options: ["Poor", "OK", "Great"], group: "Health", desc: "How well did you sleep?"),
        TrackerTemplate(name: "Headache", emoji: "🤕", color: "oklch(0.64 0.13 20)", kind: .yesno, cadence: .evening, group: "Health", desc: "Any headache today?"),
        TrackerTemplate(name: "Pain level", emoji: "🩹", color: "oklch(0.60 0.12 35)", kind: .scale, cadence: .evening, min: 0, max: 10, group: "Health", desc: "Rate your pain 0–10."),
        TrackerTemplate(name: "Caffeine", emoji: "☕️", color: "oklch(0.55 0.08 60)", kind: .number, cadence: .evening, min: 0, max: 8, unit: "cups", group: "Habits", desc: "Cups of coffee/tea."),
        TrackerTemplate(name: "Exercise", emoji: "🏃", color: "oklch(0.60 0.10 155)", kind: .yesno, cadence: .evening, group: "Habits", desc: "Did you move today?"),
        TrackerTemplate(name: "Water", emoji: "💧", color: "oklch(0.62 0.11 230)", kind: .number, cadence: .evening, min: 0, max: 12, unit: "glasses", group: "Habits", desc: "Glasses of water."),
        TrackerTemplate(name: "Productivity", emoji: "📈", color: "oklch(0.64 0.12 95)", kind: .options, cadence: .weekly, options: ["Not productive", "Mixed", "Productive"], group: "Work", desc: "Overall for the week."),
        TrackerTemplate(name: "Focus", emoji: "🎯", color: "oklch(0.60 0.10 285)", kind: .scale, cadence: .evening, min: 1, max: 5, group: "Work", desc: "How focused were you?"),
    ]

    /// Onboarding default pre-selection: Mood, Sleep quality, Medication.
    public static let defaultOnboardingPicks: [String] = ["Mood", "Sleep quality", "Medication"]

    /// Prototype-style id: 'tpl_' + name lowercased with whitespace stripped +
    /// '_' + suffix. Production uses UUIDs; this exists for fixture fidelity.
    public func prototypeID(suffix: String) -> String {
        let slug = name.lowercased().split(whereSeparator: \.isWhitespace).joined()
        return "tpl_\(slug)_\(suffix)"
    }
}

/// Derive the OKLCH hue angle from a prototype CSS color token.
/// "oklch(L C H)" → round(H); "var(--teal)" → 192; "var(--coral)" → 42
/// (the named-token hues are pinned by the demo trackers that carry both the
/// CSS string and an explicit hue). Unknown tokens → nil.
public func hueFromColor(_ color: String) -> Int? {
    switch color {
    case "var(--teal)": return 192
    case "var(--coral)": return 42
    default: break
    }
    guard color.hasPrefix("oklch("), color.hasSuffix(")") else { return nil }
    let inner = color.dropFirst("oklch(".count).dropLast()
    let parts = inner.split(separator: " ")
    guard parts.count >= 3, let h = Double(parts[2]) else { return nil }
    return Int(h.rounded())
}

/// Materialize a template into a full tracker (prototype `materializeTemplate`,
/// with the fix: hue derived from the template color, NOT hardcoded 192).
/// Reminder is enabled by default at the cadence-derived time (morning 08:00 /
/// weekly 18:00 / else 21:00); cue is derived from cadence.
///
/// - Parameter id: the new tracker's id, injected for determinism
///   (production passes a fresh UUID string).
public func materializeTemplate(_ tpl: TrackerTemplate, id: String) -> TrackerSpec {
    TrackerSpec(
        id: id,
        name: tpl.name,
        emoji: tpl.emoji,
        color: tpl.color,
        hue: hueFromColor(tpl.color),
        kind: tpl.kind,
        cadence: tpl.cadence,
        min: tpl.min,
        max: tpl.max,
        unit: tpl.unit,
        options: tpl.options,
        reminder: Reminder(on: true, time: tpl.cadence.defaultReminderTime),
        desc: tpl.desc
    )
}
