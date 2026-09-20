import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground

/// The rows of the paywall's benefit list, **in the order they are drawn**.
///
/// The order is the case order, so there is exactly one place it lives: the list
/// is built by mapping `allCases`, and `position` on the analytics event is the
/// index. It has moved twice already (the morph row from fifth to fourth, and the
/// whole set reordered when it replaced the comparison cards), which is why
/// nothing gets to keep a second copy of it.
///
/// **Species leads and morphs may not climb past fourth.** The named-creature
/// collection is the product's moat and has to be what the list opens with;
/// morphs justify the subscription and never the other way round, so the three
/// content rows above them stay above them.
///
/// Raw values are the analytics `benefit` property, so they are frozen once
/// shipped - the same rule `PaywallEntryPoint` and `PaywallStatsCard` are under.
public enum PaywallBenefit: String, Sendable, Hashable, CaseIterable {
    case species
    case themes
    case journeys
    case morphs
    case roster
    case encyclopedias
    case stats

    /// 1-based place in the list, for the scroll-depth curve.
    var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// Which surface presented the paywall. Carried on `PaywallFeature.State` and
/// attached to every step of the conversion funnel, so "which surface converts"
/// — the question that decides where the CTAs belong — is answerable.
///
/// The parameter is deliberately **required**: the paywall is reachable from
/// thirteen places, and a default would let a fourteenth silently report itself
/// as one of the others. Add a case when you add an entry point; a compile error
/// at the new call site is the whole point.
public enum PaywallEntryPoint: String, Sendable, Hashable, CaseIterable {
    /// Settings → the "Pixfin Premium" / current-plan row.
    case settingsSubscription = "settings_subscription"
    /// New-tank flow → a subscriber-locked theme card.
    case themeLocked          = "theme_locked"
    /// New-tank flow → a subscriber-locked journey card. Unreachable in v1
    /// (every premium journey sits under an already-premium theme) but wired
    /// for v1.1+ premium journeys under free themes.
    case journeyLocked        = "journey_locked"
    /// Gallery → the free-tier 3-creature cap, tapped on the **grid's header
    /// banner**: the arithmetic line stating how many creatures are kept.
    case galleryFreeCap       = "gallery_free_cap"
    /// Gallery → the same cap, tapped on an **aged-out row inside a species
    /// roster**: the lock veil over a creature the user raised and can no
    /// longer open.
    ///
    /// Split from the banner for the reason `emptyTankPill` is split from
    /// `tankPill`: the gate is the same and the person is not. One is a
    /// statement about a roster, met while browsing the grid; the other is a
    /// specific creature they named, withheld. Both used to report
    /// `gallery_free_cap`, and since analytics carries no person profiles the
    /// tap events that name the surface (`gallery_cap_banner_tapped` /
    /// `gallery_free_cap_overlay_tapped`) cannot be stitched to the impression
    /// they caused - so the funnel could count the cap's traffic and never say
    /// which half of it converts. Summing them is still available; separating
    /// them afterwards was not.
    case galleryFreeCapRow    = "gallery_free_cap_row"
    /// Gallery → any species cell in a subscriber-locked biome. Distinct from
    /// `themeLocked`, which is the new-tank flow's theme card: same gate, but
    /// a browsing tap rather than a creation one, and conflating them would
    /// hide which of the two actually converts.
    case galleryLockedBiome   = "gallery_locked_biome"
    /// Encyclopedia → a locked premium biome's section: Amazon River, Tropical Reef,
    /// Satoyama or Deep Sea.
    case encyclopediaLocked   = "encyclopedia_locked"
    /// Stats → a premium card's `LockedStatCard` Unlock button.
    case statsCard            = "stats_card"
    /// Fresh-install onboarding has finished, before the first tank is created.
    case onboardingCompleted  = "onboarding_completed"
    /// The tank has been completed and archived (ordinals 1, 3, 6, 9...).
    case tankCompleted        = "tank_completed"
    /// The premium quick-stat pill on an **active tank** - the standing upsell on
    /// the screen the app is opened on.
    ///
    /// Gated by *nothing at all*, which it shares only with `emptyTankPill`
    /// below. Every other case fires because the user reached for something they
    /// could not have, so its tap count is already an intent signal; these two
    /// fire because a crown was on screen and got pressed. That makes their
    /// conversion rate the only honest read on whether a standing upsell button
    /// is worth its space, and it is not comparable with the gated entries - a
    /// low rate here is a different finding from a low rate on `theme_locked`.
    case tankPill             = "tank_pill"
    /// The same crown on the **empty state** - a user who has not started a tank.
    ///
    /// Split from `tankPill` rather than folded into it, on the precedent
    /// `galleryLockedBiome` sets against `themeLocked`: the control is identical
    /// and the person is not. One is someone mid-tank who is using the app and
    /// glanced at the crown; the other has not begun, so their tap is closer to
    /// "what is this" than to "I want more of this" - and the empty state is also
    /// where onboarding's own paywall was declined minutes earlier, which nothing
    /// else on the funnel would reveal. Summing the two would hide whichever is
    /// the weaker surface behind the stronger.
    case emptyTankPill        = "empty_tank_pill"
    /// The colour-morph sheet's "free with Premium" line, from whichever of its three
    /// surfaces opened the sheet: the new-tank flow's naming step, the tank's morph
    /// button, or a variety's encyclopedia entry. `morph_entry_point` rides the funnel
    /// to say which.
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
/// `stats_unlock_tapped` and every `paywall_*` event read the same four strings
/// out of the same enum and cannot drift apart in spelling.
///
/// A retired fifth token is never reused, so older rows keep meaning what they
/// meant. Joining the two is the whole point of putting the card on the funnel,
/// and a second hand-written list of these tokens is exactly what would break it.
public enum PaywallStatsCard: String, Sendable, Hashable, CaseIterable {
    case monthlyAverage   = "monthly_average"
    case activityCalendar = "activity_calendar"
    case personalBests    = "personal_bests"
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
    /// It reads whether a tank was ever *paid for* a morph rather than whether
    /// one is on it now, because the offer sheet lets a morph be taken back off.
    /// A buyer who reverts is still a buyer, and dropping them is dropping them
    /// out of the one comparison this whole purchase exists to make - which is
    /// why the read is `everPurchasedMorph`, whose map is deliberately left
    /// standing through a revert, rather than the applied id.
    ///
    /// **Deliberately NOT `everCarriedMorph`, which is the wider sibling.** That
    /// one also counts a subscriber's free apply - premium sets `variantID` and
    /// records no purchase - so it called people who never paid a morph buyer,
    /// and the cohort this property exists to isolate was contaminated by
    /// exactly the users least able to convert again. A device log caught it
    /// straightforwardly: two morphs applied free after a yearly purchase, both
    /// leaving the flag true. The wider predicate is still right where it is
    /// used - the free-tier cap asks whether somebody commissioned a creature,
    /// and a subscriber's morph counts there.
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
        return currentTank?.everPurchasedMorph == true
            || galleryRecords.contains(where: \.everPurchasedMorph)
    }

    /// The tank in hand while the sheet is up, or nothing at all - carried on
    /// every funnel event, not only the impression.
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
    /// **On every event, because that question is a rate.** It rode
    /// `paywall_viewed` alone at first, which answered "how many views per
    /// ordinal" and nothing about conversion: a device log showed the purchase
    /// arriving with no tank beside a view that had one, and analytics runs with
    /// person profiles off, so nothing can put the two back together afterwards.
    /// The gate refinements on `State` ride the whole funnel for exactly that
    /// reason, and the tank now reaches every event the same way, through
    /// `funnelProperties(state:)`.
    ///
    /// Reading it per event rather than once is safe because it cannot move
    /// while a presentation lasts. Nothing replaces the current tank with the
    /// sheet up, and the one flow that starts a tank from inside it - subscribing
    /// from the naming step's morph upsell - does so only after the purchase
    /// event has been built from the state that action found, which is also the
    /// last event this presentation sends.
    ///
    /// **Two properties, not the five that describe the tank on `tank_created`,
    /// and the cut is the point.** `theme` and `species_id` on a paywall event mean the biome and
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
    /// tank's step count, and `Paywall` links no feature target - which is the
    /// thing that lets every surface in the app present it. `tank_id` reaches
    /// the stage through `tank_viewed` instead.
    ///
    /// Read at event time rather than stored on `State`, exactly as
    /// `hasBoughtMorph` above is and for the same reasons.
    ///
    /// Absent, never blank, when there is no tank: onboarding's placement has
    /// none at all, and a zero ordinal would read as a tank that exists. Note
    /// the new-tank flow has not created its tank yet, so on `theme_locked`,
    /// `journey_locked` and a `morph_offer` opened from the naming step this is
    /// the tank just *finished* rather than the one about to start. For the
    /// first two `entry_point` says which. `morph_offer` also opens from a
    /// running tank's own sheet, so there it is `morph_entry_point` that says
    /// which tank this is.
    static func tankContext() -> [AnalyticsParameterId: AnalyticsValue] {
        @Shared(.currentTank) var currentTank: Tank?
        guard let tank = currentTank else { return [:] }
        return [
            .tankId:      .string(tank.id.uuidString),
            .tankOrdinal: .int(tank.tankOrdinal),
        ]
    }

