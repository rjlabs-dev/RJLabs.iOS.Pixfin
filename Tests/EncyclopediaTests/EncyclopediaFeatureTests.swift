import Analytics
import AppDependencies
import AppTesting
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
        growthStages: [],
        symbolPlaceholder: "fish.fill"
    )

    private static let clownfish = Species(
        id: "clownfish",
        theme: .tropicalReef,
        scientificName: "Amphiprion ocellaris",
        conservationStatus: .leastConcern,
        growthStages: [],
        symbolPlaceholder: "fish.fill"
    )

    private static let anglerfish = Species(
        id: "anglerfish",
        theme: .deepSea,
        scientificName: "Melanocetus johnsonii",
        conservationStatus: .dataDeficient,
        growthStages: [],
        symbolPlaceholder: "fish.fill"
    )

    private static let catalog: [Species] = [goldfish, clownfish, anglerfish]

    private static let expectedSections: [SpeciesTheme: [Species]] = [
        .freshwater:   [goldfish],
        .tropicalReef: [clownfish],
        .deepSea:      [anglerfish],
    ]

    // MARK: - onLoad

    @Test("onLoad → free user: catalog populated, entitlement notSubscribed; tracks screen + catalog_viewed")
    func onLoadFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.catalogResolved) {
            $0.sectionsByTheme = Self.expectedSections
            $0.entitlement = .notSubscribed
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.encyclopedia),
            .track(.init(
                id: .encyclopediaCatalogViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad → premium user: catalog populated, entitlement lifetime; catalog_viewed reflects pre-fetch is_premium=false")
    func onLoadPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.catalogResolved) {
            $0.sectionsByTheme = Self.expectedSections
            $0.entitlement = .lifetime
        }

        await store.finish()
        let recorded = await recorder.commands
        // catalog_viewed fires from .onLoad with pre-base state — entitlement is still
        // the initial .notSubscribed at fire-time. The premium upgrade arrives via
        // .catalogResolved on the next reducer pass; catalog_viewed represents
        // entitlement-at-screen-open, not post-fetch.
        #expect(recorded == [
            .screen(.encyclopedia),
            .track(.init(
                id: .encyclopediaCatalogViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    // MARK: - Species selection

    @Test("speciesTapped sets selectedSpecies; tracks species_tapped with id + theme")
    func speciesTappedSetsSelected() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.speciesTapped(Self.goldfish)) {
            $0.selectedSpecies = Self.goldfish
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaSpeciesTapped,
                properties: [
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                ]
            )),
        ])
    }

    @Test("speciesTapped works for premium species even when user is free (marketing rule); tracks species_tapped")
    func speciesTappedWorksForLockedSpeciesWhenFree() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = EncyclopediaFeature.State()
        initial.entitlement = .notSubscribed
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.speciesTapped(Self.clownfish)) {
            $0.selectedSpecies = Self.clownfish
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaSpeciesTapped,
                properties: [
                    .speciesId: .string("clownfish"),
                    .theme:     .string("tropical_reef"),
                ]
            )),
        ])
    }

    @Test("setting selectedSpecies binding to nil clears it (sheet dismissal); does not track")
    func bindingClearsSelected() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = EncyclopediaFeature.State()
        initial.selectedSpecies = Self.goldfish
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.selectedSpecies, nil))) {
            $0.selectedSpecies = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Locked-section taps → delegate

    @Test("lockedSectionTapped(.tropicalReef) emits delegate; tracks locked_section_tapped")
    func lockedSectionTappedTropicalReefEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.lockedSectionTapped(.tropicalReef))
        await store.receive(\.delegate.subscribePromptTapped, .tropicalReef)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaLockedSectionTapped,
                properties: [.theme: .string("tropical_reef")]
            )),
        ])
    }

    @Test("lockedSectionTapped(.deepSea) emits delegate; tracks locked_section_tapped")
    func lockedSectionTappedDeepSeaEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.lockedSectionTapped(.deepSea))
        await store.receive(\.delegate.subscribePromptTapped, .deepSea)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaLockedSectionTapped,
                properties: [.theme: .string("deep_sea")]
            )),
        ])
    }

    @Test("lockedSectionTapped(.freshwater) is a no-op (free theme can't be locked); does not track")
    func lockedSectionTappedFreshwaterIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.lockedSectionTapped(.freshwater))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate(.dismissed); does not track")
    func closeTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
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

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed

    func currentEntitlement() async -> Entitlement { current }

    func refreshEntitlements() async throws -> Entitlement { current }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { current }

    func restorePurchases() async throws -> Entitlement { current }
}
