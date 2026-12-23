// CreateEditTrackerModelTests.swift — (pure tiers) + the min<max validation
// table and the kind-lock rule for the create/edit form model. The
// interaction tiers of (6a list row / 6b Today To-log) live in
// TrackerCRUDTests.

import Foundation
import Testing
import TrackerDomain
import TrackerViewState

@Suite("CreateEditTrackerModel")
struct CreateEditTrackerModelTests {

    // ── defaults (prototype seed state) ────────────────────────

    @Test("create mode defaults: 📊 teal scale 0–5 daily, reminder ON 21:00")
    func createDefaults() {
        let m = CreateEditTrackerModel()
        #expect(!m.isEdit && !m.kindLocked)
        #expect(m.emoji == "📊")
        #expect(m.colorCSS == "var(--teal)")
        #expect(m.kind == .scale && m.cadence == .daily)
        #expect(m.minBound == 0 && m.maxBound == 5)
        #expect(m.options == ["None", "Light", "Heavy"])
        #expect(m.reminderOn && m.reminderTime.time == "21:00")
        #expect(m.sheetTitle == "New tracker")
        #expect(m.saveButtonTitle == "Create tracker")
        #expect(CreateEditTrackerModel.emojis.count == 16)
        #expect(CreateEditTrackerModel.colors.count == 7)
    }

    // ── save gating on trimmed name ───────────────────

    @Test("Save disabled for \"   \", enabled for \"Anxiety\"")
    func saveGating() {
        var m = CreateEditTrackerModel()
        #expect(!m.canSave)
        m.name = "   "
        #expect(!m.canSave)
        m.name = "Anxiety"
        #expect(m.canSave)
    }

    // ── note kind hides config + health, keeps reminder ─

    @Test("Kind Note hides scale/number/options config and Health, keeps Reminder")
    func noteKindVisibility() {
        var m = CreateEditTrackerModel()
        m.selectKind(.note)
        #expect(!m.showsScaleConfig && !m.showsNumberConfig && !m.showsOptionsConfig)
        #expect(!m.showsHealthRow)
        #expect(m.showsReminderSection)
    }

    // ── health sync suppresses the reminder ───────────

    @Test("Number + Health on hides Reminder; draft has health=true, reminder.on=false")
    func healthSuppressesReminder() {
        var m = CreateEditTrackerModel()
        m.name = "Steps"
        m.selectKind(.number)
        m.healthOn = true
        #expect(m.showsHealthRow)
        #expect(!m.showsReminderSection)

        let spec = m.draftSpec()
        #expect(spec.health)
        #expect(spec.reminder?.on == false)
    }

    // ── kind switch drops health capability ───────────

    @Test("Number(+Health) → Yes/No drops health; Reminder reappears")
    func kindSwitchDropsHealth() {
        var m = CreateEditTrackerModel()
        m.name = "Headache"
        m.selectKind(.number)
        m.healthOn = true
        m.selectKind(.yesno)
        #expect(!m.showsHealthRow)
        #expect(m.showsReminderSection)

        let spec = m.draftSpec()
        #expect(!spec.health)
        #expect(spec.reminder?.on == true)        // remOn default survives
    }

    // ── options editor bounds 2…6 ─────────────────────

    @Test("Remove gated at 2 options, add gated at 6")
    func optionsBounds() {
        var m = CreateEditTrackerModel()
        m.selectKind(.options)
        #expect(m.options.count == 3 && m.canRemoveOption && m.canAddOption)

        m.removeOption(at: 0)
        #expect(m.options == ["Light", "Heavy"])
        #expect(!m.canRemoveOption)
        m.removeOption(at: 0)                    // no-op at the 2 floor
        #expect(m.options == ["Light", "Heavy"])

        m.addOption()                            // appends "Option {n+1}"
        #expect(m.options == ["Light", "Heavy", "Option 3"])
        m.addOption(); m.addOption(); m.addOption()
        #expect(m.options.count == 6 && !m.canAddOption)
        m.addOption()                            // no-op at the 6 ceiling
        #expect(m.options.count == 6)
    }

