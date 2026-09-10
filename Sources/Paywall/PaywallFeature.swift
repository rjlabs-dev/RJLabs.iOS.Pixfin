import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground

/// Which surface presented the paywall. Carried on `PaywallFeature.State` and
/// attached to every step of the conversion funnel, so "which surface converts"
/// — the question that decides where the CTAs belong — is answerable.
///
/// The parameter is deliberately **required**: the paywall is reachable from
/// seven places, and a default would let an eighth silently report itself as
/// one of the others. Add a case when you add an entry point; a compile error at
/// the new call site is the whole point.
public enum PaywallEntryPoint: String, Sendable, Hashable, CaseIterable {
    /// Settings → the "Pixfin Premium" / current-plan row.
    case settingsSubscription = "settings_subscription"
    /// New-tank flow → a subscriber-locked theme card.
    case themeLocked          = "theme_locked"
    /// New-tank flow → a subscriber-locked journey card. Unreachable in v1
    /// (every premium journey sits under an already-premium theme) but wired
    /// for v1.1+ premium journeys under free themes.
    case journeyLocked        = "journey_locked"
    /// Gallery → the free-tier 3-creature cap: the header banner, or an
    /// aged-out row inside a species roster.
    case galleryFreeCap       = "gallery_free_cap"
    /// Gallery → any species cell in a subscriber-locked biome. Distinct from
    /// `themeLocked`, which is the new-tank flow's theme card: same gate, but
    /// a browsing tap rather than a creation one, and conflating them would
    /// hide which of the two actually converts.
    case galleryLockedBiome   = "gallery_locked_biome"
    /// Encyclopedia → a locked Tropical Reef / Deep Sea section.
    case encyclopediaLocked   = "encyclopedia_locked"
    /// Stats → a premium card's `LockedStatCard` Unlock button.
    case statsCard            = "stats_card"
    /// Fresh-install onboarding has finished, before the first tank is created.
    case onboardingCompleted  = "onboarding_completed"
    /// The tank has been completed and archived (ordinals 1, 3, 6, 9...).
    case tankCompleted        = "tank_completed"
    /// New-tank flow → the colour-morph sheet's "free with Premium" line.
    ///
    /// The one entry point that opens from a *sale* rather than from something
    /// locked: the user is looking at a $0.99 charge and being told the
    /// subscription removes it. Distinct from every other case because it is
    /// the only one where the alternative to subscribing is paying us anyway,
    /// which makes its conversion rate mean something different.
    case morphOffer           = "morph_offer"
}

/// Which premium Stats card's Unlock CTA opened the paywall - the gate behind
/// `PaywallEntryPoint.statsCard`, and the third thing `State.attribution` can
/// carry.
///
/// It lives here rather than in `Stats` for the same reason `PaywallEntryPoint`
/// does: `Paywall` is a leaf that imports no feature target, so a gate it
/// reports has to be spelled in vocabulary it owns. One consequence is worth
/// having on purpose - the raw values ARE the analytics tokens, so
/// `stats_unlock_tapped` and every `paywall_*` event read the same five strings
/// out of the same enum and cannot drift apart in spelling. Joining the two is
/// the whole point of putting the card on the funnel, and a second hand-written
/// list of these tokens is exactly what would break it.
public enum PaywallStatsCard: String, Sendable, Hashable, CaseIterable {
    case monthlyAverage   = "monthly_average"
    case activityCalendar = "activity_calendar"
    case personalBests    = "personal_bests"
    case stepsWater       = "steps_water"
    case tankRecords      = "tank_records"
}

@Reducer
public struct PaywallFeature {

    /// Whether this person has ever received a colour morph.
    ///
    /// Carried on the two conversion events below so buyers and non-buyers can
    /// be compared, which is the whole question the $0.99 morph exists to
    /// answer: does paying once make someone likelier to subscribe. It has to
    /// ride on the event, because analytics runs with person profiles off and
    /// there are no person properties to segment by.
    ///
    /// Derived from the two slices rather than counted into a third: both are
    /// already CloudKit-mirrored, so the cohort survives a delete + reinstall
    /// for free. The one case it misses is someone who bought a credit and
    /// never spent it - they paid, but never received the creature.
    ///
    /// It reads whether a tank *ever* carried a morph rather than whether one
    /// is on it now, because the offer sheet lets a morph be taken back off. A
    /// buyer who reverts is still a buyer, and dropping them is dropping them
    /// out of the one comparison this whole purchase exists to make.
    ///
    /// Read here rather than stored on `State`. It is needed at exactly two
    /// analytics moments and nowhere in the view, so two whole shared slices in
    /// State would be plumbing for one Bool - and `Shared` is deliberately not
    /// `Hashable`, so putting them there would also cost this State a manual
    /// `hash(into:)`. The picker states pay that price because they are
    /// navigation-stack path elements and have no choice; this one does.
    static func hasBoughtMorph() -> Bool {
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        @Shared(.currentTank) var currentTank: Tank?
        return currentTank?.everCarriedMorph == true
            || galleryRecords.contains(where: \.everCarriedMorph)
    }

    /// The tank in hand when the sheet opened, or nothing at all.
    ///
    /// The impression used to say only which surface presented it, so a paywall
    /// view could not be read against the creature the person was raising, and
    /// "does this convert better on someone's third tank than on their first"
    /// had no column to group by. `tank_id` is what makes it joinable to that
    /// tank's own lifecycle; `tank_ordinal` is the one that reads on its own,
    /// because every lever the paywall has is keyed to it - the free gallery cap
    /// bites at tank four, and the guided placements fire at completions 1, 3,
    /// 6, 9.
    ///
    /// **Two properties, not the five `tank_created` carries, and the cut is the
    /// point.** `theme` and `species_id` on a paywall event mean the biome and
    /// the creature that *gated* the user (`State.attribution`), so the tank's
    /// own copies cannot also live here: carrying both put
    /// `theme: tropical-reef` beside `species_id: goldfish` on a single
    /// locked-biome impression, which describes nothing that exists. The tank's
    /// species, journey and theme are one join away on `tank_created`, keyed by
    /// the `tank_id` below; the gate is not recoverable from anywhere, so the
    /// gate is what the names are spent on.
    ///
    /// `journey_id` went with it rather than being renamed - it is recoverable
    /// through the same join, and a paywall view has no journey of its own to
    /// mean instead.
    ///
    /// No growth stage either. Deriving one needs `ProgressionBudgets` and the
    /// hydration log, and `Paywall` links no feature target - which is the
    /// thing that lets every surface in the app present it. `tank_id` reaches
    /// the stage through `tank_viewed` instead.
    ///
    /// Read at event time rather than stored on `State`, exactly as
    /// `hasBoughtMorph` above is and for the same reasons.
    ///
    /// Absent, never blank, when there is no tank: onboarding's placement has
    /// none at all, and a zero ordinal would read as a tank that exists. Note
    /// the new-tank flow has not created its tank yet, so on `theme_locked` and
    /// `journey_locked` this is the tank just *finished* rather than the one
    /// about to start - `entry_point` is what says which.
    static func tankContext() -> [AnalyticsParameterId: AnalyticsValue] {
        @Shared(.currentTank) var currentTank: Tank?
        guard let tank = currentTank else { return [:] }
        return [
            .tankId:      .string(tank.id.uuidString),
            .tankOrdinal: .int(tank.tankOrdinal),
        ]
    }

    public init() {}

    /// Tracks the StoreKit price fetch so the view can show a skeleton while
    /// loading and a retry affordance if it fails (a fetch that never lands
    /// would otherwise strand the cards on a placeholder until relaunch).
    enum PriceLoadState: Hashable, Sendable {
        case loading
        case loaded
        case failed
    }

    /// Which shape the sheet takes. `.standard` is the single scrollable
    /// screen browsing entry points open; `.guided` is the
    /// three-page flow used in Settings, after onboarding and for recurring tank prompts,
    /// explaining the creatures and trial before prices. Fixed at presentation,
    /// like the entry point: a sheet never changes shape while it is up.
    public enum Presentation: Hashable, Sendable {
        case standard
        case guided
    }

    /// The pages of the guided flow, in order. `.trial` exists only while a
    /// trial is on offer - a page explaining a free week the account cannot
    /// have would be a lie with a diagram - so an ineligible account goes
    /// value -> plans. Raw values are the analytics `step` property.
    public enum GuidedStep: String, Hashable, CaseIterable, Sendable {
        case value, trial, plans
    }

