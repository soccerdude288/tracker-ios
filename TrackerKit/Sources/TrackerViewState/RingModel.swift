// RingModel.swift — pure math for the completion ProgressRing. The
// SwiftUI view strokes a circle trimmed to `trimFraction`, rotated to start
// at 12 o'clock.

public struct RingModel: Sendable, Equatable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }

    /// `total == 0 ? 0 : done/total` — the no-divide-by-zero rule.
    public var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    /// Fraction clamped to 0…1 for drawing (`Circle().trim`).
    public var trimFraction: Double {
        min(max(fraction, 0), 1)
    }

    /// Sweep angle in degrees from 12 o'clock, clockwise.
    public var sweepDegrees: Double {
        trimFraction * 360
    }

    /// Center overlay text — `"\(done)/\(total)"` (13/740).
    public var label: String {
        "\(done)/\(total)"
    }
}
