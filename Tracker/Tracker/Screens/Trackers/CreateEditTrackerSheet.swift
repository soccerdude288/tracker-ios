// CreateEditTrackerSheet.swift — the create/edit tracker form (the prototype
// CreateTracker). Thin rendering over the pure CreateEditTrackerModel: live
// preview, name, 16 emoji + 7 color swatches, cadence chips, kind chips
// (locked once entries exist), kind-specific config (scale bounds with the
// min<max steppers, number unit, options editor 2…6), the canHealth-gated
// Apple Health row, the reminder card (hidden while Health sync is on) with
// TimeStepperView, and the tracker-tinted save button gated on the trimmed
// name.
//
// Host-agnostic — the form binds to a `Binding<CreateEditTrackerModel>` with
// save/close closures, so the Trackers tab (its sheet enum) AND the Insights
// promote-a-tag flow present the SAME form.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct CreateEditTrackerSheet: View {
    @Binding var form: CreateEditTrackerModel
    let onSave: () -> Void
    let onClose: () -> Void

    var body: some View {
        let form = currentForm
        let accent = DS.trackerColor(css: form.colorCSS)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(form)
                previewCard(form, accent: accent)

                fieldLabel("Name")
                nameField

                fieldLabel("Icon & color")
                emojiGrid(form)
                colorRow(form)
                    .padding(.top, 12)

                fieldLabel("How often?")
                cadenceChips(form)

                fieldLabel("What kind of entry?")
                kindChips(form)

                if form.showsScaleConfig { scaleConfig(form).padding(.top, 16) }
                if form.showsNumberConfig { numberConfig.padding(.top, 16) }
                if form.showsOptionsConfig { optionsConfig(form).padding(.top, 16) }

                if form.showsHealthRow { healthRow(form).padding(.top, 18) }

                if form.showsReminderSection {
                    fieldLabel("Reminder")
                    reminderCard(form)
                }

                PrimaryButton(title: form.saveButtonTitle,
                              color: accent,
                              disabled: !form.canSave,
                              axid: AXID.createSave) {
                    onSave()
                }
                .padding(.top, 28)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(DS.surface)
        .accessibilityElement(children: .contain)
        .axid("screen.create")
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
    }

    // ── form access (plain binding — hosts own the storage) ──

    private var currentForm: CreateEditTrackerModel { form }

    private func mutate(_ change: (inout CreateEditTrackerModel) -> Void) {
        change(&form)
    }

    // ── header ─────────────────────────────────────────────────

    private func header(_ form: CreateEditTrackerModel) -> some View {
        HStack {
            Text(form.sheetTitle)            // "New tracker" / "Edit tracker"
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
            .axid(AXID.createClose)
        }
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    /// FieldLabel with the prototype's 20/10 margins.
    private func fieldLabel(_ text: String) -> some View {
        SectionLabel(text)
            .padding(.top, 20)
            .padding(.bottom, 10)
    }

    // ── 1. live preview ──────────────────────────────

    private func previewCard(_ form: CreateEditTrackerModel, accent: Color) -> some View {
        HStack(spacing: 13) {
            TrackerTile(emoji: form.emoji, colorCSS: form.colorCSS, size: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(form.previewName)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(DS.ink)
                Text(form.previewSubtitle)   // "{cadenceLabel} · {kindLabel}"
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(accent.opacity(0.09))    // ≈ color-mix(color 9%, surface-2)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    // ── 2. name ────────────────────────────────────────────────

    private var nameField: some View {
        TextField("e.g. Anxiety, Steps, Caffeine", text: $form.name)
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
            .axid(AXID.createName)
    }

    // ── 3. icon & color ────────────────────────────────────────

    private func emojiGrid(_ form: CreateEditTrackerModel) -> some View {
        FlowRow(spacing: 7) {
            ForEach(Array(CreateEditTrackerModel.emojis.enumerated()),
                    id: \.offset) { i, emoji in
                let on = form.emoji == emoji
                Button {
                    mutate { $0.emoji = emoji }
                } label: {
                    Text(emoji)
                        .font(.system(size: 21))
                        .frame(width: 42, height: 42)
                        .background(on ? DS.ink : DS.surface2)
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
                .axid(AXID.createEmoji(i))
            }
        }
    }

    private func colorRow(_ form: CreateEditTrackerModel) -> some View {
        HStack(spacing: 10) {
            ForEach(Array(CreateEditTrackerModel.colors.enumerated()),
                    id: \.offset) { i, css in
                let on = form.colorCSS == css
                Button {
                    mutate { $0.colorCSS = css }
                } label: {
                    Circle()
                        .fill(DS.trackerColor(css: css))
                        .frame(width: 28, height: 28)
                        .padding(3)
                        .overlay {
                            Circle().strokeBorder(on ? DS.ink : .clear, lineWidth: 3)
                        }
                        .background {
                            Circle().strokeBorder(DS.hairline2, lineWidth: 1)
                        }
                }
                .buttonStyle(.press)
                .axid(AXID.createColor(i))
            }
        }
    }

    // ── 4./5. cadence + kind chips ─────────────────────────────

    private func cadenceChips(_ form: CreateEditTrackerModel) -> some View {
        FlowRow(spacing: 7) {
            ForEach(CreateEditTrackerModel.cadences, id: \.self) { cadence in
                segChip(CreateEditTrackerModel.cadenceLabel(cadence),
                        on: form.cadence == cadence,
                        axid: AXID.createCadence(cadence.rawValue)) {
                    mutate { $0.cadence = cadence }
                }
            }
        }
    }

    private func kindChips(_ form: CreateEditTrackerModel) -> some View {
        FlowRow(spacing: 7) {
            ForEach(CreateEditTrackerModel.kinds, id: \.self) { kind in
                let locked = form.kindLocked && form.kind != kind
                segChip(kind.label,
                        on: form.kind == kind,
                        axid: AXID.createKind(kind.rawValue)) {
                    mutate { $0.selectKind(kind) }   // no-op while locked
                }
                .opacity(locked ? 0.4 : 1)
                .disabled(locked)
            }
        }
    }

    private func segChip(_ label: String, on: Bool, axid: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .dsStyle(DesignTokens.Typography.secondary,
                         color: on ? .white : DS.ink2)
                .fontWeight(.semibold)
                .padding(.vertical, 9)
                .padding(.horizontal, 14)
                .background(on ? DS.ink : DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                     style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: on ? 0 : 1)
                }
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    // ── 6a. scale bounds (min<max steppers) ───────────────

    private func scaleConfig(_ form: CreateEditTrackerModel) -> some View {
        HStack(spacing: 12) {
            boundStepper(label: "Lowest", value: form.minBound,
                         minusAXID: AXID.createMinMinus, plusAXID: AXID.createMinPlus,
                         minus: { mutate { $0.decrementMin() } },
                         plus: { mutate { $0.incrementMin() } })
            boundStepper(label: "Highest", value: form.maxBound,
                         minusAXID: AXID.createMaxMinus, plusAXID: AXID.createMaxPlus,
                         minus: { mutate { $0.decrementMax() } },
                         plus: { mutate { $0.incrementMax() } })
        }
    }

    private func boundStepper(label: String, value: Int,
                              minusAXID: String, plusAXID: String,
                              minus: @escaping () -> Void,
                              plus: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(DS.ink3)
            HStack(spacing: 0) {
                stepButton(icon: "minus", axid: minusAXID, action: minus)
                Text("\(value)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(DS.ink)
                    .frame(maxWidth: .infinity)
                stepButton(icon: "plus", axid: plusAXID, action: plus)
            }
            .background(DS.surface2)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.confirmButton,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.confirmButton,
                                 style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(icon: String, axid: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DS.ink2)
                .frame(width: 44, height: 46)
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    // ── 6b. number unit ────────────────────────────────────────

    private var numberConfig: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Unit (optional)")
                .font(.system(size: 13))
                .foregroundStyle(DS.ink3)
            TextField("h, mg, kg, cups…", text: $form.unit)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(DS.ink)
                .frame(height: 46)
                .padding(.horizontal, 14)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(
                    cornerRadius: DesignTokens.Radius.confirmButton,
                    style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.confirmButton,
                                     style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 1)
                }
                .axid(AXID.createUnit)
        }
    }

    // ── 6c. options editor (2…6) ─────────────────────

    private func optionsConfig(_ form: CreateEditTrackerModel) -> some View {
        VStack(spacing: 8) {
            ForEach(form.options.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    TextField("Option \(i + 1)", text: optionBinding(i))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(DS.ink)
                        .frame(height: 46)
                        .padding(.horizontal, 14)
                        .background(DS.surface2)
                        .clipShape(RoundedRectangle(
                            cornerRadius: DesignTokens.Radius.confirmButton,
                            style: .continuous))
                        .overlay {
                            RoundedRectangle(
                                cornerRadius: DesignTokens.Radius.confirmButton,
                                style: .continuous)
                                .strokeBorder(DS.hairline, lineWidth: 1)
                        }
                        .axid(AXID.createOption(i))
                    if form.canRemoveOption {    // delete hidden at 2
                        Button {
                            mutate { $0.removeOption(at: i) }
                        } label: {
                            Image(systemName: DS.symbol("close"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DS.ink3)
                                .frame(width: 40, height: 40)
                                .background(DS.surface2)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.press)
                        .axid(AXID.createOptionRemove(i))
                    }
                }
            }
            if form.canAddOption {               // "+ Add option" hidden at 6
                Button {
                    mutate { $0.addOption() }
                } label: {
                    Text("+ Add option")
                        .dsStyle(DesignTokens.Typography.secondary,
                                 color: DS.tealInk)
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .overlay {
                            RoundedRectangle(
                                cornerRadius: DesignTokens.Radius.confirmButton,
                                style: .continuous)
                                .strokeBorder(DS.hairline, style: StrokeStyle(
                                    lineWidth: 1.6, dash: [6, 5]))
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .axid(AXID.createOptionAdd)
            }
        }
    }

    private func optionBinding(_ i: Int) -> Binding<String> {
        Binding(
            get: {
                let options = currentForm.options
                return options.indices.contains(i) ? options[i] : ""
            },
            set: { text in mutate { $0.setOption(text, at: i) } }
        )
    }

    // ── 7. Apple Health row (canHealth only) ───────────────────

    private func healthRow(_ form: CreateEditTrackerModel) -> some View {
        HStack(spacing: 13) {
            Text("❤️").font(.system(size: 22))
            VStack(alignment: .leading, spacing: 1) {
                Text("Sync with Apple Health")
                    .dsStyle(DesignTokens.Typography.rowBody)
                Text("Auto-fill this tracker from Health data.")
                    .dsStyle(DesignTokens.Typography.micro, color: DS.ink2)
                    .fontWeight(.regular)
            }
            Spacer(minLength: 0)
            DSToggle(on: form.healthOn, axid: AXID.createHealth) {
                mutate { $0.healthOn.toggle() }
            }
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 15)
        .background(DS.coralSoft)
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                             style: .continuous)
                .strokeBorder(DS.coral.opacity(0.18), lineWidth: 1)
        }
    }

    // ── 8. reminder (hidden while Health sync is on) ───────────

    private func reminderCard(_ form: CreateEditTrackerModel) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("🔔").font(.system(size: 20))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Remind me to log")
                        .dsStyle(DesignTokens.Typography.rowBody)
                    Text("A nudge on this tracker's schedule.")
                        .dsStyle(DesignTokens.Typography.micro, color: DS.ink3)
                        .fontWeight(.regular)
                }
                Spacer(minLength: 0)
                DSToggle(on: form.reminderOn, axid: AXID.createReminder) {
                    mutate { $0.reminderOn.toggle() }
                }
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 15)

            if form.showsReminderTimeRow {
                Rectangle().fill(DS.hairline2).frame(height: 1)
                HStack {
                    Text("Time")
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink2)
                    Spacer(minLength: 0)
                    TimeStepperView(model: $form.reminderTime,
                                    axid: AXID.createReminderTime)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 15)
            }
        }
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }
}

