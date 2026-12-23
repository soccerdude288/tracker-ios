// PinFormModel.swift — the "Pin a link" sheet's pure state machine (the
// prototype ManualLink). Owns mode selection, the pair pickers' selection
// rules, and the two ±7-day timing steppers with clamping; produces a
// `PinDraft` only when inputs are complete. The live preview's ENGINE
// numbers come from TrackerSnapshot (PinAnalysisBuilder) — this file owns
// only the pure label derivations (`PinPreviewData`), the placement rule.

import Foundation
import TrackerDomain

// MARK: - Form model

public struct PinFormModel: Sendable, Equatable {

    /// Segmented mode switch. Default: event.
    public enum Mode: String, Sendable, Equatable, CaseIterable {
        case event        // Event → Tracker
        case connection   // Tracker ↔ Tracker

        /// AXID segment — `pinsheet.mode.<event|pair>` (canonical table).
        public var axKey: String { self == .event ? "event" : "pair" }
        /// Segment label, verbatim.
        public var label: String {
            self == .event ? "Event → Tracker" : "Tracker ↔ Tracker"
        }
    }

    /// One event-picker chip (coral accent row).
    public struct EventOption: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// Stable itemId (demo string id for seeded events).
        public let axKey: String
        public let emoji: String
        public let title: String

        public init(id: UUID, axKey: String, emoji: String, title: String) {
            self.id = id
            self.axKey = axKey
            self.emoji = emoji
            self.title = title
        }
    }

    /// One tracker-picker chip (teal accent rows). The caller passes ONLY
    /// active non-note trackers (notes have no numeric series).
    public struct TrackerOption: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let axKey: String
        public let emoji: String
        public let name: String

        public init(id: UUID, axKey: String, emoji: String, name: String) {
            self.id = id
            self.axKey = axKey
            self.emoji = emoji
            self.name = name
        }
    }

    // ── stepper rules: ±7-day increments, clamped ───
    public static let stepDays = 7
    public static let windowRange = 14...84   // "Comparison window"
    public static let windowDefault = 42
    public static let lagRange = 0...84       // "Delay after event"
    public static let lagDefault = 0

    public let events: [EventOption]
    public let trackers: [TrackerOption]

    public private(set) var mode: Mode = .event
    // Event mode
    public private(set) var eventID: UUID?
    public private(set) var trackerID: UUID?
    // Connection mode
    public private(set) var firstID: UUID?
    public private(set) var secondID: UUID?
    // Timing (event mode only)
    public private(set) var windowDays: Int = PinFormModel.windowDefault
    public private(set) var lagDays: Int = PinFormModel.lagDefault

    public init(events: [EventOption] = [], trackers: [TrackerOption] = []) {
        self.events = events
        self.trackers = trackers
    }

    // ── selection ────────────────────────────────

    public mutating func selectMode(_ newMode: Mode) { mode = newMode }

    public mutating func selectEvent(_ id: UUID) { eventID = id }

    public mutating func selectTracker(_ id: UUID) { trackerID = id }

    /// First-tracker pick; the same tracker can never occupy both slots, so
    /// a pick colliding with the second slot clears it.
    public mutating func selectFirst(_ id: UUID) {
        firstID = id
        if secondID == id { secondID = nil }
    }

    /// Second-tracker pick; picking the first tracker is a no-op (its chip
    /// isn't even rendered — `secondOptions` excludes it).
    public mutating func selectSecond(_ id: UUID) {
        guard id != firstID else { return }
        secondID = id
    }

    /// The second-tracker chip row: everything but the first pick.
    public var secondOptions: [TrackerOption] {
        trackers.filter { $0.id != firstID }
    }

    // ── timing steppers ─────────────────────────────

    /// ±1 step (7 days), clamped to 14…84.
    public mutating func stepWindow(up: Bool) {
        windowDays = Self.clamp(windowDays + (up ? Self.stepDays : -Self.stepDays),
                                to: Self.windowRange)
    }

    /// ±1 step (7 days), clamped to 0…84.
    public mutating func stepLag(up: Bool) {
        lagDays = Self.clamp(lagDays + (up ? Self.stepDays : -Self.stepDays),
                             to: Self.lagRange)
    }

    private static func clamp(_ v: Int, to range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, v))
    }

    /// Prototype: `${Math.round(v/7)} wk`.
    public var windowLabel: String { Self.weekLabel(windowDays) }
    /// Prototype: 0 → "None", else `${Math.round(v/7)} wk`.
    public var lagLabel: String {
        lagDays == 0 ? "None" : Self.weekLabel(lagDays)
    }

    static func weekLabel(_ days: Int) -> String {
        "\(InsightFormat.jsRound(Double(days) / 7)) wk"
    }

    /// Explainer sentence, reflecting current values.
    public var explainer: String {
        let w = InsightFormat.jsRound(Double(windowDays) / 7)
        let tail = lagDays == 0
            ? "immediately after"
            : "\(InsightFormat.jsRound(Double(lagDays) / 7)) week(s) after"
        return "Compares the \(w) weeks before the event against the "
            + "\(w) weeks starting \(tail)."
    }

    // ── completion + draft ───────────────────────

    /// Both inputs chosen (prototype `ready`). The Pin button additionally
    /// requires a non-nil computed preview — the caller's check.
    public var isComplete: Bool {
        switch mode {
        case .event:
            return eventID != nil && trackerID != nil
        case .connection:
            return firstID != nil && secondID != nil && firstID != secondID
        }
    }

    /// The pin parameters (parameters, never results) — nil until the
    /// current mode's inputs are complete.
    public var draft: PinDraft? {
        switch mode {
        case .event:
            guard let eventID, let trackerID else { return nil }
            return .impact(eventID: eventID, trackerID: trackerID,
                           windowDays: windowDays, lagDays: lagDays)
        case .connection:
            guard let firstID, let secondID, firstID != secondID else { return nil }
            return .connection(aID: firstID, bID: secondID)
        }
    }

    /// Closing the sheet resets all selections and the mode (invoked after
    /// the dismiss animation).
    public mutating func reset() {
        mode = .event
        eventID = nil
        trackerID = nil
        firstID = nil
        secondID = nil
        windowDays = Self.windowDefault
        lagDays = Self.lagDefault
    }
}