    /// Everything a funnel event carries whatever else it reports: what gated
    /// the user (`State.attribution`), the tank in hand (`tankContext()`), and
    /// which shape the sheet took (`presentation`).
    ///
    /// Merged here rather than folded into `attribution`, because that
    /// property's contract is that it describes the gate and never the user's
    /// own tank - which is what lets `theme` and `species_id` mean one thing on
    /// this funnel. The three meet in this one place, which every event is built
    /// from.
    ///
    /// `presentation` is not a gate either, which is why it joins here rather
    /// than there: it is how the sheet was laid out, not what sent the user to
    /// it. It rode `paywall_benefit_viewed` alone at first, and a device log
    /// showed what that left: the one event that could be split by presentation
    /// was the depth profile, while the impression, the plan pick, the purchase
    /// and the dismissal it would be compared against could not. The two shapes
    /// are different sales - the guided flow walks a reader through a roster and
    /// a trial timeline before any price, the standard sheet opens on the
    /// prices - so their conversion rates are different quantities, and summing
    /// them hides whichever is the weaker. The entry point separates them
    /// perfectly today, but only through which call site passes `.guided`,
    /// which is wiring rather than a contract; an event that needs a mapping
    /// kept somewhere else to be read is one that rots.
    ///
    /// Shared with `dismissedCommand(state:)`, which presenters call for a swipe
    /// the sheet never sees, so the button and the gesture cannot report
    /// different things.
    static func funnelProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        // Disjoint keys today. The gate wins a collision anyway, because the gate
        // is the one thing on this funnel that nothing else can recover.
        var properties = state.attribution.merging(tankContext()) { gate, _ in gate }
        properties[.presentation] = .string(state.presentation.rawValue)
        return properties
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
    /// Raw values are the analytics `presentation` property, so they are frozen
    /// once shipped - the same rule every other analytics-bearing enum here is
    /// under.
    public enum Presentation: String, Hashable, Sendable {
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
        /// section). The other nine are gated by nothing themed - the free
        /// gallery cap's two surfaces, a stats card, Settings, onboarding, a
        /// completed tank, the crown pill's two, the morph sheet - and leave it
        /// `nil`, which keeps the property absent rather than blank on those
        /// events.
        ///
        /// **Adding a theme-gated entry point means passing this too.** It is
        /// defaulted rather than required because nine of the thirteen genuinely
        /// have no theme and 79 construction sites would otherwise all have to
        /// write `lockedTheme: nil`; the trade is that the compiler cannot catch a
        /// fourteenth that forgets.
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
        /// The colour morph whose "premium makes every morph free" line sent this person,
        /// when one did. **One** entry point has one: `morphOffer`.
        ///
        /// The fourth refinement of the attribution, and the one gate that is not a gate -
        /// `morph_offer` opens from a *sale*, so its conversion rate already means something
        /// different from the rest of the list. That makes which variety was on screen the
        /// only interesting axis it has, and without it the whole entry point is a single
        /// count of "somebody came from a morph sheet": whether the mustard gas upsell sells
        /// better than the marble one has no column at all.
        ///
        /// Reported as `variant_id`, the same property `morph_upsell_tapped` carries and
        /// spelled from the same catalog, so the tap and the presentation it opens are one
        /// breakdown rather than two counts nothing can stitch together - analytics runs
        /// with person profiles off, so the tap firing milliseconds earlier is unreachable
        /// from here. Exactly the argument `lockedStatsCard` above is written for.
        ///
        /// An id rather than the `CreatureVariant`, unlike `lockedSpecies`: `Paywall` links
        /// no catalog, and the sheet has no use for the value beyond naming it. Absent
        /// rather than blank on the other twelve entry points.
        public let upsellVariantID: String?
        /// Which morph sheet's upsell line sent this person, when one did. **One** entry
        /// point has one: `morphOffer`, the same one `upsellVariantID` belongs to.
        ///
        /// The fifth refinement of the attribution. The offer sheet opens from three places -
        /// the naming step, the tank's morph button and a variety's encyclopedia entry - and
        /// the tank button exists because a screen reachable on any day was guessed to sell
        /// better than one opened once per tank. That guess covers the subscription the
        /// upsell line sells as much as the morph itself, and without this every `morph_offer`
        /// presentation was one merged count whichever sheet it came from.
        /// `morph_upsell_tapped` names the surface milliseconds earlier and cannot be joined to
        /// this presentation, for the reason given on `upsellVariantID` above.
        ///
        /// It also says which tank the tank context means on this entry point. The naming
        /// step's sheet opens before its tank exists, so the tank in hand there is the one
        /// just finished, while the tank button's is the one still running.
        ///
        /// Reported as `morph_entry_point`, the property every morph event already carries,
        /// read from the same `MorphOfferEntryPoint` - so the paywall and the sheet cannot
        /// spell a surface two ways. Defaulted to `nil` like the refinements above, which is
        /// absence rather than a surface: it cannot make a new surface report itself as an
        /// existing one, which is what that enum's no-default rule exists to prevent.
        public let upsellEntryPoint: MorphOfferEntryPoint?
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
        /// Which benefit rows have already been seen, for the life of this
        /// presentation. Scrolling back up and down again is the same reader
        /// seeing the same row, so each fires once.
        var viewedBenefits: Set<PaywallBenefit> = []
        /// Rows that reported themselves visible while the benefit list was NOT the page
        /// in front of the reader. Held until it is, then reported in position order.
        ///
        /// A paged `TabView` lays its neighbouring pages out off-screen, and
        /// `onScrollVisibilityChange` measures against the scroll view's own bounds rather
        /// than the screen - so on the guided flow the top rows of the plans page report
        /// themselves while the reader is still two pages away. A device log caught it
        /// exactly: two guided presentations fired `species` and `themes` *before*
        /// `paywall_step_viewed { trial }`, and two more fired them after, which is what a
        /// pre-render race looks like.
        ///
        /// Dropping those sends outright would have been the obvious fix and is the wrong
        /// one: the row never transitions again, because it was already "visible" when the
        /// page arrived, so the event would go from early to missing. Deferring is what
        /// keeps the depth profile - which is this event's entire purpose - honest at
        /// positions 1 and 2 without losing them.
        var deferredBenefits: Set<PaywallBenefit> = []

        /// Whether the benefit rows are the page in front of the reader.
        ///
        /// Always true on the standard sheet, where they are simply below the prices in one
        /// scroll view. On the guided flow they live on the last page, so a row is only
        /// genuinely on screen once the reader has paged to it.
        var benefitRowsAreFronted: Bool {
            presentation == .standard || step == .plans
        }

        /// The held rows, in the order they are drawn, now that the page has arrived.
        ///
        /// Position order rather than set order: `position` is what the depth profile reads,
        /// and a set iterates arbitrarily, so without this the flush would emit two rows in
        /// a different order on different runs.
        var benefitsToFlush: [PaywallBenefit] {
            deferredBenefits.subtracting(viewedBenefits).sorted { $0.position < $1.position }
        }

        /// The transaction-abandonment offer is on screen: the user reached
        /// Apple's payment sheet from the yearly plan and backed out, and the
        /// sheet is now offering the monthly plan instead of a dead end.
        var showsRecovery: Bool = false
        /// Latched the first time the offer is made, for the life of this
        /// presentation. A second cancel gets the plain message, never a
        /// second pitch - one offer is a recovery, two is a pursuit.
        var hasOfferedRecovery: Bool = false
        /// Apple's offer-code sheet has been asked for and has not closed yet. An intent
        /// flag the view mirrors into local state (see `offerCodeRedemptionSheet`),
        /// cleared by `redeemCodeDismissed`.
        var isPresentingRedeemCode: Bool = false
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

