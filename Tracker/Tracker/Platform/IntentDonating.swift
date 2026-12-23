// IntentDonating.swift — the intent-donation seam. Donation happens ONLY
// after a successful MANUAL log (health/widget/siri-sourced entries never
// donate — auto-filled data is not a user habit, and a Siri-run intent is
// donated by the system itself). The live donator feeds IntentDonationManager
// so Siri/Shortcuts can predict the matching LogEntryIntent; the fake records
// donations for IntentDonationTests and keeps UI-test launches free of system
// side effects.

import AppIntents
import Foundation
import TrackerDomain
import TrackerStore

/// One recorded donation — what the seam receives at the choke point.
struct LoggedIntentDonation: Equatable, Sendable {
    let trackerID: UUID
    let trackerName: String
    let value: EntryValue
}

protocol IntentDonating: Sendable {
    /// Fire-and-forget: called after a successful manual-log upsert.
    func donateManualLog(_ donation: LoggedIntentDonation)
}

// MARK: - Live (IntentDonationManager)

/// Donates the matching LogEntryIntent for prediction. Numeric values only —
/// LogEntryIntent's value parameter is a Double, so note-kind logs (text)
/// have no intent shape to donate and are skipped.
struct LiveIntentDonator: IntentDonating {
    func donateManualLog(_ donation: LoggedIntentDonation) {
        guard let number = donation.value.numberValue else { return }
        Task {
            let intent = LogEntryIntent()
            intent.tracker = TrackerEntity(id: donation.trackerID,
                                           name: donation.trackerName)
            intent.value = number
            _ = try? await IntentDonationManager.shared.donate(intent: intent)
        }
    }
}

// MARK: - Fake (tests / --uitest-* launches)

final class FakeIntentDonator: IntentDonating, @unchecked Sendable {
    private let lock = NSLock()
    private var _donations: [LoggedIntentDonation] = []

    var donations: [LoggedIntentDonation] {
        lock.lock(); defer { lock.unlock() }
        return _donations
    }

    func donateManualLog(_ donation: LoggedIntentDonation) {
        lock.lock()
        _donations.append(donation)
        lock.unlock()
    }
}

// MARK: - The manual-log choke point

/// Every user-driven entry write goes through here (TodayViewModel.saveLog,
/// TrackersViewModel.saveEntry, LogEntryIntent.perform): upsert via the
/// store, then donate iff the source is `.manual` AND the upsert succeeded
/// (a thrown validation error must never donate a phantom habit).
enum EntryLogging {
    static func upsert(_ upsert: EntryUpsert, trackerName: String,
                       store: any TrackerStoring,
                       donations: any IntentDonating) async throws {
        try await store.upsertEntry(upsert)
        guard upsert.source == .manual else { return }
        donations.donateManualLog(LoggedIntentDonation(
            trackerID: upsert.trackerID,
            trackerName: trackerName,
            value: upsert.value
        ))
    }
}
