import AppDependencies
import Foundation

// MARK: - Recording haptics service
//
// Captures every `HapticsService` call in arrival order so a reducer test
// asserts exactly which haptic a feature fired - without a Taptic engine. An
// `actor` because `HapticsService`'s methods are `async`.
//
// Returns immediately, unlike `InertHapticsService`, which suspends forever.
// That makes it the right default for a *reducer* test: haptics are dispatched
// as fire-and-forget `.run` effects, so a suspend-forever stub hangs
// `store.finish()` on any action that happens to buzz.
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
        case waterLogged
        case cooldownFinished
    }

    public private(set) var calls: [Call] = []

    public init() {}

    public func celebrate() async {
        calls.append(.celebrate)
    }

    public func stageAdvanced() async {
        calls.append(.stageAdvanced)
    }

    public func waterLogged() async {
        calls.append(.waterLogged)
    }

    public func cooldownFinished() async {
        calls.append(.cooldownFinished)
    }
}
