// AXIDTests.swift — completeness + format of the AXID namespace against the
// canonical table. The expected lists below are an independent restatement of
// that table.

import Testing
import TrackerFixtures

@Suite("AXID namespace")
struct AXIDTests {

    /// Every FIXED (non-parameterized) id named by the table.
    static let table53Fixed: Set<String> = [
        // tab bar
        "tabbar.today", "tabbar.trackers", "tabbar.insights", "tabbar.events",
        // today
        "today.greeting", "today.ring", "today.avatar", "today.teaser",
        "today.section.attention", "today.section.pending",
        "today.section.done", "today.section.health",
        // log sheet ("logsheet.close" is an addition)
        "logsheet.control", "logsheet.note", "logsheet.save", "logsheet.close",
        // trackers
        "trackers.add", "trackers.newButton",
        // create/edit tracker ("create.min/max.*", "create.unit",
        // "create.option.add", "create.reminder.time" and "create.close" are
        // additions — the sheet's bound steppers, unit field, options editor
        // and close affordance)
        "create.name", "create.health", "create.reminder", "create.save",
        "create.min.minus", "create.min.plus", "create.max.minus",
        "create.max.plus", "create.unit", "create.option.add",
        "create.reminder.time", "create.close",
        // detail ("detail.close" is an addition — the sheet's close
        // affordance)
        "detail.chart", "detail.stat.latest", "detail.stat.logged",
        "detail.stat.links", "detail.logday", "detail.edit", "detail.archive",
        "detail.delete", "detail.delete.confirm", "detail.close",
        // entry sheet ("entrysheet.close" is an addition, same rule)
        "entrysheet.calendar", "calendar.prev", "calendar.next",
        "entrysheet.save", "entrysheet.delete", "entrysheet.close",
        // events ("eventeditor.prevday/nextday/note/close" and
        // "eventdetail.edit/archive/delete/close" are additions — the
        // editor's day-step chevrons, note field, close affordance and the
        // detail's actions)
        "events.add", "eventeditor.title", "eventeditor.save",
        "eventdetail.delete.confirm",
        "eventeditor.prevday", "eventeditor.nextday", "eventeditor.note",
        "eventeditor.close", "eventdetail.edit", "eventdetail.archive",
        "eventdetail.delete", "eventdetail.close",
        // insights ("insights.chart" and "insights.compare.clear" are
        // additions — the chart surface and the compare chip's clear
        // affordance; "insights.caveat" is an addition — the screen-level
        // caveat line)
        "insights.pin", "insights.compare.add", "insights.compare.badge",
        "insights.chart", "insights.compare.clear", "insights.caveat",
        "pinsheet.window", "pinsheet.lag", "pinsheet.save",
        // Additions — the pin sheet's stepper buttons (window/lag name the
        // value labels), preview region, close affordance, and the
        // Pinned-by-you label
        "pinsheet.window.minus", "pinsheet.window.plus",
        "pinsheet.lag.minus", "pinsheet.lag.plus",
        "pinsheet.preview", "pinsheet.close", "insights.section.pinned",
        // settings ("settings.close/back", "settings.profile.*" and
        // "settings.deleteall[.confirm]" are additions — the sheet's
        // affordances, the edit-profile form, and the two-step delete-all)
        "settings.signout",
        "settings.close", "settings.back", "settings.profile.name",
        "settings.profile.email", "settings.profile.save",
        "settings.deleteall", "settings.deleteall.confirm",
        // auth / onboarding ("auth.name/email", "auth.create.passkey",
        // "auth.back", "auth.recover.*", "auth.prompt[.confirm/.cancel]"
        // and "auth.error" are additions — the create-account form, the
        // shell back affordances, the recovery flow, the fake
        // passkey-prompt sheet, and the inline error line)
        "auth.username", "auth.passkey", "auth.apple", "auth.google",
        "auth.create", "auth.recover",
        "auth.name", "auth.email", "auth.create.passkey", "auth.back",
        "auth.recover.email", "auth.recover.send", "auth.recover.done",
        "auth.prompt", "auth.prompt.confirm", "auth.prompt.cancel",
        "auth.error",
        // local-only guest entry — "Continue without an account" (reaches
        // the app before the WebAuthn backend exists; "extend, don't rename")
        "auth.guest",
        "onb.getstarted", "onb.confirm", "onb.skip",
        // report ("report.close", "report.ready" and "report.share" are
        // additions — the report sheet's close affordance and the
        // export-success state + ShareLink, mirroring the settings.export.*
        // trio)
        "report.export", "report.disclaimer",
        "report.close", "report.ready", "report.share",
    ]

    @Test("AXID.allFixed covers the fixed-id table exactly")
    func fixedCompleteness() {
        #expect(Set(AXID.allFixed) == Self.table53Fixed)
        #expect(AXID.allFixed.count == Set(AXID.allFixed).count, "duplicates in allFixed")
    }

