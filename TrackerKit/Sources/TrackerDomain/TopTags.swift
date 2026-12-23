// TopTags.swift — suggested-to-track promotion (prototype `topTags` +
// `tagCount`).

/// A promotion suggestion: resolved tag meta + the number of days carrying it.
public struct TagSuggestion: Sendable, Hashable, Codable {
    public var id: String
    public var label: String
    public var emoji: String
    public var group: String
    public var count: Int

    public init(id: String, label: String, emoji: String, group: String, count: Int) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.group = group
        self.count = count
    }

    public init(tag: Tag, count: Int) {
        self.init(id: tag.id, label: tag.label, emoji: tag.emoji, group: tag.group, count: count)
    }
}

/// Number of days carrying a tag (prototype `tagCount`): counts DAYS, not entries.
/// `dayTags` is the per-day tag aggregate in ascending day order.
public func tagCount(_ tagId: String, dayTags: [[String]]) -> Int {
    dayTags.reduce(0) { $0 + ($1.contains(tagId) ? 1 : 0) }
}

/// Recurring tags worth promoting to a tracker/event (prototype `topTags`).
///
/// A tag qualifies iff: it appears on ≥ `threshold` (18) distinct days, its
/// label does not case-insensitively match any existing tracker name, and it
/// has not been dismissed. Top `cap` (3) by count descending.
///
/// Tie-break fidelity: the prototype builds the counts object by FIRST
/// APPEARANCE across days ascending (JS object insertion order) and then
/// stable-sorts by count desc — equal counts keep first-appearance order.
/// Swift's sort is not guaranteed stable, so the sort key is
/// (count desc, first-appearance index asc).
///
/// - Parameter dayTags: per-day tag aggregates in ascending day order.
public func topTags(
    dayTags: [[String]],
    existingTrackerNames: [String],
    dismissed: [String],
    threshold: Int = DomainConstants.promoteTagThreshold,
    cap: Int = DomainConstants.promoteTagCap,
    vocabulary: [Tag] = Tag.builtins
) -> [TagSuggestion] {
    let names = Set(existingTrackerNames.map { $0.lowercased() })
    let skip = Set(dismissed)

    // counts keyed by tag id, with first-appearance order preserved.
    var counts: [String: Int] = [:]
    var order: [String] = []
    for tags in dayTags {
        for id in tags {
            if counts[id] == nil { order.append(id) }
            counts[id, default: 0] += 1
        }
    }

    return order.enumerated()
        .map { idx, id in (idx: idx, sugg: TagSuggestion(tag: tagMeta(id, vocabulary: vocabulary), count: counts[id]!)) }
        .filter { $0.sugg.count >= threshold
            && !names.contains($0.sugg.label.lowercased())
            && !skip.contains($0.sugg.id) }
        .sorted { ($0.sugg.count, $1.idx) > ($1.sugg.count, $0.idx) }
        .prefix(cap)
        .map(\.sugg)
}
