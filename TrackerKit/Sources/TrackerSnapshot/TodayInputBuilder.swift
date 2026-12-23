// TodayInputBuilder.swift — DomainSnapshot → TodayDerivation input. Lives in
// TrackerSnapshot (the store-bridge layer) because TrackerViewState must
// stay store-free: the pure derivation takes value data; this adapter maps
// the store's snapshot onto it. Shared by the app's TodayViewModel and the
// package tests so the mapping can never drift.

import TrackerStore
import TrackerViewState

public enum TodayInputBuilder {
    /// One TodayTrackerData per ACTIVE tracker, store order preserved
    /// (createdAt, uuidString — declaration order for seeded fixtures).
    ///
    /// - `axKey`: the stable itemId — the prototype string id for mock
    ///   trackers (SeedID reverse map), the UUID string otherwise.
    /// - `userLogged`: entry source ≠ `.health` — auto-filled rows (HealthKit
    ///   write-through, pre-filled fixture rows) never satisfy a check-in
    ///   (TodayDerivation header).
    public static func trackers(from snapshot: DomainSnapshot) -> [TodayTrackerData] {
        snapshot.activeTrackers.map { stored in
            TodayTrackerData(
                id: stored.id,
                spec: stored.spec,
                axKey: SeedID.demoID(of: stored.id) ?? stored.id.uuidString,
                entries: (snapshot.entries[stored.id] ?? []).map { entry in
                    TodayEntryData(
                        day: entry.day,
                        value: entry.value,
                        userLogged: entry.source != .health
                    )
                }
            )
        }
    }
}
