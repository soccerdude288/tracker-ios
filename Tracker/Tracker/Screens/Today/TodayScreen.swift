// TodayScreen.swift — the Today tab. Thin rendering over
// the pure TodayDerivation state: header (date line, greeting, ring,
// avatar), insight teaser (hidden), the four computed sections in order,
// the log sheet, and the empty state for seed scenarios with nothing due.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct TodayScreen: View {
    @Bindable var model: TodayViewModel
    let deps: AppDependencies
    /// Teaser tap → Insights tab.
    let goInsights: () -> Void
    /// Settings → Sign out: AppModel clears the session after the sheet's
    /// 300 ms close transition.
    let signOut: () -> Void

    /// "This week's check-in" subtitle amber — prototype inline
    /// oklch(0.55 0.10 75) (tools/oklch2srgb.py → #936823).
    private static let attentionSubtitle = Color(lightHex: "936823", darkHex: "936823")
    /// Avatar gradient end — prototype oklch(0.6 0.11 230) → #218CB5.
    private static let avatarGradientEnd = Color(lightHex: "218CB5", darkHex: "218CB5")

    var body: some View {
        scroll
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { await model.start(deps: deps) }
            .sheet(item: $model.logDraft) { _ in
                LogSheetView(model: model, deps: deps)
            }
            .sheet(isPresented: $model.settingsPresented, onDismiss: {
                // Settings closed with the report armed → present the
                // Report sheet now (sequenced, never stacked).
                if model.pendingReport {
                    model.pendingReport = false
                    model.reportPresented = true
                }
            }) {
                SettingsSheet(deps: deps,
                              dismiss: { model.settingsPresented = false },
                              signOut: {
                                  model.settingsPresented = false
                                  signOut()
                              },
                              openReport: {
                                  model.pendingReport = true
                                  model.settingsPresented = false
                              })
            }
            .sheet(isPresented: $model.reportPresented) {
                ReportSheetView(deps: deps,
                                dismiss: { model.reportPresented = false })
            }
    }

    private var scroll: some View {
        ScrollView {
            // The `screen.today` container id lives on the content stack —
            // a ScrollView (or a wrapper around one) reports as scrollView,
            // which XCUITest's otherElements query misses.
            VStack(alignment: .leading, spacing: 0) {
                if let state = model.state {
                    header(state)
                    if let line = state.teaserLine {
                        teaser(line).padding(.top, 18)
                    }
                    if state.isEmpty {
                        EmptyState(emoji: "🌤️",
                                   title: "Your day starts here",
                                   message: "Daily check-ins will appear here.")
                            .padding(.top, 48)
                    } else {
                        ForEach(state.sections, id: \.kind) { section in
                            sectionView(section)
                        }
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Metrics.pagePadding)
            .padding(.bottom, DesignTokens.Metrics.tabBarHeight
                     + DesignTokens.Metrics.tabBarBottomPad + 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .axid(AppTab.today.screenAXID)
        }
        .scrollIndicators(.hidden)
    }

    // ── header ──────────────────────────────────────────

    private func header(_ state: TodayState) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.dateHeader)
                    .textCase(.uppercase)
                    .font(.system(size: 13.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(DS.tealInk)
                Text(state.greeting)
                    .dsStyle(DesignTokens.Typography.screenTitle)
                    .axid(AXID.todayGreeting)
            }
            Spacer(minLength: 0)
            ProgressRing(done: state.ring.done, total: state.ring.total)
            avatar
        }
        .padding(.top, 6)
    }

    private var avatar: some View {
        Button {
            model.settingsPresented = true
        } label: {
            Text(model.initials)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background {
                    LinearGradient(colors: [DS.teal, Self.avatarGradientEnd],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .clipShape(Circle())
                .shadow(color: DS.teal.opacity(0.4), radius: 6, x: 0, y: 4)
        }
        .buttonStyle(.press)
        .axid(AXID.todayAvatar)
    }

    // ── insight teaser (teaserLine nil hides it) ─

    private func teaser(_ line: String) -> some View {
        Button(action: goInsights) {
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(DS.coral)
                    .frame(width: 38, height: 38)
                    .overlay {
                        Image(systemName: DS.symbol("insights"))
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(TodayDerivation.teaserTitle)
                        .font(.system(size: 15, weight: .bold))
                        .tracking(-0.2)
                        .foregroundStyle(DS.ink)
                    Text(line + " →")
                        .dsStyle(DesignTokens.Typography.caption, color: DS.coralInk)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background {
                LinearGradient(colors: [DS.coralSoft, DS.surface],
                               startPoint: .leading, endPoint: .bottomTrailing)
            }
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                 style: .continuous)
                    .strokeBorder(DS.coralSoft, lineWidth: 1)
            }
        }
        .buttonStyle(.press)
        .axid(AXID.todayTeaser)
    }

    // ── sections (order; row anatomy) ────────────────

    @ViewBuilder
    private func sectionView(_ section: TodaySection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(section)
                .padding(.top, DesignTokens.Metrics.sectionLabelTopMargin)
                .padding(.bottom, DesignTokens.Metrics.sectionLabelBottomMargin)
                .padding(.horizontal, 4)

            switch section.kind {
            case .attention:
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(section.cards) { attentionCard($0) }
                }
            case .pending:
                VStack(spacing: DesignTokens.Metrics.cardGap) {
                    ForEach(section.cards) { pendingCard($0) }
                }
            case .done:
                groupedList(section.cards) { doneRow($0) }
            case .health:
                groupedList(section.cards) { healthRow($0) }
            }
        }
        .accessibilityElement(children: .contain)
        .axid(sectionAXID(section.kind))
    }

    private func sectionAXID(_ kind: TodaySectionKind) -> String {
        switch kind {
        case .attention: AXID.todaySectionAttention
        case .pending: AXID.todaySectionPending
        case .done: AXID.todaySectionDone
        case .health: AXID.todaySectionHealth
        }
    }

    @ViewBuilder
    private func sectionHeader(_ section: TodaySection) -> some View {
        switch section.kind {
        case .attention:
            HStack(spacing: 8) {
                Text(section.title)
                    .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.warn)
                if let count = section.badgeCount {
                    Text("\(count)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.vertical, 1)
                        .padding(.horizontal, 7)
                        .background(DS.warn)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        case .health:
            HStack(spacing: 7) {
                Text(section.title)
                    .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
                Text("❤️").font(.system(size: 12))
            }
        default:
            SectionLabel(section.title)
        }
    }

    /// Grouped list container: surface card with inset dividers at x=68.
    private func groupedList(_ cards: [TodayCard],
                             @ViewBuilder row: @escaping (TodayCard) -> some View) -> some View {
        Card {
            VStack(spacing: 0) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                    if i > 0 {
                        Rectangle().fill(DS.hairline2)
                            .frame(height: 1)
                            .padding(.leading, 68)
                    }
                    row(card)
                }
            }
        }
    }

    // ── PendingCard (To log) ───────────────────────────────────

    private func pendingCard(_ card: TodayCard) -> some View {
        Button {
            model.openLog(card)
        } label: {
            HStack(spacing: 14) {
                TrackerTile(emoji: card.spec.emoji, colorCSS: card.spec.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.spec.name)
                        .dsStyle(DesignTokens.Typography.rowTitle)
                    Text(card.subtitle)
                        .dsStyle(DesignTokens.Typography.caption, color: DS.ink3)
                }
                Spacer(minLength: 0)
                chevronDisc(border: DS.hairline, tint: DS.ink3)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                 style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
            .shadow(color: Color(lightHex: "14120F", lightAlpha: 0.03,
                                 darkHex: "000000", darkAlpha: 0.2),
                    radius: 2, x: 0, y: 1)
        }
        .buttonStyle(.press)
        .axid(AXID.todayPending(card.axKey))
    }

    // ── overdue weekly card (Needs attention, amber) ─

    private func attentionCard(_ card: TodayCard) -> some View {
        Button {
            model.openLog(card)
        } label: {
            HStack(spacing: 14) {
                TrackerTile(emoji: card.spec.emoji, colorCSS: card.spec.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.spec.name)
                        .dsStyle(DesignTokens.Typography.rowTitle)
                    Text(card.subtitle)
                        .dsStyle(DesignTokens.Typography.caption,
                                 color: Self.attentionSubtitle)
                }
                Spacer(minLength: 0)
                chevronDisc(border: DS.warn.opacity(0.4), tint: DS.warn)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(DS.warn.opacity(0.09))          // warn 9% over surface
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                 style: .continuous)
                    .strokeBorder(DS.warn.opacity(0.26), lineWidth: 1)
            }
        }
        .buttonStyle(.press)
        .axid(AXID.todayAttention(card.axKey))
    }

    private func chevronDisc(border: Color, tint: Color) -> some View {
        Circle()
            .strokeBorder(border, lineWidth: 1.6)
            .frame(width: 34, height: 34)
            .overlay {
                Image(systemName: DS.symbol("chevR"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
            }
    }

    // ── DoneCard (Logged today; tap re-logs, prefilled) ────────

    private func doneRow(_ card: TodayCard) -> some View {
        Button {
            model.openLog(card)                          // re-log (recommendation)
        } label: {
            HStack(spacing: 14) {
                TrackerTile(emoji: card.spec.emoji, colorCSS: card.spec.color, size: 38)
                Text(card.spec.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(DS.ink2)
                Spacer(minLength: 0)
                if let label = card.valueLabel {
                    Text(label)                          // tracker color
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.trackerColor(css: card.spec.color))
                        .padding(.trailing, 8)
                }
                Circle()
                    .fill(DS.good)                       // green --good check
                    .frame(width: 24, height: 24)
                    .overlay {
                        Image(systemName: DS.symbol("check"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .axid(AXID.todayDone(card.axKey))
    }

    // ── Health row (Synced from Health) ────────────────────────

    private func healthRow(_ card: TodayCard) -> some View {
        HStack(spacing: 14) {
            TrackerTile(emoji: card.spec.emoji, colorCSS: card.spec.color, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(card.spec.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(DS.ink2)
                Text(card.subtitle)
                    .dsStyle(DesignTokens.Typography.micro, color: DS.ink3)
                    .fontWeight(.regular)
            }
            Spacer(minLength: 0)
            Text(card.valueLabel ?? "—")                 // "—" when no sample
                .dsStyle(DesignTokens.Typography.rowBody,
                         color: DS.trackerColor(css: card.spec.color))
                .fontWeight(.bold)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        // .contain (not .combine) so the row surfaces as an Other element
        // with this id for UI tests.
        .accessibilityElement(children: .contain)
        .axid(AXID.todayHealth(card.axKey))
    }
}
