// TrackerKindLabel.swift — `TypeChip`. 12.5/600 ink-3 text;
// string map (incl. the {min}–{max} port fix) lives in
// TrackerViewState.KindChip and is unit-tested there.

import SwiftUI
import TrackerDomain
import TrackerViewState

struct TrackerKindLabel: View {
    let spec: TrackerSpec
    var axid: String?

    var body: some View {
        Text(KindChip.label(for: spec))
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(DS.ink3)
            .axid(axid)
    }
}
