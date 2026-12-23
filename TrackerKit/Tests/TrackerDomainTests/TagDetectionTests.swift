// TagDetectionTests.swift — detectTags semantics + the bundled lexicon resource.

import Testing
@testable import TrackerDomain

@Suite("tag detection & lexicon")
struct TagDetectionTests {

    @Test func test_emptyTextYieldsEmpty() {
        #expect(detectTags("") == [])
    }

    @Test func test_multiWordPhrasesMatchAsWholeSubstrings() {
        #expect(detectTags("got no sleep at all").contains("poorsleep"))
        #expect(detectTags("felt on edge all morning").contains("anxious"))
        #expect(detectTags("had an energy drink").contains("caffeine"))
        #expect(detectTags("barely slept last night").contains("poorsleep"))
    }

    @Test func test_tagIncludedAtMostOnce() {
        // Three 'work' keywords hit; tag appears once.
        #expect(detectTags("work deadline meeting") == ["work"])
    }

    @Test func test_outputOrderIsLexiconDeclarationOrder() {
        // outdoors text first, then work text — output still lexicon order.
        #expect(detectTags("at the park then the office") == ["work", "outdoors"])
    }

    @Test func test_substringNotWordBoundary() {
        // "couldn" matches couldn't with either apostrophe glyph.
        #expect(detectTags("couldn't sleep").contains("poorsleep"))
        #expect(detectTags("couldn\u{2019}t sleep").contains("poorsleep"))
        // "run" matches "running".
        #expect(detectTags("running late").contains("exercise"))
        // Accepted v1 quirk: "scoffee" matches caffeine's "coffee".
        #expect(detectTags("scoffee").contains("caffeine"))
    }

    @Test func test_caseInsensitive() {
        #expect(detectTags("COFFEE WITH FRIENDS") == ["social", "caffeine"])
        #expect(detectTags("Yoga") == ["exercise"])
    }

    @Test func test_tagMetaFallback() {
        let custom = tagMeta("meditation")
        #expect(custom == DomainTag(id: "meditation", label: "Meditation", emoji: "🏷️", group: "Custom"))
        let known = tagMeta("poorsleep")
        #expect(known == DomainTag(id: "poorsleep", label: "Poor sleep", emoji: "😴", group: "Body"))
    }

    @Test func test_lexiconIsVersionedBundledResource() {
        #expect(TagLexicon.builtin.version == 1)
        #expect(TagLexicon.builtin.lexicon.count == 19)
    }

    @Test func test_lexiconMatchesVerbatimTranscription() {
        // Byte-for-byte against the transcription, in order.
        let expected: [(String, [String])] = [
            ("work", ["work", "deadline", "meeting", "boss", "project", "office", "job", "email"]),
            ("social", ["friend", "friends", "party", "dinner", "date", "family", "people", "hangout"]),
            ("alone", ["alone", "solo", "quiet"]),
            ("travel", ["travel", "flight", "trip", "airport", "drive", "commute"]),
            ("home", ["home", "house", "chores", "cleaning"]),
            ("poorsleep", ["no sleep", "insomnia", "couldn", "barely slept", "restless", "poor sleep", "bad sleep"]),
            ("tired", ["tired", "exhausted", "fatigue", "drained", "sleepy", "groggy", "foggy"]),
            ("pain", ["pain", "ache", "sore", "hurts", "headache", "cramp"]),
            ("sick", ["sick", "cold", "flu", "nausea", "fever"]),
            ("stressed", ["stress", "stressed", "overwhelmed", "pressure", "swamped", "frazzled"]),
            ("calm", ["calm", "relaxed", "peaceful", "chill", "unwound"]),
            ("sad", ["sad", "down", "blue", "cry", "upset", "low", "depressed"]),
            ("anxious", ["anxious", "anxiety", "nervous", "worried", "on edge", "panic"]),
            ("happy", ["happy", "great", "good", "joy", "excited", "content", "wonderful"]),
            ("exercise", ["gym", "run", "ran", "workout", "exercise", "walk", "yoga", "soccer", "lift"]),
            ("caffeine", ["coffee", "caffeine", "espresso", "latte", "energy drink"]),
            ("alcohol", ["wine", "beer", "drink", "drinks", "alcohol", "cocktail", "hungover"]),
            ("screen", ["screen", "phone", "scroll", "tv", "netflix", "doomscroll"]),
            ("outdoors", ["outside", "outdoors", "park", "hike", "sun", "nature"]),
        ]
        #expect(TagLexicon.builtin.lexicon.count == expected.count)
        for (entry, exp) in zip(TagLexicon.builtin.lexicon, expected) {
            #expect(entry.id == exp.0)
            #expect(entry.keywords == exp.1)
        }
    }

    @Test func test_crossDetectionKeywords() {
        // Intentional cross-detections used in demos (note).
        #expect(detectTags("new project at work") == ["work"])     // 'project' → work
        #expect(detectTags("brain feels foggy") == ["tired"])      // 'foggy' → tired
        #expect(detectTags("headache after lunch") == ["pain"])    // 'headache' → pain
    }

    @Test func test_vocabularyMatchesSnapshotFixture() {
        // The 19-tag builtin vocabulary must equal the prototype's TAGS verbatim.
        #expect(DomainTag.builtins == Fixtures.snapshot.tags)
        #expect(DomainTag.builtins.count == 19)
    }

    @Test func test_lexiconIdsAllResolveInVocabulary() {
        for entry in TagLexicon.builtin.lexicon {
            #expect(DomainTag.builtins.contains { $0.id == entry.id },
                    "lexicon id \(entry.id) missing from vocabulary")
        }
    }
}
