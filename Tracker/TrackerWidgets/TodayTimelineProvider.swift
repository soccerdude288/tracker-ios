// TodayTimelineProvider.swift — the timeline over the shared-container
// snapshot. One entry for "now" plus a midnight rollover entry (the ring
// resets when the local day changes); intra-day freshness comes from the
// app calling WidgetCenter.reloadAllTimelines() on every relevant store
// change. Reading is the WidgetDataProviding seam — placeholder content
// whenever there is no App Group container (entitlement is not set up) or
// nothing has been written yet.

import Foundation
import TrackerDomain
import TrackerSnapshot
import TrackerViewState
import WidgetKit

struct TodayWidgetEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

struct TodayTimelineProvider: TimelineProvider {
    let dataStore: any WidgetDataProviding

    init(dataStore: any WidgetDataProviding = AppGroupWidgetDataStore()) {
        self.dataStore = dataStore
    }

    func entry(at date: Date) -> TodayWidgetEntry {
        let calendar = Calendar.current
        // A stale snapshot (written yesterday) still derives correctly:
        // TodayDerivation counts entries ON the injected today, so all of
        // today's check-ins read as unlogged — exactly right at 00:01.
        let content = WidgetTimelineDerivation.content(
            from: dataStore.load(),
            today: DayKey(date, calendar: calendar),
            hour: calendar.component(.hour, from: date)
        )
        return TodayWidgetEntry(date: date, content: content)
    }

    func placeholder(in context: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: Date(),
                         content: WidgetTimelineDerivation.placeholder())
    }

    func getSnapshot(in context: Context,
                     completion: @escaping (TodayWidgetEntry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<TodayWidgetEntry>) -> Void) {
        let now = Date()
        var entries = [entry(at: now)]
        let calendar = Calendar.current
        if let nextMidnight = calendar.nextDate(
            after: now, matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime) {
            entries.append(entry(at: nextMidnight))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}
