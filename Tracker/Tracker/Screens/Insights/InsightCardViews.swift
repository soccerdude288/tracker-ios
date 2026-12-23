// InsightCardViews.swift — the shared insight-card anatomy (the prototype
// SigPill/StatGrid/EventImpactCard/ConnectionCard/PatternCard). Thin
// rendering over the pure card payloads (TrackerViewState InsightCards +
// EventImpactCardData); every displayed string arrives pre-formatted from
// the golden-tested builders — these views add geometry and color only.
//
// Expansion: per-card toggle on the header tap, chevron rotates 180°,
// collapsed detail is REMOVED (if-branch — height 0 / out of the
// accessibility tree). The first auto-surfaced impact card renders expanded
// by default via `defaultOpen`.

import SwiftUI
import TrackerFixtures
import TrackerViewState

// ── significance pill (SigPill) ───────────────────────────

/// sig label → chip color (Strong→good, Likely→teal-ink,
/// Possible→warn, Weak→ink-3).
func sigColor(_ sigText: String) -> Color {
    switch sigText {
    case "Strong": DS.good
    case "Likely": DS.tealInk
    case "Possible": DS.warn
    default: DS.ink3
    }
}

struct SigPill: View {
    let sigText: String
    let confText: String

    var body: some View {
        HStack(spacing: 6) {
            Text(sigText)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(sigColor(sigText))
                .padding(.vertical, 3)
                .padding(.horizontal, 8)
                .background(sigColor(sigText).opacity(0.14))   // ~14% mix
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(confText)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(DS.ink3)
        }
    }
}

// ── stat grid (StatGrid) ──────────────────────────────────

struct StatGrid: View {
    let items: [(String, String)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { label, value in
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 11, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(0.3)
                        .foregroundStyle(DS.ink3)
                    Text(value)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(DS.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 9)
                .padding(.horizontal, 10)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
        .padding(.top, 14)
    }
}

// ── card chrome shared bits ────────────────────────────────────

/// Prototype card shell: surface, radius 18, hairline-2 border, soft shadow.
private struct CardShell: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
            .shadow(color: Color(lightHex: "14120F", lightAlpha: 0.03,
                                 darkHex: "000000", darkAlpha: 0.2),
                    radius: 2, x: 0, y: 1)
    }
}

private struct Chevron: View {
    let open: Bool

    var body: some View {
        Image(systemName: DS.symbol("chevD"))
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(DS.ink3)
            .rotationEffect(.degrees(open ? 180 : 0))
    }
}

/// 42pt tracker emoji tile with a small badge emoji overlapping the
/// bottom-right corner (empty badge hides it).
private struct BadgedTile: View {
    let emoji: String
    let colorCSS: String
    let badge: String

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(DS.tileFill(css: colorCSS))
            .frame(width: 42, height: 42)
            .overlay { Text(emoji).font(.system(size: 21)) }
            .overlay(alignment: .bottomTrailing) {
                if !badge.isEmpty {
                    Circle()
                        .fill(DS.surface)
                        .frame(width: 23, height: 23)
                        .overlay { Text(badge).font(.system(size: 12)) }
                        .offset(x: 5, y: 5)
                }
            }
    }
}

/// One before/after bar: label, 8pt track with
/// the normalized fill (min 4% so a bar is always visible), value below.
private struct ImpactBar: View {
    let label: String
    let value: String
    let frac: Double?
    let color: Color
    let strong: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink3)
                .padding(.bottom, 5)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(strong ? color : color.opacity(0.45))
                    .frame(width: geo.size.width * fillFraction)
            }
            .frame(height: 8)
            .background(DS.bg2)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(value)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(DS.ink)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fillFraction: CGFloat {
        guard let frac, frac.isFinite else { return 0.04 }
        return CGFloat(min(1, max(0.04, frac)))            // min 4%
    }
}

// ── event-impact card ──────────────────────

struct EventImpactCardView: View {
    let card: EventImpactCardData
    let axid: String
    var detailAXID: String?
    var defaultOpen = false
    /// Pinned instances only: a "Remove pin" action in the expanded detail;
    /// auto-surfaced instances pass nil.
    var unpinAXID: String?
    var onUnpin: (() -> Void)?
    @State private var open: Bool