        /// Whether the yearly plan's free-trial copy renders: the plan row's
        /// caption, the CTA's relief line, and the guided flow's value and trial
        /// pages. Every mention withdraws together.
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
            upsellVariantID: String? = nil,
            upsellEntryPoint: MorphOfferEntryPoint? = nil,
            presentation: Presentation = .standard,
            speciesCount: Int = BundledSpeciesRepository.catalogCount
        ) {
            self.speciesCount = speciesCount
            self.entryPoint = entryPoint
            self.lockedTheme = lockedTheme
            self.lockedSpecies = lockedSpecies
            self.lockedStatsCard = lockedStatsCard
            self.upsellVariantID = upsellVariantID
            self.upsellEntryPoint = upsellEntryPoint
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

        /// **What gated this person**: which surface opened the sheet, plus the
        /// paid biome, the creature or the Stats card behind it where those exist,
        /// and on the morph upsell the variety and the sheet that sold it.
        ///
        /// Every property here describes the *gate*, never the user's own tank -
        /// which is what makes them readable together. The tank rides every
        /// funnel event too, but it is merged in beside this by
        /// `funnelProperties(state:)` rather than living here. Each is absent
        /// rather than blank when this gate does not have one, so the six entry
        /// points nothing themed gates do not grow a blank biome of their own in a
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
            if let upsellVariantID {
                properties[.variantId] = .string(upsellVariantID)
            }
            if let upsellEntryPoint {
                properties[.morphEntryPoint] = .string(upsellEntryPoint.rawValue)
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
        /// A benefit row scrolled into view. Sent by the view on the transition
        /// into visibility, and reduced to nothing but the seen-set - the event is
        /// the whole point of the action.
        case benefitViewed(PaywallBenefit)
        case entitlementResolved(Entitlement)
        case productsResponse(Result<[SubscriptionProductInfo], Error>)
        case retryProductsTapped
        case planSelected(SubscriptionPlan)
        case subscribeTapped
        /// The offer's own button: switch to monthly and go straight to the
        /// payment sheet, so accepting is one tap rather than pick-then-tap.
        case recoveryAccepted
        case restoreTapped
        /// "Have a code? Redeem it" - under Continue on the guided flow's first page, and
        /// under Restore on both presentations.
        case redeemCodeTapped
        /// Apple's offer-code sheet closed, whether or not a code went through. Sent by
        /// the view's bridge, the only thing that sees the sheet go.
        case redeemCodeDismissed
        /// The entitlement read back after that sheet closed. Premium means a code went
        /// through, and the paywall closes the way a purchase closes it.
        case redeemCodeResolved(Entitlement)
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
    @Dependency(\.continuousClock) var clock

    /// How long to wait before reading the entitlement a second time, when the read
    /// straight after the redemption sheet closed came back free. See
    /// `redeemCodeDismissed`.
    static let redemptionRecheckDelay: Duration = .seconds(1)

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

            case let .benefitViewed(benefit):
                // Pure bookkeeping - the analytics closure above reads the pre-base
                // sets and is the only consumer.
                //
                // A row that reports itself while its page is still off-screen is held
                // rather than recorded, so arriving at the page is what promotes it. See
                // `deferredBenefits`.
                guard !state.viewedBenefits.contains(benefit) else { return .none }
                if state.benefitRowsAreFronted {
                    state.viewedBenefits.insert(benefit)
                } else {
                    state.deferredBenefits.insert(benefit)
                }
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

            case .redeemCodeTapped:
                // Same guard as Restore: Apple's sheet over a purchase or a restore in
                // flight would put two StoreKit flows on screen at once.
                guard !state.isLoading, !state.isRestoring, !state.isPresentingRedeemCode else {
                    return .none
                }
                state.isPresentingRedeemCode = true
                state.errorMessage = nil
                state.restoreMessage = nil
                return .none

            case .redeemCodeDismissed:
                guard state.isPresentingRedeemCode else { return .none }
                state.isPresentingRedeemCode = false
                return .run { [subscriptionService, clock] send in
                    // Apple's sheet says nothing about what happened in it. A redeemed
                    // code's transaction reaches the service's `Transaction.updates`
                    // listener instead, which publishes the entitlement - so reading
                    // the entitlement is the only way to know. Redeeming ends on
                    // Apple's own confirmation screen, which has to be dismissed first,
                    // so the listener has normally handled it by now; one more read a
                    // moment later covers the case where it has not. Without it,
                    // someone who has just redeemed a code is left looking at prices.
                    var entitlement = await subscriptionService.currentEntitlement()
                    if !entitlement.isPremium {
                        try await clock.sleep(for: Self.redemptionRecheckDelay)
                        entitlement = await subscriptionService.currentEntitlement()
                    }
                    await send(.redeemCodeResolved(entitlement))
                }

            case let .redeemCodeResolved(entitlement):
                state.entitlement = entitlement
                guard entitlement.isPremium else { return .none }
                return .send(.delegate(.subscribed(entitlement)))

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

            case let .stepAppeared(step):
                // Arriving at the plans page promotes whatever reported itself while the
                // page was laid out off-screen. Read from the same derivation the analytics
                // closure reports from, so the two can never disagree about which rows were
                // flushed.
                guard step == .plans else { return .none }
                state.viewedBenefits.formUnion(state.benefitsToFlush)
                state.deferredBenefits.removeAll()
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
                // A cancel at Apple's sheet used to end on "Purchase canceled."
                // with nothing to do next. From the yearly plan it now gets one
                // offer of the other recurring plan; every other cancel keeps the
                // plain message.
                //
                // `offersRecovery` keys off `.cancelled` specifically, so a
                // `.storeKitCancelled` falls straight through to the message
                // below - and must. That case means the sheet never opened, so
                // there is no price the buyer declined to fall back from. It is
                // also why this comment no longer calls a cancel "the one
                // conversion-shaped moment this funnel has produced": a timing
                // audit found every App Store cancel arriving faster than the
                // sheet can appear, so the moment it described was the defect
                // that split the two cases, not a buyer changing their mind.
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
            // `entry_point` is which surface opened the sheet, and each gate with
            // something more specific to name refines it - the paid biome, the
            // creature, the Stats card, or the morph and the sheet that sold it.
            // Every refinement travels with the entry point for the same reason:
            // on the impression alone it would give a count of views and no rate,
            // and the tap naming the same gate milliseconds earlier cannot be
            // stitched to this presentation, because analytics runs with person
            // profiles off. The tank in hand rides along on that argument too,
            // which is why this reads the funnel properties rather than the
            // attribution alone.
            let funnel = Self.funnelProperties(state: state)
            // Merged in rather than written at each site: the refinements and the
            // tank are all optional, so a dictionary literal cannot carry them
            // conditionally. The event's own properties win a collision - nothing
            // sets one of these itself today, and if something ever does it means
            // the event's own reading, not this.
            func attributed(
                _ properties: [AnalyticsParameterId: AnalyticsValue]
            ) -> [AnalyticsParameterId: AnalyticsValue] {
                properties.merging(funnel) { own, _ in own }
            }
            // One builder for both the immediate report and the deferred flush: a row
            // held until its page arrived has to be indistinguishable from one reported
            // where it stood, or the depth profile would be readable only for the rows
            // that happened to take the direct route.
            //
            // `presentation` arrives through `attributed`, as it does on every other step.
            // This event carried it first, written in here, because the rows are on both
            // presentations and a reader reaches them in a different frame of mind on each;
            // the whole funnel carries it now for the same reason.
            func benefitCommand(_ benefit: PaywallBenefit) -> AnalyticsCommand {
                .track(.init(
                    id: .paywallBenefitViewed,
                    properties: attributed([
                        .benefit:  .string(benefit.rawValue),
                        .position: .int(benefit.position),
                    ])
                ))
            }
            switch action {
            // `$screen` alone carried no properties, so paywall traffic was a
            // bare count with nothing to segment. This is the impression event:
            // which surface presented it and in which shape, which tank the
            // person was on, and whether they have ever bought a morph.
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
                var properties = funnel
                properties[.hasBoughtMorph] = .bool(Self.hasBoughtMorph())
                return [
                    .screen(.paywall),
                    .track(.init(id: .paywallViewed, properties: properties)),
                ]

            // Guarded on the pre-base set, so the reducer's own bookkeeping is what
            // makes this once-per-row and the view can send on every transition into
            // visibility without deduplicating anything itself.
            //
            // Also guarded on the rows actually being the page in front of the reader: a
            // paged `TabView` lays the plans page out off-screen, so on the guided flow
            // these arrive two pages early. Nothing is lost - the row is held and reported
            // by `stepAppeared` below when the page arrives.
            case let .benefitViewed(benefit):
                guard state.benefitRowsAreFronted, !state.viewedBenefits.contains(benefit) else { return [] }
                return [benefitCommand(benefit)]

            // These two were the only events on this screen carrying no
            // attribution, which made the one failure mode that can empty the
            // paywall the one thing not splittable by the surface that opened it.
            // A price fetch does not *depend* on the entry point, so the split is
            // not looking for a cause - it is what makes the loss comparable to
            // the funnel it interrupts: a surface's conversion rate is only
            // readable against how often its impressions arrived with no prices at
            // all, and that is a per-surface ratio.
            case let .productsResponse(.success(infos)):
                // An empty result is a soft failure (StoreKit returned nothing),
                // so it counts toward the same price-load-failure signal.
                return infos.isEmpty
                    ? [.track(.init(id: .paywallPricesLoadFailed, properties: funnel))]
                    : []

            case .productsResponse(.failure):
                return [.track(.init(id: .paywallPricesLoadFailed, properties: funnel))]

            case .retryProductsTapped:
                // Guarded on the pre-base state so a no-op retry (the control
                // isn't shown unless prices failed) isn't tracked.
                guard state.priceLoadState == .failed else { return [] }
                return [.track(.init(id: .paywallPricesRetryTapped, properties: funnel))]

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

            // `is_premium` used to ride here and has been dropped. It was read off
            // the entitlement this very success had just produced, so on every
            // real purchase it was `true` - a property that is constant in
            // practice segments nothing, and this one was worse than inert,
            // because `is_premium` means something else entirely on `tank_viewed`
            // (the standing tier of whoever is looking, which is the crown pill's
            // denominator). Property names are global; one that means two things
            // is how a breakdown gets read wrong.
            //
            // Its one non-constant case is the inconsistent state the branch
            // below in the base reducer exists for: a success whose derived
            // entitlement is not premium, where the user paid and got nothing.
            // That is worth catching, and this was the wrong place to catch it -
            // the honest signal there is that `paywall_purchase_succeeded` fires
            // at all while nothing downstream ever reports premium, and the
            // reducer already refuses to send `delegate(.subscribed)` for it.
            //
            // Reading it off pre-base `state.entitlement` instead was the obvious
            // repair and is the same tautology inverted: every paywall entry
            // point is gated on *not* being premium, so it would have been
            // ~always `false`.
            case .purchaseComplete(.success):
                var properties = attributed([
                    .plan:           .string(state.selectedPlan.rawValue),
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
                var commands: [AnalyticsCommand] = [.track(.init(
                    id: .paywallStepViewed,
                    properties: attributed([.step: .string(step.rawValue)])
                ))]
                // The step event first: the rows were not seen until the page carrying them
                // arrived, so a depth profile read against the step arrivals has to find
                // them in that order.
                guard step == .plans else { return commands }
                commands.append(contentsOf: state.benefitsToFlush.map(benefitCommand))
                return commands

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
                    properties: funnel
                ))]

            case let .restoreComplete(.success(entitlement)):
                return [.track(.init(
                    id: entitlement.isPremium ? .paywallRestoreSucceeded : .paywallRestoreEmpty,
                    properties: funnel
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
                        properties: funnel
                    ))]
                }
                return [.track(.init(
                    id: .paywallRestoreFailed,
                    properties: attributed([
                        .errorCode: .string(SubscriptionError.analyticsCode(for: error)),
                    ])
                ))]

            // A code is the third way a session on this sheet can end with the person
            // premium, beside a purchase and a restore, so it carries the funnel like
            // both. `step` says which of the guided flow's two links was used - the first
            // page's or the one under Restore - and is absent on the standard sheet,
            // which has no pages. Guarded like the reducer, so a tap that changes nothing
            // is not counted.
            case .redeemCodeTapped:
                guard !state.isLoading, !state.isRestoring, !state.isPresentingRedeemCode else {
                    return []
                }
                let page: [AnalyticsParameterId: AnalyticsValue] = state.presentation == .guided
                    ? [.step: .string(state.step.rawValue)]
                    : [:]
                return [.track(.init(id: .paywallRedeemCodeTapped, properties: attributed(page)))]

            // Premium only: a sheet closed without a code is a tap with no success behind
            // it, which the pair already says. The plan and the offer are on
            // `offer_code_redeemed`, reported from the transaction itself; this is the
            // half that knows which surface the code was entered from.
            case let .redeemCodeResolved(entitlement):
                guard entitlement.isPremium else { return [] }
                return [.track(.init(id: .paywallRedeemCodeSucceeded, properties: funnel))]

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
    ///
    /// It carries the tank in hand and the sheet's presentation as well as the gate, through
    /// the same `funnelProperties(state:)` every other step reads. A dismissal is the other
    /// outcome a purchase is weighed against, so without either here a per-ordinal or
    /// per-presentation conversion rate would have purchases to count and no abandonments to
    /// set against them.
    public static func dismissedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .paywallDismissed,
            properties: funnelProperties(state: state)
        ))
    }
}

