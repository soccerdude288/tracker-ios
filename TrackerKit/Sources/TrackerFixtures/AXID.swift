// AXID.swift — the single accessibility-identifier namespace (canonical
// table). Linked by the app, unit tests, and the UI-test bundle — no
// stringly-typed drift.
//
// Format: lowercase dot-separated `screen.element[.itemId]`; itemId is the
// stable model id (mock fixture preserves prototype ids: impat, thirst, prod,
// sleep, head, mood, ev_jog, …; user-created rows interpolate their UUID).
// Never localized, never derived from display text. Extend, don't rename.

public enum AXID {

    // ── Tab bar ────────────────────────────────────────────────
    public static let tabbarToday = "tabbar.today"
    public static let tabbarTrackers = "tabbar.trackers"
    public static let tabbarInsights = "tabbar.insights"
    public static let tabbarEvents = "tabbar.events"

    // ── Today ──────────────────────────────────────────────────
    public static let todayGreeting = "today.greeting"
    public static let todayRing = "today.ring"
    public static let todayAvatar = "today.avatar"
    public static let todayTeaser = "today.teaser"
    public static let todaySectionAttention = "today.section.attention"
    public static let todaySectionPending = "today.section.pending"
    public static let todaySectionDone = "today.section.done"
    public static let todaySectionHealth = "today.section.health"
    public static func todayPending(_ id: String) -> String { "today.pending.\(id)" }
    public static func todayDone(_ id: String) -> String { "today.done.\(id)" }
    public static func todayHealth(_ id: String) -> String { "today.health.\(id)" }
    /// Overdue-weekly rows in the Needs-attention section.
    public static func todayAttention(_ id: String) -> String { "today.attention.\(id)" }

    // ── Log sheet ──────────────────────────────────────────────
    public static let logsheetControl = "logsheet.control"
    public static func logsheetSegment(_ n: Int) -> String { "logsheet.segment.\(n)" }
    public static let logsheetNote = "logsheet.note"
    public static func logsheetTag(_ tagId: String) -> String { "logsheet.tag.\(tagId)" }
    public static func logsheetSuggested(_ tagId: String) -> String { "logsheet.suggested.\(tagId)" }
    public static let logsheetSave = "logsheet.save"
    /// Extension : the sheet's close (✕) affordance —'s no-save dismissal
    /// path needs a stable id.
    public static let logsheetClose = "logsheet.close"

    // ── Trackers ───────────────────────────────────────────────
    public static let trackersAdd = "trackers.add"
    public static func trackersRow(_ id: String) -> String { "trackers.row.\(id)" }
    public static let trackersNewButton = "trackers.newButton"

    // ── Create / edit tracker ──────────────────────────────────
    public static let createName = "create.name"
    public static func createKind(_ kind: String) -> String { "create.kind.\(kind)" }
    public static func createCadence(_ cadence: String) -> String { "create.cadence.\(cadence)" }
    public static func createColor(_ n: Int) -> String { "create.color.\(n)" }
    public static let createHealth = "create.health"
    public static let createReminder = "create.reminder"
    public static let createSave = "create.save"
    /// Extensions : the create/edit sheet's remaining interactive fields —
    /// emoji swatches, scale-bound steppers (min<max), unit field, options
    /// editor rows, reminder time stepper, and the sheet close affordance.
    public static func createEmoji(_ n: Int) -> String { "create.emoji.\(n)" }
    public static let createMinMinus = "create.min.minus"
    public static let createMinPlus = "create.min.plus"
    public static let createMaxMinus = "create.max.minus"
    public static let createMaxPlus = "create.max.plus"
    public static let createUnit = "create.unit"
    public static func createOption(_ i: Int) -> String { "create.option.\(i)" }
    public static func createOptionRemove(_ i: Int) -> String { "create.option.remove.\(i)" }
    public static let createOptionAdd = "create.option.add"
    public static let createReminderTime = "create.reminder.time"
    public static let createClose = "create.close"

