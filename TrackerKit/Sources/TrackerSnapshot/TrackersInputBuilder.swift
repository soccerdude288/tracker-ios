// TrackersInputBuilder.swift — DomainSnapshot → TrackersListDerivation
// input. Same role/placement rationale as TodayInputBuilder: the pure
// derivation in TrackerViewState takes value data only; this store-bridge
// adapter maps the snapshot onto it, shared by the app's TrackersViewModel
// and the package tests so the mapping can never drift.

import TrackerStore
import TrackerViewState

public enum TrackersInputBuilder {
    /// One TrackerListItemData per tracker — ARCHIVED INCLUDED (the
    /// derivation owns the exclusion), store order preserved (createdAt,
    /// uuidString — declaration order for seeded fixtures).
    ///
    /// - `axKey`: the stable itemId — prototype string id for mock trackers
    ///   (SeedID reverse map), the UUID string otherwise.
    /// - `userLogged` mirrors TodayInputBuilder (source ≠ `.health`); the
    ///   list derivation itself ignores it (full-series sparkline/latest).
    public static func trackers(from snapshot: DomainSnapshot) -> [TrackerListItemData] {
        snapshot.trackers.map { stored in
            TrackerListItemData(
                id: stored.id,
                spec: stored.spec,
                axKey: SeedID.demoID(of: stored.id) ?? stored.id.uuidString,
                isArchived: stored.isArchived,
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
