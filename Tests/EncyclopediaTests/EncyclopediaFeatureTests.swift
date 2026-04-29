import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Encyclopedia

@MainActor
struct EncyclopediaFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        stageNames: [:],
        symbolPlaceholder: "fish.fill"
    )

    private static let clownfish = Species(
        id: "clownfish",
        theme: .tropicalReef,
        scientificName: "Amphiprion ocellaris",
        conservationStatus: .leastConcern,
        stageNames: [:],
        symbolPlaceholder: "fish.fill"
    )

    private static let anglerfish = Species(
        id: "anglerfish",
        theme: .deepSea,
        scientificName: "Melanocetus johnsonii",
        conservationStatus: .dataDeficient,
        stageNames: [:],
        symbolPlaceholder: "fish.fill"
    )

    private static let catalog: [Species] = [goldfish, clownfish, anglerfish]

    private static let expectedSections: [SpeciesTheme: [Species]] = [
        .freshwater:   [goldfish],
        .tropicalReef: [clownfish],
        .deepSea:      [anglerfish],
    ]

    // MARK: - onLoad

    @Test("onLoad → free user: catalog populated, entitlement notSubscribed")
    func onLoadFreeUser() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
        }

        await store.send(.onLoad)
        await store.receive(\.catalogResolved) {
            $0.sectionsByTheme = Self.expectedSections
            $0.entitlement = .notSubscribed
        }
    }

    @Test("onLoad → premium user: catalog populated, entitlement lifetime")
    func onLoadPremiumUser() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
        }

        await store.send(.onLoad)
        await store.receive(\.catalogResolved) {
            $0.sectionsByTheme = Self.expectedSections
            $0.entitlement = .lifetime
        }
    }

    // MARK: - Species selection

    @Test("speciesTapped sets selectedSpecies")
    func speciesTappedSetsSelected() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.speciesTapped(Self.goldfish)) {
            $0.selectedSpecies = Self.goldfish
        }
    }

    @Test("speciesTapped works for premium species even when user is free (marketing rule)")
    func speciesTappedWorksForLockedSpeciesWhenFree() async {
        var initial = EncyclopediaFeature.State()
        initial.entitlement = .notSubscribed
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.speciesTapped(Self.clownfish)) {
            $0.selectedSpecies = Self.clownfish
        }
    }

    @Test("setting selectedSpecies binding to nil clears it (sheet dismissal)")
    func bindingClearsSelected() async {
        var initial = EncyclopediaFeature.State()
        initial.selectedSpecies = Self.goldfish
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.binding(.set(\.selectedSpecies, nil))) {
            $0.selectedSpecies = nil
        }
    }

    // MARK: - Locked-section taps → delegate

    @Test("lockedSectionTapped(.tropicalReef) emits delegate(.subscribePromptTapped(.tropicalReef))")
    func lockedSectionTappedTropicalReefEmitsDelegate() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.lockedSectionTapped(.tropicalReef))
        await store.receive(\.delegate.subscribePromptTapped, .tropicalReef)
    }

    @Test("lockedSectionTapped(.deepSea) emits delegate(.subscribePromptTapped(.deepSea))")
    func lockedSectionTappedDeepSeaEmitsDelegate() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.lockedSectionTapped(.deepSea))
        await store.receive(\.delegate.subscribePromptTapped, .deepSea)
    }

    @Test("lockedSectionTapped(.freshwater) is a no-op (free theme can't be locked)")
    func lockedSectionTappedFreshwaterIsNoop() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.lockedSectionTapped(.freshwater))
    }

    // MARK: - Close

    @Test("closeTapped emits delegate(.dismissed)")
    func closeTappedEmitsDelegate() async {
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)
    }
}

// MARK: - Stubs

private struct StubSpeciesRepository: SpeciesRepository {

    var catalog: [Species]

    func allSpecies() -> [Species] { catalog }
    func species(in theme: SpeciesTheme) -> [Species] {
        catalog.filter { $0.theme == theme }
    }
    func species(id: Species.ID) -> Species? {
        catalog.first { $0.id == id }
    }
}

private struct UnimplementedSpeciesRepository: SpeciesRepository {

    func allSpecies() -> [Species] {
        Issue.record("SpeciesRepository.allSpecies should not be called in this test")
        return []
    }

    func species(in theme: SpeciesTheme) -> [Species] {
        Issue.record("SpeciesRepository.species(in:) should not be called in this test")
        return []
    }

    func species(id: Species.ID) -> Species? {
        Issue.record("SpeciesRepository.species(id:) should not be called in this test")
        return nil
    }
}

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed

    func currentEntitlement() async -> Entitlement { current }

    func refreshEntitlements() async throws -> Entitlement { current }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { current }

    func restorePurchases() async throws -> Entitlement { current }
}

private struct UnimplementedSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement {
        Issue.record("SubscriptionService.currentEntitlement should not be called in this test")
        return .notSubscribed
    }

    func refreshEntitlements() async throws -> Entitlement {
        Issue.record("SubscriptionService.refreshEntitlements should not be called in this test")
        return .notSubscribed
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        Issue.record("SubscriptionService.purchase should not be called in this test")
        return .notSubscribed
    }

    func restorePurchases() async throws -> Entitlement {
        Issue.record("SubscriptionService.restorePurchases should not be called in this test")
        return .notSubscribed
    }
}