    // ── Tracker detail ─────────────────────────────────────────
    public static let detailChart = "detail.chart"
    public static let detailStatLatest = "detail.stat.latest"
    public static let detailStatLogged = "detail.stat.logged"
    public static let detailStatLinks = "detail.stat.links"
    public static let detailLogday = "detail.logday"
    public static func detailEntry(_ dayKey: String) -> String { "detail.entry.\(dayKey)" }
    public static let detailEdit = "detail.edit"
    public static let detailArchive = "detail.archive"
    public static let detailDelete = "detail.delete"
    public static let detailDeleteConfirm = "detail.delete.confirm"
    /// Extension : the detail sheet's close (✕) affordance — logsheet.close
    /// precedent.
    public static let detailClose = "detail.close"

    // ── Entry sheet ────────────────────────────────────────────
    public static let entrysheetCalendar = "entrysheet.calendar"
    public static func calendarDay(_ isoDate: String) -> String { "calendar.day.\(isoDate)" }
    public static let calendarPrev = "calendar.prev"
    public static let calendarNext = "calendar.next"
    public static let entrysheetSave = "entrysheet.save"
    public static let entrysheetDelete = "entrysheet.delete"
    /// Extension : the entry sheet's close (✕) affordance.
    public static let entrysheetClose = "entrysheet.close"

    // ── Events ─────────────────────────────────────────────────
    public static let eventsAdd = "events.add"
    public static func eventsRow(_ id: String) -> String { "events.row.\(id)" }
    public static let eventeditorTitle = "eventeditor.title"
    public static func eventeditorQuick(_ offset: Int) -> String { "eventeditor.quick.\(offset)" }
    public static let eventeditorSave = "eventeditor.save"
    public static let eventdetailDeleteConfirm = "eventdetail.delete.confirm"
    /// Extensions : the event editor's remaining interactive fields —
    /// Quick|Calendar mode switch, day-step chevrons, emoji swatches, note
    /// field, close affordance — and the event detail's actions +
    /// per-tracker impact cards.
    public static func eventeditorMode(_ mode: String) -> String { "eventeditor.mode.\(mode)" }
    public static let eventeditorPrevDay = "eventeditor.prevday"
    public static let eventeditorNextDay = "eventeditor.nextday"
    public static func eventeditorEmoji(_ n: Int) -> String { "eventeditor.emoji.\(n)" }
    public static let eventeditorNote = "eventeditor.note"
    public static let eventeditorClose = "eventeditor.close"
    public static let eventdetailEdit = "eventdetail.edit"
    public static let eventdetailArchive = "eventdetail.archive"
    public static let eventdetailDelete = "eventdetail.delete"
    public static let eventdetailClose = "eventdetail.close"
    public static func eventdetailImpact(_ trackerId: String) -> String { "eventdetail.impact.\(trackerId)" }

