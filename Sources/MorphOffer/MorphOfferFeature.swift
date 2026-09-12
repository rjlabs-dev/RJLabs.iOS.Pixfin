import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import Paywall
import SharedUI
import SwiftUI

/// The colour-morph purchase sheet.
///
/// **Owned by `TankFeature`, not by the naming step that opens it**, and that
/// placement is the whole reason this is its own target. The naming step lives
/// in a `NavigationStack` path element, and confirming a tank collapses that
/// path - which cancels the in-flight effects of every element removed. A
/// purchase still running at that moment would be cancelled mid-flight: StoreKit
/// charges, the credit write never happens, and the user sees nothing until the
/// next launch's reconcile. The paywall already solved this exact shape by
/// living on Tank and overlaying the pushed picker, so this follows it.
///
/// The result travels back through `@Shared(.pendingMorph)` rather than a
/// delegate, the same way a completed purchase reaches the pickers through
/// `@Shared(.iapEntitlements)`: the credit *is* the channel, so nothing has to
/// be fanned out to a screen that may have been rebuilt in the meantime.
@Reducer
public struct MorphOfferFeature {

    public init() {}

    @ObservableState
    /// `Equatable` rather than `Hashable`, because it holds a `@Shared` slice
    /// and `Shared` deliberately does not conform to `Hashable`.
    ///
    /// The three picker states work around that with a manual `hash(into:)`,
    /// but they have to: they are navigation-stack path elements. This is a
    /// sheet on `TankFeature.State`, which is itself only `Equatable`, so
    /// there is nothing to work around.
    public struct State: Equatable {

        public let species: Species
        /// Every morph this species offers, in catalog order.
        public let variants: [CreatureVariant]
        /// Whether the strip carries the species' own colouring alongside the
        /// morphs, as the way back off one.
        ///
        /// **Only once this tank has a morph to come back from** - one worn now,
        /// or one it bought earlier and has since taken off. Before that the
        /// creature already is canonical, so the entry would be an option to
        /// keep what you have, and the dismiss button underneath already says
        /// that in words. It is therefore always false at the naming step, where
        /// nothing has been raised and nothing has been bought.
        ///
        /// Both halves are load-bearing. Applied alone would strand a free user
        /// who has reverted: their tank wears nothing, so the entry would vanish
        /// and the sheet would re-open describing a morph the fish is not
        /// wearing. Owned alone would strand a subscriber, who is charged
        /// nothing and so records no purchase at all. The one case left over is
        /// a subscriber who has reverted - their tank keeps no record of the
        /// morph either way, so it is back to a state genuinely indistinguishable
        /// from never having worn one, and re-applying costs them nothing.
        public let offersCanonical: Bool
        /// Which surface opened this sheet. Drives the funnel's `entry_point`
        /// and the one piece of copy that cannot be shared: the dismiss button
        /// says "keep the standard look" about a creature that does not exist
        /// yet, and something else about one that has been swimming for days.
        public let entryPoint: MorphOfferEntryPoint

        /// Morphs already bought for the tank this sheet was opened over.
        ///
        /// **$0.99 buys one morph, so freeness is per selection rather than per
        /// tank**, and the CTA flips between Apply and Buy as the selector
        /// moves. Without it the sheet gets one of the two wrong: read as a
        /// per-tank flag it hands out every other variety free after the first
        /// purchase, and ignored entirely it bills a second time for a morph
        /// the user already owns - and a free user's credit is spent and gone
        /// by the time they come back to change their mind, so nothing else on
        /// the sheet remembers.
        ///
        /// Empty at the naming step: no tank exists yet to have bought anything.
        public let ownedVariantIDs: Set<String>
        /// Which one the sheet is showing. **Nil is the species' own colouring**
        /// rather than "nothing selected": the strip always has exactly one
        /// entry ringed, and where `offersCanonical` that entry can be the
        /// creature with no morph on it.
        public var selectedVariantID: String?

        /// An unspent credit makes this morph free - the offer becomes a
        /// redemption. Read live rather than captured so a credit that lands
        /// from the launch reconcile while the sheet is open is picked up.
        @Shared public var pendingMorph: PendingMorph?

        /// Subscribers get every morph on every tank as part of premium, so
        /// nothing is charged and no credit is spent. Read live so a purchase
        /// completed elsewhere in the session is picked up.
        @Shared public var entitlement: Entitlement

        var productInfo: MorphProductInfo?
        /// Set when the price fetch came back with nothing.
        ///
        /// A flag of its own rather than reading it off `productInfo == nil`,
        /// because that one value was carrying two states that want opposite
        /// responses - "still asking" and "asked, and there is no answer" - and
        /// the CTA rendered nothing for either.
        var priceUnavailable: Bool
        var isPurchasing: Bool
        /// Whether `.onLoad` has already run for this presentation.
        ///
        /// The view's `.onLoad` is `@State`-guarded, so one `MorphOfferView` sends the
        /// action once - but two of them send it twice, and on one of this sheet's two
        /// routes two of them exist. Opened from the creature-naming step, the sheet is
        /// attached to Tank while the naming screen is pushed above it, and its content is
        /// built twice: a device log shows `morph_offer_opened` and `$screen morph_offer`
        /// arriving in pairs with nothing between them, on every open made that way.
        /// Opened from the tank's own morph button - no pushed destination - it fires
        /// exactly once.
        ///
        /// The same shape, the same route and the same guard as `PaywallFeature.didLoad`,
        /// which found it first. It matters more here than duplicate counting usually does:
        /// the whole argument for `morph_entry_point` existing is that the two surfaces
        /// convert differently, and this doubled precisely one of the two denominators.
        ///
        /// Why guarded here rather than in the view: the view-layer cause is unconfirmed,
        /// the reducer is where the cost lands - duplicate analytics *and* a second StoreKit
        /// product fetch - and a guard here is correct whatever rebuilds the view. Retrying
        /// a failed price fetch is `retryPriceTapped`'s job and is unaffected.
        var didLoad: Bool = false
        var errorAlert = ErrorAlert.State()

