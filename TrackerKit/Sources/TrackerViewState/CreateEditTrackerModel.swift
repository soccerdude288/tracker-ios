// CreateEditTrackerModel.swift — the pure create/edit-tracker form state
// machine. The SwiftUI sheet in the app target binds to this state; every
// transition (field update, kind select, option add/remove, bound stepper)
// is a mutating func testable without rendering, and `draftSpec()` produces
// the TrackerSpec payload the store persists.
//
// Prototype counterpart: `CreateTracker`. Port fixes
// carried here:
//   Min < max is ENFORCED (the prototype's bound steppers allow
//         min ≥ max): incrementMin stops at max−1, decrementMax at min+1,
//         and the lowest bound still clamps at ≥ 0 like the prototype.
//   Kind is immutable once entries exist (`kindLocked` — the store
//         backs this with StoreError.kindChangeWithEntries); selectKind is
//         a no-op while locked.
// Edit mode seeds every field from the existing spec exactly once
// (the init — presentation code constructs a fresh model per open) and
// `draftSpec()` preserves the original id/desc/weeklyWeekday/healthMetric.

import Foundation
import TrackerDomain

public struct CreateEditTrackerModel: Sendable, Equatable {

    // ── catalogs (prototype constants) ─────────

    /// The 16 emoji swatches (the prototype EMOJIS, order preserved).
    public static let emojis = [
        "📊", "🔥", "💪", "🧠", "😴", "🍎", "💊", "🏃",
        "🧘", "☕️", "💧", "❤️", "🎯", "🌙", "📵", "🍷",
    ]
    /// The 7 color swatches — DesignTokens.palette css values.
    public static let colors: [String] = DesignTokens.palette.map(\.cssValue)
    /// Cadence chip order ("Anytime" is the prototype's 'whenever').
    public static let cadences: [Cadence] = [
        .daily, .morning, .afternoon, .evening, .weekly, .anytime,
    ]
    /// Kind chip order (prototype TYPES declaration order).
    public static let kinds: [TrackerKind] = [.scale, .options, .yesno, .number, .note]
    public static let defaultOptions = ["None", "Light", "Heavy"]
    /// Options kind bounds: 2…6 labels.
    public static let minOptionCount = 2
    public static let maxOptionCount = 6
    public static let namePlaceholder = "New tracker"

    /// Cadence chip / preview label ("Daily" … "Anytime") — distinct from
    /// the cue string ("Every day"); the preview shows the LABEL.
    public static func cadenceLabel(_ cadence: Cadence) -> String {
        switch cadence {
        case .daily: "Daily"
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .weekly: "Weekly"
        case .anytime: "Anytime"
        }
    }

    // ── mode ───────────────────────────────────────────────────

    /// Edit mode iff an initial spec with id was supplied (header).
    public let isEdit: Bool
    /// Kind is immutable once entries exist (store-enforced too).
    public let kindLocked: Bool
    /// The spec being edited — id/desc/weeklyWeekday/healthMetric/hue are
    /// preserved through `draftSpec()`.
    public let originalSpec: TrackerSpec?
    /// Promote-a-tag prefill desc ("Promoted from your #slug tag."); nil
    /// outside the promotion flow. Persisted by draftSpec() in create mode
    /// (edit mode keeps the original desc).
    public let prefillDesc: String?

    // ── fields ─────────────────────────────────────────────────

    public var name: String
    public var emoji: String
    /// Selected swatch css value ("var(--teal)", "oklch(…)"); editing a
    /// tracker with a non-palette color keeps it until a swatch is tapped.
    public var colorCSS: String
    public private(set) var kind: TrackerKind
    public var cadence: Cadence
    /// Scale bounds — mutate via the stepper funcs (min<max invariant).
    public private(set) var minBound: Int
    public private(set) var maxBound: Int
    /// Number-kind unit ("h, mg, kg, cups…" placeholder); optional.
    public var unit: String
    public private(set) var options: [String]
    public var healthOn: Bool
    public var reminderOn: Bool
    public var reminderTime: TimeStepperModel

    /// Create mode — prototype defaults (📊, teal, scale 0–5, daily,
    /// reminder ON at 21:00).
    public init() {
        isEdit = false
        kindLocked = false
        originalSpec = nil
        prefillDesc = nil
        name = ""
        emoji = Self.emojis[0]
        colorCSS = Self.colors[0]
        kind = .scale
        cadence = .daily
        minBound = 0
        maxBound = 5
        unit = ""
        options = Self.defaultOptions
        healthOn = false
        reminderOn = true
        reminderTime = TimeStepperModel()           // 21:00
    }

    /// Promotion prefill: CREATE mode
    /// seeded `{ name: tag label, emoji: tag emoji, color: teal, type:
    /// yesno, cadence: daily, desc: "Promoted from your #slug tag." }`;
    /// everything else keeps the create defaults (reminder ON at 21:00).
    public init(promotingTagLabel label: String, emoji: String) {
        self.init(prefillName: label, emoji: emoji)
    }

    /// Designated promotion init (memberwise core of the above).
    private init(prefillName: String, emoji: String) {
        isEdit = false
        kindLocked = false
        originalSpec = nil
        prefillDesc = "Promoted from your "
            + "#\(InsightFormat.tagSlug(prefillName)) tag."
        name = prefillName
        self.emoji = emoji
        colorCSS = Self.colors[0]                   // var(--teal)
        kind = .yesno
        cadence = .daily
        minBound = 0
        maxBound = 5
        unit = ""
        options = Self.defaultOptions
        healthOn = false
        reminderOn = true
        reminderTime = TimeStepperModel()           // 21:00
    }