    @ObservableState
    public struct State: Hashable {
        /// Which surface opened this paywall. Set once at presentation and
        /// never mutated; every conversion event reads it.
        public let entryPoint: PaywallEntryPoint
        /// The paid theme that gated this person, when one did. Set once at
        /// presentation beside `entryPoint`, never mutated, and carried on every
        /// event that carries the entry point.
        ///
        /// It is a *refinement of the attribution*, not a fact about the user's
        /// tank: `entry_point` says which surface opened the sheet and this says
        /// which locked biome behind it did the gating, so "does Satoyama sell
        /// better than Deep Sea" is a breakdown rather than a cross-event join
        /// nobody can run - analytics carries no person profiles, so
        /// `theme_picker_locked` firing a moment earlier cannot be stitched to
        /// this presentation.
        ///
        /// Four entry points have one and pass it: `themeLocked` (the tapped
        /// card), `journeyLocked` (its journey's theme), `galleryLockedBiome`
        /// (the tapped cell's biome) and `encyclopediaLocked` (the tapped
        /// section). The other six are gated by nothing themed - the free
        /// gallery cap, a stats card, Settings, onboarding, a completed tank,
        /// the morph sheet - and leave it `nil`, which keeps the property absent
        /// rather than blank on those events.
        ///
        /// **Adding a theme-gated entry point means passing this too.** It is
        /// defaulted rather than required because six of the ten genuinely have
        /// no theme and 79 construction sites would otherwise all have to write
        /// `lockedTheme: nil`; the trade is that the compiler cannot catch an
        /// eleventh that forgets.
        public let lockedTheme: SpeciesTheme?
        /// The creature that gated this person - the species cell they tapped
        /// in a locked biome, and nothing else. **One** entry point has one:
        /// `galleryLockedBiome`. Every other gate is a theme, a journey, a
        /// creature count or a price, none of which names a species.
        ///
        /// Reported as `species_id`, and on a paywall event that means the
        /// species that **gated** you rather than the one you are raising -
        /// exactly as `theme` means the gating biome. That is why the tank
        /// context stops at `tank_id` and `tank_ordinal`: carrying the tank's
        /// own species under the same name put `theme: tropical-reef` beside
        /// `species_id: goldfish` on one event, which is not a fact about
        /// anything. The tank's species and journey are one join on `tank_id`
        /// away, on `tank_created`.
        ///
        /// A whole `Species` rather than its id because that is what the caller
        /// is holding, and because the sheet could reasonably grow to name the
        /// creature it is withholding.
        public let lockedSpecies: Species?
        /// The premium Stats card that gated this person, when one did. **One**
        /// entry point has one: `statsCard`. Every other gate is a theme, a
        /// journey, a creature count or a price, none of which names a card.
        ///
        /// Reported as `card`, the same property `stats_unlock_tapped` carries
        /// and produced from the same enum, so the tap and the presentation it
        /// opens are one breakdown rather than two counts nothing can stitch
        /// together - analytics runs with person profiles off, so the tap firing
        /// milliseconds earlier is unreachable from here.
        ///
        /// It is the third refinement of the attribution, and it rides the whole
        /// funnel for the reason the other two do: on the impression alone it
        /// would give a count of views per card and no rate, and which of the
        /// five locked cards actually *sells* the subscription is the only
        /// question worth asking of them. Absent rather than blank on the other
        /// nine entry points.
        public let lockedStatsCard: PaywallStatsCard?
        /// See `Presentation`. Settings, onboarding and recurring tank prompts use `.guided`.
        public let presentation: Presentation

        /// The guided flow's current page. Meaningless under `.standard`,
        /// where it stays at `.value` and nothing reads it.
        var step: GuidedStep = .value
        var selectedPlan: SubscriptionPlan
        /// Whether `.onLoad` has already run for this presentation.
        ///
        /// The view's `.onLoad` is `@State`-guarded, so one `PaywallView` sends the action
        /// once - but two of them send it twice, and in production two of them exist. On the
        /// locked-theme route the sheet is attached to the navigation stack's root while a
        /// picker is pushed above it, and its content is built twice: `paywall_viewed` and
        /// `$screen paywall` both arrive in pairs ~5ms apart, on every version measured, in
        /// every session that entered this way. Entering from Settings - no pushed
        /// destination - fires exactly once.
        ///
        /// Why guarded here rather than in the view: the view-layer cause is unconfirmed (it
        /// needs a running app to pin down), the reducer is where the cost actually lands -
        /// duplicate analytics *and* a second StoreKit product fetch - and a guard here is
        /// correct whatever rebuilds the view. `.onLoad` is genuinely once-per-presentation;
        /// re-fetching prices is `retryProductsTapped`'s job and is unaffected.
        var didLoad: Bool = false
        /// The transaction-abandonment offer is on screen: the user reached
        /// Apple's payment sheet from the yearly plan and backed out, and the
        /// sheet is now offering the monthly plan instead of a dead end.
        var showsRecovery: Bool = false
        /// Latched the first time the offer is made, for the life of this
        /// presentation. A second cancel gets the plain message, never a
        /// second pitch - one offer is a recovery, two is a pursuit.
        var hasOfferedRecovery: Bool = false
        var isLoading: Bool
        var isRestoring: Bool
        var errorMessage: ErrorMessage?
        var restoreMessage: RestoreMessage?
        var entitlement: Entitlement
        /// StoreKit-resolved, storefront-localized prices keyed by plan, loaded
        /// on `.onLoad`. Empty until the fetch lands (the plan cards show a
        /// skeleton), so the displayed price always matches the buyer's currency
        /// instead of a hardcoded figure.
        var productInfos: [SubscriptionPlan: SubscriptionProductInfo]
        /// Drives the price skeleton (`.loading`) and the retry affordance
        /// (`.failed`); the prices themselves live in `productInfos`.
        var priceLoadState: PriceLoadState
        /// The legal screen pushed on the paywall's own navigation stack, or
        /// `nil`. The footer Terms / Privacy buttons push the same
        /// `LegalDocumentView` from `SharedUI` that Settings uses (a WebView over
        /// the unlisted rjlabs.app/pixfin pages); the system back chevron clears
        /// this through the `navigationDestination(item:)` binding.
        var legalDocument: LegalDocument?
        /// How many species the bundled catalog holds, interpolated into the
        /// premium tier's feature list.
        ///
        /// The count used to be typed into the copy, which meant every content
        /// drop silently invalidated it: the string still said 28 two species
        /// after the reef gained a mantis shrimp and a shark. Reading it from
        /// the catalog is the only version that cannot go stale. Resolved at
        /// init rather than on `.onLoad` so the card never renders a zero
        /// first.
        ///
        /// It comes from a static default rather than `@Dependency`, because
        /// the catalog's size is a build-time fact and reading it through the
        /// dependency system made it everyone's problem: `State.init` runs
        /// wherever the sheet is presented from, so Stats, Settings, Tank and
        /// Gallery all had to carry a species repository just to construct a
        /// paywall they never inspect. Several of them build the state outside
        /// any `withDependencies` context, where no override can reach it, and
        /// the two suites that pass `UnimplementedSpeciesRepository` to assert
        /// they never touch species would have had to stop asserting it.
        let speciesCount: Int

        /// How many themes the paid tier unlocks, and how many encyclopedias
        /// exist in total. Derived rather than stored: `SpeciesTheme` is a
        /// `CaseIterable` enum, so unlike `speciesCount` there is no catalog to
        /// read and nothing to override. They are on `State` anyway so the
        /// feature list reads all three counts the same way.
        var premiumThemeCount: Int { SpeciesTheme.allCases.filter(\.isPremium).count }
        var encyclopediaCount: Int { SpeciesTheme.allCases.count }

        /// Whether the yearly plan's free-trial copy renders: the trial callout
        /// on its comparison card, the "· 7-day free trial" tail on its plan
        /// row, and the "Start free trial" CTA.
        ///
        /// Optimistic until the product fetch lands. The trial is the shipped
        /// offer, so the only thing that can take it away is a positive answer
        /// from StoreKit that this Apple ID has already used it. Flipping the
        /// copy ON after the fetch would make the eligible majority watch the
        /// trial appear out of nowhere; flipping it OFF for an ineligible user
        /// is the one correction this exists to make. A failed fetch stays
        /// optimistic for the same reason - purchase re-reads the product on
        /// its own, and Apple's sheet states the real terms either way. A load
        /// that came back without a yearly row at all is no answer, not a no.
        var showsTrial: Bool {
            guard let yearly = productInfos[.yearly] else { return true }
            return yearly.isTrialAvailable
        }

        /// The guided pages this presentation can actually show. The trial
        /// page rides `showsTrial`, so it is on the list exactly when the
        /// plan row and the CTA are promising a trial too.
        var guidedSteps: [GuidedStep] {
            showsTrial ? GuidedStep.allCases : [.value, .plans]
        }

