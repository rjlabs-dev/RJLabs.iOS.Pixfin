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

    // MARK: - name length limit

    @Test("a name longer than the limit is clamped as it is typed (or pasted)")
    func bindingClampsOverlongName() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)
        let tooLong = String(repeating: "a", count: Tank.companionNameMaxLength + 20)

        // Two transactions, and the test is written to prove it. The over-long
        // value lands in state first; the shortening arrives as a separate
        // action a turn later. Collapsing these into one inline clamp is what
        // shipped broken - it mutates the value underneath the `TextField`'s own
        // setter, leaving the field holding text the state had already dropped.
        // If someone "simplifies" this back, `receive` here stops matching.
        await store.send(.binding(.set(\.creatureName, tooLong))) {
            $0.creatureName = tooLong
        }
        await store.receive(\.enforceNameLimit) {
            $0.creatureName = String(repeating: "a", count: Tank.companionNameMaxLength)
        }
        #expect(store.state.creatureName.count == Tank.companionNameMaxLength)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("a name exactly at the limit is left alone")
    func bindingAtLimitIsUntouched() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)
        let exact = String(repeating: "a", count: Tank.companionNameMaxLength)

        // No follow-up action: at the cap there is nothing to shorten, so the
        // binding case returns `.none` and the field is never disturbed.
        await store.send(.binding(.set(\.creatureName, exact))) {
            $0.creatureName = exact
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("the limit counts Characters, so an emoji costs one - not its UTF-8 bytes")
    func limitCountsGraphemeClusters() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)
        // A family emoji is 11 UTF-16 units and 25 UTF-8 bytes, but one Character
        // on screen. 32 of them are 32 Characters and must survive intact - a
        // limit written against `utf8.count` or `utf16.count` fails right here.
        let emoji = String(repeating: "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", count: Tank.companionNameMaxLength)
        #expect(emoji.count == Tank.companionNameMaxLength)

        // Exactly at the cap in Characters, so nothing is dispatched - a limit
        // written against `utf8.count` would dispatch here and cut it to pieces.
        await store.send(.binding(.set(\.creatureName, emoji))) {
            $0.creatureName = emoji
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("a newline is stripped, because the wrapping field's return key inserts one")
    func bindingStripsNewlines() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "Goldie"), recorder: recorder)

        // The field is vertical-axis so it wraps rather than hiding a long name
        // behind a cursor - and a vertical field's return key inserts a newline
        // instead of submitting. Left in, that newline reaches the tank's top
        // row, the widget, the watch and both share cards, every one of which
        // renders the name on a single line and would drop everything after it.
        await store.send(.binding(.set(\.creatureName, "Gol\ndie"))) {
            $0.creatureName = "Gol\ndie"
        }
        await store.receive(\.enforceNameLimit) {
            // Removed, not replaced with a space: "Gol\ndie" is someone typing
            // "Goldie" and hitting Return, so Return reads as a no-op.
            $0.creatureName = "Goldie"
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("confirmTapped clamps too, so a paste confirmed before the shortening lands is bounded")
    func confirmClampsOverlongName() async {
        let recorder = RecordingAnalyticsProvider()
        let clamped = String(repeating: "a", count: Tank.companionNameMaxLength)
        // Seeded over-long rather than typed, which is the point: the binding
        // path's shortening lands a turn later, so a paste followed straight
        // away by Confirm commits with the field still over the cap. Seeding it
        // reproduces that window without an in-flight effect racing the delegate
        // for receive order.
        let store = Self.makeStore(
            Self.makeState(name: clamped + "overflow"),
            recorder: recorder
        )

        await store.send(.confirmTapped)
        // The delegate carries the CLAMPED name, not the pasted one. Asserted at
        // the `\.delegate` level with the whole expected value, since
        // `.confirmed`'s case-path Value is a non-Equatable four-tuple.
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: clamped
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

    @Test("every species display name fits the limit, so no prefill arrives pre-cut")
    func everySpeciesPrefillFitsTheLimit() {
        // The bound that decides the constant. The naming field is seeded with
        // the species' display name, so a limit at or under the longest of those
        // would hand the user a name already truncated.
        //
        // This covers the PROCESS locale only - `displayName` resolves through
        // `Bundle.module.localizedString`, which reads the preferred
        // localization, and a test process runs English. The real bound is the
        // cross-locale maximum, measured at 25 Characters when the limit was
        // set: German "Pfauen-Fangschreckenkrebs", then Portuguese
        // "Tubarão-de-pontas-negras" and Spanish "Tiburón de puntas negras" at
        // 24. Re-measure across the catalogs when adding a species whose name is
        // long in any locale; this test only catches the English half of that.
        for species in BundledSpeciesRepository().allSpecies() {
            #expect(
                species.displayName.count <= Tank.companionNameMaxLength,
                "\(species.id) prefills \(species.displayName.count) Characters, over the limit"
            )
        }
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