        /// Set when the purchase came back `.pending` (Ask to Buy). The sheet
        /// then says the morph is waiting rather than pretending it failed.
        var isAwaitingApproval: Bool

        /// The paywall, presented **over** this sheet rather than in place of it.
        ///
        /// Owned here for the same reason `WaterLogFeature` owns the reminders
        /// sheet: each layer is a self-contained leaf, so stacking them is the
        /// natural shape. It also keeps the morph in view behind the paywall -
        /// the creature being sold is the reason to subscribe, and dismissing it
        /// to make the pitch threw that away.
        @Presents var paywall: PaywallFeature.State?

        /// Fails when the species offers nothing: a sheet with no morph in it
        /// has nothing to show, nothing to sell and nothing to apply.
        ///
        /// Failable rather than defensive, and it costs the callers nothing -
        /// both assign straight into a `@Presents` optional, where nil already
        /// means "do not present", so no unwrapping appears anywhere. What it
        /// buys is that the invariant stops living in two call-site guards that
        /// a third caller could forget.
        public init?(
            species: Species,
            variants: [CreatureVariant],
            entryPoint: MorphOfferEntryPoint,
            ownedVariantIDs: Set<String> = [],
            /// The morph the creature is already wearing, so the sheet opens on
            /// it rather than on the first entry. Opening a sarasa goldfish's
            /// sheet on shubunkin is a sheet describing a fish that is not in
            /// the tank - and its CTA would then re-apply the wrong one.
            ///
            /// Nil at the naming step, where no creature exists yet and the
            /// first entry is the only sensible opening.
            selecting appliedVariantID: String? = nil,
            // Injectable like the naming step's and Tank's, so a test gets an
            // isolated credit rather than whatever the on-disk slice holds.
            pendingMorph: Shared<PendingMorph?> = Shared(wrappedValue: nil, .pendingMorph),
            // Injectable for the same reason `pendingMorph` is: it decides
            // whether this morph is charged for at all, so a test has to own it.
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements)
        ) {
            guard let lead = variants.first else { return nil }
            // Resolved rather than taken raw. A stale id from a species change
            // names a morph this roster does not have, which is no more reason
            // to offer the way back than a tank wearing nothing is.
            let applied = variants.first { $0.id == appliedVariantID }
            let offersCanonical = applied != nil || !ownedVariantIDs.isEmpty
            self.species = species
            self.variants = variants
            self.entryPoint = entryPoint
            self.ownedVariantIDs = ownedVariantIDs
            self.offersCanonical = offersCanonical
            // Whatever the creature is actually wearing, including nothing: a
            // tank that has been reverted opens on the canonical entry rather
            // than on the morph it used to have. Where there is no way back to
            // land on, a stale id falls through to the roster's first entry,
            // which the guard above proves exists.
            self.selectedVariantID = applied?.id ?? (offersCanonical ? nil : lead.id)
            self._pendingMorph = pendingMorph
            self._entitlement = entitlement
            self.productInfo = nil
            self.priceUnavailable = false
            self.isPurchasing = false
            self.isAwaitingApproval = false
        }

        /// The morph currently on show, or **nil for the species' own
        /// colouring**. Total by construction rather than by a fallback:
        /// `variants` is a `let` and the only writer is the strip, which draws
        /// its ids from that same array - so a non-nil id always resolves, and
        /// nil is a choice rather than a failure to find one.
        public var variant: CreatureVariant? {
            selectedVariantID.flatMap { id in variants.first { $0.id == id } }
        }

        /// Whether the sheet is showing the creature with no morph on it.
        public var isCanonicalSelected: Bool { selectedVariantID == nil }

        /// Every entry the strip draws, canonical **first** where it is offered:
        /// it is the baseline the morphs vary from, and a way back that trails
        /// the choices reads as a third choice rather than as the way back.
        public var selectorOptions: [String?] {
            // `Optional(_:)` rather than a bare `map(\.id)`: an array of
            // non-optionals will not concatenate with one of optionals, and a
            // key-path map cannot promote its result on the way out.
            let morphs = variants.map { Optional($0.id) }
            return offersCanonical ? [nil] + morphs : morphs
        }

        /// Whether the sheet offers a choice at all. One morph and no way back
        /// shows no selector - a picker of one is furniture.
        public var showsSelector: Bool { selectorOptions.count > 1 }

        /// Whether an unspent credit is in hand.
        public var hasCredit: Bool { pendingMorph != nil }

        /// Whether the morph currently selected was already bought for this
        /// tank. Re-selecting one you own is free; a different variety is a
        /// second purchase.
        public var selectedIsOwned: Bool {
            guard let id = selectedVariantID else { return false }
            return ownedVariantIDs.contains(id)
        }

