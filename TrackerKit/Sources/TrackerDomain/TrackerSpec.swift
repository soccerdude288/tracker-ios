// TrackerSpec.swift — pure value-type description of a tracker. This is NOT the
// persistence model (that's TrackerStore's job); it is the shape all pure domain
// functions operate on.

/// A tracker reminder: enabled flag + 24h "HH:mm" time string (prototype shape).
public struct Reminder: Sendable, Hashable, Codable {
    public var on: Bool
    public var time: String

    public init(on: Bool, time: String) {
        self.on = on
        self.time = time
    }
}

/// Pure value-type tracker description (prototype TRACKERS element).
public struct TrackerSpec: Sendable, Hashable, Codable {
    public var id: String
    public var name: String
    public var emoji: String
    /// CSS-ish color token from the prototype ("var(--teal)", "oklch(0.62 0.11
    /// 230)"). UI maps this to a palette token; kept verbatim for fixture
    /// fidelity.
    public var color: String
    /// OKLCH hue angle used for chart tinting.
    public var hue: Int?
    public var kind: TrackerKind
    public var cadence: Cadence
    public var min: Int?
    public var max: Int?
    /// Unit suffix for `number` kind, rendered with no space ("7.5h").
    public var unit: String?
    /// Ordered labels for `options` kind; index 0 = lowest.
    public var options: [String]?
    public var reminder: Reminder?
    /// True ⇒ auto-filled from HealthKit, read-only, never due.
    public var health: Bool
    /// Health metric display name / id ("Sleep Analysis").
    public var healthMetric: String?
    public var desc: String?
    /// Weekly due weekday, 0=Sunday…6=Saturday; defaults Sunday.
    public var weeklyWeekday: Int

    public init(
        id: String,
        name: String,
        emoji: String,
        color: String = "",
        hue: Int? = nil,
        kind: TrackerKind,
        cadence: Cadence,
        min: Int? = nil,
        max: Int? = nil,
        unit: String? = nil,
        options: [String]? = nil,
        reminder: Reminder? = nil,
        health: Bool = false,
        healthMetric: String? = nil,
        desc: String? = nil,
        weeklyWeekday: Int = DomainConstants.weeklyDefaultWeekday
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.color = color
        self.hue = hue
        self.kind = kind
        self.cadence = cadence
        self.min = min
        self.max = max
        self.unit = unit
        self.options = options
        self.reminder = reminder
        self.health = health
        self.healthMetric = healthMetric
        self.desc = desc
        self.weeklyWeekday = weeklyWeekday
    }
}
