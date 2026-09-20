import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Paywall
import Sharing
import SharedUI
import Testing

@testable import MorphOffer

@MainActor
struct MorphOfferFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")
    private static let sarasa = CreatureVariant(id: "sarasa", speciesID: "goldfish")
    /// The shipped shape: a species offers more than one morph, so the sheet
    /// carries a selector and the first entry is what it opens on.
    private static let goldfishMorphs = [shubunkin, sarasa]

    private static let price = MorphProductInfo(
        displayPrice: "$0.99",
        price: 0.99,
        currencyCode: "USD"
    )

    private static func makeStore(
        service: StubMorphPurchase = StubMorphPurchase(),
        variants: [CreatureVariant] = goldfishMorphs,
        credit: PendingMorph? = nil,
        entitlement: Entitlement = .notSubscribed,
        entryPoint: MorphOfferEntryPoint = .creatureNaming,
        ownedVariantIDs: Set<String> = [],
        selecting appliedVariantID: String? = nil,
        recorder: RecordingAnalyticsProvider
    ) -> (TestStoreOf<MorphOfferFeature>, Shared<PendingMorph?>) {
        let shared = Shared<PendingMorph?>(value: credit)
        var service = service
        service.credit = shared
        // The one place a non-optional state is needed, so the one place the
        // failable init has to be unwrapped. Bang rather than `try #require`
        // because making this helper throwing would put a `try` on every test
        // that calls it - and an empty roster here is a broken fixture, which
        // is exactly what a trap at construction should report.
        let store = TestStore(
            initialState: MorphOfferFeature.State(
                species: goldfish,
                variants: variants,
                entryPoint: entryPoint,
                ownedVariantIDs: ownedVariantIDs,
                selecting: appliedVariantID,
                pendingMorph: shared,
                entitlement: Shared(value: entitlement)
            )!
        ) {
            MorphOfferFeature()
        } withDependencies: {
            $0.morphPurchaseService = service
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        return (store, shared)
    }

    // MARK: - Price

    @Test("onLoad fetches the price and reports the sheet opened")
    func onLoadFetchesPrice() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) {
            $0.productInfo = Self.price
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .hasCredit: .bool(false),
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
    /// `morph_entry_point` existing is that the two surfaces convert differently, and this
    /// doubled one of the two denominators. Same defect, same route and same guard as
    /// `PaywallFeature.didLoad`, which found it first.
    @Test("a second onLoad reports nothing and asks StoreKit nothing")
    func duplicateOnLoadIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) {
            $0.productInfo = Self.price
        }
        // The duplicate: no state change, no second price fetch, nothing recorded. A second
        // `productResponse` would fail this test on its own, since none is expected.
        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .hasCredit: .bool(false),
                .isPremium: .bool(false),
            ])),
        ])
    }

    /// The CTA had a branch for "free" and a branch for "priced" and nothing
    /// else, so a chargeable sheet drew no button at all until StoreKit
    /// answered - which, with no subscribers, is every single open.
    @Test("the CTA is loading from the open until the price lands")
    func ctaIsLoadingUntilThePriceLands() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        #expect(store.state.ctaState == .loading)
        await store.send(.onLoad) { $0.didLoad = true }
        #expect(store.state.ctaState == .loading)

        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        #expect(store.state.ctaState == .priced("$0.99"))
        await store.finish()
    }

    @Test("a price that will not load raises no alert, and offers a retry")
    func priceFailureOffersARetry() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.failure) { $0.priceUnavailable = true }

        // No alert: someone who came here to name a fish should not be
        // interrupted because StoreKit was slow.
        #expect(store.state.productInfo == nil)
        #expect(store.state.errorAlert.alert == nil)
        // But the sheet does say so, and gives them something to tap. This used
        // to render no CTA and no explanation, which reads as broken - and a
        // product not yet live in App Store Connect lands here every time.
        #expect(store.state.ctaState == .unavailable)
        await store.finish()
    }

    @Test("retrying asks again, and shows the spinner rather than the failure while it does")
    func retryAsksAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.failure) { $0.priceUnavailable = true }

        await store.send(.retryPriceTapped) {
            $0.priceUnavailable = false
        }
        #expect(store.state.ctaState == .loading)

        await store.receive(\.productResponse.failure) { $0.priceUnavailable = true }
        #expect(store.state.ctaState == .unavailable)
        await store.finish()
    }

    @Test("an unspent credit skips the price fetch entirely")
    func creditSkipsPriceFetch() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            // A product fetch here would throw and fail the test: a credit in
            // hand needs no price.
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        #expect(store.state.hasCredit)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .hasCredit: .bool(true),
                .isPremium: .bool(false),
            ])),
        ])
    }

    // MARK: - Choice

    /// The selector is the whole reason a species may carry more than one
    /// morph, so what it selects has to reach the charge, the credit and the
    /// delegate alike - not just the sprite on screen.
    @Test("the selected morph is the one bought, credited and applied")
    func selectingAMorphChangesWhatIsBought() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }

        #expect(store.state.variant?.id == "shubunkin", "the sheet opens on the first entry")
        await store.send(.variantSelected("sarasa")) { $0.selectedVariantID = "sarasa" }
        #expect(store.state.variant?.id == "sarasa")

        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.success) {
            $0.isPurchasing = false
            $0.$pendingMorph.withLock { $0 = PendingMorph(variantID: "sarasa", transactionID: 42) }
        }
        await store.receive(\.delegate.applied, "sarasa")

        await store.finish()
        #expect(credit.wrappedValue?.variantID == "sarasa")

        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseTapped,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("sarasa"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))))
        // And nothing still reports the morph the sheet merely opened on.
        #expect(!recorded.contains { command in
            if case let .track(event) = command, event.id != .morphOfferOpened {
                return event.properties[.variantId] == .string("shubunkin")
            }
            return false
        })
    }

    /// Until this event the funnel saw two morphs per sheet - the one it opened
    /// on and the one that was bought - so every variety considered in between
    /// was invisible, and a sheet browsed end to end and closed reported
    /// interest in nothing.
    @Test("moving the selector reports the variety it moved TO")
    func selectingAMorphIsReported() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(entryPoint: .tank, recorder: recorder)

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
        let (store, _) = Self.makeStore(recorder: recorder)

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

        let (one, _) = Self.makeStore(variants: [Self.shubunkin], recorder: recorder)
        #expect(!one.state.showsSelector)
        #expect(one.state.variant?.id == "shubunkin")

        let (two, _) = Self.makeStore(recorder: recorder)
        #expect(two.state.showsSelector)

        // One morph and the way back off it is two entries, so the strip comes
        // back - the rule is about how many choices there are, not how many
        // morphs the species has.
        let (onePlusWayBack, _) = Self.makeStore(
            variants: [Self.shubunkin],
            entryPoint: .tank,
            ownedVariantIDs: ["shubunkin"],
            selecting: "shubunkin",
            recorder: recorder
        )
        #expect(onePlusWayBack.state.showsSelector)
        await onePlusWayBack.finish()
    }

    /// The sheet is opened from two surfaces, and the whole reason the tank's
    /// morph button was built is the guess that it converts better than a
    /// screen that opens once per tank. One merged count cannot report that, so
    /// every event in the funnel names where it came from.
    @Test("every tracked event names the surface the sheet was opened from")
    func entryPointRidesTheWholeFunnel() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(entryPoint: .tank, recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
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

    /// Opened from a tank whose creature is already wearing a morph, the sheet
    /// has to open on THAT one. Falling back to the first entry describes a fish
    /// the user is not looking at, and the CTA would then re-apply the wrong
    /// variety - which on an unowned one is a charge they did not ask for.
    @Test("the sheet opens on the morph the creature is already wearing")
    func opensOnTheAppliedMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            entryPoint: .tank,
            ownedVariantIDs: ["sarasa"],
            selecting: "sarasa",
            recorder: recorder
        )

        #expect(store.state.selectedVariantID == "sarasa")
        #expect(store.state.variant?.id == "sarasa")
        #expect(store.state.morphIsFree, "and it is the one they already bought")
        await store.finish()
    }

    /// The naming step passes nothing, and a stale id - the user backed up and
    /// chose another species - must not leave the sheet with no selection at all.
    @Test("with nothing applied, or something unrecognised, the sheet opens on the first")
    func fallsBackToTheFirstEntry() async {
        let recorder = RecordingAnalyticsProvider()

        let (naming, _) = Self.makeStore(recorder: recorder)
        #expect(naming.state.selectedVariantID == "shubunkin")

        let (stale, _) = Self.makeStore(
            entryPoint: .tank,
            selecting: "cambodian",
            recorder: recorder
        )
        #expect(stale.state.selectedVariantID == "shubunkin")
        await naming.finish()
        await stale.finish()
    }

    // MARK: - Purchase

    @Test("a successful purchase writes the credit, dismisses, and reports revenue")
    func purchaseSucceeds() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }

        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.success) {
            $0.isPurchasing = false
            // Written by the service during the effect, not by the reducer -
            // asserted here because TestStore requires shared-state changes to
            // be accounted for wherever they land.
            $0.$pendingMorph.withLock { $0 = PendingMorph(variantID: "shubunkin", transactionID: 42) }
        }
        await store.receive(\.delegate.applied, "shubunkin")

        await store.finish()
        #expect(credit.wrappedValue?.transactionID == 42)

        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseSucceeded,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .revenue:   .decimal(0.99),
                .currency:  .string("USD"),
            ]
        ))))
    }

    @Test("backing out of Apple's sheet is recorded but raises no alert")
    func purchaseCancelledIsNotAnError() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.cancelled),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) { $0.isPurchasing = false }

        #expect(store.state.errorAlert.alert == nil)
        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseCancelled,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))))
    }

    /// The same StoreKit answer arriving as a throw rather than a result means the
    /// sheet never opened, so unlike the test above this is a failure: it alerts,
    /// and it reports a code naming it instead of passing silently as a buyer who
    /// changed their mind. This path has never run in production - nobody has
    /// reached Buy - so it is instrumented before it has to be diagnosed.
    @Test("a StoreKit-side cancel alerts and reports its own code, not a user cancel")
    func storeKitCancelIsNotAUserCancel() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.storeKitCancelled),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) { $0.isPurchasing = false }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: MorphOfferFeature.errorTitle,
                message: MorphOfferFeature.errorMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseFailed,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                // Pinned literally: the string ships into event payloads, so a
                // rename must fail here rather than split the metric's history.
                .errorCode: .string("storekit_cancelled"),
            ]
        ))))
        // And emphatically not the silent cancel it used to be recorded as.
        let trackedIDs = recorded.compactMap { command -> AnalyticsEventId? in
            if case let .track(event) = command { return event.id }
            return nil
        }
        #expect(!trackedIDs.contains(.morphPurchaseCancelled))
    }

    /// Ask to Buy. The sheet must not treat this as a failure and must not
    /// block the flow: a morph that arrives after a tank has started is
    /// unusable for that tank's whole life, because mid-tank abandonment is
    /// forbidden - so it waits for the next one and the copy says so.
    @Test("a pending purchase reports its own event and shows the awaiting-approval copy")
    func purchasePendingIsItsOwnState() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.pending),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) {
            $0.isPurchasing = false
            $0.isAwaitingApproval = true
        }

        #expect(store.state.errorAlert.alert == nil)
        // And the CTA is now inert, so a second tap cannot double-charge while
        // the first is waiting on a parent.
        #expect(!store.state.canBuy)
        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchasePending,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))))
    }

    @Test("any other failure alerts and reports a stable error code")
    func purchaseFailureAlerts() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.unknown),
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) { $0.isPurchasing = false }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: MorphOfferFeature.errorTitle,
                message: MorphOfferFeature.errorMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseFailed,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
                .errorCode: .string(SubscriptionError.analyticsCode(for: SubscriptionError.unknown)),
            ]
        ))))
    }

    /// With a credit in hand the CTA applies it rather than charging again -
    /// the guard that stops a second consumable being bought while the first is
    /// still unspent, which would orphan a paid transaction.
    @Test("buyTapped with a credit in hand dismisses without purchasing")
    func buyWithCreditAppliesRatherThanCharges() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            // A purchase attempt here would throw and fail the test.
            service: StubMorphPurchase(purchaseError: StubError.boom),
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            recorder: recorder
        )

        await store.send(.buyTapped)
        await store.receive(\.delegate.applied, "shubunkin")

        await store.finish()
        let recorded = await recorder.commands
        // No purchase-tapped event: nothing was bought.
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphPurchaseTapped }
            return false
        })
    }

    /// $0.99 buys ONE morph, so freeness moves with the selector: the variety
    /// this tank already bought applies for nothing, and the one beside it is a
    /// second purchase. Read as a per-tank flag instead, the sheet hands out
    /// every other variety free after the first sale.
    @Test("a morph already bought applies free; the one beside it still charges")
    func freenessFollowsTheSelection() async {
        let recorder = RecordingAnalyticsProvider()
        // Wearing the one it bought, which is the shape a tank is actually in
        // after a purchase - and what keeps the sheet opening on the morph
        // rather than on the way back off it.
        let (store, credit) = Self.makeStore(
            entryPoint: .tank,
            ownedVariantIDs: ["shubunkin"],
            selecting: "shubunkin",
            recorder: recorder
        )

        // A price is still fetched, because a selection that costs money is one
        // tap away - skipping it would leave the Buy button with nothing to draw.
        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        #expect(store.state.morphIsFree, "the sheet opens on the owned one")
        #expect(!store.state.showsPremiumUpsell)

        await store.send(.variantSelected("sarasa")) { $0.selectedVariantID = "sarasa" }
        #expect(!store.state.morphIsFree, "a different variety is a second purchase")
        #expect(store.state.showsPremiumUpsell)

        await store.send(.variantSelected("shubunkin")) { $0.selectedVariantID = "shubunkin" }
        await store.send(.buyTapped)
        await store.receive(\.delegate.applied, "shubunkin")
        await store.finish()

        #expect(credit.wrappedValue == nil, "re-selecting an owned morph buys nothing")
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command {
                return [.morphPurchaseTapped, .morphPurchaseSucceeded].contains(event.id)
            }
            return false
        })
    }

    // MARK: - The way back

    /// The strip carries the species' own colouring only once the tank has a
    /// morph to come back from. Before that the creature already is canonical,
    /// so the entry would offer to keep what you have - which the dismiss button
    /// underneath already says in words.
    @Test("the way back appears only once this tank has a morph to take off")
    func canonicalIsOfferedOnlyAfterAMorph() async {
        let recorder = RecordingAnalyticsProvider()
        // Typed locals rather than array literals inline: `#expect` type-checks
        // its operands separately, so a bare `["shubunkin", "sarasa"]` would
        // settle on `[String]` and refuse to compare with `[String?]`.
        let morphsOnly: [String?] = ["shubunkin", "sarasa"]
        let withWayBack: [String?] = [nil, "shubunkin", "sarasa"]

        // The naming step: nothing raised, nothing bought.
        let (naming, _) = Self.makeStore(recorder: recorder)
        #expect(!naming.state.offersCanonical)
        #expect(naming.state.selectorOptions == morphsOnly)

        // A running tank that has never had one.
        let (untouched, _) = Self.makeStore(entryPoint: .tank, recorder: recorder)
        #expect(!untouched.state.offersCanonical)

        // Wearing one. Canonical leads the strip, and the sheet still opens on
        // the morph the creature is actually in.
        let (wearing, _) = Self.makeStore(
            entryPoint: .tank,
            ownedVariantIDs: ["shubunkin"],
            selecting: "shubunkin",
            recorder: recorder
        )
        #expect(wearing.state.offersCanonical)
        #expect(wearing.state.selectorOptions == withWayBack)
        #expect(wearing.state.selectedVariantID == "shubunkin")

        // Bought one and already taken it off. The entry has to survive that or
        // the sheet would re-open describing a morph the fish is not wearing.
        let (reverted, _) = Self.makeStore(
            entryPoint: .tank,
            ownedVariantIDs: ["shubunkin"],
            recorder: recorder
        )
        #expect(reverted.state.offersCanonical)
        #expect(reverted.state.isCanonicalSelected)

        // A subscriber records no purchase, so the morph they are wearing is the
        // only thing that can offer them the way off it.
        let (subscriber, _) = Self.makeStore(
            entitlement: .lifetime,
            entryPoint: .tank,
            selecting: "sarasa",
            recorder: recorder
        )
        #expect(subscriber.state.offersCanonical)

        for store in [naming, untouched, wearing, reverted, subscriber] {
            await store.finish()
        }
    }

    /// The point of the whole entry: a morph can be taken back off. Nothing is
    /// charged, no credit is spent, and the tank keeps its record of what it
    /// bought - which is what makes putting the morph back on free.
    @Test("reverting applies no morph, charges nothing and spends no credit")
    func revertingCostsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(
            credit: PendingMorph(variantID: nil, transactionID: 7),
            entryPoint: .tank,
            ownedVariantIDs: ["shubunkin"],
            selecting: "shubunkin",
            recorder: recorder
        )

        await store.send(.variantSelected(nil)) { $0.selectedVariantID = nil }
        #expect(store.state.isCanonicalSelected)
        #expect(store.state.morphIsFree)
        #expect(store.state.variant == nil, "there is no morph to describe")
        #expect(!store.state.showsPremiumUpsell, "there is nothing to make free")

        await store.send(.buyTapped)
        // The payload is the assertion: nil is what tells the tank to take the
        // morph off, as distinct from `.dismissed`, which changes nothing.
        let noMorph: String? = nil
        await store.receive(\.delegate.applied, noMorph)
        await store.finish()

        #expect(
            credit.wrappedValue?.transactionID == 7,
            "an unspent credit is left standing - taking a morph off buys nothing"
        )
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command {
                return [.morphPurchaseTapped, .morphPurchaseSucceeded].contains(event.id)
            }
            return false
        })
    }

    /// Events that can fire while the way back is selected name no morph at all,
    /// rather than naming one with a blank id that would read as its own variety
    /// in a breakdown.
    @Test("events fired from the way back carry no variant id")
    func canonicalEventsNameNoMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            entitlement: .lifetime,
            entryPoint: .tank,
            selecting: "sarasa",
            recorder: recorder
        )

        #expect(
            store.state.showsPremiumIncludedNote,
            "on a morph, premium is why it costs nothing"
        )

        await store.send(.variantSelected(nil)) { $0.selectedVariantID = nil }
        // The note follows the selection off the morph. Taking one off is free
        // on nobody's account, so crediting the subscription for it would claim
        // a benefit for the one action premium has nothing to do with.
        #expect(!store.state.showsPremiumIncludedNote)
        #expect(!store.state.showsPremiumUpsell, "and there is still nothing to sell them")

        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)
        await store.finish()

        let recorded = await recorder.commands
        // Selecting the way back is still a selection, and it names no morph:
        // assigning nil removes the key rather than blanking it.
        #expect(recorded.contains(.track(.init(
            id: .morphVariantSelected,
            properties: [
                .speciesId: .string("goldfish"),
                .morphEntryPoint: .string("tank"),
            ]
        ))))
        #expect(recorded.contains(.track(.init(
            id: .morphDeclined,
            properties: [
                .speciesId: .string("goldfish"),
                .morphEntryPoint: .string("tank"),
            ]
        ))))
    }

    // MARK: - Premium

    /// A subscriber is never charged for a morph - it is part of what premium
    /// buys - so the sheet fetches no price and the CTA applies rather than
    /// sells.
    @Test("a subscriber is not charged and no price is fetched")
    func subscriberIsNotCharged() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(
            // A product fetch here would throw and fail the test.
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            entitlement: .lifetime,
            recorder: recorder
        )

        await store.send(.onLoad) { $0.didLoad = true }
        #expect(store.state.morphIsFree)
        #expect(store.state.productInfo == nil)
        // And no upsell: telling a subscriber to subscribe is noise.
        #expect(!store.state.showsPremiumUpsell)

        await store.send(.buyTapped)
        await store.receive(\.delegate.applied, "shubunkin")
        await store.finish()

        // Nothing was bought, and no credit was created or spent.
        #expect(credit.wrappedValue == nil)
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command {
                return [.morphPurchaseTapped, .morphPurchaseSucceeded].contains(event.id)
            }
            return false
        })
    }

    /// Someone who subscribed while holding an unspent credit keeps it. They
    /// did not use it, and it is waiting if they ever lapse.
    @Test("a subscriber's unspent credit is left untouched")
    func subscriberDoesNotSpendACredit() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            entitlement: .lifetime,
            recorder: recorder
        )

        await store.send(.buyTapped)
        await store.receive(\.delegate.applied, "shubunkin")
        await store.finish()

        #expect(credit.wrappedValue?.transactionID == 42)
    }

    /// The one cohort the upsell is for: someone who would otherwise pay.
    @Test("only a paying free user is told a subscription makes morphs free")
    func upsellShownOnlyToPayingUsers() async {
        let recorder = RecordingAnalyticsProvider()

        let (paying, _) = Self.makeStore(recorder: recorder)
        #expect(paying.state.showsPremiumUpsell)

        let (subscriber, _) = Self.makeStore(entitlement: .lifetime, recorder: recorder)
        #expect(!subscriber.state.showsPremiumUpsell)

        // Holding a credit: they already paid, so the pitch would bury the
        // thing they came here to apply.
        let (credited, _) = Self.makeStore(
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            recorder: recorder
        )
        #expect(!credited.state.showsPremiumUpsell)
    }

    /// The paywall opens **over** this sheet rather than replacing it - the
    /// creature being sold is the reason to subscribe, so it stays in view.
    /// Same shape as the paywall a locked Stats card opens over the Stats sheet.
    @Test("tapping the upsell opens the paywall over this sheet")
    func upsellPresentsPaywallOverTheSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .creatureNaming
            )
        }
        await store.finish()

        // Nothing bought, no credit created - they went to subscribe instead.
        #expect(credit.wrappedValue == nil)
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .morphUpsellTapped,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))])
        // The variety and the sheet both ride the presentation, so they ride the whole
        // paywall funnel. This entry point opens from a *sale* rather than a gate, which makes
        // which morph was on screen, and which of the three sheets was showing it, its only
        // interesting axes - and the tap above cannot be stitched to the impression it
        // causes, because analytics carries no person profiles.
        #expect(store.state.paywall?.upsellVariantID == "shubunkin")
        #expect(store.state.paywall?.upsellEntryPoint == .creatureNaming)
    }

    /// The same upsell from the tank's morph button hands the paywall that surface
    /// instead, so the two are separable past the tap. `morph_offer` is one entry point
    /// whichever sheet sent the user, and the tank button exists on the guess that it sells
    /// better than the naming step - which is a guess about the subscription this line
    /// sells as much as about the morph.
    @Test("the upsell from the tank's sheet hands the paywall the tank surface")
    func upsellFromTankCarriesTheTankSurface() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(entryPoint: .tank, recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .tank
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .morphUpsellTapped,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("tank"),
            ]
        ))])
    }

    /// The way back off a morph sends no variety: the canonical entry is not a variety on
    /// offer, and an empty string would read as its own morph in a breakdown. The sheet's
    /// surface still rides along, because that entry is on a real sheet even though it
    /// sells no real morph.
    @Test("the upsell from the canonical entry carries no variety, but still its surface")
    func upsellFromCanonicalCarriesNoVariant() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.variantSelected(nil)) { $0.selectedVariantID = nil }
        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(entryPoint: .morphOffer, upsellEntryPoint: .creatureNaming)
        }

        await store.finish()
        #expect(store.state.paywall?.upsellVariantID == nil)
        #expect(store.state.paywall?.upsellEntryPoint == .creatureNaming)
    }

    /// Subscribing is the yes, so it lands where Buy lands: the morph applies
    /// and both screens close. Returning them to the sheet with its CTA flipped
    /// to the free form asks somebody who has just paid for a year to confirm
    /// the thing they paid for.
    @Test("subscribing applies the morph and closes the sheet")
    func subscribingAppliesTheMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .creatureNaming
            )
        }
        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
        }
        await store.receive(\.delegate.applied, "shubunkin")
        await store.finish()

        // Premium pays for itself - no consumable was bought and no credit
        // written, so a credit they were already holding would survive a lapse.
        #expect(credit.wrappedValue == nil)
    }

    /// Backing out of the paywall is not a yes. Only the paywall closes; the
    /// sheet is left standing for them to decide on - and so it owes its screen again.
    ///
    /// Without that re-announcement `$screen_name` stayed `paywall` for everything after,
    /// because this feature owns that paywall and is the only thing that can see the reveal.
    /// A device log caught `morph_declined` and `morph_applied` both arriving stamped with a
    /// sheet the user had already closed.
    @Test("dismissing the paywall leaves the offer sheet standing, and re-announces it")
    func dismissingThePaywallLeavesTheOfferSheetOpen() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .creatureNaming
            )
        }
        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
        await store.receive(\.screenReappeared)

        await store.finish()
        let recorded = await recorder.commands
        // The screen WITHOUT `morph_offer_opened`, which is the one reveal in the app that
        // re-reports only half. That event is the purchase funnel's impression, so counting
        // one open as two - for exactly the people who stopped to look at the paywall -
        // would bias the conversion rate in step with the outcome.
        #expect(recorded.contains(.screen(.morphOffer)))
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphOfferOpened }
            return false
        })
    }

    /// The swipe-down route. `ifLet` absorbs it, so the paywall never sees it, and this sheet
    /// owes both halves itself: the dismissal the ✕ would have recorded, and the
    /// announcement - the same pair of cases `StatsFeature` keeps for the paywall its locked
    /// cards open over it.
    @Test("swiping the paywall away records the dismissal and re-announces the offer sheet")
    func swipingThePaywallAwayReAnnouncesTheSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .creatureNaming
            )
        }
        await store.send(.paywall(.dismiss)) {
            $0.paywall = nil
        }
        await store.receive(\.screenReappeared)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.morphOffer)))
        // With everything the ✕ would have carried, the sheet's own surface included, since
        // the paywall builds both from one place and the swipe is read from the presentation
        // still in this sheet's pre-base state.
        #expect(recorded.contains(.track(.init(id: .paywallDismissed, properties: [
            .entryPoint:      .string("morph_offer"),
            .variantId:       .string("shubunkin"),
            .morphEntryPoint: .string("creature_naming"),
            .presentation:    .string("standard"),
        ]))))
    }

    /// Subscribing closes BOTH sheets, so nothing is revealed here and this must stay silent
    /// - the tank underneath is announced by the navigation stack, which is the only thing
    /// that can see whether the tank or a pushed naming step came back.
    @Test("subscribing re-announces nothing: both sheets close")
    func subscribingAnnouncesNoScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.subscribeTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .morphOffer,
                upsellVariantID: "shubunkin",
                upsellEntryPoint: .creatureNaming
            )
        }
        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
        }
        await store.receive(\.delegate.applied, "shubunkin")

        await store.finish()
        #expect(!(await recorder.commands.contains(.screen(.morphOffer))))
    }

    // MARK: - Decline

    @Test("keeping the standard look dismisses and is recorded as a decline")
    func keepCanonicalDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        // The denominator the offer's funnel needs: without this, a sheet that
        // is opened and closed leaves no trace at all.
        #expect(recorded == [.track(.init(
            id: .morphDeclined,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .morphEntryPoint: .string("creature_naming"),
            ]
        ))])
    }
}

// MARK: - Morph purchase stub

/// Scriptable stub, at file scope like the other suites' stubs so it is a plain
/// `Sendable` struct rather than inheriting the test type's actor isolation.
///
/// It writes the shared credit on a successful purchase exactly as the live
/// service does, because "did a credit land" is the thing most of these tests
/// are actually about.
private struct StubMorphPurchase: MorphPurchaseService {
    var productResult: Result<MorphProductInfo, any Error & Sendable> = .success(
        MorphProductInfo(displayPrice: "$0.99", price: 0.99, currencyCode: "USD")
    )
    var purchaseError: (any Error & Sendable)?
    /// The same slice the store holds, so a successful purchase lands the credit
    /// exactly where the live service would put it.
    var credit: Shared<PendingMorph?>?

    func product() async throws -> MorphProductInfo { try productResult.get() }

    func purchase(variantID: String) async throws {
        if let purchaseError { throw purchaseError }
        credit?.withLock { $0 = PendingMorph(variantID: variantID, transactionID: 42) }
    }

    func commitSpentMorph(transactionID: UInt64) async {}
    func reconcileUnfinished() async {}
}
