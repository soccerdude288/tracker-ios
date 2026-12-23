// SettingsDerivationTests.swift — pure Settings derivations: routes
// (titles/back), member-since + footer strings, edit-profile save
// semantics, main-page row details, health header, appearance options,
// export row labels (shell), archived derivation, delete-all copy.

import Foundation
import Testing
import TrackerDomain
@testable import TrackerViewState

@Suite struct SettingsDerivationTests {

    // ── routes ──────────────────────────────────────

    @Test func routes_titlesAndBackChevron() {
        #expect(SettingsRoute.main.title == "Settings")
        #expect(SettingsRoute.profile.title == "Edit profile")
        #expect(SettingsRoute.health.title == "Apple Health")
        #expect(SettingsRoute.appearance.title == "Appearance")
        #expect(SettingsRoute.widgets.title == "Widgets")
        #expect(SettingsRoute.privacy.title == "Privacy & security")
        #expect(SettingsRoute.export.title == "Export data")
        #expect(SettingsRoute.archived.title == "Archived")

        #expect(!SettingsRoute.main.showsBack)
        for route in SettingsRoute.allCases where route != .main {
            #expect(route.showsBack, .init(rawValue: route.rawValue))
        }
    }

    // ── member-since + footer ────────────────────

    @Test func sinceLabel_isShortMonthAndYear() {
        #expect(SettingsDerivation.sinceLabel(DayKey(year: 2026, month: 1, day: 6)) == "Jan 2026")
        #expect(SettingsDerivation.sinceLabel(DayKey(year: 2025, month: 12, day: 31)) == "Dec 2025")
    }

    @Test func footerText_verbatim() {
        #expect(SettingsDerivation.footerText(sinceLabel: "Jan 2026")
            == "Tracker v1.0 · member since Jan 2026")
    }

    // ── edit profile ────────────────────────────────

    @Test func savedProfile_trimsBothFields() {
        let saved = SettingsDerivation.savedProfile(
            name: "  Jordan Avery ", email: " j@a.com ",
            priorName: "Old", priorEmail: "old@x.com")
        #expect(saved.name == "Jordan Avery")
        #expect(saved.email == "j@a.com")
    }

    @Test func savedProfile_emptiedFieldFallsBackToPrior() {
        let saved = SettingsDerivation.savedProfile(
            name: "   ", email: "",
            priorName: "Jordan Avery", priorEmail: "jordan.avery@example.com")
        #expect(saved.name == "Jordan Avery")
        #expect(saved.email == "jordan.avery@example.com")
    }

    @Test func canSaveProfile_disabledWhileTrimmedNameEmpty() {
        #expect(!SettingsDerivation.canSaveProfile(name: ""))
        #expect(!SettingsDerivation.canSaveProfile(name: "   "))
        #expect(SettingsDerivation.canSaveProfile(name: " J "))
    }

    // ── main-page details + health header ─

    @Test func healthDetail_countOrOff() {
        #expect(SettingsDerivation.healthDetail(connected: 0) == "Off")
        #expect(SettingsDerivation.healthDetail(connected: 1) == "1 connected")
        #expect(SettingsDerivation.healthDetail(connected: 3) == "3 connected")
    }

    @Test func healthHeader_countsOverCatalog() {
        #expect(SettingsDerivation.healthHeader(connected: 1, total: 6)
            == "1 of 6 metrics syncing")
    }

    @Test func archivedDetail_countOrNone() {
        #expect(SettingsDerivation.archivedDetail(count: 0) == "None")
        #expect(SettingsDerivation.archivedDetail(count: 2) == "2")
    }

    // ── appearance ──────────────────────────────────

    @Test func appearanceOptions_exactCardsInOrder() {
        let options = SettingsDerivation.appearanceOptions
        #expect(options.map(\.value) == ["System", "Light", "Dark"])
        #expect(options.map(\.subtitle) == ["Match device", "Always light", "Always dark"])
        #expect(options.map(\.emoji) == ["📱", "☀️", "🌙"])
    }

    // ── export shell labels ─────────────────────────

    @Test func rowsLabel_thousandsGrouping() {
        #expect(SettingsDerivation.rowsLabel(4) == "4 rows")
        #expect(SettingsDerivation.rowsLabel(1240) == "1,240 rows")
        #expect(SettingsDerivation.rowsLabel(1_234_567) == "1,234,567 rows")
        #expect(SettingsDerivation.rowsLabel(0) == "0 rows")
        #expect(SettingsDerivation.rowsLabel(100) == "100 rows")
    }

    // ── archived ─────────────────────────────────

    private func item(_ name: String, archived: Bool) -> SettingsDerivation.ArchivedItemData {
        SettingsDerivation.ArchivedItemData(
            id: UUID(), axKey: name, name: name, emoji: "📦", isArchived: archived)
    }

    @Test func deriveArchived_filtersToArchivedOnly_preservingOrder() {
        let state = SettingsDerivation.deriveArchived(
            trackers: [item("a", archived: false), item("b", archived: true),
                       item("c", archived: true)],
            events: [item("e1", archived: true), item("e2", archived: false)]
        )
        #expect(state.trackers.map(\.name) == ["b", "c"])
        #expect(state.events.map(\.name) == ["e1"])
        #expect(state.totalCount == 3)
        #expect(!state.isEmpty)
    }

    @Test func deriveArchived_emptyState_andVerbatimCopy() {
        let state = SettingsDerivation.deriveArchived(
            trackers: [item("a", archived: false)], events: [])
        #expect(state.isEmpty)
        #expect(state.totalCount == 0)
        #expect(SettingsDerivation.archivedEmptyCopy
            == "Nothing archived. Archive a tracker or event to tuck it away without losing its history.")
    }

    // ── iCloud Sync footnote (posture) ────────

    @Test func icloudSyncFooter_pinsTheHandoffPosture() {
        let footer = SettingsDerivation.icloudSyncFooter
        #expect(footer.contains("your own iCloud"))
        #expect(footer.contains("invisible to us"))
        #expect(footer.contains("analysis runs on device"))
        #expect(footer.contains("next launch"))          // apply-on-boot rule
        #expect(footer.contains("once iCloud is enabled for this build"))
    }

    // ── privacy copy ──────────────────────────

    @Test func privacyAndDeleteAllCopy() {
        #expect(SettingsDerivation.privacyFooter
            == "Your tracking data stays on this device and is protected by iOS file encryption.")
        #expect(SettingsDerivation.deleteAllTitle == "Delete all data?")
        #expect(SettingsDerivation.deleteAllConfirmLabel == "Delete everything")
        #expect(SettingsDerivation.deleteAllMessage.contains("can’t be undone"))
    }

    @Test func healthHeaderCopy_verbatim() {
        #expect(SettingsDerivation.healthHeaderCopy
            == "Synced metrics fill matching trackers automatically — no manual logging needed.")
    }
}
