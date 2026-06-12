import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import AppRoot

@MainActor
struct WatchSyncFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    /// Regression: a freshly launched (or reconnected) `WCSession` must re-push
    /// current state. The publisher's launch push on `.start` can fire before
    /// the session finishes activating and get dropped by the activation guard,
    /// which used to strand the watch on a stale tank until the next progress
    /// event. Activation completion surfaces as `reachabilityChanged`, so that
    /// event must produce a push. (Before the fix this count was 0.)
    @Test("reachabilityChanged re-pushes current state built from now")
    func reachabilityChangedRepushesCurrentState() async {
        let now = Date(timeIntervalSince1970: 1000)
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchSyncFeature.State(currentLifetimeSteps: Shared(value: 0))) {
            WatchSyncFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.date.now = now
        }

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        // Exactly one push (the re-push), and it carries a snapshot freshly
        // built from `now` — i.e. the current projection, not a cached one.
        #expect(sync.calls.count == 1)
        guard case let .pushSnapshot(snapshot) = sync.calls.first else {
            Issue.record("reachabilityChanged should push a snapshot")
            return
        }
        #expect(snapshot.generatedAt == now)
    }

    /// The phone sends snapshots but never consumes them, so an inbound snapshot
    /// echo must not trigger a push back (which would loop).
    @Test("snapshotReceived does not push anything back")
    func snapshotReceivedIsInert() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchSyncFeature.State(currentLifetimeSteps: Shared(value: 0))) {
            WatchSyncFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.date.now = Date(timeIntervalSince1970: 1000)
        }

        await store.send(.watchEvent(.snapshotReceived(.empty)))
        await store.finish()

        #expect(sync.calls.isEmpty)
    }

    /// An inbound watch "log water" request is forwarded as a delegate so
    /// `AppFeature` can run Tank's canonical quick-add path.
    @Test("logWaterRequested forwards as a delegate")
    func logWaterRequestedForwardsDelegate() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchSyncFeature.State(currentLifetimeSteps: Shared(value: 0))) {
            WatchSyncFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.date.now = Date(timeIntervalSince1970: 1000)
        }

        await store.send(.watchEvent(.logWaterRequested))
        await store.receive(\.delegate.logWaterRequested)
    }
}
