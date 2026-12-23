// AddEditEventSheet.swift — the add/edit event form (the prototype
// EventEditor). One full-height sheet for both modes, thin rendering over
// the pure EventFormModel: title field (required), "WHEN?" with the Quick |
// Calendar mini segmented control (Quick: ←/→ day-steppers that never pass
// today + Today/Yesterday/1 wk ago/1 mo ago chips; Calendar:
// MonthCalendarView with the no-future rules), the 14-emoji icon grid
// (coral selection), the optional note area, and the CORAL primary button
// gated on the trimmed title.
//
// Host-agnostic — the form binds to a `Binding<EventFormModel>` with
// save/close closures, so the Events tab (its sheet enum) AND the Insights
// promote-a-tag "Log as event" flow present the SAME form.

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct AddEditEventSheet: View {
    @Binding var form: EventFormModel
    let onSave: () -> Void
    let onClose: () -> Void

    var body: some View {
        let form = currentForm
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(form)

                fieldLabel("What happened?")
                titleField

                whenHeader(form)
                if form.mode == .quick {
                    quickPicker(form)
                } else {
                    MonthCalendarView(model: calendarBinding)
                }

                fieldLabel("Icon")
                emojiGrid(form)

                fieldLabel("Note (optional)")
                noteField

                PrimaryButton(title: form.saveButtonTitle,
                              color: DS.coral,
                              disabled: !form.canSave,
                              axid: AXID.eventeditorSave) {
                    onSave()
                }
                .padding(.top, 26)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(DS.surface)
        .accessibilityElement(children: .contain)
        .axid("screen.eventeditor")
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
    }

    // ── form access (plain binding — hosts own the storage) ──

    private var currentForm: EventFormModel { form }

    private func mutate(_ change: (inout EventFormModel) -> Void) {
        change(&form)
    }

    private var calendarBinding: Binding<MonthGridModel> {
        Binding(
            get: { currentForm.calendar },
            set: { grid in mutate { $0.calendar = grid } }
        )
    }

    // ── header ─────────────────────────────────────────────────

    private func header(_ form: EventFormModel) -> some View {
        HStack {
            Text(form.sheetTitle)            // "Add event" / "Edit event"
                .dsStyle(DesignTokens.Typography.sheetTitle)
            Spacer(minLength: 0)
            Button {
                onClose()                    // discard the draft
            } label: {
                Image(systemName: DS.symbol("close"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 30)
                    .background(DS.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.press)
            .axid(AXID.eventeditorClose)
        }
        .padding(.top, 18)
        .padding(.bottom, 6)
    }

    private func fieldLabel(_ text: String) -> some View {
        SectionLabel(text)
            .padding(.top, 20)
            .padding(.bottom, 10)
    }

    // ── 1. title ─────────────────────────────────

    private var titleField: some View {
        TextField(EventFormModel.titlePlaceholder, text: $form.title)
            .font(DS.font(DesignTokens.Typography.body))
            .foregroundStyle(DS.ink)
            .frame(height: DesignTokens.Metrics.inputHeight)
            .padding(.horizontal, 16)
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                 style: .continuous)
                    .strokeBorder(DS.hairline, lineWidth: 1)
            }
            .axid(AXID.eventeditorTitle)
    }

    // ── 2. "WHEN?" + Quick | Calendar control ────

    private func whenHeader(_ form: EventFormModel) -> some View {
        HStack(alignment: .center) {
            SectionLabel("When?")
            HStack(spacing: 4) {
                modeChip("Quick", mode: .quick, current: form.mode)
                modeChip("Calendar", mode: .calendar, current: form.mode)
            }
            .padding(3)
            .background(DS.bg2)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    private func modeChip(_ label: String, mode: EventFormModel.DateMode,
                          current: EventFormModel.DateMode) -> some View {
        let on = current == mode
        return Button {
            mutate { $0.setMode(mode) }
        } label: {
            Text(label)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(on ? DS.ink : DS.ink3)
                .padding(.vertical, 5)
                .padding(.horizontal, 12)
                .background(on ? DS.surface : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .shadow(color: on ? .black.opacity(0.1) : .clear, radius: 2, y: 1)
        }
        .buttonStyle(.press)
        .axid(AXID.eventeditorMode(mode.rawValue))
    }

    // ── 2a. quick mode: steppers + chips ───────────────────────

    private func quickPicker(_ form: EventFormModel) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                dayChevron("chevL", axid: AXID.eventeditorPrevDay,
                           dimmed: false) {
                    mutate { $0.stepBack() }
                }
                VStack(spacing: 1) {
                    Text(form.dateLabel)                    // "June 9"
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(DS.ink)
                    Text(form.relativeCaption)              // "Today" / "7 days ago"
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3)
                }
                .frame(minWidth: 160)
                // Inert + 40% dimmed at today
                dayChevron("chevR", axid: AXID.eventeditorNextDay,
                           dimmed: form.isAtToday) {
                    mutate { $0.stepForward() }
                }
            }
            HStack(spacing: 7) {
                ForEach(Array(EventFormModel.quickChipOffsets.enumerated()),
                        id: \.offset) { i, offset in
                    quickChip(EventFormModel.quickChipLabels[i],
                              offset: offset, form: form)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    private func dayChevron(_ icon: String, axid: String, dimmed: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DS.ink)
                .frame(width: 38, height: 38)
                .background(DS.surface)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(DS.hairline2, lineWidth: 1) }
                .opacity(dimmed ? 0.4 : 1)
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    private func quickChip(_ label: String, offset: Int,
                           form: EventFormModel) -> some View {
        let on = form.isQuickChipSelected(offset: offset)
        return Button {
            mutate { $0.pickQuickChip(offset: offset) }
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(on ? .white : DS.ink2)
                .padding(.vertical, 7)
                .padding(.horizontal, 12)
                .background(on ? DS.coral : DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: on ? 0 : 1)
                }
        }
        .buttonStyle(.press)
        .axid(AXID.eventeditorQuick(offset))
    }

    // ── 3. icon grid (coral selection) ────────────

    private func emojiGrid(_ form: EventFormModel) -> some View {
        FlowLayout(spacing: 7) {
            ForEach(Array(EventFormModel.emojis.enumerated()),
                    id: \.offset) { i, emoji in
                let on = form.emoji == emoji
                Button {
                    mutate { $0.emoji = emoji }
                } label: {
                    Text(emoji)
                        .font(.system(size: 21))
                        .frame(width: 42, height: 42)
                        .background(on ? DS.coral : DS.surface2)
                        .clipShape(RoundedRectangle(
                            cornerRadius: DesignTokens.Radius.chip,
                            style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                             style: .continuous)
                                .strokeBorder(DS.hairline2, lineWidth: on ? 0 : 1)
                        }
                }
                .buttonStyle(.press)
                .axid(AXID.eventeditorEmoji(i))
            }
        }
    }

    // ── 4. note ──────────────────────────────────

    private var noteField: some View {
        TextField(EventFormModel.notePlaceholder, text: $form.note,
                  axis: .vertical)
            .lineLimit(2...4)
            .font(.system(size: 16))
            .foregroundStyle(DS.ink)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                 style: .continuous)
                    .strokeBorder(DS.hairline, lineWidth: 1)
            }
            .axid(AXID.eventeditorNote)
    }
}
