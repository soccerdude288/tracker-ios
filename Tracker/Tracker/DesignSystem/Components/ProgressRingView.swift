// ProgressRingView.swift — 5 pt stroke; track = hairline;
// progress = teal, round cap, starts at 12 o'clock, animated 0.5 s; center
// text "done/total" 13/740. Math lives in RingModel (TrackerKit).

import SwiftUI
import TrackerFixtures
import TrackerViewState

struct ProgressRing: View {
    let done: Int
    let total: Int
    var size: Double = DesignTokens.Metrics.ringSize
    /// The only ring in the app is Today's.
    var axid: String? = AXID.todayRing

    var body: some View {
        let model = RingModel(done: done, total: total)
        ZStack {
            Circle()
                .stroke(DS.hairline, lineWidth: DesignTokens.Metrics.ringStrokeWidth)
            Circle()
                .trim(from: 0, to: model.trimFraction)
                .stroke(DS.teal, style: StrokeStyle(
                    lineWidth: DesignTokens.Metrics.ringStrokeWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))   // start at 12 o'clock
                .animation(.easeOut(duration: DesignTokens.Metrics.ringAnimationDuration),
                           value: model.trimFraction)
            Text(model.label)
                .dsStyle(DesignTokens.Typography.ringLabel)
        }
        .padding(DesignTokens.Metrics.ringStrokeWidth / 2)
        .frame(width: size, height: size)
        // One deterministic accessibility element (type Other): UI tests
        // query it by id and read "0/4" via .value.
        .accessibilityElement(children: .ignore)
        .axid(axid)
        .accessibilityLabel("\(done) of \(total) logged")
        .accessibilityValue(model.label)
    }
}
