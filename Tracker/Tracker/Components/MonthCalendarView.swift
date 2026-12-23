// MonthCalendarView.swift — the backfill month calendar (no
// future dates). Thin view over the pure MonthGridModel (tested in
// TrackerViewStateTests): paging, future gating and selection are model
// mutations; cells render the model's flags.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct MonthCalendarView: View {
    @Binding var model: MonthGridModel
    /// Fired after a (non-future) day is selected.
    var onSelect: ((DayKey) -> Void)?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        VStack(spacing: 4) {
            header
            weekdayRow
            dayGrid
        }
        .padding(.top, 12)
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .background(DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                                    style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                             style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .axid(AXID.entrysheetCalendar)
    }

    // ── header: "June 2026" + chevrons ─────────────────────────

    private var header: some View {
        HStack {
            Text(model.title)                       // Format
                .dsStyle(DesignTokens.Typography.rowTitle)
                .fontWeight(.bold)
            Spacer()
            HStack(spacing: 8) {
                chevron("chevL", axid: AXID.calendarPrev, enabled: model.canGoPrev) {
                    model.goPrev()
                }
                chevron("chevR", axid: AXID.calendarNext, enabled: model.canGoNext) {
                    model.goNext()                  // No-op when gated
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 6)
    }

    private func chevron(_ icon: String, axid: String, enabled: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DS.ink)
                .frame(width: 32, height: 32)
                .background(DS.surface)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(DS.hairline2, lineWidth: 1) }
                .opacity(enabled ? 1 : 0.4)         // Disabled look
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    // ── weekday header S M T W T F S ───────────────────────────

    private var weekdayRow: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(MonthGridModel.weekdayHeaders.enumerated()), id: \.offset) { _, d in
                Text(d)
                    .dsStyle(DesignTokens.Typography.micro, color: DS.ink3)
            }
        }
    }

    // ── day grid (leading blanks + day cells) ──────────────────

    private var dayGrid: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(model.cells.enumerated()), id: \.offset) { _, cell in
                if let cell {
                    dayCell(cell)
                } else {
                    Color.clear.frame(height: 38)   // leading blank
                }
            }
        }
    }

    private func dayCell(_ cell: MonthGridModel.Cell) -> some View {
        Button {
            model.select(cell.day)                  // Future rejected
            if !cell.isFuture { onSelect?(cell.day) }
        } label: {
            VStack(spacing: 1) {
                Text("\(cell.day.day)")
                    .dsStyle(DesignTokens.Typography.rowBody, color: textColor(cell))
                    .fontWeight(cell.isSelected || cell.isToday ? .bold : .medium)
                if cell.isLogged {
                    Circle()
                        .fill(cell.isSelected ? Color.white : DS.teal)
                        .frame(width: 4, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(cell.isSelected ? DS.coral : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.calendarCell,
                                        style: .continuous))
            .opacity(cell.isFuture ? 0.28 : 1)
        }
        .buttonStyle(.press)
        .disabled(cell.isFuture)                    // Not tappable
        .axid(AXID.calendarDay(Self.iso(cell.day)))
    }

    private func textColor(_ cell: MonthGridModel.Cell) -> Color {
        if cell.isSelected { return .white }
        if cell.isToday { return DS.coralInk }
        return DS.ink
    }

    /// "YYYY-MM-DD" for the `calendar.day.<isoDate>` identifier.
    static func iso(_ day: DayKey) -> String {
        String(format: "%04d-%02d-%02d", day.year, day.month, day.day)
    }
}