    @Test("options editor: rename and reorder")
    func optionsEditAndReorder() {
        var m = CreateEditTrackerModel()
        m.selectKind(.options)
        m.setOption("Mild", at: 1)
        #expect(m.options == ["None", "Mild", "Heavy"])
        m.moveOption(from: 2, to: 0)
        #expect(m.options == ["Heavy", "None", "Mild"])
        m.setOption("X", at: 9)                  // out of range → no-op
        m.moveOption(from: 0, to: 9)             // out of range → no-op
        #expect(m.options == ["Heavy", "None", "Mild"])
    }

    // ── (payload tier): the canonical create ───────────

    @Test("Anxiety / scale 0–5 / Evening / 20:00 → cue \"Every evening\", chip \"0–5\"")
    func canonicalCreatePayload() {
        var m = CreateEditTrackerModel()
        m.name = "Anxiety"
        m.cadence = .evening
        m.reminderTime = TimeStepperModel(time: "20:00")

        let spec = m.draftSpec()
        #expect(spec.name == "Anxiety")
        #expect(spec.kind == .scale && spec.min == 0 && spec.max == 5)
        #expect(spec.cadence == .evening)
        #expect(cueFor(spec.cadence) == "Every evening")     // row subtitle left half
        #expect(KindChip.label(for: spec) == "0–5")          // row subtitle right half
        #expect(spec.reminder == Reminder(on: true, time: "20:00"))
        #expect(!spec.health)
        #expect(spec.unit == nil && spec.options == nil)
        #expect(spec.hue == 192)                             // teal swatch hue
    }

    @Test("draft prunes kind-irrelevant config; unit trims; empty unit → nil")
    func draftPruning() {
        var m = CreateEditTrackerModel()
        m.name = "Sleep"
        m.selectKind(.number)
        m.unit = "  h "
        #expect(m.draftSpec().unit == "h")
        m.unit = "   "
        #expect(m.draftSpec().unit == nil)

        m.selectKind(.options)
        let spec = m.draftSpec()
        #expect(spec.min == nil && spec.max == nil && spec.unit == nil)
        #expect(spec.options == ["None", "Light", "Heavy"])

        m.selectKind(.yesno)
        let yn = m.draftSpec()
        #expect(yn.min == nil && yn.max == nil && yn.options == nil)
    }

    // ── edit mode prefill + preserved identity ────────

    @Test("Edit prefills every field; draft preserves id/desc; entries lock kind")
    func editMode() {
        let existing = TrackerSpec(
            id: "usr_42", name: "Caffeine", emoji: "☕️",
            color: "oklch(0.62 0.11 230)", hue: 230,
            kind: .number, cadence: .morning, min: 0, max: 8, unit: "cups",
            reminder: Reminder(on: false, time: "08:30"),
            desc: "Cups of coffee.")
        let m = CreateEditTrackerModel(editing: existing, hasEntries: true)

        #expect(m.isEdit && m.kindLocked)
        #expect(m.sheetTitle == "Edit tracker")
        #expect(m.saveButtonTitle == "Save changes")
        #expect(m.name == "Caffeine" && m.emoji == "☕️")
        #expect(m.colorCSS == "oklch(0.62 0.11 230)")
        #expect(m.kind == .number && m.cadence == .morning)
        #expect(m.minBound == 0 && m.maxBound == 8 && m.unit == "cups")
        #expect(!m.reminderOn && m.reminderTime.time == "08:30")

        // rename in place: same id, desc intact (entries untouched is the
        // store's contract — updateTracker never touches entry rows)
        var renamed = m
        renamed.name = "Coffee"
        let spec = renamed.draftSpec()
        #expect(spec.id == "usr_42")
        #expect(spec.name == "Coffee")
        #expect(spec.desc == "Cups of coffee.")
        #expect(spec.hue == 230)                 // non-default color preserved
    }

    @Test("Kind lock: selectKind is a no-op once entries exist; unlocked edit may switch")
    func kindLock() {
        let spec = TrackerSpec(id: "usr_1", name: "Calm", emoji: "😌",
                               kind: .scale, cadence: .daily, min: 0, max: 5)
        var locked = CreateEditTrackerModel(editing: spec, hasEntries: true)
        locked.selectKind(.yesno)
        #expect(locked.kind == .scale)           // locked → unchanged

        var unlocked = CreateEditTrackerModel(editing: spec, hasEntries: false)
        unlocked.selectKind(.yesno)
        #expect(unlocked.kind == .yesno)
    }

