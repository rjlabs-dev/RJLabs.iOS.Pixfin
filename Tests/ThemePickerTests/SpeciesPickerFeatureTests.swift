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

    private static let freshwaterJourney = BundledJourneyRepository.shared
        .defaultJourney(for: .freshwater)

    private static let freshwaterSpecies = BundledSpeciesRepository.shared
        .species(in: .freshwater)

    // MARK: - onLoad: loads species AND preselects the first one

    @Test("onLoad loads the theme's species and preselects the first; tracks screen + viewed")
    func onLoadLoadsAndPreselectsFirstSpecies() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterJourney
            )
        ) {
            SpeciesPickerFeature()
        } withDependencies: {
            $0.speciesRepository = BundledSpeciesRepository.shared
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let species = Self.freshwaterSpecies
        #expect(species.count == 3)
        #expect(species.first?.id == "goldfish")

        await store.send(.onLoad)
        await store.receive(\.speciesLoaded) {
            $0.availableSpecies = species
            $0.selectedSpecies = species.first
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerSpecies),
            .track(.init(
                id: .themePickerSpeciesViewed,
                properties: [.theme: .string("freshwater")]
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
                properties: [.speciesId: .string("goldfish")]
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
                properties: [.speciesId: .string("betta")]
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
                properties: [.speciesId: .string("goldfish")]
            )),
        ])
    }

    @Test("continueTapped with no selection is a no-op; does not track")
    func continueTappedWithoutSelectionIsNoop() async {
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

        await store.send(.continueTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}