    @Test("format: lowercase dot-separated screen.element[.itemId]")
    func format() {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.")
        let camelExceptions: Set<String> = ["trackers.newButton"]  // verbatim in the table
        for id in AXID.allFixed {
            #expect(id.allSatisfy { allowed.contains($0) }, .init(rawValue: id))
            #expect(id == id.lowercased() || camelExceptions.contains(id), .init(rawValue: id))
            #expect(id.contains("."), .init(rawValue: id))
            #expect(!id.hasPrefix(".") && !id.hasSuffix("."), .init(rawValue: id))
        }
    }

    @Test("parameterized builders interpolate the shapes")
    func parameterized() {
        #expect(AXID.todayPending("impat") == "today.pending.impat")
        #expect(AXID.todayDone("sleep") == "today.done.sleep")
        #expect(AXID.todayHealth("sleep") == "today.health.sleep")
        #expect(AXID.todayAttention("prod") == "today.attention.prod")  // Addition
        #expect(AXID.logsheetSegment(3) == "logsheet.segment.3")
        #expect(AXID.logsheetTag("work") == "logsheet.tag.work")
        #expect(AXID.logsheetSuggested("tired") == "logsheet.suggested.tired")
        #expect(AXID.trackersRow("thirst") == "trackers.row.thirst")
        #expect(AXID.createKind("scale") == "create.kind.scale")
        #expect(AXID.createCadence("weekly") == "create.cadence.weekly")
        #expect(AXID.createColor(2) == "create.color.2")
        #expect(AXID.createEmoji(0) == "create.emoji.0")                // Addition
        #expect(AXID.createOption(1) == "create.option.1")              // Addition
        #expect(AXID.createOptionRemove(2) == "create.option.remove.2") // Addition
        #expect(AXID.detailEntry("2026-06-09") == "detail.entry.2026-06-09")
        #expect(AXID.calendarDay("2026-06-09") == "calendar.day.2026-06-09")
        #expect(AXID.eventsRow("ev_jog") == "events.row.ev_jog")
        #expect(AXID.eventeditorQuick(-1) == "eventeditor.quick.-1")
        #expect(AXID.eventeditorMode("quick") == "eventeditor.mode.quick")   // Addition
        #expect(AXID.eventeditorEmoji(0) == "eventeditor.emoji.0")           // Addition
        #expect(AXID.eventdetailImpact("sleep") == "eventdetail.impact.sleep") // Addition
        #expect(AXID.insightsChip("sleep") == "insights.chip.sleep")
        #expect(AXID.insightsComparePick("sleep") == "insights.compare.pick.sleep") // Addition
        #expect(AXID.insightsRange("6m") == "insights.range.6m")
        #expect(AXID.insightsImpact("ev_jog", "impat") == "insights.impact.ev_jog.impat")
        #expect(AXID.insightsImpactDetail("ev_jog", "thirst")
            == "insights.impact.ev_jog.thirst.detail")                  // Addition
        #expect(AXID.insightsConnection("sleep", "impat") == "insights.connection.sleep.impat")
        #expect(AXID.insightsFactor("work", "impat") == "insights.factor.work.impat")
        #expect(AXID.insightsPattern("prod", "weekday") == "insights.pattern.prod.weekday")
        #expect(AXID.insightsSuggest("work") == "insights.suggest.work")
        #expect(AXID.pinsheetMode("event") == "pinsheet.mode.event")
        #expect(AXID.pinsheetMode("pair") == "pinsheet.mode.pair")          // event|pair
        #expect(AXID.pinsheetEvent("ev_jog") == "pinsheet.event.ev_jog")    // Addition
        #expect(AXID.pinsheetTracker("thirst") == "pinsheet.tracker.thirst")  // Addition
        #expect(AXID.pinsheetFirst("impat") == "pinsheet.first.impat")      // Addition
        #expect(AXID.pinsheetSecond("sleep") == "pinsheet.second.sleep")    // Addition
        #expect(AXID.insightsPinned("ev_jog.thirst") == "insights.pinned.ev_jog.thirst")
        #expect(AXID.insightsPinnedDetail("ev_jog.thirst")
            == "insights.pinned.ev_jog.thirst.detail")                       // Addition
        #expect(AXID.insightsPinnedUnpin("ev_jog.thirst")
            == "insights.pinned.ev_jog.thirst.unpin")                        // Addition
        #expect(AXID.insightsFactorDetail("poorsleep", "sleep")
            == "insights.factor.poorsleep.sleep.detail")                    // Addition
        #expect(AXID.insightsSuggestTrack("work") == "insights.suggest.work.track")
        #expect(AXID.insightsSuggestEvent("work") == "insights.suggest.work.event")
        #expect(AXID.insightsSuggestDismiss("work") == "insights.suggest.work.dismiss")
        #expect(AXID.settingsRow("export") == "settings.row.export")
        #expect(AXID.settingsToggle("faceid") == "settings.toggle.faceid")
        #expect(AXID.settingsHealthToggle("sleep") == "settings.health.toggle.sleep")
        #expect(AXID.settingsAppearance("dark") == "settings.appearance.dark") // Addition
        #expect(AXID.archivedRestore("x") == "archived.restore.x")
        #expect(AXID.archivedDelete("x") == "archived.delete.x")
        #expect(AXID.onbTemplate("daily-mood") == "onb.template.daily-mood")
        #expect(AXID.reportRange("30d") == "report.range.30d")
    }
}