    // ── Insights ───────────────────────────────────────────────
    public static let insightsPin = "insights.pin"
    public static func insightsChip(_ trackerId: String) -> String { "insights.chip.\(trackerId)" }
    public static func insightsRange(_ range: String) -> String { "insights.range.\(range)" }
    public static let insightsCompareAdd = "insights.compare.add"
    public static let insightsCompareBadge = "insights.compare.badge"
    public static func insightsImpact(_ eventId: String, _ trackerId: String) -> String { "insights.impact.\(eventId).\(trackerId)" }
    public static func insightsConnection(_ aId: String, _ bId: String) -> String { "insights.connection.\(aId).\(bId)" }
    public static func insightsFactor(_ tagId: String, _ trackerId: String) -> String { "insights.factor.\(tagId).\(trackerId)" }
    public static func insightsPattern(_ trackerId: String, _ kind: String) -> String { "insights.pattern.\(trackerId).\(kind)" }
    public static func insightsSuggest(_ tagId: String) -> String { "insights.suggest.\(tagId)" }
    /// Extensions : the Insights chart surface — the chart itself, the
    /// compare-picker chips, and the compare chip's clear (✕) affordance.
    public static let insightsChart = "insights.chart"
    public static func insightsComparePick(_ trackerId: String) -> String { "insights.compare.pick.\(trackerId)" }
    public static let insightsCompareClear = "insights.compare.clear"
    /// Extensions : an expanded impact card's detail region (bars + Welch
    /// footnote) and the screen-level caveat line (verbatim copy).
    public static func insightsImpactDetail(_ eventId: String, _ trackerId: String) -> String { "insights.impact.\(eventId).\(trackerId).detail" }
    public static let insightsCaveat = "insights.caveat"
    public static func pinsheetMode(_ mode: String) -> String { "pinsheet.mode.\(mode)" }
    public static let pinsheetWindow = "pinsheet.window"
    public static let pinsheetLag = "pinsheet.lag"
    public static let pinsheetSave = "pinsheet.save"
    /// Extensions : the Pin-a-link sheet's picker chips (event/tracker rows
    /// in event mode; first/second rows in connection mode), the ± stepper
    /// buttons (pinsheet.window/.lag name the VALUE labels), the Result
    /// preview region, the sheet close affordance — and the "Pinned by you"
    /// section (label, cards keyed by the analysis pair, expanded detail,
    /// Remove-pin action).
    public static func pinsheetEvent(_ id: String) -> String { "pinsheet.event.\(id)" }
    public static func pinsheetTracker(_ id: String) -> String { "pinsheet.tracker.\(id)" }
    public static func pinsheetFirst(_ id: String) -> String { "pinsheet.first.\(id)" }
    public static func pinsheetSecond(_ id: String) -> String { "pinsheet.second.\(id)" }
    public static let pinsheetWindowMinus = "pinsheet.window.minus"
    public static let pinsheetWindowPlus = "pinsheet.window.plus"
    public static let pinsheetLagMinus = "pinsheet.lag.minus"
    public static let pinsheetLagPlus = "pinsheet.lag.plus"
    public static let pinsheetPreview = "pinsheet.preview"
    public static let pinsheetClose = "pinsheet.close"
    public static let insightsSectionPinned = "insights.section.pinned"
    public static func insightsPinned(_ pairKey: String) -> String { "insights.pinned.\(pairKey)" }
    public static func insightsPinnedDetail(_ pairKey: String) -> String { "insights.pinned.\(pairKey).detail" }
    public static func insightsPinnedUnpin(_ pairKey: String) -> String { "insights.pinned.\(pairKey).unpin" }
    /// Extensions : an expanded factor card's detail region
    /// (insightsImpactDetail precedent) and the suggestion card's three
    /// affordances (Make tracker / Log as event / ✕ dismiss).
    public static func insightsFactorDetail(_ tagId: String, _ trackerId: String) -> String { "insights.factor.\(tagId).\(trackerId).detail" }
    public static func insightsSuggestTrack(_ tagId: String) -> String { "insights.suggest.\(tagId).track" }
    public static func insightsSuggestEvent(_ tagId: String) -> String { "insights.suggest.\(tagId).event" }
    public static func insightsSuggestDismiss(_ tagId: String) -> String { "insights.suggest.\(tagId).dismiss" }

    // ── Settings ───────────────────────────────────────────────
    public static func settingsRow(_ row: String) -> String { "settings.row.\(row)" }
    public static func settingsToggle(_ toggle: String) -> String { "settings.toggle.\(toggle)" }
    public static func settingsHealthToggle(_ metricId: String) -> String { "settings.health.toggle.\(metricId)" }
    public static let settingsSignout = "settings.signout"
    public static func archivedRestore(_ id: String) -> String { "archived.restore.\(id)" }
    public static func archivedDelete(_ id: String) -> String { "archived.delete.\(id)" }
    /// Extensions : the settings sheet's close/back affordances, the
    /// appearance option cards, the edit-profile fields + save, and the
    /// two-step delete-all (detail.delete.confirm precedent).
    public static let settingsClose = "settings.close"
    public static let settingsBack = "settings.back"
    public static func settingsAppearance(_ value: String) -> String { "settings.appearance.\(value)" }
    public static let settingsProfileName = "settings.profile.name"
    public static let settingsProfileEmail = "settings.profile.email"
    public static let settingsProfileSave = "settings.profile.save"
    public static let settingsDeleteAll = "settings.deleteall"
    public static let settingsDeleteAllConfirm = "settings.deleteall.confirm"
    /// Extensions : the Export page's generate button, the success state,
    /// and its ShareLink.
    public static let settingsExportRun = "settings.export.run"
    public static let settingsExportReady = "settings.export.ready"
    public static let settingsExportShare = "settings.export.share"

