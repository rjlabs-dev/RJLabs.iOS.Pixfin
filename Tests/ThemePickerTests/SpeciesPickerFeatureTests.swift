import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import ThemePicker

@MainActor
struct SpeciesPickerFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let freshwaterJourney = BundledJourneyRepository()
        .defaultJourney(for: .freshwater)

    private static let freshwaterSpecies = BundledSpeciesRepository()
        .species(in: .freshwater)

    // MARK: - onLoad: loads the roster and selects nothing

    /// **Nothing is preselected.** The load used to end `?? species.first`, so the roster
    /// resolving checked a creature on the user's behalf - the animal that happens to lead
    /// its theme - on the one step where the choice *is* the product.
    @Test("onLoad loads the theme's species and selects none; tracks screen + viewed")
    func onLoadLoadsWithoutPreselecting() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let species = Self.freshwaterSpecies
        #expect(species.count == 3)
        #expect(species.first?.id == "goldfish")

        await store.send(.onLoad)
        await store.receive(\.speciesLoaded) {
            $0.availableSpecies = species
        }
        #expect(store.state.selectedSpecies == nil, "the roster resolving must not choose for the user")

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerSpecies),
            .track(.init(
                id: .themePickerSpeciesViewed,
                properties: [
                    .theme:     .string("freshwater"),
                    // Picked one step back and carried in state: nothing
                    // downstream of this flow can recover it, since a theme
                    // holds several journeys and no tank id exists yet to join
                    // these events to `tank_created`.
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    @Test("speciesLoaded preserves a selection made before the list resolves")
    func speciesLoadedPreservesExistingSelection() async {
        let recorder = RecordingAnalyticsProvider()
        let species = Self.freshwaterSpecies
        let betta = species[1]
        var initial = SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterJourney
        )
        initial.selectedSpecies = betta
        let store = TestStore(initialState: initial) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The guard keeps `betta` selected even though `goldfish` is first.
        await store.send(.speciesLoaded(species)) {
            $0.availableSpecies = species
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - speciesTapped

    @Test("speciesTapped selects the creature; tracks selected")
    func speciesTappedSelectsAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.freshwaterSpecies[0]
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.speciesTapped(goldfish)) {
            $0.selectedSpecies = goldfish
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSpeciesSelected,
                properties: [
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    @Test("re-tapping a different creature replaces the selection; tracks selected each time")
    func reTappingSwitchesSelection() async {
        let recorder = RecordingAnalyticsProvider()
        let species = Self.freshwaterSpecies
        let goldfish = species[0]
        let betta = species[1]
        var initial = SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterJourney
        )
        initial.selectedSpecies = goldfish
        let store = TestStore(initialState: initial) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.speciesTapped(betta)) {
            $0.selectedSpecies = betta
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSpeciesSelected,
                properties: [
                    .speciesId: .string("betta"),
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - continueTapped

    @Test("continueTapped with a selection emits delegate(.speciesSelected); tracks continued")
    func continueTappedWithSelectionEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.freshwaterSpecies[0]
        var initial = SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterJourney
        )
        initial.selectedSpecies = goldfish
        let store = TestStore(initialState: initial) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.speciesSelected)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSpeciesContinued,
                properties: [
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    /// Nothing on this step is locked, so the tier is carried purely for the funnel - which
    /// makes it the step most likely to end up reporting a constant. A subscriber's continue
    /// has to read `true` for the property to be worth anything.
    @Test("a subscriber's continue reports is_premium=true, read off the shared entitlement")
    func continueTappedBySubscriberReportsPremium() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.freshwaterSpecies[0]
        var initial = SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterJourney
        )
        initial.selectedSpecies = goldfish
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.speciesSelected)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSpeciesContinued,
                properties: [
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    /// The state every user now starts in - the roster resolving no longer checks a creature
    /// for them - so Continue raises the validation line and reports the refusal.
    @Test("continueTapped with no selection raises the validation line and reports the refusal")
    func continueTappedWithoutSelectionAsksForOne() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.selectionMissing = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSpeciesContinueBlocked,
                properties: [
                    .theme:     .string("freshwater"),
                    .journeyId: .string(Self.freshwaterJourney.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    @Test("choosing a creature clears the validation line")
    func choosingACreatureClearsTheValidationLine() async {
        let goldfish = Self.freshwaterSpecies[0]
        var initial = SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterJourney
        )
        initial.availableSpecies = Self.freshwaterSpecies
        initial.selectionMissing = true
        let store = TestStore(initialState: initial) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.speciesTapped(goldfish)) {
            $0.selectedSpecies = goldfish
            $0.selectionMissing = false
        }

        await store.finish()
    }

    // MARK: - Preselection carried in from outside the flow

    @Test("an in-theme preselection is selected before the list resolves and survives it")
    func inThemePreselectionSurvivesLoad() async {
        let betta = Self.freshwaterSpecies.first { $0.id == "betta" }!
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney,
                preselectedSpecies: betta
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        // Checked at init, before any load - the user arriving from the Gallery
        // should never see the first row flash as the selected one.
        #expect(store.state.selectedSpecies == betta)

        await store.send(.onLoad)
        await store.receive(\.speciesLoaded) {
            $0.availableSpecies = Self.freshwaterSpecies
            $0.selectedSpecies = betta
        }
        await store.finish()
    }

    @Test("an out-of-theme preselection is dropped, leaving the step on no selection")
    func outOfThemePreselectionIsDropped() async {
        let octopus = BundledSpeciesRepository().species(id: "octopus")!
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney,
                preselectedSpecies: octopus
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        // Keeping it would check a row that is not on screen, and could hand the
        // naming step a theme and a species that do not belong together.
        #expect(store.state.selectedSpecies == nil)

        await store.send(.onLoad)
        await store.receive(\.speciesLoaded) {
            $0.availableSpecies = Self.freshwaterSpecies
        }
        #expect(store.state.selectedSpecies == nil)
        await store.finish()
    }

    @Test("a preselection the catalog no longer ships is normalised away on load")
    func stalePreselectionIsNormalisedAway() async {
        // Same theme, so the init guard lets it through - only the loaded list
        // can tell that no row would render for it.
        let retired = Species(
            id: "retired-fish",
            theme: .freshwater,
            scientificName: "Testus retiratus",
            conservationStatus: .notEvaluated,
            growthStages: [GrowthStage(id: "mature", nameKey: "GrowthStage.Mature")],
            symbolPlaceholder: "fish.fill"
        )
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney,
                preselectedSpecies: retired
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        #expect(store.state.selectedSpecies == retired)

        await store.send(.onLoad)
        await store.receive(\.speciesLoaded) {
            $0.availableSpecies = Self.freshwaterSpecies
            // A stale id would otherwise stay selected with no row on screen. It
            // clears to nothing rather than to the first row: the re-resolution
            // survives, the fallback that followed it does not.
            $0.selectedSpecies = nil
        }
        await store.finish()
    }
}
