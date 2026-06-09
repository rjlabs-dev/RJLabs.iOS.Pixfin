import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import WatchUI

@MainActor
struct WatchAppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("logTapped: bumps today count optimistically, sends one log, tracks delivery")
    func logTappedBumpsAndSends() async {
        let sync = RecordingWatchSyncService()
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 2, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped) {
            $0.pendingLogs = 1
        }
        await store.receive(\.logDelivered, .delivered) {
            $0.lastDelivery = .delivered
        }

        await store.finish()
        #expect(sync.calls == [.sendLogWater])
        // Optimistic display: the phone's count (2) plus the un-reconciled tap.
        #expect(store.state.todayWaterCount == 3)
        // The watch-side delivery is tracked with its transport outcome.
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("delivered")]))
        ])
    }

    @Test("logDelivered queued: tracks the queued transport outcome")
    func queuedDeliveryTracksQueued() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = QueuingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped) {
            $0.pendingLogs = 1
        }
        await store.receive(\.logDelivered, .queued) {
            $0.lastDelivery = .queued
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("queued")]))
        ])
    }

    @Test("logTapped twice: each tap sends and the optimistic count stacks")
    func rapidLogsEachSend() async {
        let sync = RecordingWatchSyncService()
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The two taps spawn concurrent log effects whose `.logDelivered`
        // completions interleave non-deterministically, so assert the
        // resulting behaviour rather than the intermediate ordering.
        store.exhaustivity = .off

        await store.send(.logTapped)
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls == [.sendLogWater, .sendLogWater])
        // Both optimistic taps stacked; no snapshot arrived to reconcile them.
        #expect(store.state.todayWaterCount == 2)
        // Each delivery is tracked; both delivered (completion order isn't significant).
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("delivered")])),
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("delivered")])),
        ])
    }

    @Test("logTapped with no tank: no-op — nothing sent, no optimistic bump")
    func logTappedWithoutTankIsNoOp() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
        }

        // The phone drops a tankless log, so the wrist must neither send nor
        // optimistically count it: no state change, no call.
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls.isEmpty)
        #expect(store.state.todayWaterCount == 0)
    }

    @Test("logTapped with a completed tank: no-op — the phone would drop it")
    func logTappedWithCompletedTankIsNoOp() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(logs: 4, completed: true, at: 100)
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
        }

        // hasActiveTank is true here, but canLogWater is false — a completed
        // tank can't take a log, matching the phone's quick-add guard.
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls.isEmpty)
    }

    @Test("snapshotReceived (newer): adopts it and clears the optimistic delta")
    func newerSnapshotAdopted() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.snapshot(today: 2, at: 100),
                pendingLogs: 1
            )
        ) {
            WatchAppFeature()
        }

        let fresher = Self.snapshot(today: 3, at: 200)
        await store.send(.watchEvent(.snapshotReceived(fresher))) {
            $0.snapshot = fresher
            $0.pendingLogs = 0
        }
        // 3 from the phone, optimistic delta cleared.
        #expect(store.state.todayWaterCount == 3)
    }

    @Test("snapshotReceived (stale): ignored, no state change")
    func staleSnapshotIgnored() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 5, at: 200))
        ) {
            WatchAppFeature()
        }

        // Older `generatedAt` than the current snapshot → guarded out, no change.
        await store.send(.watchEvent(.snapshotReceived(Self.snapshot(today: 1, at: 100))))
    }

    // MARK: - Milestone haptics

    @Test("snapshotReceived: a growth-stage advance buzzes the stage haptic")
    func stageAdvanceBuzzesStageHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
        }

        let advanced = Self.tankSnapshot(logs: 4, at: 200)   // stage 0 → 1
        await store.send(.watchEvent(.snapshotReceived(advanced))) {
            $0.snapshot = advanced
        }
        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
    }

    @Test("snapshotReceived: tank completion buzzes the celebrate haptic")
    func completionBuzzesCelebrate() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 4, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
        }

        let completed = Self.tankSnapshot(logs: 4, completed: true, at: 200)
        await store.send(.watchEvent(.snapshotReceived(completed))) {
            $0.snapshot = completed
        }
        await store.finish()
        #expect(await haptics.calls == [.celebrate])
    }

    @Test("snapshotReceived: same stage, not completed → no haptic")
    func noStageChangeNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 4, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
        }

        let same = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(same))) {
            $0.snapshot = same
        }
        await store.finish()
        #expect(await haptics.calls == [])
    }

    @Test("snapshotReceived: first snapshot (no prior tank) never buzzes")
    func firstTankSnapshotNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State()   // .empty — prior tank is nil
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
        }

        let first = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(first))) {
            $0.snapshot = first
        }
        await store.finish()
        #expect(await haptics.calls == [])
    }
}

// MARK: - Fixtures

extension WatchAppFeatureTests {

    fileprivate static func snapshot(today: Int, at seconds: TimeInterval) -> WatchTankSnapshot {
        WatchTankSnapshot(
            tank: nil,
            currentLifetimeSteps: 0,
            todayWaterCount: today,
            dayNumber: 0,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }

    fileprivate static let goldfish = BundledSpeciesRepository.shared.species(id: "goldfish")!

    /// A goldfish tank at a stage controlled by `logs` — the water bar IS the
    /// growth bar, and at tank-ordinal 1 the budget is 15 logs over 4 segments,
    /// so 0 logs → stage 0 and 4 logs → stage 1. `completed` sets `completedAt`.
    /// The `id` is constant across calls so the milestone check sees one
    /// continuous tank rather than a switch.
    fileprivate static func tankSnapshot(
        logs: Int,
        completed: Bool = false,
        at seconds: TimeInterval
    ) -> WatchTankSnapshot {
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            waterSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            waterLogs: (0 ..< logs).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02X", i))")!,
                    loggedAt: Date(timeIntervalSince1970: TimeInterval(i))
                )
            },
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 0,
            todayWaterCount: logs,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }
}

// A watch sync stub whose send always queues, to exercise the queued analytics
// outcome. `.logTapped` only invokes `sendLogWater()`; the rest are inert.
private struct QueuingWatchSyncService: WatchSyncService {
    func activate() async {}
    func pushSnapshot(_ snapshot: WatchTankSnapshot) async {}
    func sendLogWater() async -> WatchLogDelivery { .queued }
    func events() -> AsyncStream<WatchSyncEvent> { AsyncStream { $0.finish() } }
}