    // ── Auth / onboarding ──────────────────────────────────────
    public static let authUsername = "auth.username"
    public static let authPasskey = "auth.passkey"
    public static let authApple = "auth.apple"
    public static let authGoogle = "auth.google"
    public static let authCreate = "auth.create"
    public static let authRecover = "auth.recover"
    /// Extensions : create-account fields + submit, the auth-shell back
    /// affordance, recovery field/submit/done, the fake passkey-prompt sheet
    /// (with FakeAuthService the prompt is OUR sheet; confirm = the
    /// tap-to-complete Face-ID glyph), and the error line.
    public static let authName = "auth.name"
    public static let authEmail = "auth.email"
    public static let authCreatePasskey = "auth.create.passkey"
    public static let authBack = "auth.back"
    public static let authRecoverEmail = "auth.recover.email"
    public static let authRecoverSend = "auth.recover.send"
    public static let authRecoverDone = "auth.recover.done"
    public static let authPrompt = "auth.prompt"
    public static let authPromptConfirm = "auth.prompt.confirm"
    public static let authPromptCancel = "auth.prompt.cancel"
    public static let authError = "auth.error"
    /// "Continue without an account" — local-only guest entry (no backend;
    /// the returning sign-in / provider paths stay backend-gated). Lets a
    /// fresh install reach the app before the WebAuthn RP exists.
    public static let authGuest = "auth.guest"
    public static let onbGetstarted = "onb.getstarted"
    public static func onbTemplate(_ nameSlug: String) -> String { "onb.template.\(nameSlug)" }
    public static let onbConfirm = "onb.confirm"
    public static let onbSkip = "onb.skip"

    // ── Report ─────────────────────────────────────────────────
    public static func reportRange(_ range: String) -> String { "report.range.\(range)" }
    public static let reportExport = "report.export"
    public static let reportDisclaimer = "report.disclaimer"
    /// Extensions : the report sheet's close (✕) affordance, the success
    /// state, and its ShareLink (settings.export.* precedent).
    public static let reportClose = "report.close"
    public static let reportReady = "report.ready"
    public static let reportShare = "report.share"

    /// Every fixed (non-parameterized) identifier — for the completeness
    /// test and a drift guard.
    public static let allFixed: [String] = [
        tabbarToday, tabbarTrackers, tabbarInsights, tabbarEvents,
        todayGreeting, todayRing, todayAvatar, todayTeaser,
        todaySectionAttention, todaySectionPending, todaySectionDone, todaySectionHealth,
        logsheetControl, logsheetNote, logsheetSave, logsheetClose,
        trackersAdd, trackersNewButton,
        createName, createHealth, createReminder, createSave,
        createMinMinus, createMinPlus, createMaxMinus, createMaxPlus,
        createUnit, createOptionAdd, createReminderTime, createClose,
        detailChart, detailStatLatest, detailStatLogged, detailStatLinks,
        detailLogday, detailEdit, detailArchive, detailDelete, detailDeleteConfirm,
        detailClose,
        entrysheetCalendar, calendarPrev, calendarNext, entrysheetSave, entrysheetDelete,
        entrysheetClose,
        eventsAdd, eventeditorTitle, eventeditorSave, eventdetailDeleteConfirm,
        eventeditorPrevDay, eventeditorNextDay, eventeditorNote, eventeditorClose,
        eventdetailEdit, eventdetailArchive, eventdetailDelete, eventdetailClose,
        insightsPin, insightsCompareAdd, insightsCompareBadge,
        insightsChart, insightsCompareClear, insightsCaveat,
        pinsheetWindow, pinsheetLag, pinsheetSave,
        pinsheetWindowMinus, pinsheetWindowPlus, pinsheetLagMinus, pinsheetLagPlus,
        pinsheetPreview, pinsheetClose, insightsSectionPinned,
        settingsSignout,
        settingsClose, settingsBack, settingsProfileName, settingsProfileEmail,
        settingsProfileSave, settingsDeleteAll, settingsDeleteAllConfirm,
        authUsername, authPasskey, authApple, authGoogle, authCreate, authRecover,
        authName, authEmail, authCreatePasskey, authBack,
        authRecoverEmail, authRecoverSend, authRecoverDone,
        authPrompt, authPromptConfirm, authPromptCancel, authError, authGuest,
        onbGetstarted, onbConfirm, onbSkip,
        reportExport, reportDisclaimer,
        reportClose, reportReady, reportShare,
    ]
}
