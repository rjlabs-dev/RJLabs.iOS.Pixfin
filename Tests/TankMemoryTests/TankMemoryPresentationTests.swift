#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SwiftUI
import Testing

@testable import TankMemory

/// The flow presented the way the tank presents it: a parent holding it in a `@Presents` slot
/// and taking it down on its delegate, driven through a real store and the alert's SwiftUI
/// binding rather than a `TestStore`.
@MainActor
struct TankMemoryPresentationTests {

    @Reducer
    struct Host {
        @ObservableState
        struct State: Equatable {
            @Presents var memory: TankMemoryFeature.State?
        }
        enum Action: Sendable {
            case memory(PresentationAction<TankMemoryFeature.Action>)
        }
        var body: some ReducerOf<Self> {
            Reduce { state, action in
                switch action {
                case .memory(.presented(.delegate)):
                    state.memory = nil
                    return .none
                case .memory:
                    return .none
                }
            }
            .ifLet(\.$memory, action: \.memory) { TankMemoryFeature() }
        }
    }

    /// "Keep it" clears the alert's binding. Taking the flow down inside that same send left
    /// the binding reading a stale alert back, and TCA reported a binding set to nil whose
    /// destination wasn't nil'd out (an issue, so this test fails on it).
    @Test("Keep it on the replace question closes the flow with no stale-binding issue")
    func keepItClosesCleanly() async throws {
        var memory = TankMemoryFeature.State(
            tankID: UUID(0), stageIndex: 1,
            tankMemories: Shared(value: [TankMemory(id: UUID(1), tankID: UUID(0), stageIndex: 1, createdAt: .now,
                                                    photoID: UUID(2))])
        )
        memory.alert = TankMemoryFeature.replaceAlert
        let store = Store(initialState: Host.State(memory: memory)) {
            Host()
        } withDependencies: {
            $0.cameraAccessService = UnimplementedCameraAccessService()
            $0.analyticsService = InertAnalyticsService()
        }
        let child: StoreOf<TankMemoryFeature> = try #require(store.scope(state: \.memory, action: \.memory.presented))
        // Read once, as the alert modifier does while the alert is up.
        #expect(child.alert != nil)

        @Bindable var bindable = child
        $bindable.scope(\.alert, action: \.alert).wrappedValue = nil

        // The delegate lands a turn later and the host takes the flow down.
        for _ in 0..<20 where store.memory != nil {
            await Task.yield()
        }
        #expect(store.memory == nil)
    }
}
#endif
