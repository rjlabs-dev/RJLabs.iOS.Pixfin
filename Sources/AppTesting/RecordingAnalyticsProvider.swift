import Analytics
import Foundation

// MARK: - Recording analytics provider
//
// Captures every `AnalyticsCommand` it handles, in arrival order. Wrap in a
// real `AnalyticsServiceImpl` to assert exactly which events a feature emits:
//
//     let recorder = RecordingAnalyticsProvider()
//     let store = TestStore(initialState: ...) {
//         SomeFeature()
//     } withDependencies: {
//         $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
//     }
//
//     await store.send(.someAction)
//     await store.finish()
//     let recorded = await recorder.commands
//     #expect(recorded == [...])
//
// `await store.finish()` matters: the `.analytics { ... }` reducer modifier
// dispatches a fire-and-forget `.run { ... }` effect, and `finish()` is what
// flushes it before the assertion reads `commands`.

public actor RecordingAnalyticsProvider: AnalyticsProvider {

    public private(set) var commands: [AnalyticsCommand] = []

    public init() {}

    public func handle(_ command: AnalyticsCommand) async {
        commands.append(command)
    }
}
