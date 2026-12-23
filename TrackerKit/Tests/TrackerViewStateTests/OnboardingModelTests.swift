// OnboardingModelTests.swift — pure onboarding state + the picked-set
// materialization mapping (extends the TemplateTests which pin every
// per-template field + the hue fix).

import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite("onboarding model")
struct OnboardingModelTests {

    // ── step state + defaults ──────────────────────────────────

    @Test func test_startsOnWelcome_withDefaultPicks_A_ONB_07() {
        let model = OnboardingModel()
        #expect(model.step == .welcome)
        #expect(model.picked == Set(["Mood", "Sleep quality", "Medication"]))
    }

    // ── welcome derivations ──────────────────────

    @Test func test_welcomeTitle_firstNameOnly_A_ONB_02() {
        #expect(OnboardingModel.welcomeTitle(profileName: "Jordan Avery") == "Welcome, Jordan")
        #expect(OnboardingModel.firstName("Jordan Avery") == "Jordan")
        #expect(OnboardingModel.welcomeTitle(profileName: "Jordan") == "Welcome, Jordan")
        #expect(OnboardingModel.welcomeTitle(profileName: nil) == "Welcome")
        #expect(OnboardingModel.welcomeTitle(profileName: "") == "Welcome")
        #expect(OnboardingModel.welcomeTitle(profileName: "  ") == "Welcome")
    }

    @Test func test_welcomeBody_andValueRows_verbatim_A_ONB_03() {
        #expect(OnboardingModel.welcomeBody ==
            "Track anything your own way, mark life’s events, and let Tracker find what’s connected.")
        #expect(OnboardingModel.valueRows.map(\.emoji) == ["📊", "📌", "📈"])
        #expect(OnboardingModel.valueRows.map(\.title) ==
            ["Custom trackers", "Life events", "Found correlations"])
        #expect(OnboardingModel.valueRows.map(\.detail) == [
            "Numbers, scales, yes/no, notes — on any schedule.",
            "Meds, trips, projects — the things that might move your trends.",
            "Statistical links surfaced automatically.",
        ])
    }

    // ── picker grouping ─────────────────────────────

    @Test func test_groups_templateListOrder_A_ONB_05() {
        let groups = OnboardingModel.groups
        #expect(groups.map(\.name) == ["Mental health", "Health", "Habits", "Work"])
        #expect(groups[0].templates.map(\.name) == ["Mood", "Anxiety", "Energy"])
        #expect(groups[1].templates.map(\.name) ==
            ["Medication", "Sleep quality", "Headache", "Pain level"])
        #expect(groups[2].templates.map(\.name) == ["Caffeine", "Exercise", "Water"])
        #expect(groups[3].templates.map(\.name) == ["Productivity", "Focus"])
        #expect(groups.flatMap(\.templates).count == 12)
    }

    // ── card caption ────────────────────────────────

    @Test func test_caption_weeklyOnlyForWeeklyCadence_A_ONB_06() {
        func tpl(_ name: String) -> TrackerTemplate {
            TrackerTemplate.catalog.first { $0.name == name }!
        }
        #expect(OnboardingModel.caption(for: tpl("Mood")) == "Daily · Scale")
        #expect(OnboardingModel.caption(for: tpl("Medication")) == "Daily · Yes / No")
        #expect(OnboardingModel.caption(for: tpl("Sleep quality")) == "Daily · Pick one")
        #expect(OnboardingModel.caption(for: tpl("Caffeine")) == "Daily · Number")
        // "Weekly" only for weekly cadence — morning/evening read "Daily".
        #expect(OnboardingModel.caption(for: tpl("Productivity")) == "Weekly · Pick one")
        #expect(OnboardingModel.caption(for: tpl("Focus")) == "Daily · Scale")
    }

    @Test func test_slug_forTemplateAXIDs() {
        #expect(OnboardingModel.slug("Mood") == "mood")
        #expect(OnboardingModel.slug("Sleep quality") == "sleep-quality")
        #expect(OnboardingModel.slug("Pain level") == "pain-level")
    }

    // ── selection + CTA ─────────────────────────────

    @Test func test_toggle_andCTACounts_A_ONB_08() {
        var model = OnboardingModel()
        #expect(model.ctaLabel == "Add 3 trackers")
        #expect(model.ctaEnabled)

        model.toggle("Mood")                       // uncheck a default
        #expect(model.ctaLabel == "Add 2 trackers")
        model.toggle("Sleep quality")
        #expect(model.ctaLabel == "Add 1 tracker") // singular at 1
        model.toggle("Medication")
        #expect(model.ctaLabel == "Pick at least one")
        #expect(!model.ctaEnabled)                 // disabled at n = 0

        model.toggle("Caffeine")                   // re-check
        #expect(model.picked == ["Caffeine"])
        #expect(model.ctaLabel == "Add 1 tracker")
        #expect(model.ctaEnabled)
    }

    @Test func test_skipLabel_constant_alwaysAvailable_A_ONB_08() {
        #expect(OnboardingModel.skipLabel == "Skip for now")
    }

    // ── materialization mapping ──────────────────

    @Test func test_materializedSpecs_defaultPicks_fullMapping_A_ONB_10() {
        let model = OnboardingModel()
        var counter = 0
        let specs = model.materializedSpecs { _ in
            counter += 1
            return "id-\(counter)"
        }
        // Exactly n specs, catalog order, injected ids.
        #expect(specs.count == 3)
        #expect(specs.map(\.name) == ["Mood", "Medication", "Sleep quality"])
        #expect(specs.map(\.id) == ["id-1", "id-2", "id-3"])

        let mood = specs[0]
        #expect(mood.kind == .scale)
        #expect(mood.cadence == .evening)
        #expect(mood.min == 1)
        #expect(mood.max == 5)
        #expect(mood.hue == 192)                    // Hue from color
        #expect(mood.reminder == Reminder(on: true, time: "21:00"))
        #expect(mood.desc == "How was your mood today?")

        let med = specs[1]
        #expect(med.kind == .yesno)
        #expect(med.cadence == .morning)
        #expect(med.emoji == "💊")
        #expect(med.hue == 42)
        #expect(med.reminder == Reminder(on: true, time: "08:00"))

        let sleep = specs[2]
        #expect(sleep.kind == .options)
        #expect(sleep.options == ["Poor", "OK", "Great"])
        #expect(sleep.cadence == .morning)
        #expect(sleep.hue == 285)
        #expect(sleep.reminder == Reminder(on: true, time: "08:00"))
    }

    @Test func test_materializedSpecs_skipYieldsNone_A_ONB_09() {
        var model = OnboardingModel()
        model.picked = []
        #expect(model.materializedSpecs { _ in "x" }.isEmpty)
    }

    @Test func test_pickedTemplates_catalogOrder_regardlessOfToggleOrder() {
        var model = OnboardingModel()
        model.picked = []
        model.toggle("Focus")
        model.toggle("Mood")
        model.toggle("Water")
        #expect(model.pickedTemplates.map(\.name) == ["Mood", "Water", "Focus"])
    }
}
