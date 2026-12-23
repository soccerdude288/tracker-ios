// TemplateTests.swift — 12-template catalog + materialization (hue-from-color).

import Testing
@testable import TrackerDomain

@Suite("templates & materialization")
struct TemplateTests {

    @Test func test_catalogMatchesSnapshotFixture() {
        let snap = Fixtures.snapshot.templates
        #expect(TrackerTemplate.catalog.count == 12)
        #expect(snap.count == 12)
        for (tpl, s) in zip(TrackerTemplate.catalog, snap) {
            #expect(tpl.name == s.name)
            #expect(tpl.emoji == s.emoji)
            #expect(tpl.color == s.color)
            #expect(tpl.kind.rawValue == s.type)
            #expect(tpl.cadence == Cadence(prototypeString: s.cadence))
            #expect(tpl.min == s.min)
            #expect(tpl.max == s.max)
            #expect(tpl.unit == s.unit)
            #expect(tpl.options == s.options)
            #expect(tpl.group == s.group)
            #expect(tpl.desc == s.desc)
        }
    }

    @Test func test_materializeCopiesFields_deterministicInjectedID() {
        let mood = TrackerTemplate.catalog[0]
        let t = materializeTemplate(mood, id: "fixed-id-1")
        #expect(t.id == "fixed-id-1")
        #expect(t.name == "Mood")
        #expect(t.emoji == "🙂")
        #expect(t.color == "var(--teal)")
        #expect(t.kind == .scale)
        #expect(t.cadence == .evening)
        #expect(t.min == 1)
        #expect(t.max == 5)
        #expect(t.desc == "How was your mood today?")
        #expect(t.cadence.cue == "Every evening")      // cue is derived, never stored
        #expect(t.reminder == Reminder(on: true, time: "21:00"))
    }

    @Test func test_reminderDefaultsByCadenceClass() {
        // morning → 08:00 (Medication), weekly → 18:00 (Productivity), else → 21:00.
        let med = TrackerTemplate.catalog.first { $0.name == "Medication" }!
        let prod = TrackerTemplate.catalog.first { $0.name == "Productivity" }!
        let mood = TrackerTemplate.catalog.first { $0.name == "Mood" }!
        #expect(materializeTemplate(med, id: "a").reminder == Reminder(on: true, time: "08:00"))
        #expect(materializeTemplate(prod, id: "b").reminder == Reminder(on: true, time: "18:00"))
        #expect(materializeTemplate(mood, id: "c").reminder == Reminder(on: true, time: "21:00"))
    }

    @Test func test_cueDerivedFromCadence() {
        let prod = TrackerTemplate.catalog.first { $0.name == "Productivity" }!
        let med = TrackerTemplate.catalog.first { $0.name == "Medication" }!
        #expect(materializeTemplate(prod, id: "a").cadence.cue == "Every Sunday")
        #expect(materializeTemplate(med, id: "b").cadence.cue == "Every morning")
    }

    @Test func test_hueDerivedFromTemplateColor_notHardcoded192() {
        // Prototype quirk fixed : every materialized template got
        // hue 192; production derives it from the template color.
        let expectedHues: [String: Int] = [
            "Mood": 192, "Anxiety": 230, "Energy": 95, "Medication": 42,
            "Sleep quality": 285, "Headache": 20, "Pain level": 35,
            "Caffeine": 60, "Exercise": 155, "Water": 230,
            "Productivity": 95, "Focus": 285,
        ]
        for tpl in TrackerTemplate.catalog {
            let t = materializeTemplate(tpl, id: tpl.name)
            #expect(t.hue == expectedHues[tpl.name], "\(tpl.name) hue")
        }
        // Specifically NOT all 192:
        #expect(materializeTemplate(TrackerTemplate.catalog[1], id: "x").hue != 192)
    }

    @Test func test_hueFromColorParsing() {
        #expect(hueFromColor("var(--teal)") == 192)
        #expect(hueFromColor("var(--coral)") == 42)
        #expect(hueFromColor("oklch(0.62 0.11 230)") == 230)
        #expect(hueFromColor("oklch(0.64 0.13 20)") == 20)
        #expect(hueFromColor("not-a-color") == nil)
    }

    @Test func test_materializedIDsUnique() {
        let ids = TrackerTemplate.catalog.enumerated().map { i, tpl in
            materializeTemplate(tpl, id: "id-\(i)").id
        }
        #expect(Set(ids).count == ids.count)
    }

    @Test func test_prototypeIDShape() {
        let sq = TrackerTemplate.catalog.first { $0.name == "Sleep quality" }!
        #expect(sq.prototypeID(suffix: "x3f9") == "tpl_sleepquality_x3f9")
    }

    @Test func test_defaultPicksExistInCatalog() {
        #expect(TrackerTemplate.defaultOnboardingPicks == ["Mood", "Sleep quality", "Medication"])
        for name in TrackerTemplate.defaultOnboardingPicks {
            #expect(TrackerTemplate.catalog.contains { $0.name == name })
        }
    }

    @Test func test_groupOrder() {
        // Catalog group order drives the picker: Mental health, Health, Habits, Work.
        var seen: [String] = []
        for tpl in TrackerTemplate.catalog where !seen.contains(tpl.group) {
            seen.append(tpl.group)
        }
        #expect(seen == ["Mental health", "Health", "Habits", "Work"])
    }
}
