// ReminderReconciliationTests.swift — the SOLE gate: the fake-driven
// reconciliation suite. Everything here drives the protocol fake — no live
// UNUserNotificationCenter, no XCUITest interruption monitors (interruption
// monitors exist only in XCUITest, and simctl privacy has no notifications
// service to pre-grant).
//
// Harness = the production wiring minus the composition root's persistent
// container: an in-memory TrackerStore + SettingsStore on an isolated
// UserDefaults suite + FrozenDateProvider + FakeNotificationScheduler,
// assembled into the SAME ReminderReconciler AppDependencies spawns.

import Foundation
import Testing
import TrackerDomain
import TrackerSnapshot
import TrackerStore
import TrackerViewState
@testable import Tracker

private let fixedToday = DayKey(year: 2026, month: 6, day: 9)   // demo TODAY

private struct Harness {
    let store: TrackerStore
    let settings: SettingsStore
    let fake: FakeNotificationScheduler
    let reconciler: ReminderReconciler

    init(authorization: FakeNotificationScheduler.Authorization = .notDetermined,
         grantsAuthorization: Bool = true) throws {
        let clock = FrozenDateProvider(day: fixedToday, calendar: .current)
        store = TrackerStore(
            container: try TrackerStoreFactory.inMemoryContainer(),
            today: { fixedToday }
        )
        // Isolated suite: SettingsStore registers its defaults there
        // (remindersEnabled true), and nothing leaks across tests.
        settings = SettingsStore(
            defaults: UserDefaults(suiteName: "m21-\(UUID().uuidString)")!)
        fake = FakeNotificationScheduler(
            authorization: authorization,
            grantsAuthorization: grantsAuthorization)
        reconciler = ReminderReconciler(store: store, settings: settings,
                                        scheduler: fake, clock: clock)
    }

    func seedMock() async throws {
        try await StoreSeeder.seed(.mock, into: store, today: fixedToday,
                                   calendar: .current)
    }

    /// The mock impatience tracker's store UUID (reminder on, 21:00, daily).
    var impatID: UUID { StoreSeeder.mockTrackerIDs["impat"]! }
    var prodID: UUID { StoreSeeder.mockTrackerIDs["prod"]! }

    func updateImpatReminder(_ reminder: Reminder?) async throws {
        let snapshot = try await store.snapshot()
        var spec = snapshot.trackers.first { $0.id == impatID }!.spec
        spec.reminder = reminder
        try await store.updateTracker(id: impatID, spec: spec)
    }
}

private func dailyDraft(name: String = "Focus",
                        cadence: Cadence = .daily,
                        reminder: Reminder? = Reminder(on: true, time: "21:00"))
    -> TrackerSpec {
    TrackerSpec(id: "draft", name: name, emoji: "🎯", kind: .scale,
                cadence: cadence, min: 0, max: 5, reminder: reminder)
}

@Suite struct ReminderReconciliationTests {

    /// Exit shape 1: create with the form default (reminder ON, 21:00) →
    /// one daily trigger at 21:00 under the stable "reminder.<id>" id.
    @Test func createWithDefaultReminder_schedulesDaily2100() async throws {
        let h = try Harness()
        let id = try await h.store.createTracker(dailyDraft())
        await h.reconciler.reconcile()

        let pending = await h.fake.pending
        #expect(pending.count == 1)
        #expect(pending.first?.id == "reminder.\(id.uuidString)")
        #expect(pending.first?.hour == 21)
        #expect(pending.first?.minute == 0)
        #expect(pending.first?.weekday == nil)               // repeats daily
    }

    /// Exit shape 2: morning cadence with its default → 08:00.
    @Test func morningCadenceDefault_schedulesAt0800() async throws {
        let h = try Harness()
        _ = try await h.store.createTracker(dailyDraft(
            cadence: .morning,
            reminder: Reminder(on: true,
                               time: Cadence.morning.defaultReminderTime)))
        await h.reconciler.reconcile()

        let pending = await h.fake.pending
        #expect(pending.first?.hour == 8)
        #expect(pending.first?.minute == 0)
        #expect(pending.first?.weekday == nil)
    }

