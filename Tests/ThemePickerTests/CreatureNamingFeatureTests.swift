import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import ThemePicker

@MainActor
struct CreatureNamingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let journey = BundledJourneyRepository.shared
        .defaultJourney(for: .freshwater)

    private static let goldfish = BundledSpeciesRepository.shared
        .species(in: .freshwater)[0]

    private static func makeState(name: String? = nil) -> CreatureNamingFeature.State {
        var state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: journey,
            species: goldfish
        )
        if let name { state.creatureName = name }
        return state
    }

    private static func makeStore(
        _ state: CreatureNamingFeature.State,
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<CreatureNamingFeature> {
        TestStore(initialState: state) {
            CreatureNamingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    // MARK: - State.init

    @Test("init defaults creatureName to the species id, lowercased; canConfirm true")
    func initDefaultsNameToSpeciesId() {
        let state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish
        )
        #expect(Self.goldfish.id == "goldfish")
        #expect(state.creatureName == "goldfish")
        #expect(state.canConfirm)
    }

    // MARK: - onLoad

    @Test("onLoad tracks the naming screen + viewed; no state change")
    func onLoadTracksScreenAndViewed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerNaming),
            .track(.init(
                id: .themePickerNamingViewed,
                properties: [.speciesId: .string("goldfish")]
            )),
        ])
    }

    // MARK: - binding

    @Test("editing the name binding updates creatureName; does not track")
    func bindingUpdatesNameAndDoesNotTrack() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.binding(.set(\.creatureName, "Goldie"))) {
            $0.creatureName = "Goldie"
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("clearing the name binding leaves canConfirm false")
    func bindingClearedNameDisablesConfirm() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.binding(.set(\.creatureName, ""))) {
            $0.creatureName = ""
        }
        #expect(!store.state.canConfirm)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - confirmTapped

    @Test("confirmTapped emits delegate(.confirmed) carrying the selections; tracks confirmed")
    func confirmTappedEmitsDelegateAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "Goldie"), recorder: recorder)

        await store.send(.confirmTapped)
        // `Delegate` is Equatable but `.confirmed` carries four associated
        // values (a non-Equatable tuple), so assert at the `\.delegate` level
        // with the whole expected `Delegate` value rather than chaining into
        // `.confirmed` (whose case-path Value is the tuple).
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie"
        ))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerConfirmed,
                properties: [
                    .theme:     .string("freshwater"),
                    .speciesId: .string("goldfish"),
                ]
            )),
        ])
    }

    @Test("confirmTapped trims surrounding whitespace from the name before emitting")
    func confirmTappedTrimsName() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "  Goldie  "), recorder: recorder)

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie"
        ))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerConfirmed,
                properties: [
                    .theme:     .string("freshwater"),
                    .speciesId: .string("goldfish"),
                ]
            )),
        ])
    }

    @Test("confirmTapped with a blank name is a no-op; emits nothing and does not track")
    func confirmTappedBlankNameIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "   "), recorder: recorder)

        // canConfirm is false, so the reducer guards out before sending the
        // delegate and the analytics closure returns no commands.
        await store.send(.confirmTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}
