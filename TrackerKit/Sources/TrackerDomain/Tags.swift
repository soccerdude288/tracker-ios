// Tags.swift — global tag vocabulary + tagMeta fallback.

/// A tag in the global vocabulary (or a synthesized custom tag).
public struct Tag: Sendable, Hashable, Codable {
    public var id: String
    public var label: String
    public var emoji: String
    public var group: String

    public init(id: String, label: String, emoji: String, group: String) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.group = group
    }

    /// The built-in 19-tag vocabulary (prototype TAGS, declaration order preserved).
    public static let builtins: [Tag] = [
        Tag(id: "work", label: "Work", emoji: "💼", group: "Context"),
        Tag(id: "home", label: "Home", emoji: "🏠", group: "Context"),
        Tag(id: "travel", label: "Travel", emoji: "✈️", group: "Context"),
        Tag(id: "social", label: "Social", emoji: "👥", group: "Context"),
        Tag(id: "alone", label: "Alone", emoji: "🧍", group: "Context"),
        Tag(id: "poorsleep", label: "Poor sleep", emoji: "😴", group: "Body"),
        Tag(id: "tired", label: "Tired", emoji: "🥱", group: "Body"),
        Tag(id: "pain", label: "Pain", emoji: "🤕", group: "Body"),
        Tag(id: "sick", label: "Sick", emoji: "🤒", group: "Body"),
        Tag(id: "stressed", label: "Stressed", emoji: "😰", group: "Mind"),
        Tag(id: "calm", label: "Calm", emoji: "😌", group: "Mind"),
        Tag(id: "sad", label: "Sad", emoji: "😢", group: "Mind"),
        Tag(id: "anxious", label: "Anxious", emoji: "😟", group: "Mind"),
        Tag(id: "happy", label: "Happy", emoji: "😄", group: "Mind"),
        Tag(id: "exercise", label: "Exercise", emoji: "🏃", group: "Lifestyle"),
        Tag(id: "caffeine", label: "Caffeine", emoji: "☕️", group: "Lifestyle"),
        Tag(id: "alcohol", label: "Alcohol", emoji: "🍷", group: "Lifestyle"),
        Tag(id: "screen", label: "Screen time", emoji: "📱", group: "Lifestyle"),
        Tag(id: "outdoors", label: "Outdoors", emoji: "🌳", group: "Lifestyle"),
    ]
}

/// Resolve a tag id against the vocabulary (prototype `tagMeta`). Unknown
/// ids fall back to `{ id, label: id with first letter uppercased, emoji:
/// 🏷️, group: Custom }`.
public func tagMeta(_ id: String, vocabulary: [Tag] = Tag.builtins) -> Tag {
    if let t = vocabulary.first(where: { $0.id == id }) { return t }
    let label = id.isEmpty ? id : id.prefix(1).uppercased() + id.dropFirst()
    return Tag(id: id, label: label, emoji: "🏷️", group: "Custom")
}