    /// Mock seed → exactly impat (daily 21:00) and prod (weekly Sunday
    /// 18:00) get triggers; sleep is health-bound, the rest have no
    /// reminder. Badge = pending + overdue = To log 4 + Needs attention 1,
    /// cross-checked against TodayDerivation over the same snapshot.
    @Test func mockSeed_schedulesImpatAndProd_badgeIsPendingPlusOverdue()
        async throws {
        let h = try Harness()
        try await h.seedMock()
        await h.reconciler.reconcile()

        let pending = await h.fake.pending
        #expect(Set(pending.map(\.id)) == [
            "reminder.\(h.impatID.uuidString)",
            "reminder.\(h.prodID.uuidString)",
        ])
        let impat = pending.first { $0.trackerID == h.impatID.uuidString }
        #expect(impat?.hour == 21 && impat?.minute == 0 && impat?.weekday == nil)
        let prod = pending.first { $0.trackerID == h.prodID.uuidString }
        #expect(prod?.hour == 18 && prod?.minute == 0)
        #expect(prod?.weekday == 0)            // fires on the tracker weekday

        // Badge weld: fake's last badge == the Today screen's counts.
        let snapshot = try await h.store.snapshot()
        let today = TodayDerivation.derive(
            trackers: TodayInputBuilder.trackers(from: snapshot),
            today: fixedToday, hour: 14)
        #expect(today.toLog.count == 4)
        #expect(today.needsAttention.count == 1)
        #expect(await h.fake.badgeLog.last ==
                today.toLog.count + today.needsAttention.count)   // 5
    }

    /// Work-order flow: toggle impat's reminder OFF via store update →
    /// removal; back ON → the fake records the add and reschedules.
    @Test func toggleReminderOffThenOn_removesThenAdds() async throws {
        let h = try Harness()
        try await h.seedMock()
        await h.reconciler.reconcile()
        let impatReminderID = "reminder.\(h.impatID.uuidString)"

        try await h.updateImpatReminder(Reminder(on: false, time: "21:00"))
        await h.reconciler.reconcile()
        #expect(await h.fake.removalLog.contains(impatReminderID))
        let pendingAfterOff = await h.fake.pending
        #expect(!pendingAfterOff.contains { $0.id == impatReminderID })

        let addsBefore = await h.fake.addLog.count
        try await h.updateImpatReminder(Reminder(on: true, time: "21:00"))
        await h.reconciler.reconcile()
        let addLog = await h.fake.addLog
        #expect(addLog.count == addsBefore + 1)              // the add intent
        #expect(addLog.last?.id == impatReminderID)
        #expect(await h.fake.pending.contains { $0.id == impatReminderID })
    }

    /// Time change = remove + add of the same id; the other scheduled
    /// request is untouched (minimal diff); idempotent re-reconcile is free.
    @Test func timeChange_isRemovePlusAdd_minimal() async throws {
        let h = try Harness()
        try await h.seedMock()
        await h.reconciler.reconcile()
        let removalsBefore = await h.fake.removalLog.count
        let addsBefore = await h.fake.addLog.count

        try await h.updateImpatReminder(Reminder(on: true, time: "20:30"))
        await h.reconciler.reconcile()

        let impatReminderID = "reminder.\(h.impatID.uuidString)"
        let removalLog = await h.fake.removalLog
        let addLog = await h.fake.addLog
        #expect(removalLog.count == removalsBefore + 1)      // ONLY impat
        #expect(removalLog.last == impatReminderID)
        #expect(addLog.count == addsBefore + 1)
        #expect(addLog.last?.id == impatReminderID)
        #expect(addLog.last?.hour == 20 && addLog.last?.minute == 30)
        #expect(await h.fake.pending.count == 2)             // prod untouched

        // Nothing changed ⇒ a further reconcile performs zero operations.
        await h.reconciler.reconcile()
        #expect(await h.fake.removalLog.count == removalsBefore + 1)
        #expect(await h.fake.addLog.count == addsBefore + 1)
    }

    /// Exit shape 3: archive → trigger removed (delete behaves the same —
    /// both vanish from the desired set).
    @Test func archiveAndDelete_removeReminders() async throws {
        let h = try Harness()
        try await h.seedMock()
        await h.reconciler.reconcile()

        try await h.store.archive(.tracker(h.impatID))
        await h.reconciler.reconcile()
        let pendingAfterArchive = await h.fake.pending
        #expect(!pendingAfterArchive.contains {
            $0.trackerID == h.impatID.uuidString })

        try await h.store.delete(.tracker(h.prodID))
        await h.reconciler.reconcile()
        #expect(await h.fake.pending.isEmpty)
    }

    /// Exit shape 4: master Reminders toggle off → ALL removed (and back on
    /// → rescheduled).
    @Test func masterToggleOff_removesAll() async throws {
        let h = try Harness()
        try await h.seedMock()
        await h.reconciler.reconcile()
        #expect(await h.fake.pending.count == 2)

        h.settings.remindersEnabled = false
        await h.reconciler.reconcile()
        #expect(await h.fake.pending.isEmpty)

        h.settings.remindersEnabled = true
        await h.reconciler.reconcile()
        #expect(await h.fake.pending.count == 2)
    }

    /// Authorization is requested exactly once — on the first non-empty
    /// add (first enable), never again while granted.
    @Test func authorization_requestedOnFirstEnableOnly() async throws {
        let h = try Harness()
        await h.reconciler.reconcile()                       // empty store
        #expect(await h.fake.authorizationRequestCount == 0) // nothing to add

        try await h.seedMock()
        await h.reconciler.reconcile()
        #expect(await h.fake.authorizationRequestCount == 1)
        #expect(await h.fake.authorization == .granted)

        try await h.updateImpatReminder(Reminder(on: true, time: "20:00"))
        await h.reconciler.reconcile()
        #expect(await h.fake.authorizationRequestCount == 1) // still once
    }

    /// Permission denied: the planner still computes and the reconciler
    /// still hands the plan over (intent recorded); the scheduler degrades
    /// silently — nothing pending, badge intents recorded, no crash.
    @Test func permissionDenied_planComputed_executorNoOps() async throws {
        let h = try Harness(authorization: .denied)
        try await h.seedMock()
        await h.reconciler.reconcile()

        #expect(await h.fake.pending.isEmpty)                // silent no-op
        let addLog = await h.fake.addLog
        #expect(addLog.count == 2)                           // intent recorded
        #expect(Set(addLog.map(\.trackerID)) ==
                [h.impatID.uuidString, h.prodID.uuidString])
        #expect(await h.fake.badgeLog.last == 5)             // intent recorded

        // Re-reconcile while denied: desired never lands in pending, so the
        // same adds are re-attempted — still no crash, still nothing pending.
        await h.reconciler.reconcile()
        #expect(await h.fake.pending.isEmpty)
    }

    /// The observer task reacts to the store change feed end-to-end:
    /// run() → create a tracker → the fake receives the schedule without
    /// any manual reconcile call.
    @Test func changeFeed_drivesReconciliation() async throws {
        let h = try Harness()
        let runner = Task { await h.reconciler.run() }
        defer { runner.cancel() }

        let id = try await h.store.createTracker(dailyDraft())
        let deadline = Date().addingTimeInterval(10)
        var scheduled = false
        while Date() < deadline {
            if await h.fake.pending.contains(
                where: { $0.trackerID == id.uuidString }) {
                scheduled = true
                break
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        #expect(scheduled, "change feed never drove a reconcile")
    }

    /// Contract: ANY --uitest-* argument flags the launch as a UI test —
    /// AppDependencies then selects the fake scheduler (the live center is
    /// never touched under UI tests).
    @Test func uitestArguments_selectTheFakeScheduler() {
        #expect(LaunchOverrides.parse(["--uitest-seed=mock"]).isUITest)
        #expect(LaunchOverrides.parse(["--uitest-disable-animations"]).isUITest)
        #expect(LaunchOverrides.parse(["--uitest-today=2026-06-09"]).isUITest)
        #expect(!LaunchOverrides.parse(["/path/Tracker"]).isUITest)
    }
}