    // ── live preview ──────────────────────────────────

    @Test("Preview reflects name/cadence/kind immediately; placeholder when empty")
    func livePreview() {
        var m = CreateEditTrackerModel()
        #expect(m.previewName == "New tracker")
        #expect(m.previewSubtitle == "Daily · Scale")
        m.name = "Anxiety"
        m.cadence = .evening
        m.selectKind(.options)
        #expect(m.previewName == "Anxiety")
        #expect(m.previewSubtitle == "Evening · Pick one")
        m.cadence = .anytime
        #expect(m.previewSubtitle == "Anytime · Pick one")
    }

    // ── validation table: min<max enforced at the steppers ─

    @Test("Bounds: min clamps ≥0 and <max; max clamps >min; min<max always")
    func boundsValidationTable() {
        var m = CreateEditTrackerModel()           // 0…5
        m.decrementMin()
        #expect(m.minBound == 0)                   // lowest clamps at 0
        m.incrementMin(); m.incrementMin(); m.incrementMin(); m.incrementMin()
        #expect(m.minBound == 4)                   // 4 < max 5
        m.incrementMin()
        #expect(m.minBound == 4)                   // stops at max−1
        #expect(m.boundsValid)

        m.decrementMax()
        #expect(m.maxBound == 5)                   // stops at min+1
        m.incrementMax()
        #expect(m.maxBound == 6)
        m.decrementMax()
        #expect(m.maxBound == 5)
        #expect(m.boundsValid)

        // the produced draft always satisfies the store's invalidBounds rule
        m.name = "Scale"
        let spec = m.draftSpec()
        #expect(spec.min! < spec.max!)
    }

    @Test("reminder time round-trips the TimeStepperModel \"HH:mm\" format")
    func reminderTimeFormat() {
        var m = CreateEditTrackerModel()
        m.name = "X"
        m.reminderTime.decrement()                 // 21:00 → 20:30
        #expect(m.draftSpec().reminder?.time == "20:30")
    }

    // ── promote-a-tag prefill (prototype onPromoteTracker) ──

    @Test("promotion prefill: name/emoji/teal/yesno/daily + promoted desc")
    func promotionPrefill() {
        let m = CreateEditTrackerModel(promotingTagLabel: "Poor sleep",
                                       emoji: "😴")
        // CREATE mode (initial without id — header)
        #expect(!m.isEdit)
        #expect(m.sheetTitle == "New tracker")
        #expect(m.saveButtonTitle == "Create tracker")
        #expect(m.canSave)                          // name prefilled
        // prototype payload: { name, emoji, color: teal, type: yesno,
        // cadence: daily, desc: "Promoted from your #slug tag." }
        #expect(m.name == "Poor sleep")
        #expect(m.emoji == "😴")
        #expect(m.colorCSS == "var(--teal)")
        #expect(m.kind == .yesno)
        #expect(m.cadence == .daily)
        #expect(!m.kindLocked)                      // new tracker, no entries

        let spec = m.draftSpec()
        #expect(spec.name == "Poor sleep")
        #expect(spec.emoji == "😴")
        #expect(spec.kind == .yesno)
        #expect(spec.cadence == .daily)
        #expect(spec.desc == "Promoted from your #poorsleep tag.")
        #expect(spec.health == false)
        #expect(spec.reminder == Reminder(on: true, time: "21:00"))
        // yesno carries no numeric/options config
        #expect(spec.min == nil && spec.max == nil && spec.options == nil)
    }

    @Test("promotion prefill is fully editable (kind switch, rename)")
    func promotionPrefillEditable() {
        var m = CreateEditTrackerModel(promotingTagLabel: "Caffeine",
                                       emoji: "☕️")
        m.selectKind(.number)                       // not locked
        m.name = "Coffee cups"
        m.unit = "cups"
        let spec = m.draftSpec()
        #expect(spec.kind == .number)
        #expect(spec.name == "Coffee cups")
        #expect(spec.unit == "cups")
        #expect(spec.desc == "Promoted from your #caffeine tag.")
    }
}
