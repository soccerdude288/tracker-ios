// LogEntryIntent.swift — the Siri/Shortcuts log intent ("Log my mood").
// AppIntents at the iOS 17 floor: the intent runs IN the app's process (the
// system launches the app in the background when needed, so the normal
// composition root exists), upserts through the SAME TrackerStore API every
// screen uses with `source: .siri`, and never donates itself — system-run
// intents are recorded by the system; only MANUAL logs donate (the
// IntentDonating seam at the EntryLogging choke point).

import AppIntents
import Foundation
import TrackerDomain
import TrackerStore

// MARK: - Tracker entity (the intent's tracker parameter)

/// A loggable tracker for the Siri/Shortcuts picker. Identity is the store
/// UUID; the name is its display representation.
struct TrackerEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tracker"
    static let defaultQuery = TrackerEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct TrackerEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [TrackerEntity] {
        let loggable = try await Self.loggableTrackers()
        return identifiers.compactMap { id in
            loggable.first { $0.id == id }
        }
    }

    /// The Shortcuts picker list: active, Siri-loggable trackers (health
    /// rows auto-fill and note kinds need free text — neither fits the
    /// numeric value parameter).
    func suggestedEntities() async throws -> [TrackerEntity] {
        try await Self.loggableTrackers()
    }

    static func loggableTrackers() async throws -> [TrackerEntity] {
        guard let context = await IntentContext.resolve() else { return [] }
        let snapshot = try await context.store.snapshot()
        return snapshot.activeTrackers
            .filter { !$0.spec.health && $0.spec.kind != .note }
            .map { TrackerEntity(id: $0.id, name: $0.spec.name) }
    }
}

// MARK: - The composition-root bridge

/// The Sendable slice of AppDependencies an intent needs (the store actor +
/// the injected clock's today). Resolved on the MainActor because
/// AppDependencies is MainActor-bound and non-Sendable.
struct IntentContext: Sendable {
    let store: TrackerStore
    let today: DayKey

    @MainActor static func resolve() -> IntentContext? {
        guard let deps = AppDependencies.current else { return nil }
        return IntentContext(store: deps.store, today: deps.clock.today())
    }
}

// MARK: - The intent

struct LogEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Tracker"
    static let description = IntentDescription(
        "Logs today's value for one of your trackers.")

    @Parameter(title: "Tracker")
    var tracker: TrackerEntity

    @Parameter(title: "Value")
    var value: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$value) for \(\.$tracker)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let context = await IntentContext.resolve() else {
            return .result(dialog: "Open Tracker once to finish setting up, then try again.")
        }
        let snapshot = try await context.store.snapshot()
        guard let stored = snapshot.activeTrackers.first(where: { $0.id == tracker.id })
        else {
            return .result(dialog: "That tracker isn't available any more.")
        }
        let spec = stored.spec
        guard !spec.health else {
            return .result(dialog: "\(spec.name) is synced from Health automatically.")
        }
        guard spec.kind != .note else {
            return .result(dialog: "Open Tracker to write a note for \(spec.name).")
        }
        do {
            // The upsert (one entry per tracker/day; relog overwrites),
            // validated by the store exactly like a manual log would be.
            try await context.store.upsertEntry(EntryUpsert(
                trackerID: stored.id,
                day: context.today,
                value: .number(value),
                source: .siri
            ))
        } catch {
            return .result(dialog: "\(jsNumberString(value)) doesn't fit \(spec.name) — check the tracker's range and try again.")
        }
        return .result(dialog: "Logged \(jsNumberString(value)) for \(spec.name).")
    }
}
