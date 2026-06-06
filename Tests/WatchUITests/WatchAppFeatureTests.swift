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

    @Test("logTapped: bumps today count optimistically and sends one log")
    func logTappedBumpsAndSends() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 2, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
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
    }

    @Test("logTapped twice: each tap sends and the optimistic count stacks")
    func rapidLogsEachSend() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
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
}
