// DesignSystemSmokeTests.swift — thin construction smoke for every static
// primitive (no snapshot infra yet; rendering coverage arrives with the
// screens' UI tests). Each test constructs the view with sample data and
// touches its body type — a crash/assert here means a broken primitive.

import SwiftUI
import Testing
import TrackerDomain
import TrackerViewState
@testable import Tracker

@Suite("DesignSystem primitives construct")
@MainActor
struct DesignSystemSmokeTests {

    private var sampleSpec: TrackerSpec {
        TrackerSpec(id: "thirst", name: "Workout", emoji: "💪",
                    color: "oklch(0.62 0.11 230)", kind: .yesno, cadence: .daily)
    }

    @Test func dsColorsResolve() {
        // touching the palette forces UIColor dynamic providers to build
        _ = [DS.bg, DS.bg2, DS.surface, DS.surface2, DS.ink, DS.ink2, DS.ink3,
             DS.hairline, DS.hairline2, DS.teal, DS.tealSoft, DS.tealInk,
             DS.coral, DS.coralSoft, DS.coralInk, DS.good, DS.warn,
             DS.tagChipSelectedBorder, DS.sheetBackdrop, DS.healthBadgeFill]
        _ = DS.trackerColor(css: "var(--teal)")
        _ = DS.tileFill(css: "oklch(0.60 0.10 330)")
        _ = DS.font(DesignTokens.Typography.screenTitle)
        #expect(DS.symbol("today") == "clock")
        #expect(DS.symbol("nonsense") == "questionmark")
    }

    @Test func primaryButtonConstructs() {
        _ = PrimaryButton(title: "Save check-in", axid: "logsheet.save") {}.body
        _ = PrimaryButton(title: "Save", color: DS.coral, disabled: true) {}.body
    }

    @Test func sparklineConstructs() {
        _ = Sparkline(normalizedValues: [0.2, nil, 0.8, 0.5, 1.0], color: DS.teal).body
        _ = Sparkline(normalizedValues: [nil, 0.4]).body   // Empty case
    }

    @Test func progressRingConstructs() {
        _ = ProgressRing(done: 1, total: 4).body
        _ = ProgressRing(done: 0, total: 0).body           // Case
    }

    @Test func trackerTileConstructs() {
        _ = TrackerTile(emoji: "💪", colorCSS: "oklch(0.62 0.11 230)").body
        _ = TrackerTile(emoji: "🌙", colorCSS: "var(--teal)", size: 52).body
        _ = TrackerTile(emoji: "❓", colorCSS: "unknown-css").body   // falls back
    }

    @Test func statTileConstructs() {
        _ = StatTile(label: "Logged", value: "57×", axid: "detail.stat.logged").body
    }

    @Test func tagChipConstructs() {
        _ = TagChip(emoji: "💼", label: "Work", style: .selected, onRemove: {}).body
        _ = TagChip(emoji: "😴", label: "Tired", style: .suggest, onTap: {}).body
        _ = TagChip(emoji: "☕️", label: "Caffeine", style: .dim).body
    }

    @Test func sectionLabelConstructs() {
        _ = SectionLabel("To log · 4", axid: "today.section.pending").body
    }

    @Test func healthBadgeConstructs() {
        _ = HealthBadge().body
        _ = HealthBadge(small: true).body
    }

    @Test func trackerKindLabelConstructs() {
        _ = TrackerKindLabel(spec: sampleSpec).body
    }

    @Test func cardConstructs() {
        _ = Card { Text("content") }.body
        _ = Card(radius: 20, fill: DS.surface2) { Text("list") }.body
    }

    @Test func emptyStateConstructs() {
        _ = EmptyState(emoji: "📊", title: "No trackers yet",
                       message: "Create your first tracker to get started.").body
    }
}