    /// Edit mode — every field seeded from the existing spec; `hasEntries`
    /// locks the kind picker.
    public init(editing spec: TrackerSpec, hasEntries: Bool) {
        isEdit = true
        kindLocked = hasEntries
        originalSpec = spec
        prefillDesc = nil
        name = spec.name
        emoji = spec.emoji
        colorCSS = spec.color
        kind = spec.kind
        cadence = spec.cadence
        minBound = spec.min ?? 0
        maxBound = spec.max ?? 5
        unit = spec.unit ?? ""
        options = spec.options ?? Self.defaultOptions
        healthOn = spec.health
        reminderOn = spec.reminder?.on ?? true
        reminderTime = TimeStepperModel(time: spec.reminder?.time)
    }

    // ── kind (locked once entries exist) ─────────────────

    /// No-op while `kindLocked` (the chip row also disables visually).
    public mutating func selectKind(_ newKind: TrackerKind) {
        guard !kindLocked else { return }
        kind = newKind
    }

    // ── kind-dependent visibility ─────────────

    public var showsScaleConfig: Bool { kind == .scale }
    public var showsNumberConfig: Bool { kind == .number }
    public var showsOptionsConfig: Bool { kind == .options }
    /// Health sync offered only for number/scale.
    public var canHealth: Bool { kind == .number || kind == .scale }
    public var showsHealthRow: Bool { canHealth }
    /// The health flag that will actually persist (kind switch away from a
    /// health-capable kind drops it).
    public var healthEffective: Bool { canHealth && healthOn }
    /// Reminder section hidden entirely while Health sync is on
    /// (auto-filled trackers don't nag).
    public var showsReminderSection: Bool { !healthEffective }
    public var showsReminderTimeRow: Bool { showsReminderSection && reminderOn }

    // ── scale bounds (steppers; min<max port fix) ─────────

    /// Lowest clamps at ≥ 0 (prototype) — and below max.
    public mutating func decrementMin() { minBound = max(0, minBound - 1) }
    public mutating func incrementMin() { minBound = min(minBound + 1, maxBound - 1) }
    public mutating func decrementMax() { maxBound = max(maxBound - 1, minBound + 1) }
    public mutating func incrementMax() { maxBound += 1 }

    /// Structural invariant — steppers can't violate it; exposed for the
    /// validation table tests.
    public var boundsValid: Bool { minBound < maxBound }

    // ── options editor (2…6, edit/remove/reorder) ─

    public var canAddOption: Bool { options.count < Self.maxOptionCount }
    /// Delete buttons disappear at 2 options.
    public var canRemoveOption: Bool { options.count > Self.minOptionCount }

    /// Appends "Option {n+1}"; no-op at 6.
    public mutating func addOption() {
        guard canAddOption else { return }
        options.append("Option \(options.count + 1)")
    }

    /// No-op at 2 options or out of range.
    public mutating func removeOption(at index: Int) {
        guard canRemoveOption, options.indices.contains(index) else { return }
        options.remove(at: index)
    }

    public mutating func setOption(_ text: String, at index: Int) {
        guard options.indices.contains(index) else { return }
        options[index] = text
    }

    /// Reorder (index 0 stays "lowest" for normalization).
    public mutating func moveOption(from source: Int, to destination: Int) {
        guard options.indices.contains(source),
              options.indices.contains(destination) else { return }
        options.insert(options.remove(at: source), at: destination)
    }

    // ── validation / preview ───────────────────────────────────

    public var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Save gating: disabled while the trimmed name is empty.
    /// Bounds/options are valid by construction (steppers + add/remove
    /// guards); the reminder time is always a TimeStepperModel "HH:mm".
    public var canSave: Bool { !trimmedName.isEmpty }

    /// Live preview card name (prototype `name || 'New tracker'`).
    public var previewName: String { name.isEmpty ? Self.namePlaceholder : name }

    /// `"{cadenceLabel} · {kindLabel}"` — e.g. "Daily · Scale".
    public var previewSubtitle: String {
        "\(Self.cadenceLabel(cadence)) · \(kind.label)"
    }

    public var sheetTitle: String { isEdit ? "Edit tracker" : "New tracker" }
    public var saveButtonTitle: String { isEdit ? "Save changes" : "Create tracker" }

    // ── payload ────────────────────────────────────────────────

    /// The TrackerSpec to persist ("On create/On edit"): `health =
    /// canHealth && health`, `reminder.on = false` while health sync is on,
    /// kind-irrelevant config pruned, original
    /// id/desc/weeklyWeekday/healthMetric preserved in edit mode. The store
    /// mints the UUID on create — the placeholder spec id is never read
    /// back (StoredTracker mirrors the row UUID).
    public func draftSpec() -> TrackerSpec {
        let health = healthEffective
        let numeric = kind == .scale || kind == .number
        let trimmedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let swatch = DesignTokens.swatch(forCSS: colorCSS)
        return TrackerSpec(
            id: originalSpec?.id ?? "usr_new",
            name: trimmedName,
            emoji: emoji,
            color: colorCSS,
            // Non-palette colors only survive an untouched edit.
            hue: swatch?.hue
                ?? (colorCSS == originalSpec?.color ? originalSpec?.hue : nil),
            kind: kind,
            cadence: cadence,
            min: numeric ? minBound : nil,
            max: numeric ? maxBound : nil,
            unit: kind == .number && !trimmedUnit.isEmpty ? trimmedUnit : nil,
            options: kind == .options ? options : nil,
            reminder: Reminder(on: health ? false : reminderOn,
                               time: reminderTime.time),
            health: health,
            healthMetric: health ? originalSpec?.healthMetric : nil,
            desc: originalSpec?.desc ?? prefillDesc,
            weeklyWeekday: originalSpec?.weeklyWeekday
                ?? DomainConstants.weeklyDefaultWeekday
        )
    }
}