        /// Whether the SELECTED morph costs the user nothing - because there is
        /// no morph selected at all, because they subscribe, because they hold
        /// an unspent credit, or because they already bought this particular
        /// variety for this tank.
        ///
        /// Per selection rather than per sheet: moving along the selector strip
        /// can flip it, which is exactly what makes the CTA honest about the
        /// morph under the cursor.
        public var morphIsFree: Bool {
            // Taking a morph off is never a charge, and it leads rather than
            // folding into `selectedIsOwned` because it is free on nobody's
            // account - not premium, not a credit, not a repeat of something
            // already bought. There is simply nothing being sold.
            isCanonicalSelected || entitlement.isPremium || hasCredit || selectedIsOwned
        }

        /// Whether *some* selection on this sheet could cost money, which is
        /// what decides whether a price is worth fetching at all. Distinct from
        /// `morphIsFree`, which is about the morph under the cursor right now.
        public var mayBeCharged: Bool { !entitlement.isPremium && !hasCredit }

        /// What the CTA has to draw right now.
        ///
        /// Derived rather than stored, so it cannot disagree with the two values
        /// it reads, and switched on *wholly* by the view. The shape it replaces
        /// was `if free { } else if let price { }`, which quietly had no branch
        /// for either chargeable state that isn't priced yet - so the sheet drew
        /// no button at all and said nothing about why.
        ///
        /// That is not an edge case now that nobody is a subscriber: `.loading`
        /// is every single open of this sheet, because the price is a StoreKit
        /// round trip made after presentation.
        public var ctaState: CTAState {
            if morphIsFree { return .free }
            if let price = productInfo?.displayPrice { return .priced(price) }
            return priceUnavailable ? .unavailable : .loading
        }

        /// The states the CTA has to speak for.
        public enum CTAState: Equatable, Sendable {
            /// Nothing to charge: a subscriber, an unspent credit, or a morph
            /// this tank has already bought.
            case free
            /// The price is on its way.
            case loading
            case priced(String)
            /// Asked, and got nothing back. A product not yet live in App Store
            /// Connect looks exactly like this from in here, which is why it has
            /// to say something: it is the state most likely to greet the first
            /// users on launch day, and the one where doing nothing leaves a
            /// sheet whose only exit is the dismiss button.
            case unavailable
        }

        /// Whether to tell the user that subscribing would make every morph
        /// free. Only for someone who would otherwise pay: saying it to a
        /// subscriber is noise, and saying it to someone holding a credit
        /// buries the thing they came to apply.
        public var showsPremiumUpsell: Bool { !morphIsFree }

        /// Whether to credit premium for this one being free.
        ///
        /// Only a subscriber is told why it cost nothing - someone applying a
        /// credit, or coming back to a variety this tank already paid for,
        /// knows why. And **never on the way back**, which is free on nobody's
        /// account: crediting a subscription for taking a morph off would be
        /// claiming a benefit for the one thing on this sheet premium has
        /// nothing to do with.
        ///
        /// A named rule rather than three conditions inline in the view, so the
        /// canonical clause is something a test can hold: it is copy that would
        /// otherwise only be wrong in a rendering nobody asserts on.
        public var showsPremiumIncludedNote: Bool {
            entitlement.isPremium && !selectedIsOwned && !isCanonicalSelected
        }

        /// The creature as it will actually look at the end of the tank. The
        /// terminal stage rather than the hero, because that is the promise
        /// being made: the buyer sees the exact sprite before paying.
        public var terminalStage: GrowthStage? { species.growthStages.last }

        var canBuy: Bool { !isPurchasing && !isAwaitingApproval }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// The paywall this sheet opened over itself has closed, so the sheet is on screen
        /// again and re-announces its own screen.
        ///
        /// It owns that paywall - the upsell line opens it *over* this sheet rather than
        /// replacing it, so the creature being sold stays in view behind the pitch - which
        /// makes this the only feature that can see the reveal. Nothing did it, so
        /// `$screen_name` stayed `paywall` for everything after: `morph_declined` and
        /// `morph_applied` both arrived stamped with a sheet the user had already closed.
        ///
        /// **The screen only, deliberately, and this is where it differs from every other
        /// reveal in the app.** The rule elsewhere is that a revealed screen re-reports its
        /// view event too, but `morph_offer_opened` is the purchase funnel's *impression* -
        /// the denominator the whole `morph_entry_point` comparison divides by - so
        /// re-emitting it would count one open as two for exactly the people who stopped to
        /// look at the paywall, biasing the measured conversion rate in step with the
        /// outcome. `WaterLogFeature` takes the same shape for the same reason.
        case screenReappeared
        // `Error`, not `any Error`: the explicit-existential spelling blocks
        // CasePaths from inferring `\.productResponse.success`, which is how
        // every test asserts these.
        /// Re-asks for the price after a failed fetch. Its own action rather
        /// than re-sending `.onLoad`, which would re-announce the sheet to
        /// analytics on every tap.
        case retryPriceTapped
        case productResponse(Result<MorphProductInfo, Error>)
        /// Nil selects the species' own colouring - the way back off a morph,
        /// which the strip offers only once this tank has one to come back from.
        case variantSelected(String?)
        case buyTapped
        /// Carries the variant that was bought rather than `Void`, and the
        /// payload is load-bearing even though the reducer reads
        /// `selectedVariantID` instead of it.
        ///
        /// `Result<Void, _>` cannot be reached by a case path: `Void` is a
        /// non-nominal empty tuple, so `\.purchaseResponse.success` sends the
        /// constraint solver into a blow-up that emits **no diagnostic at all** -
        /// Xcode reports a bare "Command SwiftCompile failed with a nonzero exit
        /// code" against the whole test target with nothing under it. That took
        /// five assertions out of `MorphOfferFeatureTests` before it was traced
        /// here. A concrete success type makes the case path resolve normally.
        ///
        /// Same reason `WaterLogFeature.deleteComplete` is `Result<UUID, Error>`
        /// and returns the id it deleted. Keep every `Result` in an `Action`
        /// concrete on both sides.
        case purchaseResponse(Result<String, Error>)
        case keepCanonicalTapped
        case subscribeTapped
        case errorAlert(ErrorAlert.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The sheet is finished. Whether a morph was bought is not carried
        /// here - the credit in `@Shared(.pendingMorph)` is the answer, and a
        /// second channel saying the same thing is a second channel that can
        /// disagree.
        case dismissed
        /// The user confirmed this morph, or **nil to take the morph off** and
        /// go back to the species' own colouring. Carried explicitly rather than
        /// left to the credit, because a subscriber applies one without a credit
        /// existing at all - so the credit cannot be the only channel once more
        /// than one morph is on offer, and it says nothing at all about a
        /// revert, which spends nothing.
        case applied(variantID: String?)
    }

