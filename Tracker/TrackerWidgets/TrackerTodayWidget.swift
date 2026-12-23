// TrackerTodayWidget.swift — the widget + its family views. Medium Home:
// completion ring + up to three quick rows, each unlogged row deep-links into
// its log sheet via tracker://log/<axKey-or-uuid> (Link — per-row URLs;
// widgetURL only allows one per widget). Lock circular: the completion gauge.
// Lock inline: "3 left to log". Placeholder content (no App Group container
// yet) renders the same shapes without live links.

import SwiftUI
import TrackerViewState
import WidgetKit

struct TrackerTodayWidget: Widget {
    static let kind = "TrackerTodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind,
                            provider: TodayTimelineProvider()) { entry in
            TodayWidgetView(content: entry.content)
                .containerBackground(for: .widget) {
                    Color(.systemBackground)
                }
        }
        .configurationDisplayName("Today's check-ins")
        .description("Your completion ring and quick links to log today's trackers.")
        .supportedFamilies([.systemMedium, .accessoryCircular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let content: WidgetContent

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryInline: inline
        default: medium
        }
    }

    // ── Lock circular: the completion ring ─────────────────────

    private var circular: some View {
        Gauge(value: content.ring.trimFraction) {
            Text("LOG")
        } currentValueLabel: {
            Text(content.ring.label)
                .font(.system(size: 13, weight: .bold))
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    // ── Lock inline: "3 left to log" ───────────────────────────

    private var inline: some View {
        // ViewThatFits-free: inline widgets truncate gracefully on their own.
        Label(content.inlineText, systemImage: "checklist")
    }

    // ── Home medium: ring + quick rows ─────────────────────────

    private var medium: some View {
        HStack(spacing: 16) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: content.ring.trimFraction)
                        .stroke(Color.teal,
                                style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(content.ring.label)
                        .font(.system(size: 15, weight: .bold))
                }
                .frame(width: 58, height: 58)
                Text("TODAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 7) {
                if content.rows.isEmpty {
                    Text(content.inlineText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(content.rows) { row in
                        rowView(row)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func rowView(_ row: WidgetRow) -> some View {
        // Deep link only on real, unlogged rows — logged rows show the
        // check; placeholder content links nowhere.
        if !row.logged, !content.isPlaceholder,
           let url = WidgetDeepLink.logURL(forKey: row.key) {
            Link(destination: url) { rowLabel(row) }
        } else {
            rowLabel(row)
        }
    }

    private func rowLabel(_ row: WidgetRow) -> some View {
        HStack(spacing: 8) {
            Text(row.emoji)
                .font(.system(size: 15))
            Text(row.name)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            if row.logged {
                if let label = row.valueLabel {
                    Text(label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.green)
            } else {
                Image(systemName: "chevron.right.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
