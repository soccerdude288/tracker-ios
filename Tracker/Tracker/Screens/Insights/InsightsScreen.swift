// InsightsScreen.swift — the Insights tab's chart surface (the prototype
// ScreenInsights). Thin rendering over InsightsChartDerivation.ChartState:
// header (title + subtitle + Pin pill), tracker selector chips (notes
// excluded), the chart card (name + "{scaleCaption} · smoothed" caption +
// "Now …"; TrendChartView with the compare overlay; compare control with
// live Pearson r badge; range switcher; event legend).
//
// The auto-surfaced card sections (Event impact / Connections / Patterns)
// render below the chart from InsightsCardsBuilder.Sections via the shared
// InsightCardViews. The "Pinned by you" section (re-evaluated pins, most
// recent first, Remove-pin in the expanded detail) renders ABOVE Event
// impact; the Pin pill presents PinSheetView. Also shows Suggested to
// track (only when ≥1 suggestion; Make tracker / Log as event
// promotions present the shared create/event forms prefilled; ✕ persists
// the dismissal) and Factors from your notes & tags between Connections and
// Patterns.

import SwiftUI
import TrackerFixtures
import TrackerSnapshot
import TrackerViewState

struct InsightsScreen: View {
    @Bindable var model: InsightsViewModel
    let deps: AppDependencies

    var body: some View {
        scroll
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { await model.start(deps: deps) }
            .sheet(isPresented: $model.pinSheetPresented,
                   onDismiss: { model.pinSheetDidDismiss() }) {
                PinSheetView(model: model, deps: deps)
            }
            .sheet(item: $model.promotionSheet) { sheet in
                switch sheet {
                case .tracker:
                    CreateEditTrackerSheet(
                        form: promotedTrackerForm,
                        onSave: { model.savePromotedTracker(deps) },
                        onClose: { model.promotionSheet = nil })
                case .event:
                    AddEditEventSheet(
                        form: promotedEventForm,
                        onSave: { model.savePromotedEvent(deps) },
                        onClose: { model.promotionSheet = nil })
                }
            }
    }

    // ── promotion form bindings (drafts live in the view model) ──

    private var promotedTrackerForm: Binding<CreateEditTrackerModel> {
        Binding(
            get: {
                if case .tracker(let form) = model.promotionSheet { return form }
                return CreateEditTrackerModel()   // dismissal race — never rendered
            },
            set: { newValue in
                if case .tracker = model.promotionSheet {
                    model.promotionSheet = .tracker(newValue)
                }
            }
        )
    }

    private var promotedEventForm: Binding<EventFormModel> {
        Binding(
            get: {
                if case .event(let form) = model.promotionSheet { return form }
                // dismissal race — never rendered
                return EventFormModel(today: deps.clock.today())
            },
            set: { newValue in
                if case .event = model.promotionSheet {
                    model.promotionSheet = .event(newValue)
                }
            }
        )
    }