// MARK: - Draft (the parameters a pin stores)

public enum PinDraft: Sendable, Equatable, Hashable {
    case impact(eventID: UUID, trackerID: UUID, windowDays: Int, lagDays: Int)
    case connection(aID: UUID, bID: UUID)
}

// MARK: - Live preview payload (computed states)

/// The "inputs chosen AND engine returned a result" preview card: SigPill
/// parts + one summary line. The two earlier states render copy only
/// (InsightsCopy.pinPickBoth / pinInsufficient).
public struct PinPreviewData: Sendable, Equatable {
    public let sigText: String
    public let confText: String
    public let line: String

    /// Event mode: `"{tracker} {rose|fell} {Δ%} · {fmtAvg(before)} →
    /// {fmtAvg(after)}"`.
    public init(eventSpec spec: TrackerSpec, delta: Double, conf: Int,
                sigLabel: String, rawBefore: Double?, rawAfter: Double?) {
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."
        self.line = "\(spec.name) \(delta > 0 ? "rose" : "fell") "
            + "\(abs(InsightFormat.jsRound(delta * 100)))% · "
            + "\(InsightFormat.fmtAvg(spec, rawBefore)) → "
            + "\(InsightFormat.fmtAvg(spec, rawAfter))"
    }

    /// Connection mode: `"{rText} · {strong|moderate|weak}
    /// {positive|negative} link"`. rText arrives via the single source
    /// (InsightsChartDerivation.rBadgeText — U+2212 minus).
    public init(connectionRText rText: String, r: Double, conf: Int,
                sigLabel: String) {
        self.sigText = sigLabel
        self.confText = "\(conf)% conf."
        self.line = "\(rText) · \(InsightFormat.strengthLabel(r)) "
            + "\(r > 0 ? "positive" : "negative") link"
    }
}

// MARK: - Pinned-by-you card payload

/// One saved pin, re-evaluated against current data: the shared card payload
/// plus the pin's identity (for unpin) and its itemId.
public struct PinnedCardData: Sendable, Equatable, Identifiable {
    public enum Card: Sendable, Equatable {
        case impact(EventImpactCardData)
        case connection(ConnectionCardData)
    }

    /// PinnedLink.id — the unpin target (removes that pin only).
    public let pinID: UUID
    /// `"{eventAX}.{trackerAX}"` / `"{aAX}.{bAX}"` — interpolated into
    /// `insights.pinned.<axKey>[.detail|.unpin]`.
    public let axKey: String
    public let card: Card

    public var id: String { pinID.uuidString }

    public init(pinID: UUID, axKey: String, card: Card) {
        self.pinID = pinID
        self.axKey = axKey
        self.card = card
    }
}
