// EventDetailSheet.swift — the event detail sheet (the prototype
// EventDetail). Thin rendering over the view model's DetailContext: header
// (54 pt coral-soft emoji tile + title + full date in coral-ink + close),
// the note card (when present), "WHAT CHANGED AROUND THIS" — engine-backed
// impact cards (conf ≥ 60, cap 6; a compact version of the Insights card) or
// the exact empty-state copy — then Edit | Archive and the inline
// delete-confirm panel (mirroring TrackerDetailSheet).

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct EventDetailSheet: View {
    @Bindable var model: EventsViewModel
    let deps: AppDependencies

    /// Inline delete-confirm — view-local so closing the sheet resets it
    /// ("Closing resets confirm").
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
        .axid("screen.eventdetail")
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
    }

    private func content(_ context: EventsViewModel.DetailContext) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(context.row)

                if let note = context.row.note {        // Item 2
                    Text(note)
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 13)
                        .padding(.horizontal, 15)
                        .background(DS.surface2)
                        .clipShape(RoundedRectangle(cornerRadius: 13,
                                                    style: .continuous))
                        .padding(.top, 14)
                }

                SectionLabel("What changed around this")
                    .padding(.top, 24)
                    .padding(.bottom, 11)
                impactsSection(context)

                actions(context.row)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    // ── header ───────────────────────────────────

    private func header(_ row: EventListRow) -> some View {
        HStack(alignment: .center, spacing: 14) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(DS.coralSoft)
                .frame(width: 54, height: 54)
                .overlay { Text(row.emoji).font(.system(size: 27)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .dsStyle(DesignTokens.Typography.detailTitle)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(row.fullDateLabel)        // "Monday, May 18, 2026"
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.coralInk)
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
            .axid(AXID.eventdetailClose)
        }
    }

    // ── "What changed around this" ──────

    @ViewBuilder
    private func impactsSection(_ context: EventsViewModel.DetailContext) -> some View {
        if context.impacts.isEmpty {
            Text("No clear shifts in your trackers near this date.")
                .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card,
                                            style: .continuous))
        } else {
            // The shared expandable EventImpactCard (prototype EventDetail
            // reuses the component — screen-events.); all collapsed by
            // default here (no first-card rule).
            VStack(spacing: 10) {
                ForEach(context.impacts) { card in
                    EventImpactCardView(
                        card: card,
                        axid: AXID.eventdetailImpact(card.trackerAXKey))
                }
            }
        }
    }

    // ── actions ───────────────────────

    private func actions(_ row: EventListRow) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                actionButton("edit", "Edit", axid: AXID.eventdetailEdit) {
                    model.openEditFromDetail(deps)
                }
                actionButton("cal", "Archive", axid: AXID.eventdetailArchive) {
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
                        Text("Delete event")
                            .dsStyle(DesignTokens.Typography.rowBody,
                                     color: DS.coralInk)
                    }
                    .foregroundStyle(DS.coralInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .axid(AXID.eventdetailDelete)
            } else {
                deleteConfirmPanel(row)
            }
        }
    }

    private func deleteConfirmPanel(_ row: EventListRow) -> some View {
        VStack(spacing: 10) {
            Text(row.deleteConfirmText)        // Exact copy
                .font(.system(size: 14))
                .foregroundStyle(DS.ink)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button {
                    confirmingDelete = false               // Cancel
                } label: {
                    Text("Cancel")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(DS.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(DS.surface)
                        .clipShape(RoundedRectangle(
                            cornerRadius: DesignTokens.Radius.confirmButton,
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
                        .clipShape(RoundedRectangle(
                            cornerRadius: DesignTokens.Radius.confirmButton,
                            style: .continuous))
                }
                .buttonStyle(.press)
                .axid(AXID.eventdetailDeleteConfirm)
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
