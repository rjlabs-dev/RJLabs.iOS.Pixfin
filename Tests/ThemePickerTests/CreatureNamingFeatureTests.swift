import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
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
        pendingMorph: PendingMorph? = nil,
        entitlement: Entitlement = .notSubscribed
    ) -> CreatureNamingFeature.State {
        var state = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: journey,
            species: goldfish,
            // Isolated per state, so a credit written by one test cannot leak
            // into the next through the on-disk slice.
            pendingMorph: Shared(value: pendingMorph),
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
        variantRepository: any VariantRepository & Sendable = StubVariantRepository(),
        morphPurchaseService: any MorphPurchaseService & Sendable = UnimplementedMorphPurchaseService()
    ) -> TestStoreOf<CreatureNamingFeature> {
        TestStore(initialState: state) {
            CreatureNamingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.variantRepository = variantRepository
            $0.morphPurchaseService = morphPurchaseService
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

    // MARK: - Colour morph offer

    /// The gate that lets the morph catalog ship ahead of its sprites. A
    /// catalog entry whose art is not on disk must not be offered - the app can
    /// never sell a creature it cannot draw - and no code change is needed when
    /// the art lands.
    @Test("a morph with no art on disk is not offered")
    func offerHiddenWhenArtIsMissing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            Self.makeState(),
            recorder: recorder,
            variantRepository: StubVariantRepository(
                variants: [CreatureVariant(id: "not-a-real-morph", speciesID: "goldfish")]
            )
        )

        await store.send(.onLoad)

        #expect(store.state.offers.isEmpty)
        #expect(!store.state.showsMorphRow)
        await store.finish()
        // No impression event: the row was never on screen.
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphOfferViewed }
            return false
        })
    }

    /// A species with no morph at all - which is every premium species in v1,
    /// and will stay so until someone has costed on-demand resources.
    @Test("a species with no morph in the catalog is not offered one")
    func offerHiddenWhenSpeciesHasNoMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.makeState(), recorder: recorder)

        await store.send(.onLoad)

        #expect(store.state.offers.isEmpty)
        await store.finish()
    }

    /// The row is hidden when the price will not load, so someone who came here
    /// to name a fish is never shown an offer with no price on it.
    @Test("a price that fails to load hides the row")
    func offerHiddenWhenPriceFails() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState()
        state.offers = [CreatureVariant(id: "shubunkin", speciesID: "goldfish")]
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.morphProductResponse(nil))

        #expect(!store.state.showsMorphRow)
        #expect(store.state.confirmedVariantID == nil)
        await store.finish()
    }

    /// The naming step's morph-row impression - the denominator every downstream
    /// `morph_offer_opened { morph_entry_point: creature_naming }` is read against.
    ///
    /// The exact payload is also what pins the absent `variant_id`. The event fires
    /// on the first load, before anything can have been chosen, so the only variety it
    /// could ever name was the row's preview - the species' first, by construction -
    /// and every naming impression in the app used to pile onto that one.
    @Test("the morph row's impression names its own surface and carries the whole payload")
    func morphRowImpressionCarriesEntryPoint() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState()
        state.offers = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        let store = Self.makeStore(state, recorder: recorder)
        // Read rather than asserted as a literal: the ordinal comes off a `@Shared`
        // slice this helper does not inject, so pinning a number here would make the
        // test depend on whatever the ambient store happens to hold.
        let ordinal = store.state.tankOrdinal

        await store.send(.morphProductResponse("$0.99")) {
            $0.morphPrice = "$0.99"
        }

        #expect(store.state.showsMorphRow)
        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .morphOfferViewed,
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
                    .hasCredit:   .bool(false),
                ]
            )),
        ])
    }

    /// A credit makes a morph free, but it does not pick one. With two on offer
    /// there is nothing to auto-apply, so the choice the user made in the sheet
    /// is what rides into the confirm - the credit's own `variantID` is only a
    /// hint and is deliberately ignored here.
    @Test("the morph chosen in the sheet rides into the confirm, not the credit's hint")
    func chosenMorphRidesIntoTheConfirm() async {
        let recorder = RecordingAnalyticsProvider()
        // The credit names a morph belonging to another species entirely.
        var state = Self.makeState(
            name: "Goldie",
            pendingMorph: PendingMorph(variantID: "cambodian", transactionID: 7)
        )
        state.offers = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        state.reduce(chosenVariantID: "sarasa")

        let store = Self.makeStore(state, recorder: recorder)

        #expect(store.state.hasCredit)
        #expect(store.state.showsMorphRow, "a credit needs no price to show the row")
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
    /// sheet gets the canonical creature, which is the only honest answer once
    /// a species offers more than one morph.
    @Test("a credit with nothing chosen carries no morph into the confirm")
    func creditWithoutAChoiceCarriesNothing() {
        var state = Self.makeState(
            name: "Goldie",
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 7)
        )
        state.offers = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]

        #expect(state.morphIsFree)
        #expect(state.confirmedVariantID == nil)
    }

    /// The row asks the parent to present the sheet rather than presenting it
    /// itself: this screen is a navigation-stack element, and confirming a tank
    /// collapses that stack, cancelling the in-flight effects of everything
    /// removed - which would cancel a purchase after StoreKit had charged.
    @Test("tapping the row delegates the request upward rather than presenting anything")
    func rowTapDelegatesUpward() async {
        let recorder = RecordingAnalyticsProvider()
        let variants = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        var state = Self.makeState()
        state.offers = variants
        let store = Self.makeStore(state, recorder: recorder)

        await store.send(.morphRowTapped)
        await store.receive(\.delegate, .morphOfferRequested(species: Self.goldfish, variants: variants))
        await store.finish()

        // The sheet's own `.onLoad` is what reports the offer opened, so the
        // row must not report it too or every open would count twice.
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A subscriber is never charged: the row reads as included, no price is
    /// fetched, and the morph they picked rides into the confirm without a
    /// credit ever existing. Premium makes a morph free; it still does not pick
    /// one, which is why the choice has to be set here too.
    @Test("a subscriber gets the morph free, with no price fetch and no credit")
    func subscriberGetsMorphFree() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(name: "Goldie", entitlement: .lifetime)
        state.offers = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]
        state.reduce(chosenVariantID: "shubunkin")
        let store = Self.makeStore(
            state,
            recorder: recorder,
            // A product fetch here would fail the test: nothing to price.
            morphPurchaseService: UnimplementedMorphPurchaseService()
        )

        #expect(store.state.morphIsFree)
        #expect(!store.state.hasCredit, "premium is free on its own account, not via a credit")
        #expect(store.state.showsMorphRow, "no price needed to show the row")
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
        state.offers = [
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

    /// A free user with no credit gets nothing until they pay, which is the
    /// whole point of the rung.
    @Test("a free user without a credit carries no variant into the confirm")
    func freeUserWithoutCreditGetsNoMorph() {
        var state = Self.makeState(name: "Goldie")
        state.offers = [CreatureVariant(id: "shubunkin", speciesID: "goldfish")]

        #expect(!state.morphIsFree)
        #expect(state.confirmedVariantID == nil)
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
            name: "Goldie",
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
            Self.makeState(name: "Goldie", entitlement: .lifetime),
            recorder: recorder
        )

        await store.send(.confirmTapped)
        await store.receive(\.delegate, .confirmed(
            theme: .freshwater,
            journey: Self.journey,
            species: Self.goldfish,
            name: "Goldie",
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
            name: "Goldie",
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
