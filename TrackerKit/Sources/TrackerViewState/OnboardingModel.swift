// OnboardingModel.swift — pure onboarding state + derivations. Two steps in a
// shared shell: welcome → template picker. Selection starts at the default
// picks (Mood, Sleep quality, Medication); the CTA label counts selections
// with singular/plural handling and goes "Pick at least one" + disabled at
// zero. Confirming materializes one TrackerSpec per pick via the
// `materializeTemplate`; "Skip for now" materializes none.

import TrackerDomain

public struct OnboardingModel: Sendable, Hashable {
    public enum Step: Sendable, Hashable {
        case welcome
        case picker
    }

    public var step: Step = .welcome
    /// Selected template names — starts at the defaults.
    public var picked: Set<String>

    public init() {
        picked = Set(TrackerTemplate.defaultOnboardingPicks)
    }

    // ── step 0: welcome ──────────────────────────

    /// `"Welcome"` or `"Welcome, {first name}"` — first whitespace-delimited
    /// word of the profile name only ("Jordan Avery" → "Jordan").
    public static func welcomeTitle(profileName: String?) -> String {
        guard let first = firstName(profileName) else { return "Welcome" }
        return "Welcome, \(first)"
    }

    public static func firstName(_ name: String?) -> String? {
        name?.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }

    /// Verbatim body.
    public static let welcomeBody =
        "Track anything your own way, mark life’s events, and let Tracker find what’s connected."

    /// The three value rows: (emoji, title, detail).
    public struct ValueRow: Sendable, Hashable {
        public let emoji: String
        public let title: String
        public let detail: String
    }

    public static let valueRows: [ValueRow] = [
        ValueRow(emoji: "📊", title: "Custom trackers",
                 detail: "Numbers, scales, yes/no, notes — on any schedule."),
        ValueRow(emoji: "📌", title: "Life events",
                 detail: "Meds, trips, projects — the things that might move your trends."),
        ValueRow(emoji: "📈", title: "Found correlations",
                 detail: "Statistical links surfaced automatically."),
    ]

    // ── step 1: template picker ──────────────────

    public static let pickerTitle = "What do you want to track?"
    public static let pickerSubtitle = "Pick a few to start — add your own anytime."
    public static let skipLabel = "Skip for now"

    /// Groups in template-list order: Mental health, Health, Habits, Work —
    /// each with its templates in catalog order.
    public static var groups: [(name: String, templates: [TrackerTemplate])] {
        var order: [String] = []
        var byGroup: [String: [TrackerTemplate]] = [:]
        for tpl in TrackerTemplate.catalog {
            if byGroup[tpl.group] == nil { order.append(tpl.group) }
            byGroup[tpl.group, default: []].append(tpl)
        }
        return order.map { ($0, byGroup[$0] ?? []) }
    }

    /// Card caption `"{Daily|Weekly} · {type label}"` — "Weekly" only for
    /// `weekly` cadence, every other cadence reads "Daily".
    public static func caption(for template: TrackerTemplate) -> String {
        let cadence = template.cadence == .weekly ? "Weekly" : "Daily"
        return "\(cadence) · \(template.kind.label)"
    }

    /// AXID name-slug ("Sleep quality" → "sleep-quality") for
    /// `onb.template.<name-slug>`.
    public static func slug(_ name: String) -> String {
        name.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: "-")
    }

    public func isPicked(_ template: TrackerTemplate) -> Bool {
        picked.contains(template.name)
    }

    public mutating func toggle(_ name: String) {
        if picked.contains(name) {
            picked.remove(name)
        } else {
            picked.insert(name)
        }
    }

    /// Sticky-footer CTA label: `"Add {n} tracker{s}"` (singular at 1);
    /// `"Pick at least one"` at zero.
    public var ctaLabel: String {
        let n = picked.count
        guard n > 0 else { return "Pick at least one" }
        return "Add \(n) tracker\(n > 1 ? "s" : "")"
    }

    /// CTA disabled at n = 0. Skip is ALWAYS enabled.
    public var ctaEnabled: Bool { !picked.isEmpty }

    // ── completion ────────────────────────────

    /// Selected templates in catalog order — what "Add n trackers" materializes.
    public var pickedTemplates: [TrackerTemplate] {
        TrackerTemplate.catalog.filter { picked.contains($0.name) }
    }

    /// One full TrackerSpec per pick, with ids injected
    /// for determinism (production passes fresh UUID strings).
    public func materializedSpecs(id: (TrackerTemplate) -> String) -> [TrackerSpec] {
        pickedTemplates.map { materializeTemplate($0, id: id($0)) }
    }
}
