import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import CreatureDetail

@MainActor
struct CreatureDetailFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("closeTapped emits .delegate(.dismissed)")
    func closeEmitsDelegate() async {
        let species = Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
            symbolPlaceholder: "fish.fill"
        )
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie"
        )
        let store = TestStore(initialState: CreatureDetailFeature.State(tank: tank)) {
            CreatureDetailFeature()
        }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)
    }
}
