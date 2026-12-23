// SettingsInputBuilder.swift — DomainSnapshot → Settings-surface inputs.
// Same shape as the other input builders: maps store value snapshots onto
// the pure SettingsDerivation input. Stable axKeys (demo string id for
// seeded items, UUID otherwise).

import Foundation
import TrackerStore
import TrackerViewState

public enum SettingsInputBuilder {

    /// Every tracker as an archived-page input row (derivation owns the
    /// archived-only filter), store order preserved.
    public static func trackerItems(
        from snapshot: DomainSnapshot
    ) -> [SettingsDerivation.ArchivedItemData] {
        snapshot.trackers.map { stored in
            SettingsDerivation.ArchivedItemData(
                id: stored.id,
                axKey: SeedID.demoID(of: stored.id) ?? stored.id.uuidString,
                name: stored.spec.name,
                emoji: stored.spec.emoji,
                isArchived: stored.isArchived
            )
        }
    }

    /// Every event as an archived-page input row.
    public static func eventItems(
        from snapshot: DomainSnapshot
    ) -> [SettingsDerivation.ArchivedItemData] {
        snapshot.events.map { event in
            SettingsDerivation.ArchivedItemData(
                id: event.id,
                axKey: SeedID.demoID(of: event.id) ?? event.id.uuidString,
                name: event.title,
                emoji: event.emoji,
                isArchived: event.isArchived
            )
        }
    }

    /// Live counts for the export shell: (entry rows, event rows).
    public static func exportCounts(from snapshot: DomainSnapshot) -> (entries: Int, events: Int) {
        (snapshot.entries.values.reduce(0) { $0 + $1.count },
         snapshot.events.count)
    }
}