    init(card: EventImpactCardData, axid: String,
         detailAXID: String? = nil, defaultOpen: Bool = false,
         unpinAXID: String? = nil, onUnpin: (() -> Void)? = nil) {
        self.card = card
        self.axid = axid
        self.detailAXID = detailAXID
        self.defaultOpen = defaultOpen
        self.unpinAXID = unpinAXID
        self.onUnpin = onUnpin
        self._open = State(initialValue: defaultOpen)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                open.toggle()
            } label: {
                header
            }
            .buttonStyle(.press)
            .axid(axid)

            if open, let expanded = card.expanded {        // removed when closed
                detail(expanded)
            }
        }
        .modifier(CardShell())
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 13) {
            BadgedTile(emoji: card.trackerEmoji, colorCSS: card.trackerColorCSS,
                       badge: card.eventEmoji)
            VStack(alignment: .leading, spacing: 5) {
                Text(card.headline)
                    .font(.system(size: 15.5, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(DS.ink)
                    .multilineTextAlignment(.leading)
                SigPill(sigText: card.sigText, confText: card.confText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(card.deltaLabel)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(card.isUp ? DS.coralInk : DS.good)
                Chevron(open: open)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
    }

    private func detail(_ expanded: EventImpactCardData.Expanded) -> some View {
        let color = DS.trackerColor(css: card.trackerColorCSS)
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(DS.hairline2).frame(height: 1)
            HStack(alignment: .top, spacing: 14) {
                ImpactBar(label: expanded.beforeLabel, value: expanded.beforeValue,
                          frac: expanded.beforeFrac, color: color, strong: false)
                Image(systemName: DS.symbol("chevR"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(card.isUp ? DS.coralInk : DS.good)
                    .padding(.top, 26)
                ImpactBar(label: expanded.afterLabel, value: expanded.afterValue,
                          frac: expanded.afterFrac, color: color, strong: true)
            }
            .padding(.top, 14)
            StatGrid(items: [("Effect", expanded.effectText),
                             ("p-value", expanded.pText),
                             ("Samples", expanded.samplesText)])
            Text(expanded.footnote)
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink3)
                .lineSpacing(2)
                .padding(.top, 12)
            if let onUnpin {
                RemovePinButton(axid: unpinAXID, action: onUnpin)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .accessibilityElement(children: .contain)
        .axid(detailAXID)
    }
}

// ── "Remove pin" (pinned instances only) ─────────

/// coral-ink semibold text action in the expanded detail.
struct RemovePinButton: View {
    var axid: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(InsightsCopy.removePin)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(DS.coralInk)
        }
        .buttonStyle(.press)
        .padding(.top, 12)
        .axid(axid)
    }
}

// ── connection card ────────────────────────

struct ConnectionCardView: View {
    let card: ConnectionCardData
    let axid: String
    var detailAXID: String?
    /// Pinned instances only; auto-surfaced pass nil.
    var unpinAXID: String?
    var onUnpin: (() -> Void)?
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                open.toggle()
            } label: {
                header
            }
            .buttonStyle(.press)
            .axid(axid)

            if open {
                detail
            }
        }
        .modifier(CardShell())
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 13) {
            // overlapping emoji tiles
            HStack(spacing: -10) {
                tile(card.aEmoji, card.aColorCSS)
                tile(card.bEmoji, card.bColorCSS)
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(DS.surface, lineWidth: 2)
                    }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(card.headline)
                    .font(.system(size: 15.5, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(DS.ink)
                    .multilineTextAlignment(.leading)
                SigPill(sigText: card.sigText, confText: card.confText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(card.rText)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(card.isPositive ? DS.tealInk : DS.coralInk)
                Chevron(open: open)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
    }

    private func tile(_ emoji: String, _ colorCSS: String) -> some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(DS.tileFill(css: colorCSS))
            .frame(width: 38, height: 38)
            .overlay { Text(emoji).font(.system(size: 19)) }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(DS.hairline2).frame(height: 1)
            Text(card.sentence)
                .font(.system(size: 14.5))
                .foregroundStyle(DS.ink)
                .lineSpacing(2)
                .padding(.top, 12)
            strengthMeter
                .padding(.top, 14)
            StatGrid(items: [("Strength", card.strengthText),
                             ("p-value", card.pText),
                             ("Days", card.daysText)])
            Text(InsightsCopy.connectionFootnote)          // Verbatim
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink3)
                .lineSpacing(2)
                .padding(.top, 12)
            if let onUnpin {
                RemovePinButton(axid: unpinAXID, action: onUnpin)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .accessibilityElement(children: .contain)
        .axid(detailAXID)
    }

    /// Signed meter: track + center tick; fill extends right of center for
    /// positive r, left for negative, width |r|·50% of the track.
    private var strengthMeter: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let fill = w * CGFloat(card.absR) * 0.5
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(DS.bg2)
                    .frame(height: 8)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(card.isPositive ? DS.teal : DS.coral)
                    .frame(width: fill, height: 8)
                    .offset(x: card.isPositive ? w * 0.5 : w * 0.5 - fill)
                Rectangle()
                    .fill(DS.hairline)
                    .frame(width: 1.5, height: 14)
                    .offset(x: w * 0.5 - 0.75, y: -3)
            }
        }
        .frame(height: 11)
    }
}