    @Dependency(\.morphPurchaseService) var morphPurchaseService

    /// Ask StoreKit what the morph costs.
    ///
    /// A helper rather than an action both callers send, so the retry adds no
    /// step to the eleven tests that already drive `.onLoad` through to the
    /// response. Captured explicitly because a `.run` body is `@Sendable` and
    /// naming the dependency bare would capture `self`, which is not.
    private func fetchPrice() -> Effect<Action> {
        .run { [morphPurchaseService] send in
            await send(.productResponse(Result { try await morphPurchaseService.product() }))
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .onLoad:
                // Once per presentation - see `didLoad`. A second delivery is a duplicated
                // view, never a reason to ask StoreKit again.
                guard !state.didLoad else { return .none }
                state.didLoad = true
                // Priced on whether ANY selection could be charged, not on the
                // one the sheet opens with: freeness moves with the selector
                // now, so skipping the fetch because the opening morph is owned
                // would leave the Buy button with no price to draw the moment
                // the user moved to a variety they have not bought.
                guard state.mayBeCharged else { return .none }
                return fetchPrice()

            case .retryPriceTapped:
                // Cleared before asking, so the retry shows the spinner rather
                // than leaving the failure on screen while it works.
                state.priceUnavailable = false
                return fetchPrice()

            case let .productResponse(.success(info)):
                state.productInfo = info
                return .none

            case .productResponse(.failure):
                // Still no alert - an alert over a sheet somebody opened to look
                // at a fish is an interruption, and the CTA can carry this
                // itself. What changed is that it now does carry it: this used
                // to leave the sheet with no button and no explanation, which
                // reads as broken rather than as unavailable.
                state.productInfo = nil
                state.priceUnavailable = true
                return .none

            case let .variantSelected(id):
                state.selectedVariantID = id
                return .none

            case .buyTapped:
                guard state.canBuy else { return .none }
                // A subscriber, a credit already in hand, a morph this tank has
                // already bought - or the way back to no morph at all, which is
                // never a sale. Applied rather than charged. The `let` is what
                // the charge below needs and is redundant as a guard: canonical
                // is free by construction, so it can never reach past here.
                guard !state.morphIsFree, let variantID = state.selectedVariantID else {
                    return .send(.delegate(.applied(variantID: state.selectedVariantID)))
                }
                state.isPurchasing = true
                return .run { [morphPurchaseService] send in
                    await send(.purchaseResponse(Result {
                        try await morphPurchaseService.purchase(variantID: variantID)
                        return variantID
                    }))
                }

            case .purchaseResponse(.success):
                state.isPurchasing = false
                return .send(.delegate(.applied(variantID: state.selectedVariantID)))

            case let .purchaseResponse(.failure(error)):
                state.isPurchasing = false
                switch error as? SubscriptionError {
                case .cancelled:
                    // Backing out of Apple's sheet is not an error to report.
                    return .none
                case .pending:
                    state.isAwaitingApproval = true
                    return .none
                default:
                    return .send(.errorAlert(.show(
                        title: Self.errorTitle,
                        message: Self.errorMessage
                    )))
                }

            case .keepCanonicalTapped:
                return .send(.delegate(.dismissed))

            case .subscribeTapped:
                // The variety on screen rides the whole paywall funnel. `morph_offer` is the
                // one entry point that opens from a sale rather than a gate, so which morph
                // was being sold is the only axis it has - and `morph_upsell_tapped` firing a
                // moment earlier cannot be stitched to the presentation, because analytics
                // carries no person profiles. Same argument, and the same shape, as the
                // Stats screen's `card`.
                //
                // `state.variant` rather than the selection id, so the canonical entry sends
                // nothing: it is the way back off a morph, not a morph on offer, and an
                // empty string would read as its own variety in a breakdown.
                //
                // The sheet's own surface rides along beside it, for the question this whole
                // property exists to answer one level up: `morph_offer` is a single entry point
                // whichever of the three sheets sent the user, so without it the naming step's
                // upsell and the tank button's could not be told apart anywhere past the tap.
                // It is also what says which tank the paywall's `tank_ordinal` means - the one
                // just finished on the naming step, the one running everywhere else. Sent on
                // the canonical entry too, which has a surface even though it has no variety.
                state.paywall = PaywallFeature.State(
                    entryPoint: .morphOffer,
                    upsellVariantID: state.variant?.id,
                    upsellEntryPoint: state.entryPoint
                )
                return .none

            // Subscribing IS the yes, so it lands where the Buy button lands:
            // the morph is applied and the sheet closes on it.
            //
            // Closing only the paywall was the first cut, and it left someone
            // who had just paid $29.99 looking at a CTA reading "Raise this
            // one", asked to confirm the thing they had subscribed for - the
            // same receipt-shaped step the naming step used to have after a
            // $0.99 purchase. It is also the only honest reading of the tap:
            // the line they followed to the paywall says premium makes *this*
            // morph free, and the sheet they came from holds one creature.
            //
            // Safe on the entitlement, which the naming step's own
            // `confirmedVariantID` guard reads before it will pass a morph
            // through: the subscription service publishes to the shared slice
            // inside `purchase(plan:)`, so it is already premium by the time the
            // paywall's response action, and then this, run.
            case .paywall(.presented(.delegate(.subscribed))):
                state.paywall = nil
                return .send(.delegate(.applied(variantID: state.selectedVariantID)))

            // Backing out is not a yes. Only the paywall closes, and the sheet
            // is left standing for them to decide on - so it owes its screen again.
            case .paywall(.presented(.delegate(.dismissed))):
                state.paywall = nil
                return .send(.screenReappeared)

            // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
            // nothing to clear - only the announcement is owed.
            case .paywall(.dismiss):
                return .send(.screenReappeared)

            case .screenReappeared:
                return .none

            case .paywall:
                return .none

            case .binding, .errorAlert, .delegate:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        .analytics { state, action in
            var base: [AnalyticsParameterId: AnalyticsValue] = [
                .speciesId:       .string(state.species.id),
                .morphEntryPoint: .string(state.entryPoint.rawValue),
            ]
            // Absent rather than blank on the canonical entry: an empty string
            // would read as its own variety in a breakdown. Only two events
            // take it from there - the sheet opening on it, and the dismiss -
            // and neither is about any particular morph. A selection made from
            // it is the third, and overwrites this with the morph it moved to,
            // because this state is the one being moved off.
            if let variant = state.variant {
                base[.variantId] = .string(variant.id)
            }
            switch action {
            // The screen without the view event - see `screenReappeared`, which is the one
            // reveal in the app that deliberately re-reports only half.
            case .screenReappeared:
                return [.screen(.morphOffer)]

            case .onLoad:
                // Pre-base, so the flag still reads false on the delivery that counts and
                // true on any duplicate - the same read the reducer's guard above uses.
                // Without it the creature-naming surface reports twice the opens it had,
                // which is the one number `morph_entry_point` exists to compare.
                guard !state.didLoad else { return [] }
                return [
                    .screen(.morphOffer),
                    .track(.init(
                        id: .morphOfferOpened,
                        properties: base.merging([
                            .hasCredit: .bool(state.hasCredit),
                            .isPremium: .bool(state.entitlement.isPremium),
                        ]) { a, _ in a }
                    )),
                ]

            // Which variety the strip moved onto. The sheet's whole subject is a
            // choice between them, and until this event the only morphs ever
            // recorded were the one it opened on and the one that was bought -
            // so a sheet browsed end to end and closed reported interest in
            // nothing at all.
            case let .variantSelected(id):
                // The analytics closure runs before the base reducer, so
                // `state.selectedVariantID` is still the entry being moved OFF.
                // That is what makes a re-tap of the thumbnail already ringed
                // detectable, and it records nothing: the reducer writes the
                // same value, so counting it would inflate a per-variety
                // breakdown with taps that changed no selection.
                guard id != state.selectedVariantID else { return [] }
                var props = base
                // The NEW selection. `base` is built from that same pre-base
                // state and so still names the morph being left, which is the
                // one thing this event must not report. Assigned rather than
                // merged because assigning nil REMOVES the key, which is
                // exactly what the way back off a morph needs - it selects no
                // variety, and a blank id would read as its own in a breakdown.
                props[.variantId] = id.map(AnalyticsValue.string)
                return [.track(.init(id: .morphVariantSelected, properties: props))]

            case .buyTapped:
                guard state.canBuy, !state.morphIsFree else { return [] }
                return [.track(.init(id: .morphPurchaseTapped, properties: base))]

            case .purchaseResponse(.success):
                var props = base
                // Omitted when the price fetch failed: the purchase re-reads the
                // product itself, so it can genuinely succeed without these, and
                // an absent property beats a zero that drags every average down.
                if let info = state.productInfo {
                    props[.revenue] = .decimal(info.price)
                    props[.currency] = .string(info.currencyCode)
                }
                return [.track(.init(id: .morphPurchaseSucceeded, properties: props))]

            case let .purchaseResponse(.failure(error)):
                switch error as? SubscriptionError {
                case .cancelled:
                    return [.track(.init(id: .morphPurchaseCancelled, properties: base))]
                case .pending:
                    return [.track(.init(id: .morphPurchasePending, properties: base))]
                default:
                    // A stable closed set, never `localizedDescription`: that is
                    // localized, so one failure would arrive as one string per
                    // shipped language and never aggregate.
                    return [.track(.init(
                        id: .morphPurchaseFailed,
                        properties: base.merging([
                            .errorCode: .string(SubscriptionError.analyticsCode(for: error)),
                        ]) { a, _ in a }
                    ))]
                }

            case .keepCanonicalTapped:
                return [.track(.init(id: .morphDeclined, properties: base))]

            // A swipe-down on the paywall is absorbed by the presentation and
            // never reaches its reducer, so each feature that seats it owes the
            // dismissal event separately. Without this, a paywall opened from
            // here and swiped away would leave its funnel with no outcome.
            case .paywall(.dismiss):
                guard let paywall = state.paywall else { return [] }
                return [PaywallFeature.dismissedCommand(state: paywall)]

            case .subscribeTapped:
                return [.track(.init(id: .morphUpsellTapped, properties: base))]

            default:
                return []
            }
        }
    }
}

extension MorphOfferFeature {
    static let errorTitle = TextState("MorphOffer.Error.Title", bundle: .module)
    static let errorMessage = TextState("MorphOffer.Error.Body", bundle: .module)
}

// MARK: - View

public struct MorphOfferView: View {

