// TrackersListDerivationTests.swift — (pure tiers) for the Trackers-list
// derivation. (both "+" buttons open the same sheet) is interaction-only
// and lives in TrackerUITests/TrackerCRUDTests.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
import TrackerViewState

@Suite("TrackersListDerivation")
struct TrackersListDerivationTests {

    // ── fixtures ───────────────────────────────────────────────

    static let sleepSpec = TrackerSpec(
        id: "sleep", name: "Sleep", emoji: "🌙", color: "oklch(0.55 0.10 285)",
        kind: .number, cadence: .daily, min: 3, max: 10, unit: "h",
        health: true, healthMetric: "Sleep Analysis")

    static let scaleSpec = TrackerSpec(
        id: "impat", name: "Impatience", emoji: "😤", color: "var(--teal)",
        kind: .scale, cadence: .daily, min: 0, max: 5)

    static func day(_ d: Int) -> DayKey { DayKey(year: 2026, month: 6, day: d) }

    static func entries(_ values: [Double]) -> [TodayEntryData] {
        values.enumerated().map { i, v in
            TodayEntryData(day: DayKey(year: 2026, month: 1, day: 1 + i % 28),
                           value: .number(v))
        }
    }

    // ── count = active trackers; archived excluded ────

    @Test("Subtitle counts active trackers; archived rows excluded")
    func countSubtitleAndArchivedExclusion() {
        let active = TrackerListItemData(spec: Self.scaleSpec)
        let archived = TrackerListItemData(spec: Self.sleepSpec, isArchived: true)

        let state = TrackersListDerivation.derive(trackers: [active, archived])
        #expect(state.rows.count == 1)
        #expect(state.rows[0].axKey == "impat")
        #expect(state.countSubtitle == "1 things tracked on their own schedule.")

        // restore (un-archive) → both rows, count updates
        var restored = archived
        restored.isArchived = false
        let both = TrackersListDerivation.derive(trackers: [active, restored])
        #expect(both.rows.count == 2)
        #expect(both.countSubtitle == "2 things tracked on their own schedule.")
    }

    @Test("rows preserve input (creation) order")
    func rowOrder() {
        let specs = DemoData.trackers
        let state = TrackersListDerivation.derive(
            trackers: specs.map { TrackerListItemData(spec: $0) })
        #expect(state.rows.map(\.axKey)
                == ["impat", "thirst", "prod", "sleep", "head", "mood"])
    }

    // ── health badge instead of kind chip ─────────────

    @Test("Health-synced row flags the Health badge")
    func healthBadge() {
        let state = TrackersListDerivation.derive(trackers: [
            TrackerListItemData(spec: Self.sleepSpec),
            TrackerListItemData(spec: Self.scaleSpec),
        ])
        #expect(state.rows[0].showsHealthBadge)
        #expect(!state.rows[1].showsHealthBadge)
        // the non-health row carries the kind chip text {min}–{max}
        #expect(state.rows[1].kindLabel == "0–5")
    }

    // ── latest value label + blank sparkline ──────────

    @Test("Latest 7.5 (number, unit h) → \"7.5h\"; no entries → \"—\" + blank sparkline")
    func latestValueLabel() {
        let logged = TrackerListItemData(
            spec: Self.sleepSpec,
            entries: Self.entries([6.0, 8.0, 7.5]))
        let empty = TrackerListItemData(spec: Self.scaleSpec)

        let state = TrackersListDerivation.derive(trackers: [logged, empty])
        #expect(state.rows[0].latestValueLabel == "7.5h")
        #expect(!state.rows[0].sparklinePoints.isEmpty)

        #expect(state.rows[1].latestValueLabel == "—")
        #expect(state.rows[1].normalizedValues.isEmpty)
        #expect(state.rows[1].sparklinePoints.isEmpty)   // Empty spacer
    }

    @Test("sparkline windows to the last 22 non-nil points (reuse)")
    func sparklineWindow() {
        let item = TrackerListItemData(
            spec: Self.scaleSpec,
            entries: Self.entries((0..<30).map { Double($0 % 6) }))
        let row = TrackersListDerivation.derive(trackers: [item]).rows[0]
        #expect(row.normalizedValues.count == 30)
        #expect(row.sparklinePoints.count == SparklineModel.window)
    }

    @Test("note-kind series normalizes to nil → blank sparkline, text latest label")
    func noteKindRow() {
        let mood = TrackerSpec(id: "mood", name: "Mood note", emoji: "📝",
                               kind: .note, cadence: .daily)
        let item = TrackerListItemData(spec: mood, entries: [
            TodayEntryData(day: Self.day(8), value: .text("Slow start.")),
            TodayEntryData(day: Self.day(9), value: .text("Better day.")),
        ])
        let row = TrackersListDerivation.derive(trackers: [item]).rows[0]
        #expect(row.normalizedValues == [nil, nil])      // Note → nil
        #expect(row.sparklinePoints.isEmpty)
        #expect(row.latestValueLabel == "Better day.")
        #expect(row.hasEntries)
    }

    // ── cue line ────────────────────────────────────────

    @Test("cue derives from cadence; kind chip from KindChip")
    func cueAndKindLabel() {
        let anytime = TrackerSpec(id: "x", name: "X", emoji: "✨",
                                  kind: .yesno, cadence: .anytime)
        let state = TrackersListDerivation.derive(trackers: [
            TrackerListItemData(spec: Self.scaleSpec),
            TrackerListItemData(spec: anytime),
        ])
        #expect(state.rows[0].cue == "Every day")
        #expect(state.rows[1].cue == "Anytime")
        #expect(state.rows[1].kindLabel == "Yes / No")
    }

    // ── empty state flag ──────────────────────────────

    @Test("Zero trackers → isEmpty (placeholder + dashed button state)")
    func emptyState() {
        let state = TrackersListDerivation.derive(trackers: [])
        #expect(state.isEmpty)
        #expect(state.rows.isEmpty)
        #expect(state.countSubtitle == "0 things tracked on their own schedule.")

        let archivedOnly = TrackersListDerivation.derive(trackers: [
            TrackerListItemData(spec: Self.scaleSpec, isArchived: true),
        ])
        #expect(archivedOnly.isEmpty)
    }
}