// MARK: - DSToggle

/// The prototype's `Toggle` pill: 46×28 capsule, teal when
/// on, 22 pt white knob. A Button (not SwiftUI Toggle) so XCUITest sees it
/// under `app.buttons[id]` like every other control here.
private struct DSToggle: View {
    let on: Bool
    var axid: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(on ? DS.teal : DS.hairline)
                .frame(width: 46, height: 28)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: 22, height: 22)
                        .padding(3)
                        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                }
        }
        .buttonStyle(.press)
        .axid(axid)
        .accessibilityValue(on ? "on" : "off")
    }
}

// MARK: - FlowRow

/// Minimal wrapping row (the prototype's `flexWrap` chip groups): lays
/// subviews left-to-right at intrinsic size, wrapping when the line is
/// full. Used by the emoji grid and the cadence/kind chip rows.
private struct FlowRow: Layout {
    var spacing: Double = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                      cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return arrange(subviews, in: width).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(subviews, in: bounds.width)
        for (subview, point) in zip(subviews, arrangement.points) {
            subview.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews,
                         in width: Double) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x = 0.0, y = 0.0, lineHeight = 0.0, maxX = 0.0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            lineHeight = max(lineHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
        }
        return (points, CGSize(width: maxX, height: y + lineHeight))
    }
}
