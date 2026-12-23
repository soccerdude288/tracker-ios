// TrackerDetailSheet.swift — the tracker detail sheet (the prototype
// TrackerDetail). Thin rendering over the pure TrackerDetailState: header
// (Tile 52 + name + HealthBadge + cue·kind·🔔 subtitle + close), 6-month
// trend chart card (TrendChartView/empty state), Latest/Logged/Links stat
// tiles, recent-10 entries with "+ Log a day", Edit | Archive actions and
// the inline delete-confirm panel. The EntrySheet presents OVER this sheet
// from the view model's entryDraft.
//
// Event impact cards live on the Insights tab; only the Links COUNT is shown here.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct TrackerDetailSheet: View {
    @Bindable var model: TrackersViewModel
    let deps: AppDependencies

    /// Inline delete-confirm — view-local so closing the sheet resets it
    /// ("Closing the sheet resets the delete-confirm state").
    @State private var confirmingDelete = false

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            if let context = model.detail {
                content(context)
            } else {
                ProgressView()
            }
        }
        .accessibilityElement(children: .contain)
        .axid("screen.detail")
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
        .sheet(item: $model.entryDraft) { _ in
            EntrySheetView(model: model, deps: deps)
        }
    }

    private func content(_ context: TrackersViewModel.DetailContext) -> some View {
        let state = context.state
        let accent = DS.trackerColor(css: state.spec.color)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(state)
                if let desc = state.spec.desc, !desc.isEmpty {
                    Text(desc)
                        .dsStyle(DesignTokens.Typography.secondary, color: DS.ink2)
                        .padding(.top, 8)
                }

                chartCard(context)
                    .padding(.top, 16)

                statTiles(state)
                    .padding(.top, 14)

                recentHeader(state)
                recentList(state, accent: accent)

                actions(state)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    // ── header ───────────────────────────────────

    private func header(_ state: TrackerDetailState) -> some View {
        HStack(alignment: .center, spacing: 14) {
            TrackerTile(emoji: state.spec.emoji, colorCSS: state.spec.color,
                        size: 52)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(state.spec.name)
                        .dsStyle(DesignTokens.Typography.detailTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if state.showsHealthBadge {
                        HealthBadge(small: true)
                            .fixedSize()
                    }
                }
                Text(state.subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Button {
                model.sheet = nil
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 32, height: 32)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.detailClose)
        }
    }

    // ── trend chart card ────────────────

    private func chartCard(_ context: TrackersViewModel.DetailContext) -> some View {
        Group {
            if context.state.showsChart {
                TrendChartView(tracker: context.input.spec,
                               series: context.input.series,
                               events: context.input.chartEvents,
                               totalDays: context.input.totalDays,
                               rangeDays: ChartRange.sixMonths.days,   // 183
                               height: 150,
                               axid: AXID.detailChart)
            } else {
                Text(TrackerDetailState.chartEmptyCopy)
                    .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .axid(AXID.detailChart)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.listContainer,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.listContainer,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    // ── stat tiles ──────────────────────

    private func statTiles(_ state: TrackerDetailState) -> some View {
        HStack(spacing: 10) {
            StatTile(label: "Latest", value: state.latestLabel,
                     axid: AXID.detailStatLatest)
            StatTile(label: "Logged", value: state.loggedLabel,
                     axid: AXID.detailStatLogged)
            StatTile(label: "Links", value: state.linksLabel,
                     axid: AXID.detailStatLinks)
        }
    }

    // ── recent entries ────────────────

    private func recentHeader(_ state: TrackerDetailState) -> some View {
        HStack(alignment: .center) {
            SectionLabel("Recent entries")
            if !state.isHealth {
                Button {
                    model.openBackfill(deps)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: DS.symbol("plus"))
                            .font(.system(size: 13, weight: .semibold))
                        Text("Log a day")
                            .dsStyle(DesignTokens.Typography.caption,
                                     color: DS.tealInk)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(DS.tealInk)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .axid(AXID.detailLogday)
            }
        }
        .padding(.top, 22)
        .padding(.bottom, 11)
        .padding(.horizontal, 4)
    }

    private func recentList(_ state: TrackerDetailState, accent: Color) -> some View {
        VStack(spacing: 0) {
            if state.isHealth {
                Text(TrackerDetailState.healthCaption)
                    .dsStyle(DesignTokens.Typography.caption, color: DS.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
            }
            ForEach(Array(state.recentRows.enumerated()), id: \.element.id) { i, row in
                if i > 0 || state.isHealth {
                    Rectangle().fill(DS.hairline2).frame(height: 1)
                }
                entryRow(row, state: state, accent: accent)
            }
        }
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    private func entryRow(_ row: DetailEntryRow, state: TrackerDetailState,
                          accent: Color) -> some View {
        Button {
            model.openEditEntry(row, deps: deps)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.dateLabel)
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink2)
                    if let note = row.note {
                        Text("“\(note)”")
                            .dsStyle(DesignTokens.Typography.caption,
                                     color: DS.ink3)
                            .multilineTextAlignment(.leading)
                    }
                    if !row.tagChips.isEmpty {
                        FlowLayout(spacing: 5) {
                            ForEach(row.tagChips, id: \.id) { tag in
                                Text("\(tag.emoji) \(tag.label)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(DS.ink2)
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 7)
                                    .background(DS.surface2)
                                    .clipShape(RoundedRectangle(cornerRadius: 8,
                                                                style: .continuous))
                            }
                        }
                        .padding(.top, 3)
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    Text(row.valueLabel)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(accent)
                    if !state.isHealth {
                        Image(systemName: DS.symbol("chevR"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.ink3)
                    }
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(state.isHealth)
        .axid(AXID.detailEntry(row.isoDay))
    }

    // ── actions ─────────────────────

    private func actions(_ state: TrackerDetailState) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                actionButton("edit", "Edit", axid: AXID.detailEdit) {
                    model.openEditFromDetail()
                }
                actionButton("trackers", "Archive", axid: AXID.detailArchive) {
                    model.archiveFromDetail(deps)
                }
            }
            if !confirmingDelete {
                Button {
                    confirmingDelete = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: DS.symbol("close"))
                            .font(.system(size: 14, weight: .semibold))
                        Text("Delete tracker")
                            .dsStyle(DesignTokens.Typography.rowBody,
                                     color: DS.coralInk)
                    }
                    .foregroundStyle(DS.coralInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .axid(AXID.detailDelete)
            } else {
                deleteConfirmPanel(state)
            }
        }
    }

    private func deleteConfirmPanel(_ state: TrackerDetailState) -> some View {
        VStack(spacing: 10) {
            Text(state.deleteConfirmText)
                .font(.system(size: 14))
                .foregroundStyle(DS.ink)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button {
                    confirmingDelete = false                   // Cancel
                } label: {
                    Text("Cancel")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(DS.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(DS.surface)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.confirmButton,
                                                    style: .continuous))
                }
                .buttonStyle(.press)
                Button {
                    model.deleteFromDetail(deps)
                } label: {
                    Text("Delete")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(DS.coral)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.confirmButton,
                                                    style: .continuous))
                }
                .buttonStyle(.press)
                .axid(AXID.detailDeleteConfirm)
            }
        }
        .padding(14)
        .background(DS.coralSoft)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                    style: .continuous))
    }

    private func actionButton(_ icon: String, _ title: String, axid: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: DS.symbol(icon))
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .dsStyle(DesignTokens.Typography.rowBody, color: DS.ink)
            }
            .foregroundStyle(DS.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                 style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
        }
        .buttonStyle(.press)
        .axid(axid)
    }
}
