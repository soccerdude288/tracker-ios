// SwiftDataHostSmokeTests.swift — proves the Tier-0 assumption: the REAL
// @Model schema saves and fetches with an in-memory ModelConfiguration on
// the macOS host via plain `swift test` — no simulator. If this ever
// breaks, the whole fast-loop store-testing strategy needs revisiting.

import Foundation
import SwiftData
import Testing
import TrackerDomain
@testable import TrackerStore

@Test func swiftData_inMemoryRoundTrip_onHost() throws {
    let container = try TrackerStoreFactory.inMemoryContainer()
    let context = ModelContext(container)

    let trackerID = UUID()
    let tracker = TrackerModel(
        id: trackerID, name: "Spine", emoji: "🦴",
        kindRaw: "scale", cadenceRaw: "daily", minBound: 0, maxBound: 5
    )
    context.insert(tracker)
    let entry = EntryModel(
        trackerID: trackerID,
        dayKey: DayKey(year: 2026, month: 6, day: 9).storageKey,
        valueKindRaw: "number",
        valueNumeric: 3
    )
    entry.tracker = tracker
    context.insert(entry)
    try context.save()

    let trackers = try context.fetch(FetchDescriptor<TrackerModel>())
    #expect(trackers.count == 1)
    #expect(trackers.first?.name == "Spine")
    #expect(trackers.first?.entries?.count == 1)

    // Raw-column predicate (the only query style the store uses — iOS 17
    // #Predicate can't filter enum-typed properties).
    let key = 2026_06_09
    let entries = try context.fetch(
        FetchDescriptor<EntryModel>(
            predicate: #Predicate { $0.trackerID == trackerID && $0.dayKey == key }
        )
    )
    #expect(entries.count == 1)
    #expect(entries.first?.valueNumeric == 3)
}
