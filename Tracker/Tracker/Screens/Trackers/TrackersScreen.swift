// TrackersScreen.swift — the Trackers tab. Thin rendering
// over the pure TrackersListState: header ("Trackers" + 40 pt teal "+"),
// count subtitle, one grouped card of rows (tile · name · cue·badge/chip ·
// sparkline over latest value), the dashed "+ New tracker" footer (same
// action as the header "+"), the empty state, and the sheet host (the
// TrackerDetail / the create-edit form).

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct TrackersScreen: View {
    @Bindable var model: TrackersViewModel
    let deps: AppDependencies

    var body: some View {
        scroll
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { await model.start(deps: deps) }
            .sheet(item: $model.sheet) { sheet in
                switch sheet {
                case .detail:
                    TrackerDetailSheet(model: model, deps: deps)
                case .form:
                    CreateEditTrackerSheet(form: formBinding,
                                           onSave: { model.saveForm(deps) },
                                           onClose: { model.sheet = nil })
                }
            }
    }

    /// The form draft lives in the view model's sheet case; the
    /// host-agnostic sheet reads/writes it through this binding.
    private var formBinding: Binding<CreateEditTrackerModel> {
        Binding(
            get: {
                if case .form(let form, _) = model.sheet { return form }
                return CreateEditTrackerModel()   // dismissal race — never rendered
            },
            set: { newValue in
                if case .form(_, let target) = model.sheet {
                    model.sheet = .form(newValue, target: target)
                }
            }
        )
    }

    private var scroll: some View {
        ScrollView {
            // `screen.trackers` lives on the content stack (precedent:
            // ScrollView itself reports as scrollView and the otherElements
            // query would miss the container id).
            VStack(alignment: .leading, spacing: 0) {
                if let state = model.state {
                    header
                    Text(state.countSubtitle)
                        .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                        .padding(.bottom, 14)

                    if state.isEmpty {
                        // (port addition)
                        EmptyState(emoji: "📊", title: "No trackers yet",
                                   message: "Trackers you create will appear here.")
                    } else {
                        groupedList(state.rows)
                    }

                    newTrackerButton
                        .padding(.top, 14)
                }
            }
            .padding(.horizontal, DesignTokens.Metrics.pagePadding)
            .padding(.bottom, DesignTokens.Metrics.tabBarHeight
                     + DesignTokens.Metrics.tabBarBottomPad + 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .axid(AppTab.trackers.screenAXID)
        }
        .scrollIndicators(.hidden)
    }

    // ── header (title + 40 pt teal circular "+") ─────────

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Trackers")
                .dsStyle(DesignTokens.Typography.screenTitle)
            Spacer(minLength: 0)
            Button {
                model.openCreate()
            } label: {
                Circle()
                    .fill(DS.teal)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: DS.symbol("plus"))
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: DS.teal.opacity(0.45), radius: 8, x: 0, y: 6)
            }
            .buttonStyle(.press)
            .axid(AXID.trackersAdd)
        }
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    // ── grouped list (radius 20, inset dividers at x=74) ───────

    private func groupedList(_ rows: [TrackerListRow]) -> some View {
        Card(radius: DesignTokens.Radius.listContainer) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    if i > 0 {
                        Rectangle().fill(DS.hairline2)
                            .frame(height: 1)
                            .padding(.leading, 74)
                    }
                    trackerRow(row)
                }
            }
        }
    }

    // ── row anatomy ─────────────────────────────────────

    private func trackerRow(_ row: TrackerListRow) -> some View {
        Button {
            model.openRow(row, deps: deps)      // Detail sheet
        } label: {
            HStack(spacing: 14) {
                TrackerTile(emoji: row.spec.emoji, colorCSS: row.spec.color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.spec.name)
                        .dsStyle(DesignTokens.Typography.rowTitle)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(row.cue)
                            .font(.system(size: 13))
                            .foregroundStyle(DS.ink3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .layoutPriority(1)
                        Circle().fill(DS.ink3).frame(width: 3, height: 3)
                        if row.showsHealthBadge {
                            HealthBadge(small: true)
                                .fixedSize()
                        } else {
                            Text(row.kindLabel)             // {min}–{max}
                                .dsStyle(DesignTokens.Typography.micro,
                                         color: DS.ink3)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Sparkline(normalizedValues: row.normalizedValues,
                              color: DS.trackerColor(css: row.spec.color))
                    Text(row.latestValueLabel)              // "—" when empty
                        .dsStyle(DesignTokens.Typography.micro, color: DS.ink2)
                        .lineLimit(1)
                        .frame(maxWidth: 110, alignment: .trailing)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .axid(AXID.trackersRow(row.axKey))
    }

    // ── dashed "+ New tracker" footer (same sheet) ───

    private var newTrackerButton: some View {
        Button {
            model.openCreate()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: DS.symbol("plus"))
                    .font(.system(size: 16, weight: .semibold))
                Text("New tracker")
                    .dsStyle(DesignTokens.Typography.rowBody, color: DS.tealInk)
            }
            .foregroundStyle(DS.tealInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                 style: .continuous)
                    .strokeBorder(DS.hairline,
                                  style: StrokeStyle(lineWidth: 1.6, dash: [6, 5]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .axid(AXID.trackersNewButton)
    }

}
