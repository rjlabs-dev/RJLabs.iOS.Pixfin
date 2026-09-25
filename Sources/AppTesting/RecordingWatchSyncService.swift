import AppDependencies
import Foundation
import Models
import Synchronization

// MARK: - Recording watch-sync service
//
// Captures every `activate` / `pushSnapshot` / `pushSprite` / `requestSprite` /
// `isWatchPaired` call, in arrival order, so a reducer test asserts exactly what a
// feature sent over the WCSession bridge — without a live `WCSession`. `emit(_:)`
// lets the test simulate inbound events from the counterpart device (a phone
// snapshot, a watch's sprite request), and `init(watchPaired:)` sets what
// `isWatchPaired` answers:
//
//     let sync = RecordingWatchSyncService()
//     let store = TestStore(...) { WatchAppFeature() } withDependencies: {
//         $0.watchSyncService = sync
//     }
//     await store.send(.onLoad)
//     await store.finish()
//     #expect(sync.calls.first == .activate)
//
// A `final class` (not an `actor`) because `WatchSyncService`'s methods are
// synchronous protocol requirements an actor can't satisfy in-isolation; the
// mutable state is `Mutex`-guarded instead.

public final class RecordingWatchSyncService: WatchSyncService, @unchecked Sendable {

    public enum Call: Equatable, Sendable {
        case activate
        case pushSnapshot(WatchTankSnapshot)
        // Records the key only, not the PNG bytes: a test asserts *which*
        // sprite was sent and how often, never the pixels.
        case pushSprite(key: String)
        case requestSprite(key: String)
        case isWatchPaired
    }

    private struct Storage {
        var calls: [Call] = []
        var continuations: [UUID: AsyncStream<WatchSyncEvent>.Continuation] = [:]
    }

    private let storage = Mutex<Storage>(Storage())

    /// What `isWatchPaired` answers.
    private let watchPaired: Bool

    public init(watchPaired: Bool = false) {
        self.watchPaired = watchPaired
    }

    /// Every call the service received, in order.
    public var calls: [Call] { storage.withLock { $0.calls } }

    public func activate() async {
        storage.withLock { $0.calls.append(.activate) }
    }

    public func pushSnapshot(_ snapshot: WatchTankSnapshot) async {
        storage.withLock { $0.calls.append(.pushSnapshot(snapshot)) }
    }

    public func pushSprite(_ pngData: Data, key: String) async -> Bool {
        storage.withLock { $0.calls.append(.pushSprite(key: key)) }
        return true
    }

    public func requestSprite(key: String) async {
        storage.withLock { $0.calls.append(.requestSprite(key: key)) }
    }

    public func isWatchPaired() async -> Bool {
        storage.withLock { $0.calls.append(.isWatchPaired) }
        return watchPaired
    }

    public func events() -> AsyncStream<WatchSyncEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<WatchSyncEvent>.makeStream()
        storage.withLock { $0.continuations[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.storage.withLock { _ = $0.continuations.removeValue(forKey: id) }
        }
        return stream
    }

    /// Test hook: simulate an inbound event from the counterpart device.
    public func emit(_ event: WatchSyncEvent) {
        storage.withLock { storage in
            for continuation in storage.continuations.values { continuation.yield(event) }
        }
    }
}
