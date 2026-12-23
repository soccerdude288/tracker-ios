// PinPersistenceTests.swift — the "pin → relaunch → present" proof. The
// launch-arg contract forces an IN-MEMORY store under any --uitest-seed, so
// a UI-test relaunch can never observe persisted data; the persistence claim
// is therefore proven HERE with the probe-(b) pattern: a persistent
// ModelContainer on a temp file, pin saved through store A, a SECOND
// container/store on the same file reads it back, and the Insights
// derivation renders the pinned card from the reopened store.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore

@Suite struct PinPersistenceTests {

    @Test func pin_persistsAcrossContainers_andRendersPinnedCard() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m19-pin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storeURL = dir.appendingPathComponent("Pins.store")

        let today = DayKey(year: 2026, month: 6, day: 9)
        let eventDay = DayKey(year: 2026, month: 6, day: 2)
        // 14 logged days straddling the event: May 27 – Jun 1 fall in the
        // before window (6 ≥ 5 samples), Jun 2 – Jun 9 in the after window
        // (8 ≥ 5) — eventImpact computes at any W ≥ 14.
        let loggedDays = (27...31).map { DayKey(year: 2026, month: 5, day: $0) }
            + (1...9).map { DayKey(year: 2026, month: 6, day: $0) }

        // ── store A: seed + pin (the "before relaunch" session) ──
        let containerA = try TrackerStoreFactory.persistentContainer(url: storeURL)
        let storeA = TrackerStore(container: containerA, today: { today })
        let trackerID = try await storeA.createTracker(
            TrackerSpec(id: "focus", name: "Focus", emoji: "🎯", kind: .scale,
                        cadence: .daily, min: 0, max: 5))
        for (i, day) in loggedDays.enumerated() {
            try await storeA.upsertEntry(EntryUpsert(
                trackerID: trackerID, day: day,
                value: .number(day < eventDay ? 1 : 4),
                source: i % 2 == 0 ? .manual : .widget))
        }
        let event = StoredEvent(title: "Started journaling", emoji: "📓",
                                day: eventDay)
        try await storeA.saveEvent(event)
        let pin = PinnedLink(mode: .event, eventID: event.id,
                             trackerAID: trackerID,
                             windowDays: 42, lagDays: 0)
        try await storeA.savePin(pin)

        // ── store B: a SECOND container over the SAME file ──
        let containerB = try TrackerStoreFactory.persistentContainer(url: storeURL)
        let storeB = TrackerStore(container: containerB, today: { today })
        let snapshot = try await storeB.snapshot()

        // pin present with its parameters intact
        #expect(snapshot.pins.count == 1)
        let restored = try #require(snapshot.pins.first)
        #expect(restored.id == pin.id)
        #expect(restored.mode == .event)
        #expect(restored.eventID == event.id)
        #expect(restored.trackerAID == trackerID)
        #expect(restored.windowDays == 42)
        #expect(restored.lagDays == 0)

        // and the derivation renders it as a live Pinned-by-you card
        let input = InsightsInputBuilder.build(from: snapshot, today: today,
                                               calendar: testCalendar)
        #expect(input.pinned.count == 1)
        #expect(input.pinned.first?.pinID == pin.id)
        guard case .impact(let card) = input.pinned.first?.card else {
            Issue.record("expected an impact card")
            return
        }
        #expect(card.headline == "Focus rose after “Started journaling”")
        #expect(card.eventEmoji == "📓")
    }
}
