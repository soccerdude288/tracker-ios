// HealthMetrics.swift — the HealthKit metric catalog.

/// A connectable Apple Health metric (prototype HEALTH_METRICS element).
public struct HealthMetric: Sendable, Hashable, Codable {
    public var id: String
    public var name: String
    public var emoji: String
    public var unit: String
    /// Demo-state default; production connects nothing until authorized.
    public var connectedByDefault: Bool

    public init(id: String, name: String, emoji: String, unit: String, connectedByDefault: Bool) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.unit = unit
        self.connectedByDefault = connectedByDefault
    }

    /// The 6-metric catalog (prototype HEALTH_METRICS, declaration order).
    public static let catalog: [HealthMetric] = [
        HealthMetric(id: "sleep", name: "Sleep Analysis", emoji: "🌙", unit: "h", connectedByDefault: true),
        HealthMetric(id: "steps", name: "Steps", emoji: "👟", unit: "steps", connectedByDefault: false),
        HealthMetric(id: "hr", name: "Resting Heart Rate", emoji: "❤️", unit: "bpm", connectedByDefault: false),
        HealthMetric(id: "energy", name: "Active Energy", emoji: "🔥", unit: "kcal", connectedByDefault: false),
        HealthMetric(id: "mind", name: "Mindful Minutes", emoji: "🧘", unit: "min", connectedByDefault: false),
        HealthMetric(id: "weight", name: "Weight", emoji: "⚖️", unit: "kg", connectedByDefault: false),
    ]
}
