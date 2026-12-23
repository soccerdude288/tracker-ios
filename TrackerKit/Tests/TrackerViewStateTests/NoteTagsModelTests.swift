// NoteTagsModelTests.swift — the pure NoteTagsModel. Suggestion filtering
// rides the golden-tested domain `detectTags` (real bundled lexicon — same
// vectors the golden replay pins).

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("NoteTagsModel")
struct NoteTagsModelTests {

    @Test("'work had me wired' suggests Work; accepting moves it to selected and out of suggestions")
    func aTag1_suggestAndAccept() {
        var m = NoteTagsModel(note: "work had me wired")
        #expect(m.suggested.contains("work"))
        #expect(m.suggestedTags.contains { $0.label == "Work" && $0.emoji == "💼" })

        m.toggle("work")                         // tap the suggested chip
        #expect(m.tags == ["work"])
        #expect(!m.suggested.contains("work"))   // moved out of suggestions
    }

    @Test("'no sleep, gym at lunch' detects poorsleep + exercise; empty text suggests nothing")
    func aTag2_detectTagsReuse() {
        let m = NoteTagsModel(note: "no sleep, gym at lunch")
        #expect(m.suggested.contains("poorsleep"))
        #expect(m.suggested.contains("exercise"))

        #expect(NoteTagsModel(note: "").suggested.isEmpty)
        #expect(detectTags("") == [])
    }

    @Test("golden-domain vectors flow through suggestions unchanged when nothing is selected")
    func goldenVectorsThroughSuggestions() {
        // same vectors the domain golden replay pins
        #expect(NoteTagsModel(note: "Deadline at the office, totally swamped").suggested
                == ["work", "stressed"])
        #expect(NoteTagsModel(note: "barely slept, groggy all day").suggested
                == ["poorsleep", "tired"])
        #expect(NoteTagsModel(note: "great run in the park").suggested
                == ["happy", "exercise", "outdoors"])
        #expect(NoteTagsModel(note: "wine with friends").suggested
                == ["social", "alcohol"])
    }

    @Test("Already-added tags are not re-suggested; remaining suggestions keep lexicon order")
    func aNlp03_noResuggest() {
        var m = NoteTagsModel(note: "great run in the park")
        #expect(m.suggested == ["happy", "exercise", "outdoors"])

        m.toggle("exercise")
        #expect(m.suggested == ["happy", "outdoors"])   // filtered, order kept

        m.toggle("happy")
        m.toggle("outdoors")
        #expect(m.suggested.isEmpty)
        #expect(m.tags == ["exercise", "happy", "outdoors"])  // insertion order
    }

    @Test("Custom tag 'Late Night' normalizes to id latenight, label Latenight with 🏷️")
    func aTag3_customNormalization() {
        var m = NoteTagsModel()
        let id = m.addCustom("Late Night")
        #expect(id == "latenight")
        #expect(m.tags == ["latenight"])

        let meta = m.selectedTags[0]
        #expect(meta.label == "Latenight")
        #expect(meta.emoji == "🏷️")
        #expect(meta.group == "Custom")

        // trim + lowercase + strip ALL whitespace, prototype replace(/\s+/g,'')
        #expect(NoteTagsModel.normalizeCustomID("  LATE  night \n") == "latenight")
        // empty and duplicate adds are no-ops
        #expect(m.addCustom("   ") == nil)
        #expect(m.addCustom("late night") == nil)
        #expect(m.tags == ["latenight"])
    }

    @Test("A tag id selects at most once; re-toggling removes it")
    func aTag4_toggleOnce() {
        var m = NoteTagsModel()
        m.toggle("work")
        m.toggle("work")
        #expect(m.tags.isEmpty)

        m.toggle("work")
        m.toggle("calm")
        m.toggle("work")                          // removes, never duplicates
        #expect(m.tags == ["calm"])
        #expect(m.isSelected("calm"))
        #expect(!m.isSelected("work"))
    }

    @Test("Note-type tracker hides the note field but keeps tags")
    func aTag5_hideNote() {
        var m = NoteTagsModel(hideNote: true)
        #expect(m.hideNote)
        m.toggle("tired")                         // tags still fully usable
        #expect(m.tags == ["tired"])
    }

    @Test("library picker groups: Context/Body/Mind/Lifestyle in vocabulary order, 19 tags total")
    func libraryGroups() {
        let groups = NoteTagsModel.libraryGroups
        #expect(groups.map(\.name) == ["Context", "Body", "Mind", "Lifestyle"])
        #expect(groups.flatMap(\.tags).count == 19)
        #expect(groups[0].tags.map(\.id) == ["work", "home", "travel", "social", "alone"])
    }
}
