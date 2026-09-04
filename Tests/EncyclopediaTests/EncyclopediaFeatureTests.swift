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

    @Test("onLoad → free user: catalog populated synchronously; tracks screen + catalog_viewed with isPremium=false")
    func onLoadFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.sectionsByTheme = Self.expectedSections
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

    /// A pop above the catalog, or a sheet closing over it, reveals it again - and the view
    /// event has to follow, or it stops counting the same thing the screen does.
    ///
    /// It did not, until this shipped. Giving the species entry a screen of its own meant
    /// popping back re-announced the catalog, while `encyclopedia_catalog_viewed` still
    /// fired on load alone: a device log browsing three entries recorded four
    /// `screen: encyclopedia` against one view event.
    ///
    /// The track WITHOUT a screen is the assertion. The hosting stack announces that, being
    /// the only thing that can see what a pop revealed; announcing it here too would double
    /// every reveal.
    @Test("screenReappeared re-reports the catalog view, and leaves the screen to the stack")
    func screenReappearedReportsTheViewNotTheScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.screenReappeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .encyclopediaCatalogViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad → premium user (seeded shared slice): catalog populated; catalog_viewed records isPremium=true")
    func onLoadPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = EncyclopediaFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = StubSpeciesRepository(catalog: Self.catalog)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.sectionsByTheme = Self.expectedSections
        }

        await store.finish()
        let recorded = await recorder.commands
        // Entitlement gating reads the @Shared slice directly, so the viewed
        // event reflects premium immediately — no resolve round-trip.
        #expect(recorded == [
            .screen(.encyclopedia),
            .track(.init(
                id: .encyclopediaCatalogViewed,
                properties: [.isPremium: .bool(true)]
            )),
        ])
    }

    // MARK: - Species selection

    @Test("speciesTapped emits delegate(.speciesSelected); tracks species_tapped with id + theme")
    func speciesTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The detail is pushed by the parent nav stack; tapping a row just
        // announces the selection — no local state change.
        await store.send(.speciesTapped(Self.goldfish))
        await store.receive(\.delegate.speciesSelected, Self.goldfish)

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
        let initial = EncyclopediaFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.speciesTapped(Self.clownfish))
        await store.receive(\.delegate.speciesSelected, Self.clownfish)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaSpeciesTapped,
                properties: [
                    .speciesId: .string("clownfish"),
                    .theme:     .string("tropical-reef"),
                ]
            )),
        ])
    }

    // MARK: - Locked-section taps → delegate

    @Test("lockedSectionTapped(.tropicalReef) emits delegate; tracks locked_section_tapped")
    func lockedSectionTappedTropicalReefEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.lockedSectionTapped(.tropicalReef))
        await store.receive(\.delegate.subscribePromptTapped, .tropicalReef)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaLockedSectionTapped,
                properties: [.theme: .string("tropical-reef")]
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
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.lockedSectionTapped(.deepSea))
        await store.receive(\.delegate.subscribePromptTapped, .deepSea)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .encyclopediaLockedSectionTapped,
                properties: [.theme: .string("deep-sea")]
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
