// TrackerWidgetsBundle.swift — the widget extension entry point. One
// widget, three families: Home medium (today's check-ins with completion +
// deep-link rows), Lock circular (completion ring) and Lock inline ("3 left
// to log").
//
// Data path: the extension CANNOT read the app's SwiftData store until the
// App Group entitlement lands on both targets. It reads the snapshot JSON
// the app writes to the shared container through the WidgetDataProviding
// seam; no container ⇒ placeholder content. All derivation is the
// package-tested WidgetTimelineDerivation over TodayDerivation — no logic
// lives in this target.

import SwiftUI
import WidgetKit

@main
struct TrackerWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TrackerTodayWidget()
    }
}
