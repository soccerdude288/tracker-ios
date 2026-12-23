// EntrySheetView.swift — the backfill / edit-entry sheet (the prototype
// EntrySheet). One component, two modes, rendered over the pure
// EntrySheetModel: backfill shows the MonthCalendarView date field (no
// future dates; picking a date loads any existing entry), edit shows the
// static date banner plus "Delete this entry". LogControl + NoteTags below,
// then the tracker-tinted Save/Update button gated on a set value.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct EntrySheetView: View {
    @Bindable var model: TrackersViewModel
    let deps: AppDependencies

    var body: some View {
        if let draft = model.entryDraft {
            let accent = DS.trackerColor(css: draft.model.spec.color)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(draft)

                    HStack(spacing: 12) {
                        TrackerTile(emoji: draft.model.spec.emoji,
                                    colorCSS: draft.model.spec.color)
                        Text(draft.model.spec.desc ?? draft.model.spec.name)
                            .dsStyle(DesignTokens.Typography.secondary,
                                     color: DS.ink2)
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 8)

                    if draft.model.isBackfill {
                        SectionLabel("Date")
                            .padding(.top, 14)
                            .padding(.bottom, 9)
                        MonthCalendarView(model: calendarBinding) { day in
                            model.backfillDayPicked(day, deps: deps)
                        }
                    } else if let label = draft.model.staticDateLabel {
                        Text(label)                       // static date banner
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DS.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(DS.surface2)
                            .clipShape(RoundedRectangle(
                                cornerRadius: 13, style: .continuous))
                            .padding(.top, 12)
                    }

                    LogControl(model: controlBinding)
                        .padding(.top, 20)

                    NoteTagsSection(model: noteTagsBinding)
                        .padding(.top, 22)

                    PrimaryButton(title: draft.model.saveTitle,
                                  color: accent,
                                  disabled: !draft.model.canSave,
                                  axid: AXID.entrysheetSave) {
                        model.saveEntry(deps)
                    }
                    .padding(.top, 24)

                    if !draft.model.isBackfill {
                        Button {
                            model.deleteEntry(deps)
                        } label: {
                            Text("Delete this entry")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.coralInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                        .axid(AXID.entrysheetDelete)
                        .padding(.top, 10)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(DS.surface)
            .accessibilityElement(children: .contain)
            .axid("screen.entrysheet")
            .presentationDetents([.large])
            .presentationCornerRadius(DesignTokens.Radius.sheet)
            .presentationDragIndicator(.visible)
        }
    }

    private func header(_ draft: TrackersViewModel.EntryDraft) -> some View {
        HStack {
            Text(draft.model.title)   // "Log a past day" / "Edit entry"
                .dsStyle(DesignTokens.Typography.sheetTitle)
            Spacer(minLength: 0)
            Button {
                model.entryDraft = nil          // dismiss persists nothing
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 30)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.entrysheetClose)
        }
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    // Bindings into the draft (no-ops once the sheet is dismissing —
    // LogSheetView pattern).

    private var calendarBinding: Binding<MonthGridModel> {
        Binding(
            get: {
                model.entryDraft?.model.calendar
                    ?? MonthGridModel(today: deps.clock.today())
            },
            set: { model.entryDraft?.model.calendar = $0 }
        )
    }

    private var controlBinding: Binding<LogControlModel> {
        Binding(
            get: {
                model.entryDraft?.model.control
                    ?? LogControlModel(spec: EntrySpecPlaceholder.empty)
            },
            set: { model.entryDraft?.model.control = $0 }
        )
    }

    private var noteTagsBinding: Binding<NoteTagsModel> {
        Binding(
            get: { model.entryDraft?.model.noteTags ?? NoteTagsModel() },
            set: { model.entryDraft?.model.noteTags = $0 }
        )
    }
}

/// Inert spec for the dismissal race (the body's `if let` means it never
/// renders; bindings just need a non-crashing fallback).
private enum EntrySpecPlaceholder {
    static let empty = TrackerSpec(
        id: "placeholder", name: "", emoji: "", kind: .scale, cadence: .daily,
        min: 0, max: 0)
}