        /// The page after the current one, or `nil` on the last. A current
        /// page that is no longer on the list (the trial page, withdrawn
        /// under the user) resolves to the prices rather than nowhere.
        var nextGuidedStep: GuidedStep? {
            guard let index = guidedSteps.firstIndex(of: step) else { return .plans }
            let next = guidedSteps.index(after: index)
            return next < guidedSteps.endIndex ? guidedSteps[next] : nil
        }

        /// `speciesCount` is defaulted rather than fixed so a test can still
        /// pin it to a known number and prove the feature list is not carrying
        /// a literal.
        public init(
            entryPoint: PaywallEntryPoint,
            lockedTheme: SpeciesTheme? = nil,
            lockedSpecies: Species? = nil,
            lockedStatsCard: PaywallStatsCard? = nil,
            presentation: Presentation = .standard,
            speciesCount: Int = BundledSpeciesRepository.catalogCount
        ) {
            self.speciesCount = speciesCount
            self.entryPoint = entryPoint
            self.lockedTheme = lockedTheme
            self.lockedSpecies = lockedSpecies
            self.lockedStatsCard = lockedStatsCard
            self.presentation = presentation
            self.selectedPlan = .yearly
            self.isLoading = false
            self.isRestoring = false
            self.errorMessage = nil
            self.restoreMessage = nil
            self.entitlement = .notSubscribed
            self.productInfos = [:]
            self.priceLoadState = .loading
            self.legalDocument = nil
        }

        /// **What gated this person**, and the only thing every funnel event is
        /// split by: which surface opened the sheet, plus the paid biome and the
        /// creature behind it where those exist.
        ///
        /// Every property here describes the *gate*, never the user's own tank -
        /// which is what makes them readable together. Each is absent rather
        /// than blank when this gate does not have one, so the six entry points
        /// nothing themed gates do not grow a blank biome of their own in a
        /// breakdown, and the nine with no card do not grow a blank one.
        var attribution: [AnalyticsParameterId: AnalyticsValue] {
            var properties: [AnalyticsParameterId: AnalyticsValue] = [
                .entryPoint: .string(entryPoint.rawValue),
            ]
            if let lockedTheme {
                properties[.theme] = .string(lockedTheme.analyticsName)
            }
            if let lockedSpecies {
                properties[.speciesId] = .string(lockedSpecies.id)
            }
            if let lockedStatsCard {
                properties[.card] = .string(lockedStatsCard.rawValue)
            }
            return properties
        }
    }

    /// Purchase / restore failure as a case rather than resolved copy — see the
    /// note on `SettingsFeature.RestoreMessage`. A `String` assigned here would
    /// be resolved in the process language when the reducer ran, so it couldn't
    /// follow the environment locale at render.
    public enum ErrorMessage: Equatable, Sendable {
        case purchaseFailed
        case restoreFailed
        case purchaseCancelled

        var textKey: LocalizedStringKey {
            switch self {
            case .purchaseFailed:    return "Paywall.Error.PurchaseFailed"
            case .restoreFailed:     return "Paywall.Error.RestoreFailed"
            case .purchaseCancelled: return "Paywall.Error.Cancelled"
            }
        }
    }

    /// Restore completed but found nothing to restore.
    public enum RestoreMessage: Equatable, Sendable {
        case nothingToRestore

