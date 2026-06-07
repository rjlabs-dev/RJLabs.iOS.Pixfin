import AppDependencies
import Foundation

// MARK: - Recording haptics service
//
// Captures `celebrate()` / `stageAdvanced()` calls in arrival order so a reducer
// test asserts exactly which milestone haptic a feature fired — without a Taptic
// engine. An `actor` because `HapticsService`'s methods are `async`.
//
//     let haptics = RecordingHapticsService()
//     let store = TestStore(...) { WatchAppFeature() } withDependencies: {
//         $0.hapticsService = haptics
//     }
//     await store.send(.watchEvent(.snapshotReceived(advanced))) { ... }
//     await store.finish()
//     #expect(await haptics.calls == [.stageAdvanced])

public actor RecordingHapticsService: HapticsService {

    public enum Call: Equatable, Sendable {
        case celebrate
        case stageAdvanced
    }

    public private(set) var calls: [Call] = []

    public init() {}

    public func celebrate() async {
        calls.append(.celebrate)
    }

    public func stageAdvanced() async {
        calls.append(.stageAdvanced)
    }
}