// MARK: - View

public struct PaywallView: View {

    @Bindable var store: StoreOf<PaywallFeature>
    // Observed once here and passed down to the purchase bar and the guided
    // pager, which own every animated control on the sheet. The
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
                    // The scroll view ends where the purchase bar begins rather
                    // than running under it, which is why this composes a VStack
                    // instead of `.safeAreaInset(edge: .bottom)`. The inset is the
                    // more idiomatic modifier and its whole purpose is to let
                    // content scroll *behind* the pinned control - and this CTA is
                    // clear glass, so a plan card sliding under it shows through as
                    // doubled, mirrored text. The two ways out are an opaque scrim
                    // across the water or ending the scroll view at the bar; the
                    // new-tank flow took the second and so does this.
                    VStack(spacing: 0) {
                        ScrollView {
                            PaywallScreenContent(store: store)
                        }
                        .accessibilityIdentifier(AccessibilityID.Paywall.root)

                        PaywallPurchaseBar(store: store, reduceMotion: reduceMotion)
                    }
                    // The hero block is gone and this title is what replaced it:
                    // the sheet's whole framing now costs one 44pt bar instead of
                    // a third of the viewport, which is what buys the plan rows
                    // the top of the screen. It names the product rather than the
                    // benefit, because a 17pt inline title beside a close button
                    // has about 278pt on a phone and no value proposition
                    // survives that in the long locales - the benefit is on the
                    // button, in the same verb.
                    .navigationTitle(Text("Paywall.NavTitle", bundle: .module))
                    .navigationBarTitleDisplayMode(.inline)
                    // Resolves to the default adaptive chrome in both appearances
                    // over this particular backdrop (dark title in Light over the
                    // bright reef, white in Dark). Declared anyway rather than left
                    // to that coincidence: the bar genuinely is over-water chrome,
                    // and a future backdrop change should move the title with it.
                    .sceneOverlayNavigationBarStyle()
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
        // so the plan rows + benefit rows aren't cramped. No effect on
        // the iPhone bottom sheet, which sizes via detents. Applied here (once)
        // so all paywall entry points inherit it.
        .presentationSizing(.page)
        // Apple's offer-code sheet, over the paywall. Both redeem links drive the one
        // flag, so the guided flow's first page and the plans page share this.
        .offerCodeRedemptionSheet(isRequested: store.isPresentingRedeemCode) {
            store.send(.redeemCodeDismissed)
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical stack of paywall sections — extracted from `PaywallView` so
/// snapshot tests can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic content size. Marked `internal` so `@testable
/// import Paywall` exposes it to tests.
struct PaywallScreenContent: View {

    @Bindable var store: StoreOf<PaywallFeature>

    /// **Prices first, justification under them, and the CTA pinned outside
    /// this view entirely.** Both presentations draw all of it: the guided flow's
    /// last page used to drop the benefit rows, on the reasoning that its first
    /// two pages had already made the pitch and repeating it under the prices is
    /// what value-before-price exists to avoid. What that actually produced was a
    /// screen of prices over half a viewport of empty water, and a reader who
    /// swiped past the pitch pages with nothing to come back to. The rows are the
    /// only answer on either presentation to *"what am I buying?"*, so both get
    /// them.
    ///
    /// It used to open on a full-bleed hero - a `largeTitle` headline plus a
    /// two-line subhead - and the cost of that was the whole screen: the plan
    /// rows sat below a comparison table and a preview grid, so a user arrived
    /// at an emotional claim and had to scroll past everything the sheet knows
    /// to reach a price or a button. The hero is gone (its framing survives as
    /// the sheet's one inline navigation title, which costs 44pt rather than a
    /// third of the viewport), the plan rows take the top, and the purchase
    /// controls live in `PaywallPurchaseBar` where they can be pinned.
    ///
    /// **Three plan rows in one stack, Yearly in the middle.** Lifetime used to
    /// sit under a "Prefer to pay once?" header and Yearly used to lead; the
    /// recommended plan's hierarchy now comes from the centre position and from
    /// being the only row that is pre-selected, accent-bordered, badged and
    /// carrying a struck comparison, rather than from a heading and an ordinal.
    ///
    /// **Restore comes second, directly under the prices**, which looks like a
    /// demotion of the feature list and is the opposite: a returning user who
    /// just reinstalled needs exactly one control on this screen and should not
    /// have to read a pitch aimed at somebody who has never paid to find it.
    /// Apple wants it prominent; above the fold is prominent. The redeem link sits
    /// directly under it for the same reason: someone who was given a code is the
    /// other person who should not be reading prices to find their way in.
    ///
    /// **The auto-renewal disclosure stays in the scroll rather than riding the
    /// pinned bar.** It runs to four lines in the long locales, which would take
    /// a third of a phone's height away from the thing the screen sells. What
    /// the bar carries instead is the one-line relief copy - the consumer-facing
    /// half of the same terms - and the three facts Apple requires on a purchase
    /// screen (plan name, price, period) are now the *first* thing on it rather
    /// than something below a headline.
    var body: some View {
        VStack(spacing: 28) {
            subscriptionPlanCards
            priceLoadRetry
            // The two ways in for someone who should not be paying here: they already
            // did, or they were given a code. One block, so the section rhythm above and
            // below is unchanged.
            VStack(spacing: 12) {
                restoreButton
                PaywallRedeemCodeButton(
                    store: store,
                    accessibilityIdentifier: AccessibilityID.Paywall.redeemCode
                )
            }
            benefitRows
            disclosure
            legalLinks
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    /// What the subscription buys, one benefit per row: a picture of the thing,
    /// its name, and a sentence.
    ///
    /// **This replaces two sections that were saying the same things twice.** A
    /// "What's Included?" comparison stacked three cards - Free, Monthly, Yearly -
    /// each carrying a single `·`-separated run of eight or nine inclusions, and a
    /// "A peek at what's inside" grid then previewed six of those same inclusions
    /// as art. The comparison's inclusions line is the densest paragraph in the
    /// app: it is unreadable at a glance, it is the same list three times over with
    /// the second two saying "everything in the one above", and the grid beneath it
    /// was the same list a third time with pictures. Merging them gives each
    /// benefit one row that carries both halves - the art the grid had and the
    /// words the card had - which is the arrangement the reference this was rebuilt
    /// against uses, and the one a reader can actually skim.
    ///
    /// **The Free card is gone with it, and that is a real trade.** It headlined
    /// what stays free forever - home-screen widget, Apple Watch, iCloud sync -
    /// against a benchmark rival that paywalls exactly those three and is loudly
    /// resented for it, so it was a trust lever as much as a feature list. The
    /// call is that a paywall enumerating what the reader already has is spending
    /// its most valuable rows on the thing it is not selling. If conversion on the
    /// free-forever framing turns out to matter, it belongs in one line under the
    /// benefits rather than as a third card competing with the plans.
    ///
    /// **Order lives on `PaywallBenefit`**, whose case order is the render order
    /// and the analytics `position` alike - species first because the
    /// named-creature collection is the moat, and morphs no higher than fourth.
    /// That type's doc carries the rule; this view just draws what it is handed.
    ///
    /// Each row reports itself the first time it scrolls into view, which is how
    /// far down the sheet anyone actually gets.
    private var benefitRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paywall.Benefits.Header", bundle: .module)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.Paywall.benefits)

            ForEach(benefits) { benefit in
                PaywallBenefitRow(
                    content: benefit.content,
                    titleKey: benefit.titleKey,
                    detail: benefit.detail
                )
                // How far down the sheet a reader actually travels, one row at a
                // time. **Visibility rather than `.onAppear`**: the list is a
                // plain `VStack`, not a lazy one, so every row is created on the
                // first layout pass and would "appear" at once whether or not
                // anyone scrolled - `.onAppear` here would report seven rows seen
                // on every impression and answer nothing.
                //
                // Half the row on screen counts as seen. Lower would count a row
                // peeking over the fold, which is a weaker claim than the event
                // makes; the reducer's seen-set is what makes it fire once, so
                // this sends freely on every transition.
                .onScrollVisibilityChange(threshold: 0.5) { isVisible in
                    guard isVisible else { return }
                    store.send(.benefitViewed(benefit.id))
                }
            }
        }
    }

    private var benefits: [PaywallBenefitSpec] {
        let creatures = PaywallShowcase.speciesSprites
        // Mapped over `PaywallBenefit.allCases` rather than written in order here,
        // so the order lives in exactly one place - the enum's case order, which is
        // also what the analytics `position` indexes into. An exhaustive switch
        // means a row added to the enum is a compile error until it is drawn.
        //
        // Each row's art is a real preview - creature sprites, the theme palettes,
        // a composed journey scene, a chart motif - rather than an SF Symbol,
        // because "show, don't tell" is the strongest thing this screen has and
        // the creatures are the product's moat. The tile is small, so a row's art
        // is either **one** sprite or a 2x2: a 3x3 renders at eleven points a cell
        // and is mush.
        return PaywallBenefit.allCases.map { benefit in
            switch benefit {
            case .species:
                return .init(
                    id: benefit,
                    content: .creatures(Array(creatures.prefix(1)), columns: 1),
                    titleKey: "Paywall.Benefit.Species.Title",
                    detail: Text("Paywall.Benefit.Species.Body \(store.speciesCount)", bundle: .module)
                )

            case .themes:
                return .init(
                    id: benefit,
                    content: .gradientBands(
                        SpeciesTheme.allCases.filter(\.isPremium).map(\.galleryGradientColors)
                    ),
                    titleKey: "Paywall.Benefit.Themes.Title",
                    detail: Text("Paywall.Benefit.Themes.Body \(store.premiumThemeCount)", bundle: .module)
                )

            case .journeys:
                return .init(
                    id: benefit,
                    content: .journeyScene(
                        colors: JourneyGradients.tropicalReefSwim,
                        creature: PaywallShowcase.speciesRepo.species(id: "clownfish")
                    ),
                    titleKey: "Paywall.Benefit.Journeys.Title",
                    detail: Text("Paywall.Benefit.Journeys.Body", bundle: .module)
                )

            // One fish in four colourings - the only way to state what a morph is
            // without a paragraph, and the reason this row keeps a grid.
            case .morphs:
                return .init(
                    id: benefit,
                    content: .creatures(PaywallShowcase.morphs, columns: 2),
                    titleKey: "Paywall.Benefit.Morphs.Title",
                    detail: Text("Paywall.Benefit.Morphs.Body", bundle: .module)
                )

            // Four different creatures from the species row's one, so the two
            // rows cannot read as the same picture twice - and a handful of them
            // at once is what "unlimited" looks like.
            case .roster:
                return .init(
                    id: benefit,
                    content: .creatures(Array(creatures.dropFirst().prefix(4)), columns: 2),
                    titleKey: "Paywall.Benefit.Roster.Title",
                    detail: Text("Paywall.Benefit.Roster.Body", bundle: .module)
                )

            case .encyclopedias:
                return .init(
                    id: benefit,
                    content: .creatures(Array(creatures.dropFirst(5).prefix(1)), columns: 1),
                    titleKey: "Paywall.Benefit.Encyclopedias.Title",
                    detail: Text("Paywall.Benefit.Encyclopedias.Body \(store.encyclopediaCount)", bundle: .module)
                )

            case .stats:
                return .init(
                    id: benefit,
                    content: .miniBars,
                    titleKey: "Paywall.Benefit.Stats.Title",
                    detail: Text("Paywall.Benefit.Stats.Body", bundle: .module)
                )
            }
        }
    }

    private var subscriptionPlanCards: some View {
        VStack(spacing: 10) {
            ForEach([SubscriptionPlan.monthly, .yearly, .lifetime], id: \.self) { plan in
                PlanCard(
                    plan: plan,
                    displayPrice: store.productInfos[plan]?.displayPrice,
                    comparisonPrice: plan == .yearly ? yearlyComparisonPrice : nil,
                    showsTrial: store.showsTrial,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }
        }
    }

    /// What twelve months at the monthly rate would cost - the struck-through
    /// figure on the yearly row.
    ///
    /// **Derived from the fetched product, never written down.** Prices differ by
    /// storefront (and Apple re-prices tiers), so a literal would be wrong in most
    /// of the world within a release or two. It multiplies StoreKit's numeric
    /// `price` by twelve and formats against that product's own `currencyCode`;
    /// it never parses `displayPrice`, which is already formatted in the buyer's
    /// locale and would mean undoing a decimal comma to get a number back.
    ///
    /// `nil` until the monthly product lands, so the row shows no comparison
    /// rather than a made-up one - which also covers the price-fetch failure and
    /// the loading skeleton for free.
    ///
    /// **It formats with StoreKit's own `priceFormatStyle`, not `.currency(code:)`.**
    /// That style carries the *storefront's* locale; building one from the code
    /// alone falls back to the device's, which formats the storefront's currency
    /// with the wrong conventions - a US-storefront price on a European device
    /// came out `US$59,88` beside StoreKit's own `$29.99`, disagreeing on both the
    /// symbol and the decimal separator in a row whose whole job is comparing two
    /// numbers.
    private var yearlyComparisonPrice: String? {
        guard let monthly = store.productInfos[.monthly] else { return nil }
        return (monthly.price * 12).formatted(monthly.priceFormatStyle)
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

    private var restoreButton: some View {
        Button {
            store.send(.restoreTapped)
        } label: {
            Text("Paywall.CTA.Restore", bundle: .module)
                .font(.subheadline)
        }
        .buttonStyle(.plain)
        // Tinted rather than `.secondary` since the move above the fold. At the
        // foot of the sheet a grey label read as an ancillary action, which it
        // was; directly under a stack of cards it would read as a caption on
        // them, which it is not.
        .foregroundStyle(.tint)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(AccessibilityID.Paywall.restore)
    }

    private var disclosure: some View {
        Text(disclosureKey, bundle: .module)
            .font(.caption2)
            // .secondary rather than .tertiary, which washes out over the reef
            // backdrop. (It used to be phrased as matching Restore Purchases;
            // that label is tinted since it moved above the fold.)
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

/// The pinned purchase controls: whatever the last action had to say, the
/// transaction-abandonment offer, the CTA, and the one-line relief copy under
/// it. Split out of `PaywallScreenContent` so both presentations can pin it
/// below their scroll view - a button parked at the end of a sheet this long is
/// a button most readers never reach, which is what the screenshot that
/// prompted this showed.
///
/// **The feedback line rides the bar rather than sitting beside the control it
/// answers.** Restore now lives above the fold and the CTA is pinned, so a
/// message left inline could land off-screen in either direction; in the bar it
/// is always where the user just tapped.
///
/// Marked `internal` so the snapshot suite can compose it under
/// `PaywallScreenContent`, the same way it renders that view directly.
struct PaywallPurchaseBar: View {

    @Bindable var store: StoreOf<PaywallFeature>

    /// Freezes the CTA's attention pulse to its static rim. Observed once by
    /// `PaywallView` and passed down as a value rather than read here, because
    /// the `accessibilityReduceMotion` environment key is read-only and a
    /// snapshot suite could not otherwise override it.
    let reduceMotion: Bool

    /// Extra clearance below the bar. The guided flow's pager draws its page
    /// dots over the bottom of every page, so its plans page pays the same 56pt
    /// the value and trial pages already pay their own buttons; the standard
    /// sheet needs none and the safe area handles the home indicator.
    var bottomInset: CGFloat = 0

    var body: some View {
        VStack(spacing: 12) {
            feedbackArea
            recoveryCard
            primaryAction
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12 + bottomInset)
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
                // No accent wash, since the CTA below took the tint: two filled
                // blue capsules one above the other read as a wall of blue with no
                // hierarchy between them.
                //
                // **An accent outline instead, because clear on its own was nearly
                // invisible here.** This is the one clear capsule in the app that
                // sits on a glass card rather than on water, and clear glass takes
                // its colour from what is behind it - a frosted card already close
                // to white - so it came out a shade dimmer than the card and read as
                // disabled. Under Reduce Transparency the card and capsule fall back
                // to the same grey, which hid its edge outright. Estimated from a
                // device screenshot, this stroke - the card's own border, on the
                // same background - separates from the card by about ΔE2000 34. An
                // outline beside a filled button is also the standard
                // secondary/primary pair, so the bar still has exactly one filled
                // control, and it is the screen's.
                //
                // **The white wash rides on top of the outline, not instead of it.**
                // On its own it separates from a card that pale by only about
                // ΔE2000 4, so it is not what makes the button findable. What it
                // does is turn the capsule the right way round: brighter than its
                // card, which reads as raised, rather than a shade dimmer, which
                // read as disabled. The colorset's Dark variant carries 0.4, which
                // the style halves to a 20% lift, because the label is white there
                // and a full-strength wash would put mid-grey behind it at under 4:1.
                Button {
                    store.send(.recoveryAccepted)
                } label: {
                    recoveryCTA
                }
                .glassButtonStyle(
                    tint: Color("Paywall.RecoveryWash", bundle: .module),
                    outline: .accentColor
                )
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
            // **The same capsule every over-water CTA uses, tinted.** Untinted it
            // was near-invisible: clear glass takes its colour from what is behind
            // it, and behind this is the pale turquoise reef, so the one button in
            // the product that has to out-compete everything around it had no
            // figure against its ground.
            //
            // `.buttonStyle(.glassProminent)` was the obvious fix and is the wrong
            // one - it is Apple's *filled* prominent variant and renders as a solid
            // accent capsule with a faint sheen. It stands out and it stops being
            // glass, on a screen whose whole surface is a live water scene. Tinting
            // the glass keeps both: the water still moves through the capsule, and
            // the capsule is blue.
            //
            // **The boundary for the tint is the screen, not the button's role.**
            // Every primary control inside the paywall presentation takes it,
            // including the guided flow's two Continue buttons - a flow whose
            // pages disagreed about what a primary button looks like is worse
            // than either answer on its own. Outside it nothing does: onboarding's
            // Next, the empty tank's Create and the new-tank flow's steps sit on
            // screens where the water *is* the content, and a control that recedes
            // into it is correct there.
            Button {
                store.send(.subscribeTapped)
            } label: {
                // Bare Text — the style owns the font / width / padding / label color.
                Text(primaryCTAKey, bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            // Green over accent-blue, which is the contrast a pulse wants. Tinting
            // it to the accent would make the halo the same hue as the button and
            // leave it invisible, and this is the app-wide standard preset besides.
            .attentionPulse(reduceMotion: reduceMotion)
            .disabled(store.isLoading || store.isRestoring)
            .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)

            Text(reliefKey, bundle: .module)
                .font(.caption)
                // .secondary rather than .tertiary, which washes out over the
                // reef backdrop.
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
    /// benefit and its safety read as one unit - and the yearly plan row still
    /// carries the trial on its own caption line.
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
}

/// The bundled-catalog showcase every preview on the sheet draws from - the
/// benefit rows' tiles and the guided flow's opening page alike. Fixed content,
/// not user data, so one instance for the file.
private enum PaywallShowcase {

    /// One bundled-catalog instance for resolving the benefit rows' fixed
    /// showcase content (not dynamic user data) — shared by the creature tiles,
    /// the morph tile and the journey scene.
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

    /// `species` as tile cells - the benefit rows and the guided flow's opening
    /// page both draw it, each taking a slice.
    static let speciesSprites: [PaywallSpriteSpec] = species.map { PaywallSpriteSpec(species: $0) }

    /// The colour-morph row's tile: one betta in its own colouring plus three of its
    /// varieties, so the cell reads as *the same fish, recoloured* rather than
    /// as four more creatures. The canonical leads for exactly that reason - it
    /// is the anchor the other three are read against.
    ///
    /// Marble, Nemo and Mustard Gas over Cambodian and Butterfly on contrast:
    /// the tile sits on a `.tertiary` fill, which is mid-grey in both
    /// appearances, and both of those two are largely white.
    static let morphs: [PaywallSpriteSpec] = {
        guard let betta = speciesRepo.species(id: "betta") else { return [] }
        let variants: [String?] = [nil, "marble", "nemo", "mustard-gas"]
        return variants.map { PaywallSpriteSpec(species: betta, variant: $0) }
    }()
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

            // The standard sheet exactly, under the same pinned bar, plus the
            // pager's own 56pt of clearance - which is what the value and trial
            // pages already pay their buttons so the page dots never sit on a
            // control. The scroll view stops at the bar rather than running under
            // it, for the reason the standard sheet composes a VStack.
            VStack(spacing: 0) {
                ScrollView {
                    PaywallScreenContent(store: store)
                }

                PaywallPurchaseBar(store: store, reduceMotion: reduceMotion, bottomInset: 44)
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

/// "Have a code? Redeem it" - opens Apple's offer-code sheet. Drawn in two places,
/// under Continue on the guided flow's first page and under Restore, and styled
/// like Restore so the two read as the same kind of control: a quiet way in for
/// someone who should not be paying here. A text link rather than a button with
/// weight of its own, so it does not suggest a discount to anyone without a code.
private struct PaywallRedeemCodeButton: View {

    let store: StoreOf<PaywallFeature>
    let accessibilityIdentifier: String

    var body: some View {
        Button {
            store.send(.redeemCodeTapped)
        } label: {
            Text("Paywall.CTA.RedeemCode", bundle: .module)
                .font(.subheadline)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(accessibilityIdentifier)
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

            PaywallCreatureGrid(
                sprites: Array(PaywallShowcase.speciesSprites.prefix(9)),
                columns: 3
            )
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

            // Accent-tinted, like the purchase CTA the flow ends on. The
            // boundary for the tint is the **screen**, not the button's role:
            // everything inside the paywall presentation takes it, and the rest
            // of the app's over-water CTAs stay clear. Untinted, this was the
            // same washed-out capsule the purchase button was - clear glass takes
            // its colour from the reef behind it - and a flow whose three pages
            // disagreed about what a primary button looks like is worse than
            // either answer.
            VStack(spacing: 16) {
                Button {
                    store.send(.nextTapped)
                } label: {
                    // Bare Text — the style owns the font / width / padding / label color.
                    Text("Paywall.Guided.Continue", bundle: .module)
                }
                .glassButtonStyle(tint: .accentColor)
                .accessibilityIdentifier(AccessibilityID.Paywall.guidedValueNext)

                // On this page as well as under Restore, because this page is where most
                // people leave: of the first twelve real installs to see this flow after
                // onboarding, seven closed it before reaching the plans. Anyone holding a
                // code is shown this flow, since it only skips people who are already
                // premium, so a link on the last page alone would miss most of them.
                PaywallRedeemCodeButton(
                    store: store,
                    accessibilityIdentifier: AccessibilityID.Paywall.guidedRedeemCode
                )
            }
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
            // Display only, so plain `.regular` glass like the benefit rows.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 24)

            Text("Paywall.Guided.Trial.Footer", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            // Accent-tinted, like the purchase CTA the flow ends on. The
            // boundary for the tint is the **screen**, not the button's role:
            // everything inside the paywall presentation takes it, and the rest
            // of the app's over-water CTAs stay clear. Untinted, this was the
            // same washed-out capsule the purchase button was - clear glass takes
            // its colour from the reef behind it - and a flow whose three pages
            // disagreed about what a primary button looks like is worse than
            // either answer.
            Button {
                store.send(.nextTapped)
            } label: {
                // Bare Text — the style owns the font / width / padding / label color.
                Text("Paywall.Guided.Continue", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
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
    /// same way the benefit rows resolve their showcase species.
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
    /// A grid of creature hero sprites (species roster 2×2, unlimited gallery
    /// 3×3, one fish in four of its colour morphs 2×2).
    case creatures([PaywallSpriteSpec], columns: Int)
    /// Stacked lit theme bands (the premium biomes).
    case gradientBands([[Color]])
    /// A composed underwater scene — a creature swimming through god rays — for
    /// the journeys tile.
    case journeyScene(colors: [Color], creature: Species?)
    /// A decorative bar motif for the advanced-stats tile.
    case miniBars
}

/// One cell of a `PaywallCreatureGrid`: a species, optionally drawn in one of
/// its colour morphs. The morph tile draws the *same* species four times, so a
/// cell cannot be identified by its species the way the roster grids were - the
/// four ids would collide and `ForEach` would render one fish.
private struct PaywallSpriteSpec: Identifiable {
    let species: Species
    /// `nil` is the species' own colouring; otherwise a `CreatureVariant.id`.
    /// Declared `var` purely so the memberwise init can default it - every
    /// roster cell is canonical and only the morph tile passes one.
    var variant: String? = nil

    var id: String { variant.map { "\(species.id)-\($0)" } ?? species.id }
}

private struct PaywallBenefitSpec: Identifiable {
    let id: PaywallBenefit
    let content: PaywallTileContent
    let titleKey: LocalizedStringKey
    /// Already a `Text` rather than a key, because three of the seven interpolate
    /// a catalog count - the counts are read from the bundled catalogs so no
    /// number on this screen can drift from its source.
    let detail: Text
}

/// One benefit: a 60pt preview tile, its name, and a sentence.
///
/// The tile is where the old "A peek at what's inside" grid's art went, so the
/// row carries both halves of what used to be two sections. Its art is capped at
/// one sprite or a 2×2 for a reason the grid did not have: 48pt of drawable area
/// puts a 3×3 at eleven points a cell.
private struct PaywallBenefitRow: View {

    let content: PaywallTileContent
    let titleKey: LocalizedStringKey
    let detail: Text

    var body: some View {
        HStack(spacing: 12) {
            tile

            VStack(alignment: .leading, spacing: 2) {
                Text(titleKey, bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                detail
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // Title and sentence read as one phrase, and the art is decorative - the
        // words carry every word of the meaning.
        .accessibilityElement(children: .combine)
    }

    private var tile: some View {
        tileContent
            .padding(6)
            .frame(width: 60, height: 60)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.tertiary)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var tileContent: some View {
        switch content {
        case let .creatures(sprites, columns):
            PaywallCreatureGrid(sprites: sprites, columns: columns)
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
/// species roster, the unlimited gallery and the colour morphs. Falls back to a
/// species' SF Symbol when its hero imageset hasn't shipped.
private struct PaywallCreatureGrid: View {

    let sprites: [PaywallSpriteSpec]
    let columns: Int

    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: columns)
        let rows = max(1, (sprites.count + columns - 1) / columns)
        LazyVGrid(columns: cols, spacing: 4) {
            ForEach(sprites) { spec in
                sprite(for: spec)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            }
        }
        // Cells are square, so the grid's HEIGHT is driven by the width it is
        // given - and a `maxHeight: .infinity` proposal does not bound a child
        // whose intrinsic size is aspect-driven. That cost a real defect once: in
        // the preview grid this art used to live in, a wider column grew a 2×2
        // from 116pt to 145pt, overflowed the tile's fixed height and pushed its
        // caption out through the bottom edge. Declaring the grid's own aspect
        // makes it *fit* the proposed box instead, whichever of width or height
        // binds. It is not load-bearing in today's square 48pt benefit tile, and
        // is kept because the next container to hold this view will not be square
        // either.
        //
        // The ratio ignores the 4pt gutters, which is exact only while the grid
        // is square - every shipped one is (1×1 and 2×2), and the error is
        // sub-pixel for anything close to it.
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
    }

    @ViewBuilder
    private func sprite(for spec: PaywallSpriteSpec) -> some View {
        if let art = spec.species.image(.hero, variant: spec.variant) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: spec.species.symbolPlaceholder)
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
/// row set's third visual language (grids = collection, bands = biomes, scene =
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

private struct PlanCard: View {

    let plan: SubscriptionPlan
    /// StoreKit's localized price for this plan, or `nil` while it loads.
    let displayPrice: String?
    /// The struck-through tier comparison - twelve months at the monthly rate,
    /// on the yearly row only. `nil` on every other plan, and on yearly until
    /// the monthly product has been fetched. Computed by the caller from
    /// StoreKit's numbers, never a literal: it differs per storefront.
    let comparisonPrice: String?
    /// Whether the yearly row may promise its trial - `State.showsTrial`.
    /// Read only by the yearly branch; the other plans never carry one.
    let showsTrial: Bool
    let isSelected: Bool
    let onTap: () -> Void

    /// Three columns: the radio, the plan's name over its terms, and the price
    /// over its period. The saving badge sits between the name and the price, and
    /// the yearly row carries a struck-through tier comparison above its term.
    ///
    /// It used to be two: name and badge on one line, and the whole price
    /// sentence ("12,99 € / year · 7-day free trial") underneath as one grey
    /// subheadline. The price was therefore the *smallest* thing in a row whose
    /// entire job is to carry a price, and comparing two plans meant reading two
    /// sentences rather than two numbers. Splitting it puts the number where the
    /// eye goes and leaves the terms as the caption they always were.
    ///
    /// **The badge has two placements and `ViewThatFits` picks.** Inline (the
    /// reference arrangement) needs the title, the badge and the price to fit one
    /// line, and in German they do not: "Ca. 50 % sparen" measures about 102pt
    /// against English's 71, which squeezes "Jährlich" past truncating. Estimated
    /// across the nine locales, English / Spanish / Japanese / both Chinese sit
    /// comfortably inline, German falls to the fallback, and French and Italian
    /// land within a couple of points of the line - so they flip on a narrower
    /// phone or at a larger Dynamic Type size. The fallback moves
    /// the badge under the caption in the leading column, keeping the radio left
    /// and the price right so the row never stops reading as a plan row. Same
    /// mechanism, and same `idealWidth: 0` caveat, as the tank's top row: the
    /// caption wraps, so its natural width would decide the query if it were not
    /// taken out of it, and the title - which must not wrap - is what should.
    var body: some View {
        Button(action: onTap) {
            ViewThatFits(in: .horizontal) {
                row(badgeUnderCaption: false)
                row(badgeUnderCaption: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The selected row takes an accent wash *under* the glass, which is
            // where a selection tint belongs. The snapshot / Reduce-Transparency
            // fallback replaces that whole layer with an opaque fill and so hides
            // it - acceptable, and not a coverage regression, because the 2pt
            // accent border below is the appearance-independent cue and is what
            // the baselines have always shown.
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.12 : 0))
            }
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

    private func row(badgeUnderCaption: Bool) -> some View {
        // No `Spacer` between the columns: the caption is greedy, so the leading
        // column already absorbs the slack, and a Spacer would only add another
        // of the HStack's gaps to the width the fit query has to clear.
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(titleKey, bundle: .module)
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                    // Naturally sized and unwrappable, so it is the thing the fit
                    // query is actually asking about. It still truncates in the
                    // fallback arrangement, which is the floor rather than a bug.
                    .lineLimit(1)

                comparisonLine

                Text(captionKey, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    // Greedy for layout, invisible to the fit query: it is longer
                    // than the title in every locale and is meant to wrap, so left
                    // in the query it would choose the arrangement on how long a
                    // term happens to be.
                    .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)

                if badgeUnderCaption, let badgeKey {
                    badge(badgeKey)
                }
            }

            if !badgeUnderCaption, let badgeKey {
                badge(badgeKey)
            }

            priceBlock
        }
    }

    /// Twelve months at the monthly rate struck through, an arrow, and what the
    /// yearly plan actually costs.
    ///
    /// **Both numbers are formatted by StoreKit** - the struck one through the
    /// monthly product's own `priceFormatStyle`, the second being `displayPrice`
    /// verbatim - so the pair cannot disagree on symbol, separator or placement
    /// the way a device-locale format does. The arrow is a glyph rather than a
    /// localized string: it is punctuation between two numerals, and every shipped
    /// locale is left-to-right.
    ///
    /// **It carried a "billed monthly" label and now stands alone - a deliberate
    /// call, with a risk worth writing down rather than losing.** A struck price
    /// with an arrow reads as *"this used to cost more"*, and the yearly plan
    /// never did cost this; what the figure is is the price of the row directly
    /// above. In the five EU locales this ships to, a strikethrough presented as a
    /// **price reduction** is a claim with rules attached, and a monthly-equivalent
    /// is not a former price. Without the label the reading rests on the reader
    /// connecting it to the Monthly row above and the "Save ~50%" badge beside it.
    /// If this is ever challenged, restoring a short qualifier is the fix - not
    /// removing the comparison.
    ///
    /// `fixedSize` throughout because a truncated price is the one thing this line
    /// may not do.
    @ViewBuilder
    private var comparisonLine: some View {
        if let comparisonPrice, let displayPrice {
            HStack(spacing: 4) {
                Text(verbatim: comparisonPrice)
                    .strikethrough()
                Text(verbatim: "→")
                    // The glyph is punctuation; the spoken form is on the line.
                    .accessibilityHidden(true)
                Text(verbatim: displayPrice)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize()
            // Out of the fit query for the same reason the caption is: the
            // title is what a branch should be measured against.
            .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
            // One phrase rather than two numerals and a hidden glyph. It says the
            // actual price first, because that is the one a listener needs.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("Paywall.Plan.Yearly.CompareAccessibility \(displayPrice) \(comparisonPrice)", bundle: .module)
            )
        }
    }

    /// The price and its period, right-aligned. `fixedSize` horizontally because
    /// this is the one thing in the row that may never compress or wrap - a
    /// truncated price is worse than a truncated anything else here.
    private var priceBlock: some View {
        VStack(alignment: .trailing, spacing: 1) {
            priceText

            if let periodKey, let periodAccessibilityKey {
                Text(periodKey, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    // "/ year" is read aloud as "slash year". The spoken form is
                    // its own string rather than a reworded visible one, because
                    // the slash is what the reference layout reads as at a glance.
                    .accessibilityLabel(Text(periodAccessibilityKey, bundle: .module))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The real StoreKit-localized price, or a redacted skeleton of the same
    /// line while it loads (or awaits a retry). Never a hardcoded currency, and
    /// never a `LocalizedStringKey`: the price is data, so it goes through
    /// `Text(verbatim:)` rather than being looked up as a key.
    @ViewBuilder
    private var priceText: some View {
        if let displayPrice {
            Text(verbatim: displayPrice)
                .font(.title3.bold())
                .foregroundStyle(.primary)
                .lineLimit(1)
        } else {
            Text(verbatim: Self.skeletonPrice)
                .font(.title3.bold())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .redacted(reason: .placeholder)
                .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
        }
    }

    private func badge(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.tint, in: Capsule())
            .foregroundStyle(.white)
            // Never wraps or truncates: a two-line capsule reads as a mistake,
            // and the arrangement fallback exists so it never has to.
            .fixedSize()
    }

    /// Width-representative filler for the redacted skeleton — masked by
    /// redaction, so only its rendered width matters, not the characters.
    private static let skeletonPrice = "$00.00"

    private var titleKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Title"
        case .yearly:   return "Paywall.Plan.Yearly.Title"
        case .lifetime: return "Paywall.Plan.Lifetime.Title"
        }
    }

    /// The one-line term under the plan's name. The yearly row keeps carrying
    /// its trial on its own - the CTA's relief line is not the only mention on
    /// purpose - and drops it the moment StoreKit says the Apple ID is no longer
    /// eligible, exactly as every other mention does.
    private var captionKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Caption"
        case .yearly:   return showsTrial ? "Paywall.Plan.Yearly.Caption" : "Paywall.Plan.Yearly.Caption.NoTrial"
        case .lifetime: return "Paywall.Plan.Lifetime.Caption"
        }
    }

    /// `nil` for Lifetime, which has no period - that absence is the whole
    /// difference the row is drawing.
    private var periodKey: LocalizedStringKey? {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Period"
        case .yearly:   return "Paywall.Plan.Yearly.Period"
        case .lifetime: return nil
        }
    }

    private var periodAccessibilityKey: LocalizedStringKey? {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Period.Accessibility"
        case .yearly:   return "Paywall.Plan.Yearly.Period.Accessibility"
        case .lifetime: return nil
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
