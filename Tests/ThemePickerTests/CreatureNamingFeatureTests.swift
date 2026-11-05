import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import SharedUI
import Testing

@testable import ThemePicker

@MainActor
struct CreatureNamingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let journey = BundledJourneyRepository()
        .defaultJourney(for: .freshwater)

    private static let goldfish = BundledSpeciesRepository()
        .species(in: .freshwater)[0]

    private static func makeState(
        name: String? = nil,
        entitlement: Entitlement = .notSubscribed
    ) -> CreatureNamingFeature.State {
        var state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: journey,
            species: goldfish,
            entitlement: Shared(value: entitlement)
        )
        if let name { state.creatureName = name }
        return state
    }

    /// Empty by default rather than the bundled catalog, so these tests do not
    /// silently change behaviour the day the morph art ships: with no variant
    /// on offer, `.onLoad` returns no effect and every pre-existing assertion
    /// here stays about naming.
    private struct StubVariantRepository: VariantRepository {
        var variants: [CreatureVariant] = []
        func allVariants() -> [CreatureVariant] { variants }
        func variants(forSpeciesID id: String) -> [CreatureVariant] {
            variants.filter { $0.speciesID == id }
        }
    }

    private static func makeStore(
        _ state: CreatureNamingFeature.State,
        recorder: RecordingAnalyticsProvider,
        variantRepository: any VariantRepository & Sendable = StubVariantRepository()
    ) -> TestStoreOf<CreatureNamingFeature> {
        TestStore(initialState: state) {
            CreatureNamingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.variantRepository = variantRepository
        }
    }

    // MARK: - State.init

    /// The field opens empty, with the species' suggested name as its placeholder, and the
    /// user types the name. It used to open filled in with the species' display name, which
    /// made "Goldfish" the name of every creature nobody renamed.
    @Test("init opens on an empty field, so Start tank waits for a name; the placeholder is the suggestion")
    func initOpensOnAnEmptyField() {
        let state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish
        )
        #expect(Self.goldfish.id == "goldfish")
        #expect(state.creatureName == "")
        #expect(!state.canConfirm)
        #expect(!state.nameMissing, "nothing has been refused yet")
        #expect(state.nameRequests == 0)
        // A pet name, never the animal's word for itself.
        #expect(Self.goldfish.suggestedName == "Goldie")

        let squid = BundledSpeciesRepository().species(id: "giant-squid")!
        let squidState = CreatureNamingFeature.State(
            theme: .deepSea,
            journey: BundledJourneyRepository().defaultJourney(for: .deepSea),
            species: squid
        )
        #expect(squidState.creatureName == "")
        #expect(squid.suggestedName == "Kraken")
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
                    .isPremium: .bool(false),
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

    @Test("clearing the name binding leaves canConfirm false and raises no line by itself")
    func bindingClearedNameDisablesConfirm() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "Goldie"), recorder: recorder)

        await store.send(.binding(.set(\.creatureName, ""))) {
            $0.creatureName = ""
        }
        #expect(!store.state.canConfirm)
        // The line answers a refused Start tank, never an edit.
        #expect(!store.state.nameMissing)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A name typed answers the line, as a choice clears the pickers' line - and only a
    /// name: spaces leave it up, since Start tank would refuse them too.
    @Test("typing a name after a refused Start tank takes the line down; spaces leave it up")
    func typingANameClearsTheLine() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState()
        state.nameMissing = true
        state.nameRequests = 1
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.binding(.set(\.creatureName, "   "))) {
            $0.creatureName = "   "
        }
        #expect(store.state.nameMissing)

        await store.send(.binding(.set(\.creatureName, "Goldie"))) {
            $0.creatureName = "Goldie"
            $0.nameMissing = false
        }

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
        // `.confirmed`'s case-path Value is a non-Equatable five-tuple.
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: clamped,
            variantID: nil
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
                    .isPremium: .bool(false),
                    .usedSuggestion: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - Colour morph sheet

    /// The gate that lets the morph catalog ship ahead of its sprites. A
    /// catalog entry whose art is not on disk must not be offered - the app can
    /// never sell a creature it cannot draw - and no code change is needed when
    /// the art lands.
    @Test("a morph with no art on disk is not offered")
    func rowHiddenWhenArtIsMissing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            Self.makeState(),
            recorder: recorder,
            variantRepository: StubVariantRepository(
                variants: [CreatureVariant(id: "not-a-real-morph", speciesID: "goldfish")]
            )
        )

        await store.send(.onLoad)

        #expect(store.state.availableMorphs.isEmpty)
        #expect(!store.state.showsMorphRow)
        await store.finish()
        // No impression event: the row was never on screen.
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphViewed }
            return false
        })
    }

    /// A species with no morph at all - which is every premium species in v1,
    /// and will stay so until someone has costed on-demand resources.
    @Test("a species with no morph in the catalog is not offered one")
    func rowHiddenWhenSpeciesHasNoMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.onLoad)

        #expect(store.state.availableMorphs.isEmpty)
        await store.finish()
    }

    /// The row's only condition is that this species has a morph whose art has
    /// shipped. It used to wait on a StoreKit price as well, so a fetch that
    /// failed hid the row rather than showing an offer with no price on it.
    @Test("the row shows as soon as there is a morph to show, with nothing to wait for")
    func rowShowsAsSoonAsThereIsAMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let variants = [CreatureVariant(id: "shubunkin", speciesID: "goldfish")]
        let store = Self.makeStore(
            Self.makeState(),
            recorder: recorder,
            variantRepository: StubVariantRepository(variants: variants)
        )

        #expect(!store.state.showsMorphRow, "nothing resolved yet")
        await store.send(.onLoad) { $0.availableMorphs = variants }
        await store.receive(\.morphRowShown)

        #expect(store.state.showsMorphRow)
        await store.finish()
    }

    /// The naming step's morph-row impression - the denominator every downstream
    /// `morph_opened { morph_entry_point: creature_naming }` is read against.
    ///
    /// The exact payload is also what pins the absent `variant_id`. The event fires
    /// on the first load, before anything can have been chosen, so the only variety it
    /// could ever name was the row's preview - the species' first, by construction -
    /// and every naming impression in the app used to pile onto that one.
    @Test("the morph row's impression names its own surface and carries the whole payload")
    func morphRowImpressionCarriesEntryPoint() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState()
        state.availableMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        let store = Self.makeStore(state, recorder: recorder)
        // Read rather than asserted as a literal: the ordinal comes off a `@Shared`
        // slice this helper does not inject, so pinning a number here would make the
        // test depend on whatever the ambient store happens to hold.
        let ordinal = store.state.tankOrdinal

        await store.send(.morphRowShown)

        #expect(store.state.showsMorphRow)
        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .morphViewed,
                properties: [
                    // Constant, because this event is emitted from nowhere else - and
                    // carried for exactly that reason: without it the naming step's
                    // tap-through rate can only be computed by someone who already
                    // knows which feature file emits which event.
                    .morphEntryPoint: .string("creature_naming"),
                    .speciesId:   .string("goldfish"),
                    .morphChoiceCount: .int(2),
                    .tankOrdinal: .int(ordinal),
                    .isPremium:   .bool(false),
                ]
            )),
        ])
    }

    /// The choice the user made in the sheet is what rides into the confirm.
    @Test("the morph chosen in the sheet rides into the confirm")
    func chosenMorphRidesIntoTheConfirm() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(name: "Goldie")
        state.availableMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        state.reduce(chosenVariantID: "sarasa")

        let store = Self.makeStore(state, recorder: recorder)

        #expect(store.state.showsMorphRow)
        #expect(store.state.confirmedVariantID == "sarasa")

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie",
            variantID: "sarasa"
        ))
        await store.finish()
    }

    /// Being free is not the same as being chosen. Someone who never opens the
    /// sheet gets the canonical creature, which is the only honest answer once a
    /// species offers more than one morph - and the row being free for everyone
    /// makes that the rule rather than an edge case.
    @Test("a row nobody opened carries no morph into the confirm")
    func rowNotOpenedCarriesNothing() {
        var state = Self.makeState(name: "Goldie")
        state.availableMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]

        #expect(state.showsMorphRow)
        #expect(state.confirmedVariantID == nil)
    }

    /// The row asks the parent to present the sheet rather than presenting it
    /// itself: this screen is a navigation-stack element, and confirming a tank
    /// collapses that stack, cancelling the in-flight effects of everything
    /// removed - which would drop the sheet's `.applied` delegate on the very
    /// tap that sends it.
    @Test("tapping the row delegates the request upward rather than presenting anything")
    func rowTapDelegatesUpward() async {
        let recorder = RecordingAnalyticsProvider()
        let variants = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        var state = Self.makeState()
        state.availableMorphs = variants
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.morphRowTapped)
        await store.receive(\.delegate, .morphSheetRequested(species: Self.goldfish, variants: variants))
        await store.finish()

        // The sheet's own `.onLoad` is what reports the offer opened, so the
        // row must not report it too or every open would count twice.
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A subscriber is one of the two tiers that can reach this step - the
    /// other is somebody inside their grace - and the row behaves identically
    /// for both, because nothing about it is charged for either.
    @Test("a subscriber's row behaves exactly as anyone else's")
    func subscriberGetsMorphFree() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(name: "Goldie", entitlement: .lifetime)
        state.availableMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        state.reduce(chosenVariantID: "shubunkin")
        let store = Self.makeStore(state, recorder: recorder)

        #expect(store.state.showsMorphRow)
        #expect(store.state.confirmedVariantID == "shubunkin")

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie",
            variantID: "shubunkin"
        ))
        await store.finish()
    }

    /// The row is a preview of one morph even when several are on offer, so it
    /// has to show the one the sheet last confirmed - otherwise a user who
    /// chose the second morph would come back to a row still showing the first.
    @Test("the row previews the chosen morph, falling back to the first on offer")
    func rowPreviewsTheChosenMorph() {
        var state = Self.makeState()
        state.availableMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]

        #expect(state.previewVariant?.id == "shubunkin", "nothing chosen yet: the first on offer")

        state.reduce(chosenVariantID: "sarasa")
        #expect(state.previewVariant?.id == "sarasa")

        // A stale choice - the user backed up and picked another species - is
        // not in this species' offers, so the row falls back rather than
        // previewing a creature that is not on the screen.
        state.reduce(chosenVariantID: "cambodian")
        #expect(state.previewVariant?.id == "shubunkin")
    }

    // MARK: - confirmTapped

    @Test("confirmTapped emits delegate(.confirmed) carrying the selections; tracks confirmed")
    func confirmTappedEmitsDelegateAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "Marigold"), recorder: recorder)

        await store.send(.confirmTapped)
        // `Delegate` is Equatable but `.confirmed` carries four associated
        // values (a non-Equatable tuple), so assert at the `\.delegate` level
        // with the whole expected `Delegate` value rather than chaining into
        // `.confirmed` (whose case-path Value is the tuple).
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Marigold",
            variantID: nil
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
                    .isPremium: .bool(false),
                    .usedSuggestion: .bool(false),
                ]
            )),
        ])
    }

    /// The terminal step of a funnel read per tier, so a subscriber's confirm has to report
    /// it - a Freshwater goldfish is a tank either tier can start, which is exactly the case
    /// `theme` cannot tell apart.
    @Test("a subscriber's confirm reports is_premium=true")
    func confirmTappedBySubscriberReportsPremium() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            Self.makeState(name: "Marigold", entitlement: .lifetime),
            recorder: recorder
        )

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Marigold",
            variantID: nil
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
                    .isPremium: .bool(true),
                    .usedSuggestion: .bool(false),
                ]
            )),
        ])
    }

    @Test("confirmTapped trims surrounding whitespace from the name before emitting")
    func confirmTappedTrimsName() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "  Marigold  "), recorder: recorder)

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Marigold",
            variantID: nil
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
                    .isPremium: .bool(false),
                    .usedSuggestion: .bool(false),
                ]
            )),
        ])
    }

    /// Start tank is live, as the pickers' Continue is: a blank name is where every user
    /// starts, so a refused tap says what it waits for - and counts, because the count is
    /// the price of the field no longer opening filled in.
    @Test("confirmTapped with a blank name raises the line and asks for the keyboard; emits nothing; tracks the refusal", arguments: ["", "   "])
    func confirmTappedBlankNameRaisesTheLine(name: String) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: name), recorder: recorder)

        await store.send(.confirmTapped) {
            $0.nameMissing = true
            $0.nameRequests = 1
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerConfirmBlocked,
                properties: [
                    .theme:     .string("freshwater"),
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.journey.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    /// A second refusal with the line already up still asks for the keyboard: the morph
    /// row takes it down, and a refusal through its sheet would otherwise leave the user
    /// reading the line with nothing to answer it with.
    @Test("a second refusal counts again, so the keyboard comes back each time")
    func secondRefusalCountsAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.confirmTapped) {
            $0.nameMissing = true
            $0.nameRequests = 1
        }
        await store.send(.confirmTapped) {
            $0.nameRequests = 2
        }

        await store.finish()
    }

    /// The morph sheet's Raise this one confirms this step for the user, and can be tapped
    /// before anything is typed. The refusal keeps the morph and carries it, which is what
    /// says the sheet was the tap that met the empty field.
    @Test("a refusal with a morph chosen keeps the morph and reports it")
    func refusalWithAMorphCarriesIt() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState()
        state.availableMorphs = [CreatureVariant(id: "sarasa", speciesID: "goldfish")]
        state.reduce(chosenVariantID: "sarasa")
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.confirmTapped) {
            $0.nameMissing = true
            $0.nameRequests = 1
        }
        #expect(store.state.confirmedVariantID == "sarasa")

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerConfirmBlocked,
                properties: [
                    .theme:     .string("freshwater"),
                    .speciesId: .string("goldfish"),
                    .journeyId: .string(Self.journey.id),
                    .isPremium: .bool(false),
                    .variantId: .string("sarasa"),
                ]
            )),
        ])
    }

    /// Whether the suggestions are names people keep: the suggestion typed out, in any
    /// case, counts as taking it. The name itself never rides the event.
    @Test("confirming the suggestion typed out reports used_suggestion true")
    func confirmingTheSuggestionReportsIt() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(name: "goldie"), recorder: recorder)

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "goldie",
            variantID: nil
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
                    .isPremium: .bool(false),
                    .usedSuggestion: .bool(true),
                ]
            )),
        ])
    }

    /// The line goes down with the step it was raised on. Unreachable from the field, which
    /// takes it down as a name is typed, but a confirm that keeps a name never leaves it up.
    @Test("a confirm that keeps a name takes a line left up down with it")
    func confirmClearsTheLine() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(name: "Goldie")
        state.nameMissing = true
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.confirmTapped) {
            $0.nameMissing = false
        }
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie",
            variantID: nil
        ))

        await store.finish()
    }
}
