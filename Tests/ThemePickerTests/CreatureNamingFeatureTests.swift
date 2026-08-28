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

    private static let journey = BundledJourneyRepository()
        .defaultJourney(for: .freshwater)

    private static let goldfish = BundledSpeciesRepository()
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

    @Test("init defaults creatureName to the species display name (capitalized); canConfirm true")
    func initDefaultsNameToSpeciesDisplayName() {
        let state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish
        )
        #expect(Self.goldfish.id == "goldfish")
        #expect(state.creatureName == "Goldfish")
        #expect(state.canConfirm)

        // A multi-word species defaults to the catalog's display name verbatim
        // ("Giant squid"), never the raw kebab id ("giant-squid"). Sentence
        // case is the convention across all 19 multi-word English names, so
        // do not "restore" the title case: it was corrected deliberately, and
        // title-casing a localized name would mangle the other eight locales.
        let squid = BundledSpeciesRepository().species(id: "giant-squid")!
        let squidState = CreatureNamingFeature.State(
            theme: .deepSea,
            journey: BundledJourneyRepository().defaultJourney(for: .deepSea),
            species: squid
        )
        #expect(squid.id == "giant-squid")
        #expect(squidState.creatureName == "Giant squid")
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
                properties: [
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.journey.id),
                ]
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
                    // The flow's terminal step, and the only place the journey
                    // is reportable before a tank exists to carry its id.
                    .journeyId: .string(Self.journey.id),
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
                    .journeyId: .string(Self.journey.id),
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