// ── factor card (expandable) ──────────

struct FactorCardView: View {
    let card: FactorCardData
    let axid: String
    var detailAXID: String?
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                open.toggle()
            } label: {
                header
            }
            .buttonStyle(.press)
            .axid(axid)

            if open {
                detail
            }
        }
        .modifier(CardShell())
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 13) {
            BadgedTile(emoji: card.trackerEmoji, colorCSS: card.trackerColorCSS,
                       badge: card.tagEmoji)
            VStack(alignment: .leading, spacing: 5) {
                headlineText                               // teal #slug
                    .multilineTextAlignment(.leading)
                SigPill(sigText: card.sigText, confText: card.confText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(card.deltaLabel)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(card.isUp ? DS.coralInk : DS.good)
                Chevron(open: open)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
    }

    /// `"{name} is {higher|lower} on "` + teal `"#{slug}"` + `" days"`.
    private var headlineText: Text {
        tintedHeadline(prefix: card.headlinePrefix, tag: card.headlineTag,
                       suffix: card.headlineSuffix)
    }

    private var detail: some View {
        let color = DS.trackerColor(css: card.trackerColorCSS)
        let expanded = card.expanded
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(DS.hairline2).frame(height: 1)
            HStack(alignment: .top, spacing: 14) {
                ImpactBar(label: expanded.otherLabel, value: expanded.otherValue,
                          frac: expanded.otherFrac, color: color, strong: false)
                Image(systemName: DS.symbol("chevR"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(card.isUp ? DS.coralInk : DS.good)
                    .padding(.top, 26)
                ImpactBar(label: expanded.taggedLabel, value: expanded.taggedValue,
                          frac: expanded.taggedFrac, color: color, strong: true)
            }
            .padding(.top, 14)
            StatGrid(items: [("Effect", expanded.effectText),
                             ("p-value", expanded.pText),
                             ("Days", expanded.daysText)])
            Text(expanded.footnote)
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink3)
                .lineSpacing(2)
                .padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .accessibilityElement(children: .contain)
        .axid(detailAXID)
    }
}

// ── suggested-to-track card ──────────

struct SuggestionCardView: View {
    let card: SuggestionCardData
    let axid: String
    let onMakeTracker: () -> Void
    let onLogAsEvent: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 13) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(DS.tealSoft)
                    .frame(width: 42, height: 42)
                    .overlay { Text(card.emoji).font(.system(size: 21)) }
                VStack(alignment: .leading, spacing: 1) {
                    headlineText
                        .multilineTextAlignment(.leading)
                    Text(card.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3)
                }
                Spacer(minLength: 8)
                Button(action: onDismiss) {
                    Image(systemName: DS.symbol("close"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.press)
                .axid(AXID.insightsSuggestDismiss(card.tagID))
            }
            HStack(spacing: 10) {
                Button(action: onMakeTracker) {
                    HStack(spacing: 7) {
                        Image(systemName: DS.symbol("trackers"))
                            .font(.system(size: 14, weight: .semibold))
                        Text(InsightsCopy.makeTracker)
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(DS.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 12,
                                                style: .continuous))
                }
                .buttonStyle(.press)
                .axid(AXID.insightsSuggestTrack(card.tagID))

                Button(action: onLogAsEvent) {
                    HStack(spacing: 7) {
                        Image(systemName: DS.symbol("events"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(InsightsCopy.logAsEvent)
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(DS.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(DS.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: 12,
                                                style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(DS.hairline2, lineWidth: 1)
                    }
                }
                .buttonStyle(.press)
                .axid(AXID.insightsSuggestEvent(card.tagID))
            }
            .padding(.top, 13)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .modifier(CardShell())
        .accessibilityElement(children: .contain)
        .axid(axid)
    }

    /// `"You tag "` + teal `"#{slug}"` + `" a lot"`.
    private var headlineText: Text {
        tintedHeadline(prefix: card.headlinePrefix, tag: card.headlineTag,
                       suffix: card.headlineSuffix)
    }
}

// ── pattern cards (non-expandable) ─────────

struct PatternCardView: View {
    let card: PatternCardData
    let axid: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 13) {
                TrackerTile(emoji: card.emoji, colorCSS: card.colorCSS)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.headline)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(DS.ink)
                        .multilineTextAlignment(.leading)
                    Text(card.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3)
                }
                Spacer(minLength: 0)
                if case .trend(let deltaText, let isUp) = card.detail {
                    Text(deltaText)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(isUp ? DS.coralInk : DS.good)
                }
            }
            if case .weekday(let avgs, let hi) = card.detail {
                weekdayBars(avgs: avgs, hi: hi)
                    .padding(.top, 12)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .modifier(CardShell())
        .accessibilityElement(children: .contain)
        .axid(axid)
    }

    /// 7-bar mini chart (Sun…Sat): heights ∝ weekday mean / max mean
    /// (32pt scale, 6pt floor); nil = 2pt hairline stub; peak bar full
    /// tracker color + bold label.
    private func weekdayBars(avgs: [Double?], hi: Int) -> some View {
        let color = DS.trackerColor(css: card.colorCSS)
        let maxAvg = avgs.compactMap(\.self).max() ?? 1
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                let v = i < avgs.count ? avgs[i] : nil
                VStack(spacing: 4) {
                    VStack {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(i == hi ? color
                                  : v == nil ? DS.hairline
                                  : color.opacity(0.35))
                            .frame(height: barHeight(v, maxAvg: maxAvg))
                    }
                    .frame(height: 32)
                    Text(InsightFormat.weekdayLetters[i])
                        .font(.system(size: 10, weight: i == hi ? .bold : .medium))
                        .foregroundStyle(i == hi ? DS.ink : DS.ink3)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func barHeight(_ v: Double?, maxAvg: Double) -> CGFloat {
        guard let v, maxAvg > 0 else { return 2 }          // no-data stub
        return CGFloat(max(6, v / maxAvg * 32))
    }
}

// ── teal-slug headline (shared by factor + suggestion cards) ───

/// Card headline with the `#slug` segment tinted teal: per-segment
/// foregroundStyle so the concatenation keeps both colors.
func tintedHeadline(prefix: String, tag: String, suffix: String) -> Text {
    (Text(prefix).foregroundStyle(DS.ink)
        + Text(tag).foregroundStyle(DS.tealInk)
        + Text(suffix).foregroundStyle(DS.ink))
        .font(.system(size: 15.5, weight: .semibold))
}

// ── dashed empty-state placeholder ──────────────────

struct DashedEmptyCard: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(DS.ink3)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(18)
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(DS.hairline, style: StrokeStyle(lineWidth: 1,
                                                                  dash: [5, 4]))
            }
    }
}
