// NoteTagsModel.swift — pure interaction model behind NoteTagsSection.
// Note text drives live suggestions through the
// golden-tested domain `detectTags`; selection is an ORDERED list of tag
// ids (insertion order, each at most once).

import TrackerDomain

public struct NoteTagsModel: Sendable, Equatable {
    /// Free-text note (drives `suggested`). For note-kind trackers the note
    /// field is hidden (`hideNote`) because the value *is* the note; tags
    /// remain available.
    public var note: String
    /// Selected tag ids, insertion-ordered, unique.
    public private(set) var tags: [String]
    /// True for note-kind trackers — view hides the free-text note input.
    public let hideNote: Bool

    public init(note: String = "", tags: [String] = [], hideNote: Bool = false) {
        self.note = note
        self.tags = tags
        self.hideNote = hideNote
    }

    // ── suggestions ──────────────────────

    /// `detectTags(note)` minus already-selected ids, in lexicon order.
    /// Already-added tags are never re-suggested.
    public var suggested: [String] {
        detectTags(note).filter { !tags.contains($0) }
    }

    /// Suggested ids resolved to display metadata (emoji/label chips).
    public var suggestedTags: [Tag] {
        suggested.map { tagMeta($0) }
    }

    // ── selection transitions ──────────────────────────────────

    /// A tag id can be selected at most once; re-toggling removes it.
    /// Tapping a suggested chip routes here too — adding moves it out of
    /// `suggested`.
    public mutating func toggle(_ id: String) {
        if let i = tags.firstIndex(of: id) {
            tags.remove(at: i)
        } else {
            tags.append(id)
        }
    }

    public func isSelected(_ id: String) -> Bool {
        tags.contains(id)
    }

    /// Selected ids resolved to display metadata (removable chips).
    public var selectedTags: [Tag] {
        tags.map { tagMeta($0) }
    }

    // ── custom tags ──────────────────────────────────

    /// Prototype id normalization: `trim().toLowerCase().replace(/\s+/g,'')`
    /// — lowercased with ALL whitespace stripped ("Late Night" → "latenight").
    public static func normalizeCustomID(_ raw: String) -> String {
        raw.lowercased().filter { !$0.isWhitespace }
    }

    /// Add a user-typed custom tag. Empty / already-selected ids are no-ops
    /// (the view clears its field either way, like the prototype).
    /// - Returns: the normalized id when something was added, else nil.
    @discardableResult
    public mutating func addCustom(_ raw: String) -> String? {
        let id = Self.normalizeCustomID(raw)
        guard !id.isEmpty, !tags.contains(id) else { return nil }
        tags.append(id)
        return id
    }

    // ── library picker ─────────────────────────────────────────

    /// All built-in tags grouped by group name, group order = first
    /// appearance in the vocabulary (Context, Body, Mind, Lifestyle).
    public static var libraryGroups: [(name: String, tags: [Tag])] {
        var names: [String] = []
        for t in Tag.builtins where !names.contains(t.group) {
            names.append(t.group)
        }
        return names.map { g in (g, Tag.builtins.filter { $0.group == g }) }
    }
}
