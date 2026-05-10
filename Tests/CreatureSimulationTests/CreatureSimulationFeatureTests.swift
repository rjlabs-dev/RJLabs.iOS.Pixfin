import ComposableArchitecture
import Testing

@testable import CreatureSimulation

@MainActor
struct CreatureSimulationFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("State and reducer compile — placeholder feature has nothing else to assert")
    func stubCompiles() async {
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        }
        // No actions handled by EmptyReducer; the only assertion that makes
        // sense is that the state can be constructed and the store can be
        // created without crashing.
        _ = store
    }
}
