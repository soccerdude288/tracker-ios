// TagLexicon.swift — the TAG_KEYWORDS lexicon (bundled, versioned JSON) and the
// detectTags v1 matcher.

import Foundation

/// The keyword lexicon: an ORDERED list of (tag id, keywords) entries.
/// Order is load-bearing — detectTags output preserves lexicon declaration
/// order, and the golden vectors pin it.
public struct TagLexicon: Sendable, Hashable, Codable {
    public struct Entry: Sendable, Hashable, Codable {
        public var id: String
        public var keywords: [String]

        public init(id: String, keywords: [String]) {
            self.id = id
            self.keywords = keywords
        }
    }

    /// Resource format version (bump when the lexicon changes).
    public var version: Int
    public var lexicon: [Entry]

    public init(version: Int, lexicon: [Entry]) {
        self.version = version
        self.lexicon = lexicon
    }

    /// The shipped v1 lexicon, decoded once from the bundled
    /// `tag-keywords.json` resource.
    public static let builtin: TagLexicon = {
        guard let url = Bundle.module.url(forResource: "tag-keywords", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lex = try? JSONDecoder().decode(TagLexicon.self, from: data)
        else {
            fatalError("TrackerDomain: missing or undecodable tag-keywords.json bundle resource")
        }
        return lex
    }()
}

/// v1 keyword tag detection (prototype `detectTags`) — pure, deterministic, fully
/// on-device. Case-insensitive SUBSTRING match (not word-boundary; "couldn"
/// matches "couldn't", "run" matches "running" — intentional). The
/// leading/trailing space padding mirrors the prototype exactly; since the JS
/// used plain `s.includes(k)` with unanchored keywords it changes nothing, but it
/// is replicated for bit-faithfulness. Empty text → []. Output order = lexicon
/// declaration order; each tag at most once.
public func detectTags(_ text: String, lexicon: TagLexicon = .builtin) -> [String] {
    if text.isEmpty { return [] }
    let s = " " + text.lowercased() + " "
    return lexicon.lexicon
        .filter { entry in entry.keywords.contains { s.contains($0) } }
        .map(\.id)
}