    @Bindable var store: StoreOf<MorphOfferFeature>

    public init(store: StoreOf<MorphOfferFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                MorphOfferScreenContent(store: store)
            }
            // On the ScrollView rather than the NavigationStack around it. An
            // identifier on a bare container propagates down and overwrites
            // every descendant leaf's - which would have collapsed the buy,
            // upsell and dismiss ids into this one and left them unqueryable.
            // A scroll view is a real element and holds its own.
            .accessibilityIdentifier(AccessibilityID.MorphOffer.root)
            .background(.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { store.send(.keepCanonicalTapped) }
                }
            }
        }
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { paywallStore in
            PaywallView(store: paywallStore)
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The sheet's content, split out so snapshot tests can render it at its
/// natural height instead of clipping to a viewport.
struct MorphOfferScreenContent: View {

    /// The sheet's own inset. Named rather than written twice because the
    /// selector's scrolling branch cancels it to reach the screen edges and
    /// then restores it as a content margin - two numbers that have to be the
    /// same one, or the carousel comes to rest out of line with the copy above
    /// and below it.
    static let horizontalPadding: CGFloat = 20

    @Bindable var store: StoreOf<MorphOfferFeature>

    var body: some View {
        VStack(spacing: 28) {
            creature
            selector
            copy
            facts
            cta
            // A separate row rather than part of the CTA group: buying and
            // declining are different kinds of action, and at a shared 12pt
            // they read as peers.
            keepCanonical
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, 24)
    }

    /// The creature at its **terminal** stage, in the morph. This is the promise
    /// the purchase makes - what the tank ends on - so it is shown before any
    /// money moves rather than being left to a reveal.
    ///
    /// Pinned to the hero band's height, the way every other hero surface in
    /// the app pins it. Left unpinned it takes whatever height the sprite's own
    /// aspect and resolution cap happen to give it, so moving along the
    /// selector strip resized the artwork and shoved the whole sheet up and
    /// down beneath it - the strip itself, the copy, the facts and both
    /// buttons. What this screen exists to compare is colour, and colour is the
    /// one thing that cannot be compared while everything around it is moving.
    private var creature: some View {
        CreatureHeroArt(
            species: store.species,
            stage: store.terminalStage,
            variantID: store.selectedVariantID,
            metrics: .heroCard
        )
        // Width first, then height, matching the gallery entry and the creature
        // detail: `scaledToFit` on a landscape sprite otherwise proposes its own
        // natural width outward before the height frame ever sees it.
        .frame(maxWidth: .infinity)
        .frame(height: CreatureHeroArt.Metrics.heroCard.bandHeight)
    }

    private var copy: some View {
        VStack(spacing: 8) {
            if let variant = store.variant {
                Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                // Where the variety came from, and roughly when. This is how the
                // sheet says "rare" - a named cultivated variety with a history -
                // without a tier or a star rating, which is the gacha vocabulary
                // this app is defined against.
                Text(LocalizedStringKey(variant.originKey), bundle: .sharedUI)
                    .font(.caption)
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.tint)

                Text(LocalizedStringKey(variant.blurbKey), bundle: .sharedUI)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // The species itself, filling the same three slots a morph
                // fills, so moving along the strip changes the words and
                // nothing else. This entry used to drop the provenance line and
                // the facts, on the reasoning that both describe where a
                // *cultivated variety* came from - true, and it cost more than
                // it bought: the sheet collapsed upward on the one entry whose
                // whole job is to be compared against its neighbours.
                store.species.displayNameText
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                // The provenance slot, saying the analogous thing about the
                // animal rather than about a variety of it: a morph's line is
                // where it was bred, and this one is what the creature actually
                // is. Italic rather than the morph's uppercase, because a
                // binomial is set italic and that is how every other screen in
                // the app draws this one - same size and the same single line,
                // so the slot holds still either way.
                Text(verbatim: store.species.scientificName)
                    .font(.caption.italic())
                    .foregroundStyle(.tint)

                Text("MorphOffer.Canonical.Blurb", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.isAwaitingApproval {
                // Ask to Buy. Said plainly rather than dressed as a failure:
                // nothing went wrong, and the morph really will be waiting -
                // but not for this tank, because a tank once started must be
                // run to completion.
                Text("MorphOffer.Pending", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The morphs this species offers, as a row of thumbnails - led by the
    /// species' own colouring once this tank has a morph to come back off.
    ///
    /// Hidden when that leaves only one entry - a picker of one is furniture.
    /// The selected entry is ringed rather than merely brightened, so selection
    /// survives a morph whose own colours are pale.
    ///
    /// A plain centred row while the entries fit, a horizontal carousel once
    /// they do not. The goldfish carries five morphs, and with the way back
    /// that is six entries of 64pt at 12pt spacing - 444pt against the 335pt of
    /// content a 375pt phone leaves, and the 390pt a 430pt one does. Reaching
    /// straight for a scroll view would fix that and charge every *other*
    /// species for it: a betta's three would sit against the leading edge where
    /// they are centred today. `ViewThatFits` takes the row while it fits, so
    /// only the species that overflows pays.
    ///
    /// The scrolling branch bleeds to the screen edges - a negative outer
    /// padding against the sheet's own, restored as a content margin - so
    /// entries scroll out under the margin instead of stopping short of it, and
    /// it opens scrolled to the entry the sheet opened on. Without that a user
    /// wearing the last morph would find their own creature's swatch off
    /// screen on a sheet whose whole job is comparing it against its
    /// neighbours.
    @ViewBuilder
    private var selector: some View {
        if store.showsSelector {
            ViewThatFits(in: .horizontal) {
                selectorRow
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        selectorRow
                    }
                    .contentMargins(.horizontal, Self.horizontalPadding, for: .scrollContent)
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, -Self.horizontalPadding)
                    .onAppear { proxy.scrollTo(store.selectedVariantID, anchor: .center) }
                }
            }
        }
    }

    private var selectorRow: some View {
        HStack(spacing: 12) {
            ForEach(store.selectorOptions, id: \.self) { variantID in
                let isSelected = variantID == store.selectedVariantID
                Button {
                    store.send(.variantSelected(variantID))
                } label: {
                    thumbnail(variantID)
                        .frame(width: 56, height: 56)
                        .padding(4)
                        .background {
                            Circle().fill(Color(uiColor: .secondarySystemBackground))
                        }
                        .overlay {
                            Circle()
                                .strokeBorder(.tint, lineWidth: isSelected ? 3 : 0)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                // The glyph carries no name, so the morph's own is the label
                // - or the species' own, which is exactly what the canonical
                // entry means. Selection is a trait rather than a second
                // announcement.
                .accessibilityLabel(optionLabel(variantID))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier(AccessibilityID.MorphOffer.option(variantID))
            }
        }
    }

    /// The strip's label for one entry: the morph's name, or the species' own
    /// for the canonical entry.
    private func optionLabel(_ variantID: String?) -> Text {
        guard
            let variantID,
            let variant = store.variants.first(where: { $0.id == variantID })
        else { return store.species.displayNameText }
        return Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
    }

    private func thumbnail(_ variantID: String?) -> some View {
        Group {
            if let stage = store.terminalStage,
               let art = store.species.image(.stage(stage), variant: variantID) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: store.species.symbolPlaceholder)
                    .font(.system(size: 22, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .accessibilityHidden(true)
    }

    /// Three "did you know" bullets, on every entry the strip offers - the way
    /// back included.
    ///
    /// Left-aligned sparkle bullets, deliberately the same shape the
    /// Encyclopedia uses for species facts - a morph is the same kind of
    /// content as a species, so it should not invent its own presentation.
    ///
    /// **The canonical entry carries three of its own rather than none**, which
    /// reverses an earlier call. Dropping them was defensible on content
    /// grounds - a morph's facts are about a cultivated variety and the way
    /// back is not one - but it made this the only entry that resized the
    /// sheet, so the thing being compared moved every time somebody compared
    /// it. What fills the slot is not the species' biology, which belongs to
    /// the Encyclopedia, but the three things somebody hovering over the way
    /// back actually wants settled: it is not a sale, what they bought stays
    /// bought, and nothing here is final yet. Leading with "nothing is charged"
    /// is also what stops the entry reading as a fourth variety on offer, which
    /// was the other half of the original worry.
    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(1...CreatureVariant.factCount, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "sparkle")
                        .font(.footnote)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    factText(index)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One bullet: the selected morph's fact, or the way back's own.
    ///
    /// Both keys are assembled as a `String` and handed to
    /// `LocalizedStringKey(_ value:)`. Writing the interpolation inside the
    /// literal instead picks the `StringInterpolation` initializer, which turns
    /// the index into a `%@` placeholder and looks up a key nothing has - and a
    /// key nothing has is drawn on screen as itself rather than failing.
    private func factText(_ index: Int) -> Text {
        guard let variant = store.variant else {
            let key = "MorphOffer.Canonical.Fact\(index)"
            return Text(LocalizedStringKey(key), bundle: .module)
        }
        return Text(LocalizedStringKey(variant.factKey(index)), bundle: .sharedUI)
    }

    /// The CTA is in the same two registers the dismiss button is, and for the
    /// same reason: at the naming step the creature has not been raised yet, so
    /// "raise this one" is literally what the tap does. On a running tank it is
    /// three days old and the tap recolours it.
    /// `Text` rather than `some View`, so the loading state can hand the same
    /// value to `.accessibilityLabel` while a spinner covers it - a button whose
    /// label is swapped for a spinner is nameless to VoiceOver otherwise.
    private var freeCTALabel: Text {
        switch store.entryPoint {
        case .creatureNaming:      Text("MorphOffer.CTA.Apply", bundle: .module)
        case .tank, .encyclopedia: Text("MorphOffer.CTA.Use", bundle: .module)
        }
    }

    private func paidCTALabel(_ price: String) -> Text {
        switch store.entryPoint {
        case .creatureNaming:      Text("MorphOffer.CTA.Buy \(price)", bundle: .module)
        case .tank, .encyclopedia: Text("MorphOffer.CTA.BuyForTank \(price)", bundle: .module)
        }
    }

    private var cta: some View {
        VStack(spacing: 12) {
            // Every state gets a button. The shape this replaced had a branch
            // for "free" and a branch for "priced" and nothing else, so a sheet
            // waiting on StoreKit - or one whose product will not resolve at all
            // - drew no CTA and offered no account of itself.
            switch store.ctaState {
            case .free:
                Button {
                    store.send(.buyTapped)
                } label: {
                    freeCTALabel
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .glassProminentButtonStyle()
                .accessibilityIdentifier(AccessibilityID.MorphOffer.buy)

                if store.showsPremiumIncludedNote {
                    Text("MorphOffer.Premium.Included", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

            case .loading:
                // The free label under a spinner, which is the action with its
                // price left off - so nothing has to be invented for a state
                // that usually lasts a few hundred milliseconds, and the button
                // grows a price rather than appearing from nowhere. Same
                // treatment `isPurchasing` gets below, for the same reason.
                Button {} label: {
                    freeCTALabel
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .opacity(0)
                        .overlay { ProgressView() }
                }
                .glassProminentButtonStyle()
                .disabled(true)
                .accessibilityLabel(freeCTALabel)
                .accessibilityIdentifier(AccessibilityID.MorphOffer.buy)

            case let .priced(price):
                Button {
                    store.send(.buyTapped)
                } label: {
                    // A stable name through every state: swapping the label for
                    // a spinner leaves the button nameless to VoiceOver and
                    // unreachable to the UI tests.
                    paidCTALabel(price)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .opacity(store.isPurchasing ? 0 : 1)
                        .overlay { if store.isPurchasing { ProgressView() } }
                }
                .glassProminentButtonStyle()
                .disabled(!store.canBuy)
                .accessibilityLabel(paidCTALabel(price))
                .accessibilityIdentifier(AccessibilityID.MorphOffer.buy)

            case .unavailable:
                // A retry rather than a disabled button, because the commonest
                // cause is transient and the second commonest - a product not
                // yet live - is one the user will come back to. A dead control
                // would leave the dismiss button as the only thing that works.
                Button {
                    store.send(.retryPriceTapped)
                } label: {
                    Text("MorphOffer.CTA.RetryPrice", bundle: .module)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .glassProminentButtonStyle()
                .accessibilityIdentifier(AccessibilityID.MorphOffer.retryPrice)

                Text("MorphOffer.Price.Unavailable", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Shown to whoever would otherwise pay, and tappable: this is the
            // one place in the app where someone is looking at a charge we can
            // remove, which makes it the most honest upsell surface there is.
            // The paywall opens *over* this sheet rather than replacing it, so
            // the creature stays visible behind the pitch.
            if store.showsPremiumUpsell {
                Button {
                    store.send(.subscribeTapped)
                } label: {
                    Text("MorphOffer.Upsell", bundle: .module)
                        // A step up from the footnote it started as, and the
                        // reason is that it is not a footnote: it names the one
                        // way to make the charge above it go away. At 13pt in
                        // the sheet's smallest size it read as small print
                        // under a price, which is the one thing it must not be.
                        // Semibold rather than another size step, so it gains
                        // presence without starting to compete with the filled
                        // capsule above it.
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        // Inside the label, so it is hit region as well as
                        // breathing room - at 12 the row clears the 44pt
                        // minimum target that bare text does not.
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Outside the label, so this half is dead space rather than
                // target. It has to be: the gap sits directly under the primary
                // CTA, and a hit region reaching up into it would turn a tap
                // that fell short of Buy into an unasked-for paywall.
                //
                // The sheet's rhythm is 28 between groups and 12 within one, and
                // this line was reading as the second - a caption belonging to
                // the button. It is its own control, so it wants to sit nearer
                // the group boundary, but not on it: what it says is about the
                // price on the button above.
                .padding(.top, 8)
                // Accent-tinted rather than secondary, because it is now a
                // control and has to look like one - the same text in grey
                // reads as a caption nobody taps.
                .foregroundStyle(.tint)
                .accessibilityIdentifier(AccessibilityID.MorphOffer.upsell)
            }

        }
    }

    /// Decline. A row of its own rather than the third item in the CTA stack:
    /// buying and declining are different kinds of action, and at a shared
    /// 12pt gap they read as peers.
    private var keepCanonical: some View {
        Button {
            store.send(.keepCanonicalTapped)
        } label: {
            // Two registers, because the sentence is about different things.
            // At the naming step there is no creature yet, so declining keeps
            // the *standard look*. On a running tank there is one, possibly
            // already wearing a morph, and telling its owner to "keep the
            // standard look" reads as an offer to undo something.
            Group {
                switch store.entryPoint {
                case .creatureNaming:
                    Text("MorphOffer.CTA.KeepCanonical", bundle: .module)
                case .tank, .encyclopedia:
                    Text("MorphOffer.CTA.NotNow", bundle: .module)
                }
            }
                .frame(maxWidth: .infinity)
                // Bare text is a ~20pt target, under the 44pt minimum. The
                // padding plus an explicit shape is what makes the whole row
                // tappable rather than just the glyphs.
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier(AccessibilityID.MorphOffer.keepCanonical)
    }
}