    private var scroll: some View {
        ScrollView {
            // `screen.insights` lives on the content stack (precedent:
            // ScrollView itself reports as scrollView and otherElements
            // queries would miss the container id).
            VStack(alignment: .leading, spacing: 0) {
                if model.input != nil {
                    header
                    if let chart = model.chart {
                        selector(chart)
                        chartCard(chart)
                        cardSections
                    } else {
                        EmptyState(emoji: "📈",
                                   title: "Nothing to connect yet",
                                   message: "Log a few entries to see what's connected.")
                            .padding(.top, 48)
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Metrics.pagePadding)
            .padding(.bottom, DesignTokens.Metrics.tabBarHeight
                     + DesignTokens.Metrics.tabBarBottomPad + 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .axid(AppTab.insights.screenAXID)
        }
        .scrollIndicators(.hidden)
    }

    // ── header (title + subtitle + Pin pill) ───────────────

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Insights")
                    .dsStyle(DesignTokens.Typography.screenTitle)
                Text("Ranked by statistical strength.")
                    .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
            }
            Spacer(minLength: 0)
            Button {
                model.openPinSheet()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: DS.symbol("plus"))
                        .font(.system(size: 15, weight: .semibold))
                    Text("Pin")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(DS.tealInk)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(DS.surface)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(DS.hairline, lineWidth: 1))
            }
            .buttonStyle(.press)
            .axid(AXID.insightsPin)
        }
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    // ── tracker selector chips ───

    private func selector(_ chart: InsightsChartDerivation.ChartState) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(model.input?.options ?? [], id: \.id) { option in
                    selectorChip(option, on: option.id == chart.selected.id)
                }
            }
            .padding(.vertical, 2)      // border breathing room inside the clip
        }
        .scrollIndicators(.hidden)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func selectorChip(_ option: InsightsInputBuilder.TrackerOption,
                              on: Bool) -> some View {
        let color = DS.trackerColor(css: option.spec.color)
        return Button {
            model.select(option.id)
        } label: {
            HStack(spacing: 7) {
                Text(option.spec.emoji).font(.system(size: 15))
                Text(option.spec.name)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(on ? DS.ink : DS.ink2)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 13)
            .background(on ? DS.tileFill(css: option.spec.color) : DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(on ? color : DS.hairline2,
                                  lineWidth: on ? 1.5 : 1)
            }
        }
        .buttonStyle(.press)
        .axid(AXID.insightsChip(option.axKey))
    }

    // ── chart card ───────────────────────────────

    private func chartCard(_ chart: InsightsChartDerivation.ChartState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            cardHeader(chart)
            TrendChartView(
                tracker: chart.selected.spec,
                series: chart.selected.series,
                events: model.input?.chartEvents ?? [],
                totalDays: model.input?.totalDays ?? 0,
                rangeDays: model.range.days,
                compare: chart.compare.map {
                    ChartCompare(tracker: $0.option.spec,
                                 series: $0.option.series)
                },
                axid: AXID.insightsChart)
            compareControl(chart)
                .padding(.top, 10)
            RangeSwitcher(selection: $model.range)
                .padding(.top, 12)
            if !chart.legend.isEmpty {
                legend(chart.legend)
                    .padding(.top, 12)
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .padding(.top, 8)
    }

    private func cardHeader(_ chart: InsightsChartDerivation.ChartState) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(chart.selected.spec.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(DS.ink)
                Text(chart.caption)
                    .font(.system(size: 12))
                    .foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 8)
            if let now = chart.nowLabel {
                Text(now)
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink3)
            }
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 6)
    }

    // ── compare control ─────────────

    @ViewBuilder
    private func compareControl(_ chart: InsightsChartDerivation.ChartState) -> some View {
        if let compare = chart.compare {
            compareChip(compare)
        } else {
            Button {
                model.compareOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: DS.symbol("plus"))
                        .font(.system(size: 14, weight: .semibold))
                    Text("Compare another tracker")
                        .font(.system(size: 13.5, weight: .semibold))
                }
                .foregroundStyle(DS.tealInk)
                .padding(.vertical, 7)
                .padding(.horizontal, 12)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: 1)
                }
            }
            .buttonStyle(.press)
            .axid(AXID.insightsCompareAdd)

            if model.compareOpen {
                comparePicker(chart.compareOptions)
                    .padding(.top, 8)
            }
        }
    }

    /// The set-compare chip: dashed swatch + "{emoji} {name}" + live r badge
    /// (teal positive / coral negative) + clear ✕.
    private func compareChip(_ compare: InsightsChartDerivation.CompareState) -> some View {
        let color = DS.trackerColor(css: compare.option.spec.color)
        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                dashSwatch(color)
                Text("\(compare.option.spec.emoji) \(compare.option.spec.name)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink)
                if let badge = compare.rBadge {
                    Text(badge.text)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(badge.isPositive ? DS.tealInk : DS.coralInk)
                }
            }
            .accessibilityElement(children: .combine)        // combine FIRST
            .axid(AXID.insightsCompareBadge)
            Spacer(minLength: 0)
            Button {
                model.clearCompare()
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ink3)
                    .frame(width: 26, height: 26)
                    .background(DS.surface)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.insightsCompareClear)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    /// a 22×10 dashed line sample in the compare color.
    private func dashSwatch(_ color: Color) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: 5))
            p.addLine(to: CGPoint(x: 22, y: 5))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round,
                                          dash: [5, 4]))
        .frame(width: 22, height: 10)
    }

    /// Horizontal chip row of chartable trackers minus the selected one;
    /// picking one sets the compare and collapses the row.
    private func comparePicker(_ options: [InsightsInputBuilder.TrackerOption]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.id) { option in
                    Button {
                        model.pickCompare(option.id)
                    } label: {
                        HStack(spacing: 6) {
                            Text(option.spec.emoji).font(.system(size: 14))
                            Text(option.spec.name)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(DS.ink2)
                        }
                        .padding(.vertical, 7)
                        .padding(.horizontal, 11)
                        .background(DS.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(DS.hairline2, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.press)
                    .axid(AXID.insightsComparePick(option.axKey))
                }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.hidden)
    }

    // ── event legend ───────────────────

    private func legend(_ events: [ChartEvent]) -> some View {
        FlowLayout(spacing: 14) {
            ForEach(events, id: \.id) { event in
                HStack(spacing: 6) {
                    Text(event.emoji).font(.system(size: 13))
                    Text(event.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DS.ink2)
                }
            }
        }
        .padding(.horizontal, 2)
    }

    // ── insight-card sections ──
    // Section order: Event impact · N → Connections between trackers · N →
    // Patterns · N, each a ranked card list at the engine's auto-surface
    // gating, with the dashed empty placeholders and caveat line below.
    // (Pinned by you lands; Suggested to track + Factors.)

    @ViewBuilder
    private var cardSections: some View {
        if let cards = model.input?.cards {
            // ── Pinned by you (only if ≥1 pin renders) ──
            if let pinned = model.input?.pinned, !pinned.isEmpty {
                sectionLabel(InsightsCopy.pinnedTitle)
                    .axid(AXID.insightsSectionPinned)
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(pinned) { item in
                        pinnedCard(item)
                    }
                }
            }

            sectionLabel("\(InsightsCopy.impactsTitle) · \(cards.impacts.count)")
            if cards.impacts.isEmpty {
                DashedEmptyCard(InsightsCopy.impactsEmpty)
            } else {
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(Array(cards.impacts.enumerated()), id: \.element.id) { i, card in
                        EventImpactCardView(
                            card: card,
                            axid: AXID.insightsImpact(card.eventAXKey,
                                                      card.trackerAXKey),
                            detailAXID: AXID.insightsImpactDetail(card.eventAXKey,
                                                                  card.trackerAXKey),
                            defaultOpen: i == 0)
                    }
                }
            }

            sectionLabel("\(InsightsCopy.connectionsTitle) · \(cards.connections.count)")
            if cards.connections.isEmpty {
                DashedEmptyCard(InsightsCopy.connectionsEmpty)
            } else {
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(cards.connections) { card in
                        ConnectionCardView(
                            card: card,
                            axid: AXID.insightsConnection(card.aAXKey,
                                                          card.bAXKey))
                    }
                }
            }

            // ── Suggested to track: the whole section is
            //    omitted — no header — when empty; no count in the label ──
            if !cards.suggestions.isEmpty {
                sectionLabel(InsightsCopy.suggestedTitle)
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(cards.suggestions) { card in
                        SuggestionCardView(
                            card: card,
                            axid: AXID.insightsSuggest(card.tagID),
                            onMakeTracker: { model.promoteToTracker(card) },
                            onLogAsEvent: { model.promoteToEvent(card, deps) },
                            onDismiss: { model.dismissSuggestion(card.tagID,
                                                                 deps) })
                    }
                }
            }

            // ── Factors from your notes & tags ──
            sectionLabel("\(InsightsCopy.factorsTitle) · \(cards.factors.count)")
            if cards.factors.isEmpty {
                DashedEmptyCard(InsightsCopy.factorsEmpty)
            } else {
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(cards.factors) { card in
                        FactorCardView(
                            card: card,
                            axid: AXID.insightsFactor(card.tagAXKey,
                                                      card.trackerAXKey),
                            detailAXID: AXID.insightsFactorDetail(
                                card.tagAXKey, card.trackerAXKey))
                    }
                }
            }

            sectionLabel("\(InsightsCopy.patternsTitle) · \(cards.patterns.count)")
            if cards.patterns.isEmpty {
                DashedEmptyCard(InsightsCopy.patternsEmpty)
            } else {
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(cards.patterns) { card in
                        PatternCardView(
                            card: card,
                            axid: AXID.insightsPattern(card.trackerAXKey,
                                                       card.kind))
                    }
                }
            }

            Text(InsightsCopy.caveat)                  // verbatim
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 18)
                .padding(.horizontal, 4)
                .axid(AXID.insightsCaveat)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        SectionLabel(title)
            .padding(.top, DesignTokens.Metrics.sectionLabelTopMargin)
            .padding(.bottom, DesignTokens.Metrics.sectionLabelBottomMargin)
            .padding(.horizontal, 4)
    }

    /// One re-evaluated pin: the shared card views with the Remove-pin
    /// action wired (deletes that pin only). Pinned cards start collapsed
    /// (applies only to the auto-surfaced impact list).
    @ViewBuilder
    private func pinnedCard(_ item: PinnedCardData) -> some View {
        switch item.card {
        case .impact(let card):
            EventImpactCardView(
                card: card,
                axid: AXID.insightsPinned(item.axKey),
                detailAXID: AXID.insightsPinnedDetail(item.axKey),
                unpinAXID: AXID.insightsPinnedUnpin(item.axKey),
                onUnpin: { model.unpin(item.pinID, deps) })
        case .connection(let card):
            ConnectionCardView(
                card: card,
                axid: AXID.insightsPinned(item.axKey),
                detailAXID: AXID.insightsPinnedDetail(item.axKey),
                unpinAXID: AXID.insightsPinnedUnpin(item.axKey),
                onUnpin: { model.unpin(item.pinID, deps) })
        }
    }
}
