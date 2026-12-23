// WidgetSnapshotStore.swift — the widget data seam + App Group JSON store
// (with a graceful fallback when there is no group container).
//
// Until the App Group entitlement lands, the widget extension CANNOT read
// the app's SwiftData store. Instead the app writes a lightweight snapshot
// JSON (WidgetSnapshot — the TodayDerivation input, entries trimmed to the
// recent window) to the shared container on every store change, and the
// extension reads it through the WidgetDataProviding seam. No container (no
// entitlement) ⇒ load returns nil (the widget shows placeholder content)
// and write is a silent no-op — never a throw, never a crash. Lives in
// TrackerSnapshot because the builder maps DomainSnapshot (TrackerStore)
// onto TrackerViewState input — the bridge layer's job.

import Foundation
import TrackerDomain
import TrackerStore
import TrackerViewState

// MARK: - Seam

/// What the widget timeline provider reads. The live implementation is
/// AppGroupWidgetDataStore; tests inject fixed snapshots.
public protocol WidgetDataProviding: Sendable {
    func load() -> WidgetSnapshot?
}

// MARK: - Codec (deterministic JSON)

public enum WidgetSnapshotCodec {
    /// Sorted keys — byte-stable across writes of equal content.
    public static func encode(_ snapshot: WidgetSnapshot) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(snapshot)
    }

    /// Nil for undecodable bytes or a version this reader does not speak —
    /// the widget degrades to placeholder, never crashes on a payload from
    /// a newer app.
    public static func decode(_ data: Data) -> WidgetSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self,
                                                       from: data),
              snapshot.version == WidgetSnapshot.currentVersion
        else { return nil }
        return snapshot
    }
}

// MARK: - App Group file store

/// Reads/writes `widget-snapshot.json` in the App Group container.
/// `containerURL` is nil without the entitlement (real device pre-grant) —
/// every operation then degrades gracefully. NOTE: the simulator resolves
/// group containers permissively even unentitled, so sim runs may
/// read/write for real; that is harmless and is exactly what the
/// widget-gallery smoke uses once the capability is added.
public struct AppGroupWidgetDataStore: WidgetDataProviding {
    public static let fileName = "widget-snapshot.json"

    public let containerURL: URL?

    /// Resolves the shared container if available (the default seam).
    public init(
        groupID: String = TrackerStoreFactory.appGroupID,
        resolveGroupURL: (String) -> URL? = { id in
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        }
    ) {
        self.containerURL = resolveGroupURL(groupID)
    }

    /// Direct-injection initializer (tests use a temp dir).
    public init(containerURL: URL?) {
        self.containerURL = containerURL
    }

    public var fileURL: URL? {
        containerURL?.appendingPathComponent(Self.fileName)
    }

    public func load() -> WidgetSnapshot? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL)
        else { return nil }
        return WidgetSnapshotCodec.decode(data)
    }

    /// Atomic write; false (silently) when there is no container or the
    /// write fails — the degraded no-entitlement path.
    @discardableResult
    public func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let fileURL, let data = WidgetSnapshotCodec.encode(snapshot)
        else { return false }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Builder (DomainSnapshot → WidgetSnapshot)

public enum WidgetSnapshotBuilder {
    /// Entry window kept per tracker: today back through 8 days prior.
    /// Covers everything the widget derivation can need — today's entries
    /// (ring/logged), the current week back to any weeklyWeekday (≤ 7
    /// days), and the latest health value for fresh syncs — while keeping
    /// the JSON a few KB.
    public static let recentDaysKept = 9

    /// Maps the store snapshot through the SAME TodayInputBuilder the
    /// Today tab uses (axKeys, userLogged semantics included), trimmed to
    /// the recent window.
    public static func snapshot(from domain: DomainSnapshot,
                                today: DayKey) -> WidgetSnapshot {
        let cutoff = TodayDerivation.addDays(today, -(recentDaysKept - 1))
        let trackers = TodayInputBuilder.trackers(from: domain).map { tracker in
            var trimmed = tracker
            trimmed.entries = tracker.entries.filter { $0.day >= cutoff }
            return trimmed
        }
        return WidgetSnapshot(day: today, trackers: trackers)
    }
}
