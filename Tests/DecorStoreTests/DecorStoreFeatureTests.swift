import ComposableArchitecture
import Models
import Testing

@testable import DecorStore

@MainActor
struct DecorStoreFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("closeTapped emits .delegate(.dismissed)")
    func closeEmitsDelegate() async {
        let store = TestStore(initialState: DecorStoreFeature.State(theme: .freshwater)) {
            DecorStoreFeature()
        }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)
    }
}
