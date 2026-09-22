import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import SharedUI
import Testing

@testable import MorphOffer

/// The colour-morph sheet.
///
/// **This suite lost more than half its tests when the morph stopped costing
/// money**, and what went is worth naming so it is not re-derived: a price
/// fetch and its retry, four purchase outcomes (success with revenue, the
/// buyer's cancel, StoreKit's own refusal, Ask to Buy), a credit that skipped
/// the fetch, and the per-selection freeness that flipped the CTA between Apply
/// and Buy as the strip moved. None of it has a code path left. What remains is
/// the chooser: which entry the sheet opens on, whether the way back is
/// offered, and the funnel that says what anyone looked at.
@MainActor
struct MorphOfferFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")
    private static let sarasa = CreatureVariant(id: "sarasa", speciesID: "goldfish")
    /// The shipped shape: a species offers more than one morph, so the sheet
    /// carries a selector.
    private static let goldfishMorphs = [shubunkin, sarasa]

    private static func makeStore(
        variants: [CreatureVariant] = goldfishMorphs,
        entitlement: Entitlement = .notSubscribed,
        entryPoint: MorphOfferEntryPoint = .creatureNaming,
        selecting appliedVariantID: String? = nil,
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<MorphOfferFeature> {
        // The one place a non-optional state is needed, so the one place the
        // failable init has to be unwrapped. Bang rather than `try #require`
        // because making this helper throwing would put a `try` on every test
        // that calls it - and an empty roster here is a broken fixture, which
        // is exactly what a trap at construction should report.
        TestStore(
            initialState: MorphOfferFeature.State(
                species: goldfish,
                variants: variants,
                entryPoint: entryPoint,
                selecting: appliedVariantID,
                entitlement: Shared(value: entitlement)
            )!
        ) {
            MorphOfferFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    // MARK: - Opening

    @Test("onLoad reports the sheet opened and fetches nothing")
    func onLoadReportsTheOpen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        // No effect at all. While the morph was a purchase this returned a
        // StoreKit product fetch, which is why `.onLoad` used to be followed by
        // a `productResponse` here.
        await store.send(.onLoad) { $0.didLoad = true }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .isPremium: .bool(false),
            ])),
        ])
    }

    /// Opened over the creature-naming step, this sheet's content is built twice and
    /// `.onLoad` arrives twice with it - the naming screen is pushed above the Tank root the
    /// sheet is attached to. A device log shows `morph_offer_opened` and
    /// `$screen morph_offer` in pairs with nothing between them on every open made that way,
    /// against exactly one apiece from the tank's own morph button.
    ///
    /// It matters more than duplicate counting usually does: the whole argument for
    /// `morph_entry_point` existing is that the surfaces convert differently, and this
    /// doubled one of the denominators. Same defect, same route and same guard as
    /// `PaywallFeature.didLoad`, which found it first.
    @Test("a second onLoad reports nothing")
    func duplicateOnLoadIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        // The duplicate: no state change, nothing recorded.
        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .isPremium: .bool(false),
            ])),
        ])
    }

    /// `is_premium` decides nothing on this sheet - every morph is free to
    /// anyone who can reach it. It rides the open because under the hard paywall
    /// a `false` is somebody inside their grace, which is the one cohort worth
    /// splitting these events by while it drains.
    @Test("the open reports the tier without gating on it")
    func openReportsTheTier() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entitlement: .lifetime, recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(id: .morphOfferOpened, properties: [
            .speciesId: .string("goldfish"),
            .variantId: .string("shubunkin"),
            .morphEntryPoint: .string("creature_naming"),
            .isPremium: .bool(true),
        ]))))
    }

    /// Opened from a tank whose creature is already wearing a morph, the sheet
    /// has to open on THAT one. Falling back to the first entry describes a fish
    /// the user is not looking at, and the CTA would then re-apply the wrong
    /// variety.
    @Test("the sheet opens on the morph the creature is already wearing")
    func opensOnTheAppliedMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entryPoint: .tank, selecting: "sarasa", recorder: recorder)

        #expect(store.state.selectedVariantID == "sarasa")
        #expect(store.state.variant?.id == "sarasa")
        await store.finish()
    }

    /// Two different fallbacks, decided by whether a creature exists yet.
    ///
    /// Over a tank a stale id - a species changed under the sheet - has to land
    /// on the way back, because that is what the creature is actually wearing.
    /// At the naming step there is no way back to land on, so it falls through
    /// to the roster's first entry rather than leaving the sheet with nothing
    /// selected at all.
    @Test("an absent or unrecognised morph opens on canonical over a tank, and on the first at naming")
    func fallbackDependsOnWhetherACreatureExists() async {
        let recorder = RecordingAnalyticsProvider()

        let naming = Self.makeStore(recorder: recorder)
        #expect(naming.state.selectedVariantID == "shubunkin")

        let stale = Self.makeStore(entryPoint: .tank, selecting: "cambodian", recorder: recorder)
        #expect(stale.state.isCanonicalSelected)

        let canonicalTank = Self.makeStore(entryPoint: .tank, recorder: recorder)
        #expect(canonicalTank.state.isCanonicalSelected)

        for store in [naming, stale, canonicalTank] { await store.finish() }
    }

    // MARK: - The way back

    /// **The rule reversed when the morph became free.** It used to be "only
    /// once this tank has a morph to take off" - one worn now, or one bought and
    /// since reverted - because a reverted morph had to stay free to put back on
    /// and the sheet had to remember that. With nothing to remember, the way
    /// back is offered wherever a creature exists, which is every surface but
    /// the naming step.
    @Test("the way back is offered over a tank and never at the naming step")
    func canonicalIsOfferedWhereverACreatureExists() async {
        let recorder = RecordingAnalyticsProvider()
        // Typed locals rather than array literals inline: `#expect` type-checks
        // its operands separately, so a bare `["shubunkin", "sarasa"]` would
        // settle on `[String]` and refuse to compare with `[String?]`.
        let morphsOnly: [String?] = ["shubunkin", "sarasa"]
        let withWayBack: [String?] = [nil, "shubunkin", "sarasa"]

        // The naming step: nothing raised, so the entry would be an option to
        // keep what you have and the dismiss button already says that in words.
        let naming = Self.makeStore(recorder: recorder)
        #expect(!naming.state.offersCanonical)
        #expect(naming.state.selectorOptions == morphsOnly)

        // A running tank that has never had a morph. This is the case that
        // changed: it used to be refused the entry and so opened on a variety
        // the creature was not wearing.
        let untouched = Self.makeStore(entryPoint: .tank, recorder: recorder)
        #expect(untouched.state.offersCanonical)
        #expect(untouched.state.selectorOptions == withWayBack)
        #expect(untouched.state.isCanonicalSelected)

        // Wearing one. Canonical leads the strip, and the sheet still opens on
        // the morph the creature is actually in.
        let wearing = Self.makeStore(entryPoint: .tank, selecting: "shubunkin", recorder: recorder)
        #expect(wearing.state.offersCanonical)
        #expect(wearing.state.selectorOptions == withWayBack)
        #expect(wearing.state.selectedVariantID == "shubunkin")

        // Reached from a variety's encyclopedia entry, which routes to the tank.
        let encyclopedia = Self.makeStore(entryPoint: .encyclopedia, recorder: recorder)
        #expect(encyclopedia.state.offersCanonical)

        for store in [naming, untouched, wearing, encyclopedia] { await store.finish() }
    }

    /// The point of the whole entry: a morph can be taken back off, and the
    /// delegate's nil payload is what tells the tank to do it - as distinct from
    /// `.dismissed`, which changes nothing.
    @Test("reverting applies no morph")
    func revertingAppliesNoMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entryPoint: .tank, selecting: "shubunkin", recorder: recorder)

        await store.send(.variantSelected(nil)) { $0.selectedVariantID = nil }
        #expect(store.state.isCanonicalSelected)
        #expect(store.state.variant == nil, "there is no morph to describe")

        await store.send(.applyTapped)
        let noMorph: String? = nil
        await store.receive(\.delegate.applied, noMorph)
        await store.finish()
    }

    /// Events that can fire while the way back is selected name no morph at all,
    /// rather than naming one with a blank id that would read as its own variety
    /// in a breakdown.
    @Test("events fired from the way back carry no variant id")
    func canonicalEventsNameNoMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entryPoint: .tank, selecting: "sarasa", recorder: recorder)

        await store.send(.variantSelected(nil)) { $0.selectedVariantID = nil }
        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)
        await store.finish()

        let tracked = await recorder.commands.compactMap { command -> AnalyticsEvent? in
            if case let .track(event) = command { return event }
            return nil
        }
        #expect(!tracked.isEmpty)
        for event in tracked {
            #expect(
                event.properties[.variantId] == nil,
                "\(event.id) named a variety while the way back was selected"
            )
        }
    }

    // MARK: - Selector

    @Test("moving the selector reports the variety it moved TO")
    func selectingAMorphIsReported() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entryPoint: .tank, selecting: "shubunkin", recorder: recorder)

        await store.send(.variantSelected("sarasa")) { $0.selectedVariantID = "sarasa" }
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .morphVariantSelected, properties: [
                .speciesId: .string("goldfish"),
                // The new selection. The closure runs before the base reducer,
                // so the state it reads still names shubunkin - reporting that
                // would name the morph being left on every single tap.
                .variantId: .string("sarasa"),
                .morphEntryPoint: .string("tank"),
            ])),
        ])
    }

    /// The reducer writes the same value, so the tap changed no selection.
    /// Counting it would inflate a per-variety breakdown with taps that did
    /// nothing - and the ringed thumbnail is the largest target on the strip.
    @Test("re-tapping the entry already selected reports nothing")
    func reselectingTheSameMorphIsNotReported() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        #expect(store.state.selectedVariantID == "shubunkin", "the sheet opens on the first entry")
        await store.send(.variantSelected("shubunkin"))
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A picker of one is furniture, so a sheet with a single entry shows none -
    /// and it still works, because the selection is just that entry. What counts
    /// is entries rather than morphs: the way back is one of them.
    @Test("the selector shows only when there is more than one entry to pick")
    func singleMorphShowsNoSelector() async {
        let recorder = RecordingAnalyticsProvider()

        let one = Self.makeStore(variants: [Self.shubunkin], recorder: recorder)
        #expect(!one.state.showsSelector)
        #expect(one.state.variant?.id == "shubunkin")

        let two = Self.makeStore(recorder: recorder)
        #expect(two.state.showsSelector)

        // One morph and the way back off it is two entries, so the strip comes
        // back - the rule is about how many choices there are, not how many
        // morphs the species has.
        let onePlusWayBack = Self.makeStore(
            variants: [Self.shubunkin],
            entryPoint: .tank,
            selecting: "shubunkin",
            recorder: recorder
        )
        #expect(onePlusWayBack.state.showsSelector)

        for store in [one, two, onePlusWayBack] { await store.finish() }
    }

    // MARK: - Confirming and declining

    @Test("applying hands the parent the selected morph")
    func applyingSendsTheSelection() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.variantSelected("sarasa")) { $0.selectedVariantID = "sarasa" }
        await store.send(.applyTapped)
        await store.receive(\.delegate.applied, "sarasa")
        await store.finish()
    }

    @Test("keeping the standard look dismisses and is recorded as a decline")
    func keepCanonicalDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        // The denominator the funnel needs: without this, a sheet that is
        // opened and closed leaves no trace at all.
        #expect(recorded == [.track(.init(
            id: .morphDeclined,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))])
    }

    /// The sheet is opened from three surfaces, and the whole reason the tank's
    /// morph button was built is the guess that it converts better than a screen
    /// that opens once per tank. One merged count cannot report that, so every
    /// event in the funnel names where it came from.
    @Test("every tracked event names the surface the sheet was opened from")
    func entryPointRidesTheWholeFunnel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(entryPoint: .tank, selecting: "shubunkin", recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.send(.variantSelected("sarasa")) { $0.selectedVariantID = "sarasa" }
        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)
        await store.finish()

        let tracked = await recorder.commands.compactMap { command -> AnalyticsEvent? in
            if case let .track(event) = command { return event }
            return nil
        }
        #expect(!tracked.isEmpty)
        for event in tracked {
            #expect(
                event.properties[.morphEntryPoint] == .string("tank"),
                "\(event.id) does not say which surface it came from"
            )
        }
    }
}
