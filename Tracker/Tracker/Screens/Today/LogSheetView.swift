// LogSheetView.swift — the Today log sheet: "Log {name}" title + close,
// tile + desc caption, LogControl for the tracker's kind, NoteTags (note
// hidden for note-type trackers), and a tracker-tinted "Save entry" gated
// on LogControlModel.canSave. Dismissing any way other than Save persists
// nothing (the draft is ephemeral view-model state).

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct LogSheetView: View {
    @Bindable var model: TodayViewModel
    let deps: AppDependencies

    var body: some View {
        if let draft = model.logDraft {
            let accent = DS.trackerColor(css: draft.card.spec.color)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(draft)

                    HStack(spacing: 12) {
                        TrackerTile(emoji: draft.card.spec.emoji,
                                    colorCSS: draft.card.spec.color)
                        Text(draft.card.spec.desc ?? "")
                            .dsStyle(DesignTokens.Typography.secondary, color: DS.ink2)
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 18)

                    LogControl(model: controlBinding)

                    NoteTagsSection(model: noteTagsBinding)
                        .padding(.top, 22)

                    PrimaryButton(title: "Save entry",
                                  color: accent,
                                  disabled: !draft.control.canSave,
                                  axid: AXID.logsheetSave) {
                        model.saveLog(deps)
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(DS.surface)
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(DesignTokens.Radius.sheet)
            .presentationDragIndicator(.visible)
        }
    }

    private func header(_ draft: TodayViewModel.LogDraft) -> some View {
        HStack {
            Text("Log \(draft.card.spec.name)")
                .dsStyle(DesignTokens.Typography.sheetTitle)
            Spacer(minLength: 0)
            Button {
                model.logDraft = nil                    // Nothing persists
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 30)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.logsheetClose)
        }
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    // Bindings into the draft (no-ops once the sheet is dismissing).

    private var controlBinding: Binding<LogControlModel> {
        Binding(
            get: {
                model.logDraft?.control
                    ?? LogControlModel(spec: TrackerSpecPlaceholder.empty)
            },
            set: { model.logDraft?.control = $0 }
        )
    }

    private var noteTagsBinding: Binding<NoteTagsModel> {
        Binding(
            get: { model.logDraft?.noteTags ?? NoteTagsModel() },
            set: { model.logDraft?.noteTags = $0 }
        )
    }
}

/// Inert spec for the dismissal race (the body's `if let` means it never
/// renders; bindings just need a non-crashing fallback).
private enum TrackerSpecPlaceholder {
    static let empty = TrackerSpec(
        id: "placeholder", name: "", emoji: "", kind: .scale, cadence: .daily,
        min: 0, max: 0)
}
