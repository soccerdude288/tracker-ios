// EventsScreen.swift — the Events tab (the prototype ScreenEvents). Thin
// rendering over the pure EventsListState: header ("Events" + 40 pt CORAL
// "+" — coral is the events/insights identity), subtitle, the vertical
// timeline (2 pt hairline spine, 40 pt coral-bordered emoji nodes, surface
// cards with title + right-aligned "MMM d" date in coral-ink + optional
// note line), the empty state, and the sheet host (the EventDetail / the
// add-edit form).

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct EventsScreen: View {
    @Bindable var model: EventsViewModel
    let deps: AppDependencies

    var body: some View {
        scroll
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { await model.start(deps: deps) }
            .sheet(item: $model.sheet) { sheet in
                switch sheet {
                case .detail:
                    EventDetailSheet(model: model, deps: deps)
                case .form:
                    AddEditEventSheet(form: formBinding,
                                      onSave: { model.saveForm(deps) },
                                      onClose: { model.sheet = nil })
                }
            }
    }

    /// The form draft lives in the view model's sheet case; the
    /// host-agnostic sheet reads/writes it through this binding.
    private var formBinding: Binding<EventFormModel> {
        Binding(
            get: {
                if case .form(let form, _) = model.sheet { return form }
                // dismissal race — never rendered
                return EventFormModel(today: deps.clock.today())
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
            // `screen.events` lives on the content stack (precedent:
            // ScrollView itself reports as scrollView and the otherElements
            // query would miss the container id).
            VStack(alignment: .leading, spacing: 0) {
                if let state = model.state {
                    header
                    Text("Life moments to cross-reference against your trends.")
                        .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                        .padding(.bottom, 18)

                    if state.isEmpty {
                        // (port addition)
                        EmptyState(emoji: "🚩",
                                   title: EventsListDerivation.emptyTitle,
                                   message: EventsListDerivation.emptyMessage)
                    } else {
                        timeline(state.rows)
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Metrics.pagePadding)
            .padding(.bottom, DesignTokens.Metrics.tabBarHeight
                     + DesignTokens.Metrics.tabBarBottomPad + 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .axid(AppTab.events.screenAXID)
        }
        .scrollIndicators(.hidden)
    }

    // ── header (title + 40 pt CORAL circular "+") ────────

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Events")
                .dsStyle(DesignTokens.Typography.screenTitle)
            Spacer(minLength: 0)
            Button {
                model.openAdd(deps)
            } label: {
                Circle()
                    .fill(DS.coral)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: DS.symbol("plus"))
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: DS.coral.opacity(0.45), radius: 8, x: 0, y: 6)
            }
            .buttonStyle(.press)
            .axid(AXID.eventsAdd)
        }
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    // ── timeline (spine at the node centerline x = 20) ───

    private func timeline(_ rows: [EventListRow]) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(DS.hairline)
                .frame(width: 2)
                .padding(.leading, 19)      // node center (40 pt node / 2 − 1)
                .padding(.top, 8)
                .padding(.bottom, 18)
            VStack(spacing: 16) {
                ForEach(rows) { row in
                    eventRow(row)
                }
            }
        }
    }

    // ── node + card anatomy ─────────────────────────────

    private func eventRow(_ row: EventListRow) -> some View {
        Button {
            model.openRow(row, deps: deps)              // Detail sheet
        } label: {
            HStack(alignment: .top, spacing: 16) {
                Circle()
                    .strokeBorder(DS.coral, lineWidth: 2)
                    .background(Circle().fill(DS.surface))
                    .frame(width: 40, height: 40)
                    .overlay {
                        Text(row.emoji).font(.system(size: 19))
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.title)
                            .dsStyle(DesignTokens.Typography.rowTitle)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(row.dateLabel)             // "May 18"
                            .dsStyle(DesignTokens.Typography.micro,
                                     color: DS.coralInk)
                            .fixedSize()
                    }
                    if let note = row.note {
                        Text(note)
                            .dsStyle(DesignTokens.Typography.caption,
                                     color: DS.ink3)
                            .fontWeight(.regular)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                     style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .axid(AXID.eventsRow(row.axKey))
    }
}