        var textKey: LocalizedStringKey {
            switch self {
            case .nothingToRestore: return "Paywall.Restore.NothingToRestore"
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case entitlementResolved(Entitlement)
        case productsResponse(Result<[SubscriptionProductInfo], Error>)
        case retryProductsTapped
        case planSelected(SubscriptionPlan)
        case subscribeTapped
        /// The offer's own button: switch to monthly and go straight to the
        /// payment sheet, so accepting is one tap rather than pick-then-tap.
        case recoveryAccepted
        case restoreTapped
        case termsTapped
        case privacyTapped
        case closeTapped
        /// Guided flow only: the Continue button on a page. Swiping drives
        /// `step` through the binding instead; both routes arrive as
        /// `stepAppeared`.
        case nextTapped
        /// Guided flow only: a page came on screen, by button or by swipe.
        /// Sent from the view's `onChange(of: step)` so both routes report,
        /// the way onboarding's step arrival does. Analytics only.
        case stepAppeared(GuidedStep)
        case purchaseComplete(Result<Entitlement, Error>)
        case restoreComplete(Result<Entitlement, Error>)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case subscribed(Entitlement)
        case dismissed
    }

    @Dependency(\.subscriptionService) var subscriptionService

    /// Whether a purchase failure earns the transaction-abandonment offer.
    /// Only a cancel, only from the yearly plan, and only once: Lifetime has
    /// no monthly to fall back to, a cancel from monthly has already declined
    /// the fallback, and a second cancel from yearly has answered the offer.
    /// Shared by the reducer and the analytics map so the two can never
    /// disagree about whether the offer went up.
    static func offersRecovery(after error: Error, state: State) -> Bool {
        (error as? SubscriptionError) == .cancelled
            && state.selectedPlan == .yearly
            && !state.hasOfferedRecovery
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                // Once per presentation. A second delivery is a duplicated view, never a
                // reason to fetch StoreKit again.
                guard !state.didLoad else { return .none }
                state.didLoad = true
                // Load the localized prices first (the visible thing), then the
                // entitlement. One sequential effect keeps the action order
                // deterministic; neither value gates the paywall from showing.
                return .run { [subscriptionService] send in
                    await send(.productsResponse(Result {
                        try await subscriptionService.products()
                    }))
                    await send(.entitlementResolved(
                        await subscriptionService.currentEntitlement()
                    ))
                }

            case .entitlementResolved(let entitlement):
                state.entitlement = entitlement
                return .none

            case .productsResponse(.success(let infos)):
                state.productInfos = Dictionary(
                    infos.map { ($0.plan, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                // An empty result is a soft failure (StoreKit returned nothing) —
                // surface retry rather than stranding the cards on skeletons.
                state.priceLoadState = infos.isEmpty ? .failed : .loaded
                // The trial page can be withdrawn under the user: the flow
                // opens optimistic, and this is the moment StoreKit can say
                // the trial is used up. A selection pointing at a page that
                // no longer exists is the one thing a paged TabView cannot
                // recover from on its own.
                if state.step == .trial, !state.showsTrial {
                    state.step = .plans
                }
                return .none

            case .productsResponse(.failure):
                // Keep prices empty and flag the failure so the cards keep their
                // skeleton and a retry control appears. Purchase still works (it
                // re-fetches the product independently of this display fetch).
                state.priceLoadState = .failed
                return .none

            case .retryProductsTapped:
                guard state.priceLoadState == .failed else { return .none }
                state.priceLoadState = .loading
                return .run { [subscriptionService] send in
                    await send(.productsResponse(Result {
                        try await subscriptionService.products()
                    }))
                }

            case .planSelected(let plan):
                state.selectedPlan = plan
                // Picking any plan by hand means the user has moved on from
                // the offer, whether or not they took it.
                state.showsRecovery = false
                return .none

            case .subscribeTapped:
                guard !state.isLoading, !state.isRestoring else { return .none }
                state.isLoading = true
                state.errorMessage = nil
                state.restoreMessage = nil
                state.showsRecovery = false
                let plan = state.selectedPlan
                return .run { [subscriptionService] send in
                    await send(.purchaseComplete(Result {
                        try await subscriptionService.purchase(plan: plan)
                    }))
                }

            case .restoreTapped:
                guard !state.isLoading, !state.isRestoring else { return .none }
                state.isRestoring = true
                state.errorMessage = nil
                state.restoreMessage = nil
                return .run { [subscriptionService] send in
                    await send(.restoreComplete(Result {
                        try await subscriptionService.restorePurchases()
                    }))
                }

            case .termsTapped:
                state.legalDocument = .terms
                return .none

            case .privacyTapped:
                state.legalDocument = .privacy
                return .none

            case .nextTapped:
                guard state.presentation == .guided, let next = state.nextGuidedStep else { return .none }
                state.step = next
                return .none

            case .stepAppeared:
                return .none

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .purchaseComplete(.success(let entitlement)):
                state.isLoading = false
                state.entitlement = entitlement
                if entitlement.isPremium {
                    return .send(.delegate(.subscribed(entitlement)))
                }
                return .none

            case .purchaseComplete(.failure(let error)):
                state.isLoading = false
                // A deferred purchase (Ask to Buy / SCA) isn't a failure and
                // isn't actionable on the paywall — the request is in flight
                // and resolves later through the service's `Transaction.updates`
                // listener (which publishes premium app-wide on approval).
                // Approval is asynchronous (a parent may approve minutes or
                // days later), so close the paywall rather than stranding the
                // user on it; the system Ask-to-Buy sheet already confirmed the
                // request was sent.
                if (error as? SubscriptionError) == .pending {
                    return .send(.delegate(.dismissed))
                }
                // A cancel at Apple's sheet is the one conversion-shaped moment
                // this funnel has actually produced, and it used to end on
                // "Purchase canceled." with nothing to do next. From the yearly
                // plan it now gets one offer of the other recurring plan; every
                // other cancel keeps the plain message.
                if Self.offersRecovery(after: error, state: state) {
                    state.hasOfferedRecovery = true
                    state.showsRecovery = true
                    return .none
                }
                state.errorMessage = Self.errorMessage(for: error, isRestore: false)
                return .none

            case .recoveryAccepted:
                guard state.showsRecovery else { return .none }
                state.showsRecovery = false
                // Straight through `subscribeTapped` rather than a parallel
                // purchase path, so the guards, the loading state and the
                // subscribe analytics are the ones every other purchase gets.
                state.selectedPlan = .monthly
                return .send(.subscribeTapped)

            case .restoreComplete(.success(let entitlement)):
                state.isRestoring = false
                state.entitlement = entitlement
                if entitlement.isPremium {
                    return .send(.delegate(.subscribed(entitlement)))
                }
                state.restoreMessage = .nothingToRestore
                return .none

            case .restoreComplete(.failure(let error)):
                state.isRestoring = false
                // `nil` on a cancel: the user dismissed the App Store sign-in
                // sheet themselves and needs no line telling them so, least of
                // all in the error slot.
                state.errorMessage = Self.errorMessage(for: error, isRestore: true)
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            // Every funnel step carries the attribution, not just the view: it
            // is only useful if the impression AND the conversion can be split
            // by the same key.
            //
            // Two properties, not one. `entry_point` is which surface opened the
            // sheet; `theme` is which paid biome did the gating, present only on
            // the four entry points that have one. The second is a refinement of
            // the first and travels with it for the same reason - a theme on the
            // impression alone would give a count of views per biome and no rate,
            // and `theme_picker_locked` firing milliseconds earlier cannot be
            // stitched to this presentation, because analytics runs with person
            // profiles off.
            let attribution = state.attribution
            // Merged in rather than written at each site: `theme` is optional, so
            // a dictionary literal cannot carry it conditionally. The event's own
            // properties win a collision - nothing sets `theme` itself today, and
            // if something ever does it means the event's own reading, not this.
            func attributed(
                _ properties: [AnalyticsParameterId: AnalyticsValue]
            ) -> [AnalyticsParameterId: AnalyticsValue] {
                properties.merging(attribution) { own, _ in own }
            }
            switch action {
            // `$screen` alone carried no properties, so paywall traffic was a
            // bare count with nothing to segment. This is the impression event:
            // which surface presented it, which tank the person was on, and
            // whether they have ever bought a morph.
            //
            // Deliberately NOT `is_premium` or the selected plan - both are
            // still at their initial values on this pass (the entitlement fetch
            // hasn't landed and the plan is the yearly default), so recording
            // them here would only ever log the defaults.
            case .onLoad:
                // Pre-base, so the flag still reads false on the delivery that counts and
                // true on any duplicate - the same read `retryProductsTapped` below uses.
                // Without it `paywall_viewed` double-counts the top of the only conversion
                // funnel there is, and only on one of its entry points, which skews the
                // comparison between them rather than merely inflating a total.
                guard !state.didLoad else { return [] }
                var properties = attributed(Self.tankContext())
                properties[.hasBoughtMorph] = .bool(Self.hasBoughtMorph())
                return [
                    .screen(.paywall),
                    .track(.init(id: .paywallViewed, properties: properties)),
                ]

            case let .productsResponse(.success(infos)):
                // An empty result is a soft failure (StoreKit returned nothing),
                // so it counts toward the same price-load-failure signal.
                return infos.isEmpty ? [.track(.init(id: .paywallPricesLoadFailed))] : []

            case .productsResponse(.failure):
                return [.track(.init(id: .paywallPricesLoadFailed))]

            case .retryProductsTapped:
                // Guarded on the pre-base state so a no-op retry (the control
                // isn't shown unless prices failed) isn't tracked.
                guard state.priceLoadState == .failed else { return [] }
                return [.track(.init(id: .paywallPricesRetryTapped))]

            // Entry point here too: it sits between the impression and the
            // subscribe tap, which both carry it, so without it the funnel has
            // a hole exactly where "which surface makes people reach for
            // Lifetime rather than Yearly" would be answered.
            case let .planSelected(plan):
                return [.track(.init(
                    id: .paywallPlanSelected,
                    properties: attributed([.plan: .string(plan.rawValue)])
                ))]

            case .subscribeTapped:
                guard !state.isLoading, !state.isRestoring else { return [] }
                return [.track(.init(
                    id: .paywallSubscribeTapped,
                    properties: attributed([.plan: .string(state.selectedPlan.rawValue)])
                ))]

            case let .purchaseComplete(.success(entitlement)):
                var properties = attributed([
                    .plan:           .string(state.selectedPlan.rawValue),
                    .isPremium:      .bool(entitlement.isPremium),
                    .hasBoughtMorph: .bool(Self.hasBoughtMorph()),
                ])
                // Revenue rides along only when the price fetch landed. Purchase
                // works independently of that fetch (it re-reads the product), so
                // this really can be missing — and an absent property is far
                // better than a 0, which would silently drag every average down.
                if let info = state.productInfos[state.selectedPlan] {
                    properties[.revenue] = .decimal(info.price)
                    properties[.currency] = .string(info.currencyCode)
                }
                return [.track(.init(id: .paywallPurchaseSucceeded, properties: properties))]

            case let .purchaseComplete(.failure(error)):
                // Pending (deferred) is neither a failure nor a cancellation —
                // keep the funnel honest with its own event.
                let id: AnalyticsEventId
                switch error as? SubscriptionError {
                case .cancelled: id = .paywallPurchaseCancelled
                case .pending:   id = .paywallPurchasePending
                default:         id = .paywallPurchaseFailed
                }
                // The entry point belongs on all three, and its absence was the one place
                // this map broke the rule stated at the top of it. Every other step carried
                // it, so a surface's drop between `paywall_subscribe_tapped` and
                // `paywall_purchase_succeeded` was visible and unattributable - and that gap
                // is made up ENTIRELY of these three events, so "which surface loses people
                // at the StoreKit sheet" was the one funnel question the property could not
                // answer. Seen on a 2026-09-04 device log as a bare
                // `paywall_purchase_cancelled { plan: lifetime }` between a subscribe tap
                // and a dismissal that both named `encyclopedia_locked`.
                var properties = attributed([.plan: .string(state.selectedPlan.rawValue)])
                // `error_code` rides only the genuine failure, exactly as it does on the
                // restore branch below and for the same reason: on a cancel or a deferral it
                // could only repeat what the event id already says. Without it a purchase
                // failure was a bare count, while the restore path two branches down had
                // carried the code all along.
                if id == .paywallPurchaseFailed {
                    properties[.errorCode] = .string(SubscriptionError.analyticsCode(for: error))
                }
                var commands: [AnalyticsCommand] = [.track(.init(id: id, properties: properties))]
                // The impression of the offer, beside the cancel that earned it
                // rather than instead of it: the cancel is the funnel step, the
                // offer is what this presentation did about it. Pre-base state,
                // so the same predicate the reducer is about to apply.
                if Self.offersRecovery(after: error, state: state) {
                    commands.append(.track(.init(
                        id: .paywallRecoveryShown,
                        properties: attributed([.plan: .string(state.selectedPlan.rawValue)])
                    )))
                }
                return commands

            // How far into the guided flow a presentation got. `paywall_viewed` already
            // covers the opening page, so this fires for the arrivals after it; a swipe
            // and a Continue land here the same way, through the view's step change.
            case let .stepAppeared(step):
                return [.track(.init(
                    id: .paywallStepViewed,
                    properties: attributed([.step: .string(step.rawValue)])
                ))]

            // The plan carried is the one being taken, not the one cancelled from - the
            // `paywall_recovery_shown` a moment earlier already named that, and this is
            // the event that pairs with the `paywall_subscribe_tapped` it triggers.
            // Guarded on the pre-base flag the reducer guards on, so a tap that reaches
            // the reducer as a no-op is not counted as an acceptance.
            case .recoveryAccepted:
                guard state.showsRecovery else { return [] }
                return [.track(.init(
                    id: .paywallRecoveryAccepted,
                    properties: attributed([.plan: .string(SubscriptionPlan.monthly.rawValue)])
                ))]

            // Restoring carries the entry point too, which completes the rule at the top of
            // this map rather than extending it. It is not a step in the purchase funnel, but
            // it IS the other way a session on this sheet resolves, and `restore_succeeded`
            // leaves the user premium exactly as a purchase does - so without it a returning
            // subscriber reads, per surface, as an impression followed by a dismissal, which
            // is indistinguishable from an abandonment.
            //
            // Note this family is the paywall's alone: Settings' own Restore Purchases row
            // fires `settings_restore_*`, so these rows never mix two surfaces and the entry
            // point is separating paywall presentations from each other.
            case .restoreTapped:
                guard !state.isLoading, !state.isRestoring else { return [] }
                return [.track(.init(
                    id: .paywallRestoreTapped,
                    properties: attribution
                ))]

            case let .restoreComplete(.success(entitlement)):
                return [.track(.init(
                    id: entitlement.isPremium ? .paywallRestoreSucceeded : .paywallRestoreEmpty,
                    properties: attribution
                ))]

            case let .restoreComplete(.failure(error)):
                // Same split as `purchaseComplete` above, for the same reason: a
                // user who backs out of the App Store sign-in sheet has not hit a
                // failure, and folding the two together made `restore_failed`
                // read 100% failure when every one of them was a cancellation.
                // `error_code` rides only the genuine failures - on a cancel it
                // could only ever repeat what the event id already says.
                guard (error as? SubscriptionError) != .cancelled else {
                    return [.track(.init(
                        id: .paywallRestoreCancelled,
                        properties: attribution
                    ))]
                }
                return [.track(.init(
                    id: .paywallRestoreFailed,
                    properties: attributed([
                        .errorCode: .string(SubscriptionError.analyticsCode(for: error)),
                    ])
                ))]

            case .termsTapped:
                return [.track(.init(id: .paywallTermsTapped))]

            case .privacyTapped:
                return [.track(.init(id: .paywallPrivacyTapped))]

            case .closeTapped:
                return [Self.dismissedCommand(state: state)]

            default:
                return []
            }
        }
    }
}

extension PaywallFeature {

    /// `nil` means "say nothing", which is the right answer for a restore the
    /// user cancelled: they dismissed the App Store sign-in sheet on purpose and
    /// already know it. A cancelled *purchase* keeps its acknowledgement, which
    /// is an existing deliberate choice and a different moment - the user was
    /// mid-transaction rather than mid-recovery.
    ///
    /// The cancel check used to come before the `isRestore` one and returned
    /// `.purchaseCancelled` either way, so a cancelled restore reported
    /// "Purchase canceled." about a purchase that never happened.
    static func errorMessage(for error: Error, isRestore: Bool) -> ErrorMessage? {
        if (error as? SubscriptionError) == .cancelled {
            return isRestore ? nil : .purchaseCancelled
        }
        return isRestore ? .restoreFailed : .purchaseFailed
    }
}

extension PaywallFeature {

    /// The dismissal event. Entry point rides on it, so a surface's conversion rate has a
    /// denominator that isn't just impressions.
    ///
    /// Exposed rather than kept to the `.closeTapped` case because this feature cannot see
    /// every way it is closed. An interactive swipe-down arrives as
    /// `PresentationAction.dismiss`, which `ifLet` handles on the **parent** - so for as
    /// long as only the ✕ reported, every swipe was an impression with no dismissal. A
    /// device log showed six `paywall_viewed` against four `paywall_dismissed`, the two
    /// gaps landing exactly where a swipe restored the screen underneath. That undercounts
    /// per-surface abandonment and leaves "viewed, neither dismissed nor purchased" as a
    /// phantom bucket which is really just the people who swiped.
    ///
    /// The payload lives here rather than being rebuilt at each of the four presentation
    /// sites, so the button and the gesture can never disagree about what they report.
    /// Presenters read it from their own pre-base state, where the sheet is still present.
    public static func dismissedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .paywallDismissed,
            properties: state.attribution
        ))
    }
}

// MARK: - View

public struct PaywallView: View {

