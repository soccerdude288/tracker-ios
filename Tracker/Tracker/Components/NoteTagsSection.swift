// NoteTagsSection.swift — the note + structured-tags block
// appended to every check-in (Today log, backfill, edit entry). Thin view
// over the pure NoteTagsModel (tested in TrackerViewStateTests):
// suggestions come from the golden `detectTags`, selection transitions are
// model mutations.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct NoteTagsSection: View {
    @Binding var model: NoteTagsModel
    @State private var pickerOpen = false
    @State private var customText = ""
    @State private var noteOpen: Bool

    init(model: Binding<NoteTagsModel>) {
        self._model = model
        // prototype: useState(!!note) — start expanded when a note exists
        self._noteOpen = State(initialValue: !model.wrappedValue.note.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Tags · optional")
                .padding(.bottom, 9)
            selectedRow

            if !model.suggested.isEmpty {
                suggestedRow.padding(.top, 10)
            }
            if pickerOpen {
                libraryPicker.padding(.top, 12)
            }
            if !model.hideNote {
                noteBlock.padding(.top, 14)
            }
        }
    }

    // ── selected chips + "+ Tag" toggle ────────────────────────

    private var selectedRow: some View {
        FlowLayout(spacing: 8) {
            ForEach(model.selectedTags, id: \.id) { tag in
                TagChip(emoji: tag.emoji, label: tag.label, style: .selected,
                        axid: AXID.logsheetTag(tag.id),
                        onTap: {},
                        onRemove: { model.toggle(tag.id) })
            }
            Button {
                pickerOpen.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: DS.symbol("plus"))
                        .font(.system(size: 13, weight: .semibold))
                    Text("Tag")
                        .dsStyle(DesignTokens.Typography.caption, color: DS.ink2)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(DS.ink2)
                .padding(.vertical, 7)
                .padding(.horizontal, 12)
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.chip,
                                     style: .continuous)
                        .strokeBorder(DS.hairline, style: StrokeStyle(lineWidth: 1.4, dash: [4]))
                }
            }
            .buttonStyle(.press)
        }
    }

    // ── ✨ suggestions from note text ──────

    private var suggestedRow: some View {
        FlowLayout(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: DS.symbol("spark"))
                    .font(.system(size: 12, weight: .semibold))
                Text("Suggested")
                    .dsStyle(DesignTokens.Typography.badge, color: DS.ink3)
            }
            .foregroundStyle(DS.ink3)

            ForEach(model.suggestedTags, id: \.id) { tag in
                TagChip(emoji: tag.emoji, label: tag.label, style: .suggest,
                        axid: AXID.logsheetSuggested(tag.id),
                        onTap: { model.toggle(tag.id) })
            }
        }
    }

    // ── library picker (grouped) + custom tag field ────────────

    private var libraryPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(NoteTagsModel.libraryGroups, id: \.name) { group in
                VStack(alignment: .leading, spacing: 7) {
                    Text(group.name)
                        .dsStyle(DesignTokens.Typography.badge, color: DS.ink3)
                        .textCase(.uppercase)
                    FlowLayout(spacing: 7) {
                        ForEach(group.tags, id: \.id) { tag in
                            libraryChip(tag)
                        }
                    }
                }
            }
            customRow
        }
        .padding(12)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
    }

    private func libraryChip(_ tag: Tag) -> some View {
        let on = model.isSelected(tag.id)
        return Button {
            model.toggle(tag.id)                    // Toggle semantics
        } label: {
            HStack(spacing: 5) {
                Text(tag.emoji).font(.system(size: 13))
                Text(tag.label)
                    .dsStyle(DesignTokens.Typography.caption,
                             color: on ? .white : DS.ink2)
                    .fontWeight(.semibold)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(on ? DS.teal : DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                        style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                 style: .continuous)
                    .strokeBorder(on ? DS.teal : DS.hairline2, lineWidth: 1)
            }
        }
        .buttonStyle(.press)
    }

    private var customRow: some View {
        HStack(spacing: 8) {
            TextField("Custom tag…", text: $customText)
                .font(DS.font(DesignTokens.Typography.secondary))
                .foregroundStyle(DS.ink)
                .frame(height: 40)
                .padding(.horizontal, 12)
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                     style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 1)
                }
                .onSubmit { addCustom() }
            Button(action: addCustom) {
                Image(systemName: DS.symbol("plus"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(DS.teal)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                                style: .continuous))
            }
            .buttonStyle(.press)
        }
        .padding(.top, 4)
    }

    private func addCustom() {
        model.addCustom(customText)                 // Normalization
        customText = ""                             // prototype clears either way
    }

    // ── note field (collapsed link → 2-row text area) ──────────

    @ViewBuilder
    private var noteBlock: some View {
        if !noteOpen {
            Button {
                noteOpen = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: DS.symbol("edit"))
                        .font(.system(size: 15, weight: .semibold))
                    Text("Add a note")
                        .dsStyle(DesignTokens.Typography.secondary, color: DS.tealInk)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(DS.tealInk)
            }
            .buttonStyle(.press)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("Note")
                TextField(
                    "What happened? Mentions like “work” or “tired” become suggested tags.",
                    text: $model.note,
                    axis: .vertical
                )
                .lineLimit(2, reservesSpace: true)
                .font(DS.font(DesignTokens.Typography.rowTitle))
                .fontWeight(.regular)
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                     style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 1)
                }
                .axid(AXID.logsheetNote)
            }
        }
    }
}

// ── minimal wrapping layout for chip rows ──────────────────────
// (iOS 16+ Layout; chips keep intrinsic size and wrap like the
// prototype's flex-wrap rows.)

struct FlowLayout: Layout {
    var spacing: Double = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = computeRows(proposal: proposal, subviews: subviews)
        let width = proposal.width ?? rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * Double(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in computeRows(proposal: proposal, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: Double = 0
        var height: Double = 0
    }

    private func computeRows(proposal: ProposedViewSize, subviews: Subviews) -> [Row] {
        let maxWidth = proposal.width ?? .infinity
        var rows: [Row] = []
        var current = Row()
        for (i, sub) in subviews.enumerated() {
            let size = sub.sizeThatFits(.unspecified)
            let next = current.indices.isEmpty
                ? size.width
                : current.width + spacing + size.width
            if next > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.indices.append(i)
            current.height = max(current.height, size.height)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
