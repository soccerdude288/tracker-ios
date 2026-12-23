// SparklineModel.swift — pure path-point computation for the Sparkline
// primitive. The SwiftUI view in the app target draws exactly these
// points; all geometry is testable here.

/// One sparkline path point in view coordinates (origin top-left, y down —
/// same convention as the prototype's SVG).
public struct SparklinePoint: Sendable, Equatable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum SparklineModel {
    /// The prototype plots the last 22 *non-nil* points (`.filter(v !=
    /// nil).slice(-22)`).
    public static let window = 22

    /// Default canvas size (64×26, #5).
    public static let defaultWidth: Double = 64
    public static let defaultHeight: Double = 26

    /// Path points for a normalized series.
    ///
    /// - Parameter normalizedValues: the tracker series mapped through
    ///   `normVal` (0…1), nil for unlogged days / note entries. Nils are
    ///   dropped *before* the last-22 window is taken (nil-gap handling:
    ///   gaps never consume window slots, exactly like the prototype's
    ///   filter-then-slice).
    /// - Returns: `[]` when fewer than 2 non-nil values exist (the view
    ///   renders an empty fixed-size spacer); otherwise one point per
    ///   plotted value with `x = i/(n−1)·width`, `y = height − 3 −
    ///   v·(height − 6)`.
    public static func points(
        normalizedValues: [Double?],
        width: Double = defaultWidth,
        height: Double = defaultHeight
    ) -> [SparklinePoint] {
        let vals = normalizedValues.compactMap(\.self).suffix(window)
        guard vals.count >= 2 else { return [] }
        let n = vals.count
        return vals.enumerated().map { i, v in
            SparklinePoint(
                x: Double(i) / Double(n - 1) * width,
                y: height - 3 - v * (height - 6)
            )
        }
    }
}