    @Bindable var store: StoreOf<PaywallFeature>
    // Observed once here and passed down to PaywallScreenContent. The
    // accessibilityReduceMotion environment value is read-only, so passing it as a
    // value (rather than having the child read the environment) is what lets snapshot
    // tests inject it — mirrors EmptyStateView.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<PaywallFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            Group {
                switch store.presentation {
                case .standard:
                    ScrollView {
                        PaywallScreenContent(store: store, reduceMotion: reduceMotion)
                    }
                    .accessibilityIdentifier(AccessibilityID.Paywall.root)
                case .guided:
                    PaywallGuidedContent(store: store, reduceMotion: reduceMotion)
                }
            }
            .background(PaywallBackdrop())
            // The reef scene is bright in Light mode, so declare it: the over-water
            // glass CTA's label flips to dark in Light mode (and stays white in Dark)
            // instead of washing out on the pale turquoise.
            .sceneOverlayBackdrop(brightInLightMode: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Paywall.close)
                }
            }
            .overlay {
                if store.isLoading || store.isRestoring {
                    ProgressView()
                        .controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            // Footer Terms / Privacy push the shared legal screen onto the
            // paywall's own stack — an in-app WebView loading the unlisted
            // rjlabs.app/pixfin pages.
            .navigationDestination(item: $store.legalDocument) { document in
                LegalDocumentView(document: document)
            }
        }
        // On iPad the sheet presents as a centered card; size it to a full page
        // so the comparison cards + gallery strip aren't cramped. No effect on
        // the iPhone bottom sheet, which sizes via detents. Applied here (once)
        // so all paywall entry points inherit it.
        .presentationSizing(.page)
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical stack of paywall sections — extracted from `PaywallView` so
/// snapshot tests can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic content size. Marked `internal` so `@testable
/// import Paywall` exposes it to tests.
struct PaywallScreenContent: View {

    @Bindable var store: StoreOf<PaywallFeature>

    // Drives the pay button's attention pulse; freezes it to a static ring under
    // Reduce Motion. Received as a value from PaywallView (which observes the
    // environment) rather than read here, so snapshot tests can inject it — the
    // accessibilityReduceMotion environment value is read-only and can't be overridden.
    let reduceMotion: Bool

    /// Whether the pitch sections (hero + gallery strip) render above the
    /// comparison and plans. The standard sheet shows them; the guided flow's
    /// last page omits them, because its first two pages already made the
    /// pitch and repeating it under the prices is what value-before-price
    /// exists to avoid.
    var includesPitch: Bool = true

    var body: some View {
        VStack(spacing: 28) {
            if includesPitch { hero }
            comparisonCards
            if includesPitch { galleryStrip }
            subscriptionPlanCards
            oneTimePurchaseSection
            priceLoadRetry
            feedbackArea
            recoveryCard
            primaryAction
            restoreButton
            disclosure
            legalLinks
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Text("Paywall.Title", bundle: .module)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text("Paywall.Subtitle", bundle: .module)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var comparisonCards: some View {
        VStack(spacing: 12) {
            Text("Paywall.Comparison.Header", bundle: .module)
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            ComparisonCard(
                titleKey: "Paywall.Comparison.Free.Title",
                features: Text("Paywall.Comparison.Free.Features", bundle: .module),
                badgeKey: "Paywall.Comparison.Free.Badge",
                trialKey: nil,
                isHighlighted: false
            )
            ComparisonCard(
                titleKey: "Paywall.Comparison.Monthly.Title",
                features: Text(
                    "Paywall.Comparison.Monthly.Features \(store.speciesCount) \(store.premiumThemeCount) \(store.encyclopediaCount)",
                    bundle: .module
                ),
                badgeKey: nil,
                trialKey: nil,
                isHighlighted: false
            )
            ComparisonCard(
                titleKey: "Paywall.Comparison.Yearly.Title",
                features: Text("Paywall.Comparison.Yearly.Features", bundle: .module),
                badgeKey: "Paywall.Comparison.Yearly.Badge",
                trialKey: store.showsTrial ? "Paywall.Comparison.Yearly.TrialCallout" : nil,
                isHighlighted: true
            )
        }
    }

    private var galleryStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paywall.Gallery.Header", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(galleryTiles) { tile in
                        PaywallGalleryTile(content: tile.content, titleKey: tile.titleKey)
                    }
                }
            }
        }
    }

    private var galleryTiles: [PaywallGalleryTileSpec] {
        // Ordered to lead with the proven conversion levers (the named-creature
        // collection is the moat; themes rank below it): species → themes →
        // journeys → unlimited gallery → stats. Each tile *shows* real content
        // (creature sprites, theme gradients, a chart motif) rather than a flat
        // SF Symbol — "show, don't tell".
        let creatures = PaywallShowcase.species
        return [
            .init(id: "species",
                  content: .creatures(Array(creatures.prefix(4)), columns: 2),
                  titleKey: "Paywall.Gallery.Species"),
            // Every premium theme, one band each — and the two green ones
            // are doing the real work. Two blue bands read as one product with
            // a brightness slider; Satoyama's moss and Amazon's jungle green
            // are what say the paid tier is somewhere else entirely rather than
            // deeper. They are 47° apart at Stop2, which is the whole reason
            // this tile can carry two greens without them reading as one.
            .init(id: "themes",
                  content: .gradientBands(
                      SpeciesTheme.allCases.filter(\.isPremium).map(\.galleryGradientColors)
                  ),
                  titleKey: "Paywall.Gallery.Themes"),
            .init(id: "journeys",
                  content: .journeyScene(
                      colors: JourneyGradients.tropicalReefSwim,
                      creature: PaywallShowcase.speciesRepo.species(id: "clownfish")
                  ),
                  titleKey: "Paywall.Gallery.Journeys"),
            .init(id: "unlimited",
                  content: .creatures(Array(creatures.prefix(9)), columns: 3),
                  titleKey: "Paywall.Gallery.UnlimitedGallery"),
            .init(id: "stats", content: .miniBars, titleKey: "Paywall.Gallery.Stats"),
        ]
    }


    private var subscriptionPlanCards: some View {
        VStack(spacing: 10) {
            ForEach([SubscriptionPlan.yearly, .monthly], id: \.self) { plan in
                PlanCard(
                    plan: plan,
                    displayPrice: store.productInfos[plan]?.displayPrice,
                    showsTrial: store.showsTrial,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }
        }
    }

    private var oneTimePurchaseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paywall.OneTime.Header", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            PlanCard(
                plan: .lifetime,
                displayPrice: store.productInfos[.lifetime]?.displayPrice,
                showsTrial: store.showsTrial,
                isSelected: store.selectedPlan == .lifetime,
                onTap: { store.send(.planSelected(.lifetime)) }
            )
        }
    }

    @ViewBuilder
    private var priceLoadRetry: some View {
        if store.priceLoadState == .failed {
            Button {
                store.send(.retryProductsTapped)
            } label: {
                Label {
                    Text("Paywall.Price.LoadFailed", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(.footnote)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier(AccessibilityID.Paywall.retryPrices)
        }
    }

    @ViewBuilder
    private var feedbackArea: some View {
        if let errorMessage = store.errorMessage {
            Text(errorMessage.textKey, bundle: .module)
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.Paywall.errorMessage)
        }
        if let restoreMessage = store.restoreMessage {
            Text(restoreMessage.textKey, bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    /// The transaction-abandonment offer: shown once, after a cancel at
    /// Apple's sheet from the yearly plan. It offers the other recurring plan
    /// and nothing else - no discount (there is no discounted product to
    /// offer), no countdown - and the close button above still works. It sits
    /// directly above the CTA so the year just backed out of and the month
    /// are one glance apart.
    @ViewBuilder
    private var recoveryCard: some View {
        if store.showsRecovery {
            VStack(alignment: .leading, spacing: 10) {
                // The card's visibility anchor sits on the title rather than on the
                // VStack around it. An identifier on a bare container propagates down
                // and overwrites every descendant's own - which took the accept
                // button's away, leaving the card queryable and its one action not.
                Text("Paywall.Recovery.Title", bundle: .module)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.Paywall.recovery)
                Text("Paywall.Recovery.Body", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    store.send(.recoveryAccepted)
                } label: {
                    recoveryCTA
                        .frame(maxWidth: .infinity)
                }
                .glassProminentButtonStyle()
                .disabled(store.isLoading || store.isRestoring)
                .accessibilityIdentifier(AccessibilityID.Paywall.recoveryAccept)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
    }

    /// Names the price on the button when StoreKit has supplied it, so the
    /// offer is a complete sentence - "Switch to monthly · 4,99 € / month" -
    /// and falls back to the plain switch when the fetch failed (purchase
    /// re-reads the product on its own, and Apple's sheet states the price).
    private var recoveryCTA: Text {
        if let price = store.productInfos[.monthly]?.displayPrice {
            return Text("Paywall.Recovery.CTA \(price)", bundle: .module)
        }
        return Text("Paywall.Recovery.CTA.NoPrice", bundle: .module)
    }

    private var primaryAction: some View {
        VStack(spacing: 10) {
            Button {
                store.send(.subscribeTapped)
            } label: {
                // Bare Text — glassButtonStyle owns the font / width / padding / label color.
                Text(primaryCTAKey, bundle: .module)
            }
            .glassButtonStyle()
            .attentionPulse(reduceMotion: reduceMotion)
            .disabled(store.isLoading || store.isRestoring)
            .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)

            Text(reliefKey, bundle: .module)
                .font(.caption)
                // Match the Restore Purchases label (.secondary); .tertiary washes
                // out over the reef backdrop.
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Paywall.relief)
        }
    }

    /// The button names what the tap buys, in the product's own noun, rather
    /// than what the tap costs. "Start free trial" left the free week to do
    /// the selling alone and said nothing about what was on the other side of
    /// it. The trial now leads the relief line directly beneath, so the
    /// benefit and its safety read as one unit - and the yearly row and the
    /// comparison card still carry the trial on their own.
    private var primaryCTAKey: LocalizedStringKey {
        store.selectedPlan.isRecurring
            ? "Paywall.CTA.Subscribe.Recurring"
            : "Paywall.CTA.Subscribe.Lifetime"
    }

    /// The line under the button answers the objection the tap is actually
    /// about. On a recurring plan that objection is commitment, so the line
    /// says there is none; when a trial is on offer the free week leads it.
    /// Lifetime buyers are the anti-subscription cohort by definition, so
    /// theirs says the one thing they came for. It tracks `showsTrial` the
    /// same way the plan row does, so an ineligible Apple ID is never promised
    /// a trial here that the row above has already withdrawn.
    private var reliefKey: LocalizedStringKey {
        switch store.selectedPlan {
        case .yearly:   return store.showsTrial ? "Paywall.CTA.Relief.Trial" : "Paywall.CTA.Relief.Recurring"
        case .monthly:  return "Paywall.CTA.Relief.Recurring"
        case .lifetime: return "Paywall.CTA.Relief.Lifetime"
        }
    }

    private var restoreButton: some View {
        Button {
            store.send(.restoreTapped)
        } label: {
            Text("Paywall.CTA.Restore", bundle: .module)
                .font(.subheadline)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(AccessibilityID.Paywall.restore)
    }

    private var disclosure: some View {
        Text(disclosureKey, bundle: .module)
            .font(.caption2)
            // Match the Restore Purchases label (.secondary); .tertiary washes out
            // over the reef backdrop.
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
    }

    private var disclosureKey: LocalizedStringKey {
        store.selectedPlan.isRecurring
            ? "Paywall.Disclosure.AutoRenewal"
            : "Paywall.Disclosure.OneTime"
    }

    private var legalLinks: some View {
        HStack(spacing: 16) {
            Button {
                store.send(.termsTapped)
            } label: {
                Text("Paywall.CTA.Terms", bundle: .module)
                    .font(.footnote)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityIdentifier(AccessibilityID.Paywall.terms)

            Text(verbatim: "·")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)

            Button {
                store.send(.privacyTapped)
            } label: {
                Text("Paywall.CTA.Privacy", bundle: .module)
                    .font(.footnote)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityIdentifier(AccessibilityID.Paywall.privacy)
        }
    }
}

/// The bundled-catalog showcase every preview grid on the sheet draws from -
/// the strip's tiles and the guided flow's opening page alike. Fixed content,
/// not user data, so one instance for the file.
private enum PaywallShowcase {

    /// One bundled-catalog instance for resolving the strip's fixed showcase
    /// content (not dynamic user data) — shared by the grids and the journey scene.
    static let speciesRepo = BundledSpeciesRepository()

    /// Curated premium creatures for the preview grids, ordered + chosen for
    /// square-cell fit (compact/round shapes first, measured by hero aspect ratio).
    /// Viperfish (2.6:1) and the seahorse (tall & thin) are deliberately left out —
    /// they shrink to nothing in a square cell. They still ship in-app; this is
    /// only the paywall preview.
    ///
    /// **Satoyama's five remaining and Amazon's seven art-less species are
    /// deliberately absent until their heroes land.** `PaywallCreatureGrid`
    /// falls back to a species' SF Symbol when its hero imageset hasn't
    /// shipped — correct
    /// behaviour in-app, and the wrong thing on the single highest-value
    /// conversion surface in the product, where a row of grey glyphs beside
    /// finished sprites reads as an unfinished app rather than a bigger roster.
    /// The theme bands above already sell both themes on colour with no art
    /// dependency at all.
    ///
    /// The pond turtle joins as Satoyama's first showcase creature. Add koi and
    /// the giant salamander once their heroes exist, plus the river stingray
    /// and poison frog from Amazon. The boto and arapaima are long and will
    /// shrink like the viperfish does.
    ///
    /// Amazon is **not** unrepresented in the meantime: the angelfish was
    /// always here and its sprites shipped long ago; the biology correction
    /// that moved it out of Tropical Reef quietly made this grid's premium
    /// showcase span four themes instead of three.
    static let species: [Species] = [
        // The prominent 2×2 Species tile (prefix 4) — highest fill + most
        // variety, and one species from each paid theme:
        "octopus", "jellyfish", "angelfish", "japanese-pond-turtle",
        // …rounded out for the 3×3 Unlimited-gallery tile (prefix 9):
        "clownfish", "giant-squid", "gulper-eel", "snowflake-moray", "blue-tang",
    ].compactMap { speciesRepo.species(id: $0) }
}

/// The three-page shape of the sheet: sell the creature, explain the trial,
/// then show the prices. The paging mirrors onboarding - a `.page` TabView
/// driven by `store.step`, VoiceOver focus moved to each page's title as it
/// arrives - because it is the same kind of screen: a short linear pitch
/// inside one presentation, not a navigation stack. The `.plans` page is the
/// standard content with its pitch sections removed, so the two shapes share
/// every card, every price line and the CTA. Marked `internal` so the
/// snapshot suite can render it, as it does `PaywallScreenContent`.
struct PaywallGuidedContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool
    @AccessibilityFocusState private var focusedStep: PaywallFeature.GuidedStep?

    var body: some View {
        TabView(selection: $store.step) {
            PaywallGuidedValuePage(store: store, focusedStep: $focusedStep)
                .tag(PaywallFeature.GuidedStep.value)

            // Present exactly when the plan row and the CTA are promising a
            // trial too; the reducer moves a selection off this page if the
            // product fetch withdraws it.
            if store.showsTrial {
                PaywallGuidedTrialPage(store: store, focusedStep: $focusedStep)
                    .tag(PaywallFeature.GuidedStep.trial)
            }

            ScrollView {
                PaywallScreenContent(store: store, reduceMotion: reduceMotion, includesPitch: false)
            }
            .tag(PaywallFeature.GuidedStep.plans)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .accessibilityIdentifier(AccessibilityID.Paywall.guided)
        .onChange(of: store.step) { _, newStep in
            // Move VoiceOver focus to the newly shown page's title on page change.
            focusedStep = newStep
        }
        // A second `onChange` rather than a line in the one above, as in onboarding:
        // that one is an accessibility side effect, this one is the funnel's
        // step-arrival signal, and they should be readable apart.
        .onChange(of: store.step) { _, newStep in
            store.send(.stepAppeared(newStep))
        }
    }
}

/// Page one: the roster is the pitch. Nine premium creatures in real art, the
/// emotional reframe under them, and the first of the flow's several mentions
/// of the trial - the flow's whole job is that a user reaches the prices
/// already knowing there is nothing to lose.
private struct PaywallGuidedValuePage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            PaywallCreatureGrid(species: Array(PaywallShowcase.species.prefix(9)), columns: 3)
                .frame(maxWidth: 300)
                .padding(.horizontal, 32)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Paywall.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .value)

                Text("Paywall.Subtitle", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                // Withheld, like every other mention, when StoreKit says the
                // trial is used up.
                if store.showsTrial {
                    Text("Paywall.Guided.Value.Trial", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .sceneOverlayForegroundStyle()
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            Spacer()

            Button {
                store.send(.nextTapped)
            } label: {
                Text("Paywall.Guided.Continue", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .glassButtonStyle()
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.Paywall.guidedValueNext)
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}

/// Page two: how the trial works, as a timeline rather than a badge. Today
/// everything unlocks; until day seven cancelling is two taps and costs
/// nothing; on day seven the yearly plan starts at the real price. Every row
/// is something the app can actually stand behind - there is no reminder
/// promised here, because none is sent.
private struct PaywallGuidedTrialPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Text("Paywall.Guided.Trial.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .trial)
                .padding(.horizontal, 32)

            VStack(alignment: .leading, spacing: 0) {
                timelineRow(
                    titleKey: "Paywall.Guided.Trial.Today.Title",
                    body: Text("Paywall.Guided.Trial.Today.Body \(store.speciesCount)", bundle: .module),
                    isLast: false
                )
                timelineRow(
                    titleKey: "Paywall.Guided.Trial.Middle.Title",
                    body: Text("Paywall.Guided.Trial.Middle.Body", bundle: .module),
                    isLast: false
                )
                timelineRow(
                    titleKey: "Paywall.Guided.Trial.Day7.Title",
                    body: day7Body,
                    isLast: true
                )
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Display only, so plain `.regular` glass like the comparison cards.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 24)

            Text("Paywall.Guided.Trial.Footer", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            Button {
                store.send(.nextTapped)
            } label: {
                Text("Paywall.Guided.Continue", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .glassButtonStyle()
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.Paywall.guidedTrialNext)
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }

    /// Names the real yearly price when StoreKit has supplied it, so the last
    /// row is the exact sentence Apple's sheet will show; falls back to the
    /// same row without a figure when the fetch failed.
    private var day7Body: Text {
        if let price = store.productInfos[.yearly]?.displayPrice {
            return Text("Paywall.Guided.Trial.Day7.Body \(price)", bundle: .module)
        }
        return Text("Paywall.Guided.Trial.Day7.Body.NoPrice", bundle: .module)
    }

    private func timelineRow(titleKey: LocalizedStringKey, body: Text, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(.tint)
                    .frame(width: 10, height: 10)
                    .padding(.top, 5)
                if !isLast {
                    Rectangle()
                        .fill(.tint.opacity(0.35))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(titleKey, bundle: .module)
                    .font(.headline)
                body
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : 16)
        }
    }
}

// MARK: - Subviews

/// Soft depth wash behind the whole paywall. The paywall is the one screen
/// deliberately *not* over the live water scene, so this is a lightweight bespoke
/// backdrop in the same spirit as `PaywallJourneyScene`: an opaque system-background
/// floor with a gentle reef-tinted glow up top that fades out before the dense
/// comparison + legal copy. It stays light enough that the existing dark/white
/// content text reads unchanged in both appearances, and it gives the glass cards
/// near the top some color to refract — so they read as glass rather than flat
/// panels over plain white. Applied at the `PaywallView` level (behind the
/// `ScrollView`), so it's pinned to the viewport and the content scrolls over it,
/// exactly like a system sheet's fixed backdrop.
/// Marked `internal` rather than `private` so the guided flow's snapshot suite
/// can compose it behind `PaywallGuidedContent` the way `PaywallView` does.
struct PaywallBackdrop: View {

    // Respect Reduce Motion: TankBackgroundView freezes its bubble drift + parallax
    // when this is set. View-only animation input, so read it here directly.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The Tropical Reef Swim journey scene (turquoise gradient + rising bubble
    /// particles), resolved once from the bundled catalog — pure in-app data, the
    /// same way the gallery strip resolves its showcase species.
    private static let reefSwim = BundledJourneyRepository().defaultJourney(for: .tropicalReef)

    var body: some View {
        ZStack {
            // Opaque floor — nothing behind the sheet ever bleeds through, so the
            // dense comparison text + legal fine print stay fully legible. Same
            // `.background` ShapeStyle the paywall used before.
            Rectangle().fill(.background)

            // The live reef-swim scene (turquoise gradient + swimming bubbles),
            // full-screen behind the sheet. The mask holds its alpha below 1
            // everywhere — richest behind the hero, eased (but still present) over
            // the dense content — so the bright turquoise never overwhelms the text:
            // the glass cards frost the scene beneath them, and the bare hero /
            // section / legal text stays legible over the knocked-back wash.
            // progress 0.6 matches onboarding / the new-tank pickers (mid-intensity
            // bubbles). Tune the stops to taste (raise all three toward 1 for a
            // fully uniform, more immersive fill).
            TankBackgroundView(journey: Self.reefSwim, progress: 0.6, reduceMotion: reduceMotion)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.72), location: 0.0),
                            .init(color: .white.opacity(0.45), location: 0.30),
                            .init(color: .white.opacity(0.32), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private enum PaywallTileContent {
    /// A grid of creature hero sprites (species roster 2×2, unlimited gallery 3×3).
    case creatures([Species], columns: Int)
    /// Stacked lit theme bands (the premium biomes).
    case gradientBands([[Color]])
    /// A composed underwater scene — a creature swimming through god rays — for
    /// the journeys tile.
    case journeyScene(colors: [Color], creature: Species?)
    /// A decorative bar motif for the advanced-stats tile.
    case miniBars
}

private struct PaywallGalleryTileSpec: Identifiable {
    let id: String
    let content: PaywallTileContent
    let titleKey: LocalizedStringKey
}

private struct PaywallGalleryTile: View {

    let content: PaywallTileContent
    let titleKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            tileContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(titleKey, bundle: .module)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: 140, height: 180)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.tertiary)
        }
        // The preview art is decorative; the title text carries the meaning, so
        // collapse the tile to a single element labeled by its title.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(titleKey, bundle: .module))
    }

    @ViewBuilder
    private var tileContent: some View {
        switch content {
        case let .creatures(species, columns):
            PaywallCreatureGrid(species: species, columns: columns)
        case let .gradientBands(bands):
            PaywallGradientBands(bands: bands)
        case let .journeyScene(colors, creature):
            PaywallJourneyScene(colors: colors, creature: creature)
        case .miniBars:
            PaywallMiniBars()
        }
    }
}

/// A grid of creature hero sprites — the "show, don't tell" preview of the
/// species roster and the unlimited gallery. Falls back to a species' SF Symbol
/// when its hero imageset hasn't shipped.
private struct PaywallCreatureGrid: View {

    let species: [Species]
    let columns: Int

    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: columns)
        LazyVGrid(columns: cols, spacing: 4) {
            ForEach(species) { creature in
                sprite(for: creature)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func sprite(for creature: Species) -> some View {
        if let art = creature.image(.hero) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: creature.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
                .padding(4)
        }
    }
}

/// Stacked underwater-scene bands — previews the premium themes (two bands) and
/// the flagship journey (one vivid band). Each band lifts a real palette out of a
/// flat swatch with a surface light + drifting bubbles, so it reads as a lit
/// scene rather than a dull rectangle.
private struct PaywallGradientBands: View {

    let bands: [[Color]]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(bands.enumerated()), id: \.offset) { _, colors in
                PaywallEnvironmentBand(colors: colors)
            }
        }
    }
}

private struct PaywallEnvironmentBand: View {

    let colors: [Color]

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                // A soft light from the surface lifts the flat gradient into a lit scene.
                LinearGradient(
                    colors: [.white.opacity(0.3), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .overlay { bubbles }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var bubbles: some View {
        GeometryReader { geo in
            ForEach(Self.spots) { spot in
                Circle()
                    .fill(.white.opacity(spot.opacity))
                    .frame(width: spot.size, height: spot.size)
                    .position(x: geo.size.width * spot.x, y: geo.size.height * spot.y)
            }
        }
    }

    private struct Bubble: Identifiable {
        let id: Int
        let x, y, size, opacity: CGFloat
    }

    // Fixed positions — deterministic (no RNG), so snapshots stay stable.
    private static let spots: [Bubble] = [
        .init(id: 0, x: 0.22, y: 0.30, size: 4, opacity: 0.55),
        .init(id: 1, x: 0.70, y: 0.20, size: 3, opacity: 0.45),
        .init(id: 2, x: 0.52, y: 0.60, size: 5, opacity: 0.40),
        .init(id: 3, x: 0.84, y: 0.74, size: 3, opacity: 0.50),
        .init(id: 4, x: 0.34, y: 0.82, size: 4, opacity: 0.35),
    ]
}

/// A composed underwater scene for the journeys tile — a creature swimming
/// through god rays over the vivid reef-swim water, with a soft seabed below. The
/// strip's third visual language (grids = collection, bands = biomes, scene =
/// journey), so journeys reads as a *place you travel*, not a flat swatch.
private struct PaywallJourneyScene: View {

    let colors: [Color]
    let creature: Species?

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) { surfaceLight }
            .overlay { lightRays }
            .overlay(alignment: .bottom) { seabed }
            .overlay { swimmer }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var surfaceLight: some View {
        LinearGradient(
            colors: [.white.opacity(0.28), .clear],
            startPoint: .top,
            endPoint: .center
        )
    }

    /// Diagonal light shafts from the surface — the "god rays" that turn the
    /// water into a scene.
    private var lightRays: some View {
        GeometryReader { geo in
            ForEach(Self.rayOffsets, id: \.self) { offset in
                Rectangle()
                    .fill(LinearGradient(
                        colors: [.white.opacity(0.30), .white.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .frame(width: geo.size.width * 0.14, height: geo.size.height * 1.6)
                    .rotationEffect(.degrees(18))
                    .position(x: geo.size.width * offset, y: geo.size.height * 0.4)
            }
        }
    }

    private static let rayOffsets: [CGFloat] = [0.24, 0.54, 0.82]

    /// A soft, blurred mound suggesting the seabed/scenery and adding depth.
    private var seabed: some View {
        Ellipse()
            .fill(Color.black.opacity(0.22))
            .frame(height: 44)
            .blur(radius: 10)
            .offset(y: 20)
    }

    @ViewBuilder
    private var swimmer: some View {
        if let art = creature?.image(.hero) {
            art
                .resizable()
                .scaledToFit()
                .frame(width: 60)
                .rotationEffect(.degrees(-8))   // a gentle swim tilt
                .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                .offset(x: -4, y: 6)
        }
    }
}

/// A small bar motif evoking the premium Stats charts. Decorative — not real data.
private struct PaywallMiniBars: View {

    private let fractions: [CGFloat] = [0.45, 0.7, 0.35, 0.95, 0.6]

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(fractions.enumerated()), id: \.offset) { _, fraction in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.accentColor.opacity(0.85))
                        .frame(height: max(4, geo.size.height * fraction))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }
}

private struct ComparisonCard: View {

    let titleKey: LocalizedStringKey
    /// Built by the caller rather than passed as a key, because the premium
    /// tier interpolates the live species count into its list.
    let features: Text
    let badgeKey: LocalizedStringKey?
    let trialKey: LocalizedStringKey?
    let isHighlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(titleKey, bundle: .module)
                    .font(.headline)
                Spacer()
                if let badgeKey {
                    Text(badgeKey, bundle: .module)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.tint, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            if let trialKey {
                Text(trialKey, bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.tint)
            }
            features
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Liquid Glass card (iOS 26); the highlight stroke overlay marks the
        // recommended tier. Non-interactive (display only), so plain `.regular`.
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 2)
        }
    }
}

private struct PlanCard: View {

    let plan: SubscriptionPlan
    /// StoreKit's localized price for this plan, or `nil` while it loads.
    let displayPrice: String?
    /// Whether the yearly row may promise its trial - `State.showsTrial`.
    /// Read only by the yearly branch; the other plans never carry one.
    let showsTrial: Bool
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(titleKey, bundle: .module)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        if let badgeKey {
                            Text(badgeKey, bundle: .module)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.tint, in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    priceLine
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Liquid Glass card (iOS 26); the selection stroke overlay below
            // marks the chosen plan.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected ? 2 : 0.5
                    )
            }
            // Full-card hit region — the glass fill (unlike the old opaque
            // material background) isn't hit-testable across the empty part of
            // the full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Paywall.plan(plan))
        // Announce selection as a trait (VoiceOver: "…, selected") rather than reading the
        // decorative circle glyph, which is hidden above.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var titleKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Title"
        case .yearly:   return "Paywall.Plan.Yearly.Title"
        case .lifetime: return "Paywall.Plan.Lifetime.Title"
        }
    }

    /// The price line — the real StoreKit-localized price, or a redacted
    /// skeleton of the same line while it loads (or awaits a retry). Never a
    /// hardcoded currency.
    @ViewBuilder
    private var priceLine: some View {
        if let displayPrice {
            subtitle(price: displayPrice)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            subtitle(price: Self.skeletonPrice)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .redacted(reason: .placeholder)
                .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
        }
    }

    /// Width-representative filler for the redacted skeleton — masked by
    /// redaction, so only its rendered width matters, not the characters.
    private static let skeletonPrice = "$00.00"

    /// Injects the StoreKit-localized price into the per-plan format string
    /// (e.g. "%@ / month" → "5,99 € / month").
    /// Returns a `Text`, not a `String`: `String(localized:)` resolves against
    /// the process language rather than the environment locale, which would
    /// leave the price line in English inside a localized render. The
    /// StoreKit-localized `price` is interpolated as a plain value either way.
    private func subtitle(price: String) -> Text {
        switch plan {
        case .monthly:
            return Text("Paywall.Plan.Monthly.Subtitle \(price)", bundle: .module)
        case .yearly:
            return showsTrial
                ? Text("Paywall.Plan.Yearly.Subtitle \(price)", bundle: .module)
                : Text("Paywall.Plan.Yearly.Subtitle.NoTrial \(price)", bundle: .module)
        case .lifetime:
            return Text("Paywall.Plan.Lifetime.Subtitle \(price)", bundle: .module)
        }
    }

    private var badgeKey: LocalizedStringKey? {
        switch plan {
        case .monthly:  return nil
        case .yearly:   return "Paywall.Plan.Yearly.Badge"
        case .lifetime: return nil
        }
    }
}

#Preview {
    PaywallView(
        store: Store(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        }
    )
}
