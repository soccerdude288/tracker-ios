// TopTagsTests.swift — topTags gates tested independently.

import Testing
@testable import TrackerDomain

@Suite("topTags promotion gates")
struct TopTagsTests {
    /// dayTags where `tag` appears on exactly `n` days.
    func days(_ counts: [String: Int]) -> [[String]] {
        let maxN = counts.values.max() ?? 0
        return (0..<maxN).map { d in
            counts.compactMap { id, n in d < n ? id : nil }.sorted()
        }
    }

    @Test func test_thresholdGate_17vs18days() {
        #expect(topTags(dayTags: days(["caffeine": 17]),
                        existingTrackerNames: [], dismissed: []).isEmpty)
        let sugg = topTags(dayTags: days(["caffeine": 18]),
                           existingTrackerNames: [], dismissed: [])
        #expect(sugg.map(\.id) == ["caffeine"])
        #expect(sugg.first?.count == 18)
    }

    @Test func test_nameCollisionGate_caseInsensitive() {
        let tags = days(["exercise": 30])
        #expect(topTags(dayTags: tags, existingTrackerNames: ["Exercise"], dismissed: []).isEmpty)
        #expect(topTags(dayTags: tags, existingTrackerNames: ["EXERCISE"], dismissed: []).isEmpty)
        // Collision compares the LABEL, so "Poor sleep" (label) excludes 'poorsleep'.
        let ps = days(["poorsleep": 30])
        #expect(topTags(dayTags: ps, existingTrackerNames: ["poor sleep"], dismissed: []).isEmpty)
        #expect(topTags(dayTags: ps, existingTrackerNames: ["poorsleep"], dismissed: []).count == 1)
    }

    @Test func test_dismissalGate() {
        let tags = days(["caffeine": 30, "work": 25])
        let got = topTags(dayTags: tags, existingTrackerNames: [], dismissed: ["caffeine"])
        #expect(got.map(\.id) == ["work"])
    }

    @Test func test_sortDescendingAndCap3() {
        let tags = days(["work": 40, "caffeine": 50, "social": 30, "outdoors": 20])
        let got = topTags(dayTags: tags, existingTrackerNames: [], dismissed: [])
        #expect(got.map(\.id) == ["caffeine", "work", "social"])  // top 3 only
        #expect(got.map(\.count) == [50, 40, 30])
    }

    @Test func test_countTieBreak_firstAppearanceAcrossDays() {
        // Two tags, equal counts; 'outdoors' first appears on day 0, 'social'
        // on day 1 — JS object insertion order + stable sort keep 'outdoors' first.
        var tags: [[String]] = [["outdoors"]]
        tags += Array(repeating: ["social", "outdoors"], count: 17)
        tags += [["social"]]
        let got = topTags(dayTags: tags, existingTrackerNames: [], dismissed: [])
        #expect(got.map(\.id) == ["outdoors", "social"])
        #expect(got.map(\.count) == [18, 18])
    }

    @Test func test_countsDaysViaTagCount() {
        let tags: [[String]] = [["work"], [], ["work"], ["caffeine"]]
        #expect(tagCount("work", dayTags: tags) == 2)
        #expect(tagCount("caffeine", dayTags: tags) == 1)
        #expect(tagCount("missing", dayTags: tags) == 0)
    }

    @Test func test_customTagsGetMetaFallbackInSuggestions() {
        let got = topTags(dayTags: days(["meditation": 20]),
                          existingTrackerNames: [], dismissed: [])
        #expect(got == [TagSuggestion(id: "meditation", label: "Meditation",
                                      emoji: "🏷️", group: "Custom", count: 20)])
    }
}
