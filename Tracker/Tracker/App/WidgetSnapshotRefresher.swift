// WidgetSnapshotRefresher.swift — the app-side widget data writer. On boot
// and on every entry/tracker-shaped StoreChange it rebuilds the lightweight
// WidgetSnapshot (TodayDerivation input, recent window) and writes it to
// the App Group container, then asks WidgetKit to reload. Without the App Group
// entitlement the write is a silent no-op and the widget keeps showing
// placeholder content. Runs only on normal launches (no --uitest-* boot
// touches WidgetCenter; seeded stores are in-memory test data
// anyway).

import Foundation
import TrackerSnapshot
import TrackerStore
import TrackerViewState
import WidgetKit

final class WidgetSnapshotRefresher: Sendable {
    private let store: TrackerStore
    private let clock: any DateProviding
    private let dataStore: AppGroupWidgetDataStore

    init(store: TrackerStore, clock: any DateProviding,
         dataStore: AppGroupWidgetDataStore = AppGroupWidgetDataStore()) {
        self.store = store
        self.clock = clock
        self.dataStore = dataStore
    }

    /// Boot write + change-feed loop (subscribe before the first write so
    /// no change falls between — the pattern).
    func run() async {
        let changes = store.changes()
        await writeOnce()
        for await change in changes {
            guard !Task.isCancelled else { return }
            switch change {
            case .trackersChanged, .entriesChanged, .dataWiped,
                 .duplicatesRepaired:
                await writeOnce()
            case .eventsChanged, .tagsChanged, .profileChanged, .pinsChanged:
                continue   // nothing the widget renders
            }
        }
    }

    func writeOnce() async {
        guard let domain = try? await store.snapshot() else { return }
        let snapshot = WidgetSnapshotBuilder.snapshot(from: domain,
                                                      today: clock.today())
        guard dataStore.write(snapshot) else { return }   // no container — no-op
        WidgetCenter.shared.reloadAllTimelines()
    }
}
