import Analytics
import AppDependencies
import AudioServices
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground
import UIKit

/// Why the paywall or offer is in front of the user. Carried on
/// `PaywallFeature.State` and attached to every step of the conversion funnel.
///
/// There is no longer a *surface* that opens the paywall - the freemium gates
/// that used to (a locked theme card, a Gallery cell, a `LockedStatCard`, the
/// crown pill, Settings' premium row, the morph sheet's upsell line) are all
/// gone, because nothing inside the app is locked any more: `PremiumGate` makes
/// "anyone who can see the app has everything" an invariant. Entries name the
/// gate's decision or an explicit request for an offer.
///
/// The parameter stays **required**, so every new route names its own funnel.
///
/// Raw values are frozen once shipped. `onboarding_completed` keeps its value
/// and its meaning - it was already "the tour has just ended", which is now the
/// first thing the gate decides - so the one series with real history carries
/// through the change rather than restarting.
public enum PaywallEntryPoint: String, Sendable, Hashable, CaseIterable {
    /// A fresh install has finished the tour. The paywall is the last thing it
    /// hands over to, and the app is not reachable past it. It opens on the showcase,
    /// with the companion the tour chose.
    case onboardingCompleted  = "onboarding_completed"
    /// The app opened and the gate said no: an existing user with no tank still
    /// running, or a subscription that has lapsed since the last launch.
    ///
    /// The one entry a user did not ask for in any sense - it is simply what
    /// launching the app now does when nobody is paying - so its conversion rate
    /// is the closest thing to a cold measurement the funnel has.
    ///
    /// It opens on the showcase: with the companion the tour chose while no tank
    /// has been started on the install, which is a reader who left on the tour's
    /// paywall and came back, and with nobody chosen once one has.
    case launchGate           = "launch_gate"
    /// "Start a new tank" (or "Create your first tank") was tapped without a
    /// subscription - the moment grace ends for a user who has just finished the
    /// tank they were running.
    ///
    /// Split from `launchGate` because the person is not the same: this one has
    /// just watched a creature mature and asked for another, which is the
    /// warmest the funnel ever sees them, and folding it into the launch count
    /// would hide that behind a much colder denominator.
    ///
    /// The one gate that opens on the carousel: this reader has raised the creature
    /// the tour chose, and picks the next one there before the showcase draws it.
    case newTankGate          = "new_tank_gate"
    /// The resubscribe banner on the tank was tapped: a subscriber who has switched renewal off,
    /// on a free trial or a paid plan, still inside the period they have, asked for the 80% off
    /// offer. The only entry point whose reader is premium
    /// while the paywall is up, so it opens on the special offer alone
    /// (`Presentation.specialOffer`) and closes like any sheet.
    case resubscribeBanner    = "resubscribe_banner"
    /// The non-subscriber's Home Screen quick action, opening directly on the gift.
    case homeScreenGift       = "home_screen_gift"
}


@Reducer
public struct PaywallFeature {

    /// The tank in hand while the sheet is up, or nothing at all - carried on
    /// every funnel event, not only the impression.
    ///
    /// The impression used to say only which surface presented it, so a paywall
    /// view could not be read against the creature the person was raising, and
    /// "does this convert better on someone's third tank than on their first"
    /// had no column to group by. `tank_id` is what makes it joinable to that
    /// tank's own lifecycle; `tank_ordinal` is the one that reads on its own,
    /// because it says how far into Pixfin somebody was when the door closed -
    /// on a completed first tank, or on their tenth.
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
    /// sheet up, and the one flow that starts a tank from inside it - a purchase
    /// with a creature chosen, on the tour or on the new-tank gate's carousel - does
    /// so only after the purchase event has been built from the state that action
    /// found, which is also the last event this presentation sends.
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
    /// No growth stage either. The gate only ever goes up over no tank or a
    /// finished one - an unfinished tank is what earns grace - so the stage would
    /// be absent or the last one on every event, which says nothing `tank_id`
    /// does not already reach through `tank_viewed`.
    ///
    /// Read at event time rather than stored on `State`. It is needed at the
    /// analytics moments and nowhere in the view, so a shared slice on `State`
    /// would be plumbing for two values - and `Shared` is deliberately not
    /// `Hashable`, so putting one there would also cost this State a manual
    /// `hash(into:)`.
    ///
    /// Absent, never blank, when there is no tank: a fresh install's
    /// `onboarding_completed` has none at all, and a zero ordinal would read as a
    /// tank that exists. On `new_tank_gate` it is the tank just *finished* -
    /// asking for another is what shut the door - and on `launch_gate` it is
    /// whatever the launch found, which for a lapsed subscriber is a finished
    /// tank and for everyone else is nothing.
    static func tankContext() -> [AnalyticsParameterId: AnalyticsValue] {
        @Shared(.currentTank) var currentTank: Tank?
        guard let tank = currentTank else { return [:] }
        return [
            .tankId:      .string(tank.id.uuidString),
            .tankOrdinal: .int(tank.tankOrdinal),
        ]
    }

    /// Where the reader told the onboarding tour they heard about Pixfin, as
    /// `acquisition_source`, or nothing when the tour never asked - carried on every
    /// funnel event, as the tank is.
    ///
    /// **The only per-reader channel data there is.** Pixfin has no attribution SDK,
    /// and analytics runs with person profiles off, so nothing can join a purchase back
    /// to the TikTok video or the friend that brought the reader in. The tour's source
    /// page asks instead, and the answer rides the events a channel's conversion rate is
    /// read from: the impression and the purchase, and the dismissal it is weighed
    /// against.
    ///
    /// **On every gate, not only the one the tour opens.** Where somebody heard about the
    /// app does not change when their trial lapses or their tank grows up, so a
    /// `launch_gate` or `new_tank_gate` presentation carries it too - which is how a
    /// channel is credited with the readers who buy at a later gate, not only with those
    /// who buy the moment the tour ends.
    ///
    /// Read at event time from the tour's answers rather than stored on `State`, for
    /// `tankContext()`'s reasons: it is needed at the analytics moments and nowhere in the
    /// view, and `Shared` is not `Hashable`. It cannot move while a presentation lasts -
    /// the tour has ended by the time any gate shuts, and the Settings replay never
    /// writes the answers.
    ///
    /// Absent, never blank, when the page never asked - an install whose tour ended before
    /// it, or a returning subscriber, who skips the questions - since an empty source
    /// would read as a channel of its own.
    static func acquisitionSource() -> [AnalyticsParameterId: AnalyticsValue] {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        guard let source = profile.source else { return [:] }
        return [.acquisitionSource: .string(source.rawValue)]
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
    /// are different sales - the guided flow walks a reader past the plan
    /// and the showcase before any price, the standard sheet opens on the
    /// prices - so their conversion rates are different quantities, and summing
    /// them hides whichever is the weaker. The entry point separates them
    /// perfectly today, but only through which call site passes `.guided`,
    /// which is wiring rather than a contract; an event that needs a mapping
    /// kept somewhere else to be read is one that rots.
    ///
    /// Shared with `dismissedCommand(state:)`, which presenters call for a
    /// dismissal this sheet never sees, so every route reports the same shape.
    ///
    /// **And the creature the reader chose, once they have chosen one**, as
    /// `chosen_species_id`. The choice exists to make a subscription feel like
    /// bringing someone home, so the question it has to answer is whether people
    /// who choose convert more than people who do not - a rate, needing the choice
    /// on the impression's successors and on the purchase alike. Absent rather than
    /// blank before a choice, which is every event on the standard sheet and every
    /// one on the new-tank gate until a tank on its carousel is tapped. The tour's
    /// choice is handed over with the presentation (`tourCompanion`), so there it
    /// rides from `paywall_viewed` on. Its own name rather than `species_id`, which
    /// on this funnel still means the creature that *gated* the user in the rows
    /// recorded before the hard paywall.
    ///
    /// **And where the reader heard about Pixfin**, as `acquisition_source`, once the
    /// tour's source page has asked (`acquisitionSource()`): the funnel's only channel
    /// split, since nothing else joins a sale to what brought the reader in.
    static func funnelProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        // Disjoint keys today. The gate wins a collision anyway, because the gate
        // is the one thing on this funnel that nothing else can recover.
        var properties = state.attribution
            .merging(tankContext()) { gate, _ in gate }
            .merging(acquisitionSource()) { gate, _ in gate }
        properties[.presentation] = .string(state.presentation.rawValue)
        if let chosen = state.chosenSpecies {
            properties[.chosenSpeciesId] = .string(chosen.id)
        }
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

    /// Which shape the sheet takes. `.guided` is the flow of pages - the reader's walk,
    /// then the prices, after the creatures on the new-tank gate - and it is what all
    /// three of the hard gate's moments use: value before price is the whole
    /// design of a screen somebody cannot walk past, and there is no longer a
    /// reader who arrived already knowing what they were being sold.
    ///
    /// `.standard` opens straight on the prices, which is what the freemium gates
    /// used: a user who had just hit a lock wanted the price and nothing else. It
    /// draws the guided flow's prices page alone now, the one page it has
    /// (`State.guidedSteps`). No entry point constructs it any more, so it
    /// survives as the shape rather than a live route - the analytics property
    /// still reports it, which is what keeps the historical series readable. It
    /// stays the *default* on `State.init` deliberately, so the shape and its
    /// tests do not rot; every production call site passes `.guided` explicitly.
    /// Fixed at presentation, like the entry point: a sheet never changes shape
    /// while it is up.
    /// Raw values are the analytics `presentation` property, so they are frozen
    /// once shipped - the same rule every other analytics-bearing enum here is
    /// under.
    public enum Presentation: String, Hashable, Sendable {
        case standard
        case guided
        /// The special offer alone (`PaywallSpecialOfferScreen`), opened from the tank's
        /// resubscribe banner. No walk page and no prices under it: its close button closes
        /// the whole presentation (`Delegate.dismissed`) rather than revealing the prices, and
        /// its one button buys the discounted yearly plan.
        case specialOffer = "special_offer"
    }

    /// The pages of the guided flow, in order: the carousel, the showcase, the reminder, then
    /// the prices. Raw values are the analytics `step` property. A presentation shows the ones
    /// in `State.guidedSteps`, which draws the carousel on the new-tank gate alone and the
    /// reminder while the free trial can be started. The showcase is on every guided
    /// presentation: the first page, and the second on the new-tank gate, after the carousel.
    /// The prices are always last, with a way back to the page before.
    ///
    /// **`value` stays the carousel's.** The plan is the value pitch Brainrot opens its paywall
    /// on, so `value` would have been the obvious name for it, but the rows recorded before
    /// name the carousel `value`, and a frozen name moved to another page would make one
    /// series mean two things.
    ///
    /// **Four ids are retired and never reused**: `trial`, a Today / Days 1-6 / Day 7
    /// timeline of the free trial; `trial_offer` and `trial_reminder`, the free trial's offer
    /// and the promise of a reminder before it ends, which sat between the walk page and the
    /// prices in the 3.0.0 TestFlight builds; and `walk`, the walk page itself, "Your plan
    /// with {name}" over the plan's chart and five story cards, which was folded into the
    /// showcase on 2026-11-14. Rows recorded before keep the old values: in them `walk` is the
    /// first page and `showcase` the second, so a drop-off read across the change starts a
    /// new series at the showcase.
    ///
    /// **`showcase` is Brainrot's and Cal AI's "Try for free" page with the plan told over it**:
    /// the reader's own companion growing in its tank, on the home-screen widget and on the
    /// wrist, with the plan and the cards built from the tour's answers captioned under the
    /// beats, before the prices.
    ///
    /// **`reminder` asks when to remind the reader before the free trial ends** (2026-11-15,
    /// `PaywallReminderPage`): two or three days before, and the purchase that starts the trial
    /// queues that reminder (`TrialReminder`). Its own id rather than the retired
    /// `trial_reminder`, whose page only promised a fixed reminder and asked nothing.
    public enum GuidedStep: String, Hashable, CaseIterable, Sendable {
        case value
        case showcase
        case reminder
        case plans
    }

    /// How many days the yearly plan's free trial runs: its introductory offer in App Store
    /// Connect and the StoreKit configuration. The reminder page draws its days from it; every
    /// other trial string carries the number in its words.
    static let freeTrialDays = 14

    /// Which way the guided flow last moved: forward on a page's own button, back on the
    /// arrow in the navigation bar on every page but the first. The push between pages
    /// slides by it, and `paywall_step_viewed` reports it, so an arrival by the back arrow
    /// can be told from progress. Raw values are the analytics `direction` property, the
    /// tour's own words for its moves.
    public enum MoveDirection: String, Hashable, Sendable {
        case forward
        case back
    }

    /// The plans the prices page sells, in the order it draws them: Yearly on top, the
    /// preselected plan under the banner, then Monthly - Brainrot's order.
    ///
    /// **Lifetime is not sold any more** (3.0.0, by product call). `SubscriptionPlan.lifetime`
    /// stays, because a reader who bought it before is premium for good and the entitlement
    /// path still restores it; it is only never offered.
    ///
    /// **Nor is the special offer's discounted yearly plan**, which only the offer sells
    /// (`PaywallSpecialOfferScreen`): a card for it here would be the discount offered to
    /// everybody.
    static let offeredPlans: [SubscriptionPlan] = [.yearly, .monthly]

    /// Page one's betta, which the pages drawing the reader's companion draw when nobody has
    /// been chosen: the tour's own creature, and so the companion a reader who never chose one
    /// has already met. Read through the carousel, so it comes with the water its carousel tank
    /// is drawn in.
    static let standInSpeciesID: Species.ID = "betta"

    /// A yearly price as twelve months of it - "$3.75" for $44.99 - formatted by the product's
    /// own StoreKit style, so it follows the storefront's conventions the way `displayPrice`
    /// does. Rounded by that style, to the nearest of the currency's smallest unit.
    static func monthlyEquivalent(of yearly: SubscriptionProductInfo) -> String {
        (yearly.price / 12).formatted(yearly.priceFormatStyle)
    }

    @ObservableState
    public struct State: Hashable {
        /// Which surface opened this paywall. Set once at presentation and
        /// never mutated; every conversion event reads it.
        public let entryPoint: PaywallEntryPoint
        /// See `Presentation`. Every gate seats `.guided`; nothing constructs `.standard` now.
        public let presentation: Presentation

        /// Whether this presentation's guided flow opens on the carousel: the new-tank
        /// gate's alone. The paywall follows the tour, which asked who the reader will walk
        /// with on its own companion page, so every other gate opens on the showcase with
        /// that answer (`PaywallFeature.tourCompanion`). The new-tank gate is the exception
        /// because its reader is choosing the next creature: they have raised the tour's
        /// already. Fixed at presentation, like the entry point. Meaningless under
        /// `.standard`.
        let showsCarousel: Bool
        /// The guided flow's current page, which starts on the first of
        /// `guidedSteps`. Always the prices under `.standard`, its only page.
        var step: GuidedStep = .value
        /// Which way the flow last moved (`MoveDirection`): forward until the back arrow is
        /// tapped, and forward again on the next page's button.
        var moveDirection: MoveDirection = .forward
        /// The creature the reader chose - on the tour's companion page before the
        /// paywall opened, or on the new-tank gate's carousel, by tapping its tank - and
        /// `nil` until they do. The new-tank gate's reader need never choose: they choose
        /// on the theme step after buying.
        ///
        /// It exists so the purchase is about someone in particular. The CTA
        /// draws it beside its label, every funnel event after the choice
        /// carries it, and a presentation that ends premium hands it back in
        /// `Outcome`, so the presenter can start that creature's tank. Before
        /// this, choosing a creature came only after paying.
        var chosenSpecies: Species?
        /// The journey `chosenSpecies`' tank swims in: the one its carousel tank
        /// is drawn in, which is also the water the tour swam in once it chose.
        /// Set with the choice and handed back with it in `Outcome`, so the tank a
        /// purchase starts is the one the reader saw.
        var chosenJourneyID: Journey.ID?
        /// The name the tour gave `chosenSpecies` on its naming page, handed back with
        /// the choice in `Outcome` so the tank a purchase starts carries it. `nil` for a
        /// creature chosen here, on the carousel, which nobody has named yet: its tank
        /// starts under the pet name its species suggests (`Species.defaultCompanionName`).
        ///
        /// The showcase's headline says it. Never reported - it is the reader's own text.
        var chosenName: String?
        /// Where the tour's reader said they want their companion to live, on its placement
        /// page, handed back in `Outcome` so the tank the purchase starts can open the widget
        /// how-to that page promised. It comes with the tour's companion (`TourCompanion`),
        /// so it is `nil` wherever that is: the new-tank gate, a launch gate after a tank has
        /// been started, and a tour that never asked.
        ///
        /// These are the reader’s choices from the tour. The showcase's loop follows them.
        var tourPlacements: Set<OnboardingProfile.Placement>?
        /// The reader's own last week of steps, read from Health on `.onLoad`: `nil` until
        /// that read lands, and for good when there is nothing honest to say
        /// (`PaywallWeek`). The showcase's plan starts from the goal it sets.
        var week: PaywallWeek?
        /// Whether Health has answered the week's read, with a week or without one.
        var hasReadWeek = false
        /// Whether the showcase can draw the plan: once Health has answered the week's read
        /// (`hasReadWeek`), so its first frame is never a plan the reader's week is a moment
        /// from replacing. Until then a spinner stands in for its stage. A presentation that
        /// reads no week - the Home Screen gift and the special offer, which never draw the
        /// showcase - is never kept waiting on one.
        var planIsReady: Bool {
            hasReadWeek || presentation == .specialOffer || entryPoint == .homeScreenGift
        }
        /// The plan the week sets and what it would mean for the next companion: `week`'s, when
        /// there is one.
        var stepPace: StepPace? { week?.pace }
        /// The daily goal the tour's answers set, which the showcase starts the plan from when
        /// Health has no week to give: how active the reader said their days are
        /// (`DailyWalkGoal.starterSteps`), or 5,000 for a reader the tour never asked. Read once,
        /// at presentation. Never reported - it is an answer about the reader's body.
        let starterGoal: Int
        var selectedPlan: SubscriptionPlan
        /// The reminder page's pick: how long before the free trial ends the reader wants to be
        /// reminded. **"2 days before" is preselected** as the page comes on screen
        /// (`State.move(to:direction:now:)`), as the prices page preselects Yearly, so its button
        /// always moves on; the reader can change it. `nil` until the page has been seen, and so
        /// for good on a route that never draws it: a purchase that starts the yearly plan's free
        /// trial queues the reminder for the pick (`TrialReminder`), and with none it queues
        /// none, since nothing offered one.
        var reminderLead: TrialReminder.Lead?
        /// When a free trial started now would end, which the reminder page draws its two days
        /// from. Set as the page comes on screen (`State.move(to:direction:now:)`), so the days
        /// are the ones a purchase made then would be reminded on.
        var reminderTrialEnd: Date?
        /// The reminder page's button is waiting on the notification permission: its read, or
        /// the system prompt. A second tap meanwhile changes nothing.
        var isCheckingNotifications = false
        /// "Notifications are off": the friendly word the reminder page's button puts up for a
        /// reader who declined notifications before, since iOS will not ask twice. Open Settings
        /// keeps them on the page; Not now moves on to the prices.
        @Presents var notificationsOffAlert: AlertState<NotificationsOffAlert>?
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

        /// The special offer is up (`PaywallSpecialOfferScreen`): the reader reached Apple's
        /// payment sheet and backed out, and the yearly plan at its discounted price now covers
        /// the whole paywall. It goes up after **every** such cancel, from either plan - it is
        /// not a one-off, which is why nothing on it says "one time" - and its close button
        /// takes it down, back to the prices.
        var showsSpecialOffer: Bool = false
        /// The gift is up (`PaywallGiftScreen`): "We have a gift for you" over the whole
        /// paywall, the moment a cancel at Apple's sheet lands, and the special offer behind it.
        /// "Open my gift" swaps it for the offer; its close button goes back to the prices. Every
        /// cancel that would open the offer opens the gift first (`opensSpecialOffer`). The
        /// Home Screen quick action starts here directly and closes the presentation on ✕.
        var showsGift: Bool = false
        /// The purchase in flight is the special offer's own, so its outcome is the offer's: a
        /// cancel there leaves the offer up with the plain message rather than opening it again
        /// over itself, and the purchase reports the discounted plan (`purchasePlan`).
        var isPurchasingSpecialOffer: Bool = false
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
        /// The legal screen pushed on the special offer's own navigation stack, or `nil`: the
        /// offer is laid over the paywall's pages with a stack of its own, so a Terms or Privacy
        /// tap made on it is pushed there, where it can be seen, and never also on the stack
        /// underneath, where it would be found waiting once the offer closed.
        var offerLegalDocument: LegalDocument?
        /// The creature the showcase draws for the reader's companion: the one chosen - on the
        /// tour's companion page or on the new-tank gate's carousel - or page one's betta when
        /// nobody has been (`PaywallFeature.standInSpeciesID`). `nil` only for a catalog that
        /// has lost both, which draws no tank.
        ///
        /// The prices page's photograph draws it too, on its phone's screen (`PaywallParkScene`).
        var drawnCompanion: Species? {
            chosenSpecies ?? CreatureCarouselRoster.species(id: PaywallFeature.standInSpeciesID)
        }

        /// The water `drawnCompanion` swims in on the prices page's photographed phone: the
        /// chosen tank's, or the stand-in's carousel tank's, the water the showcase draws it in.
        var drawnCompanionJourneyID: Journey.ID? {
            chosenJourneyID ?? drawnCompanion.flatMap { CreatureCarouselRoster.journeyID(of: $0.id) }
        }

        /// The yearly plan's price a month - "$3.75" for $44.99 - drawn in the line under the
        /// yearly card's name, or `nil` until the yearly product lands. The card's big figure
        /// is the billed price, which is what Apple asks to be the most prominent.
        ///
        /// **Derived from the fetched product, never written down.** Prices differ by
        /// storefront, so a literal would be wrong in most of the world. It divides StoreKit's
        /// numeric `price` by twelve and never parses `displayPrice`, which is already
        /// formatted in the buyer's locale. Composed by `PaywallFeature.monthlyEquivalent(of:)`,
        /// through the product's own `priceFormatStyle`, which carries the storefront's locale:
        /// a style built from the currency code alone falls back to the device's, and once drew
        /// `US$59,88` beside StoreKit's own `$29.99`.
        var yearlyPerMonthPrice: String? {
            productInfos[.yearly].map(PaywallFeature.monthlyEquivalent(of:))
        }

        /// How much the yearly plan saves against twelve months of the monthly plan, as a whole
        /// percentage rounded down - 62 at $44.99 against $9.99 - for the yearly card's badge.
        /// Rounded down so the badge never claims more than the prices give. `nil` until both
        /// plans are priced, and when the yearly plan saves nothing in a storefront.
        var yearlySavingPercent: Int? {
            guard let yearly = productInfos[.yearly], let monthly = productInfos[.monthly],
                  monthly.price > 0 else { return nil }
            var saving = (1 - yearly.price / (monthly.price * 12)) * 100
            var whole = Decimal()
            NSDecimalRound(&whole, &saving, 0, .down)
            let percent = NSDecimalNumber(decimal: whole).intValue
            return percent > 0 ? percent : nil
        }

        /// Whether this Apple ID can still start the yearly plan's free trial. `false` until
        /// StoreKit has answered, so nothing promises a trial it has not confirmed.
        var isYearlyTrialAvailable: Bool {
            productInfos[.yearly]?.isTrialAvailable ?? false
        }

        /// The plan the purchase in flight buys: the special offer's discounted yearly plan
        /// while the offer's own purchase is under way, and the picked card's otherwise. What
        /// the purchase reports.
        var purchasePlan: SubscriptionPlan {
            isPurchasingSpecialOffer ? .yearlyDiscount : selectedPlan
        }

        /// What the special offer draws, or `nil` until StoreKit has priced both the offer and
        /// the monthly plan whose price it strikes through (`PaywallSpecialOffer`). The offer
        /// only goes up while this has an answer.
        var specialOffer: PaywallSpecialOffer? {
            guard let offer = productInfos[.yearlyDiscount], let monthly = productInfos[.monthly] else {
                return nil
            }
            return PaywallSpecialOffer(offer: offer, monthly: monthly)
        }

        /// The flow's pages for this presentation, in order: the carousel on the new-tank
        /// gate, the showcase, then the prices. The standard sheet, which opens
        /// straight on the prices, has them alone.
        public var guidedSteps: [GuidedStep] {
            guard presentation == .guided else { return [.plans] }
            return GuidedStep.allCases.filter { page in
                switch page {
                case .value:    showsCarousel
                // Only while the free trial it reminds about can be started - until StoreKit
                // says this Apple ID has none left, as the showcase's promise is - and always
                // while it is the page in front, so an answer landing on it cannot strand it.
                case .reminder: showcaseOffersTrial || step == .reminder
                case .showcase, .plans: true
                }
            }
        }

        /// Moves the guided flow to `step`, the way `direction` says. The reminder page takes
        /// its days from the moment it comes on screen.
        ///
        /// `now` is read only for that page, so a move between the others never asks the clock.
        mutating func move(to step: GuidedStep, direction: MoveDirection, now: @autoclosure () -> Date) {
            moveDirection = direction
            self.step = step
            if step == .reminder {
                reminderTrialEnd = Calendar.current.date(
                    byAdding: .day, value: PaywallFeature.freeTrialDays, to: now()
                )
                // Preselected on the first arrival; a pick the reader changed is kept on a return.
                if reminderLead == nil { reminderLead = .twoDays }
            }
        }

        /// What "Try for $0.00" says the free trial costs: nothing, in the yearly product's own
        /// currency and the storefront's conventions once StoreKit has priced it, and in the
        /// device locale's currency before then.
        var trialStartPrice: String {
            if let yearly = productInfos[.yearly] {
                return Decimal.zero.formatted(yearly.priceFormatStyle)
            }
            let currency = Locale.current.currency?.identifier ?? "USD"
            return Decimal.zero.formatted(Decimal.FormatStyle.Currency(code: currency, locale: .current))
        }

        /// Whether the showcase page promises the free trial: until StoreKit says this Apple ID
        /// has none left. Nothing is charged on that page, so the promise is only ever withdrawn,
        /// never guessed in: its button leads to the prices, which say exactly what a tap costs.
        var showcaseOffersTrial: Bool {
            productInfos[.yearly]?.isTrialAvailable ?? true
        }

        /// The page after the current one on this presentation, or `nil` on the
        /// last.
        var nextGuidedStep: GuidedStep? {
            guard let index = guidedSteps.firstIndex(of: step) else { return nil }
            let next = guidedSteps.index(after: index)
            return next < guidedSteps.endIndex ? guidedSteps[next] : nil
        }

        /// The page before the current one on this presentation, which the back arrow
        /// returns to, or `nil` on the first page, where there is nothing behind it and the
        /// gate has no way out but a purchase. The prices have one too, back to the reminder (the
        /// showcase where it is not drawn): they ended the flow as Brainrot's do, with no way
        /// back, until 2026-11-02.
        var previousGuidedStep: GuidedStep? {
            guard let index = guidedSteps.firstIndex(of: step),
                  index > guidedSteps.startIndex
            else { return nil }
            return guidedSteps[guidedSteps.index(before: index)]
        }

        /// **The companion the tour chose is read here**, for the one presentation
        /// the tour opens (`PaywallFeature.tourCompanion`), so every way the gate
        /// seats a paywall gets it without any presenter having to know about it.
        /// So is the goal the tour's answers set (`PaywallFeature.starterGoal()`),
        /// for the showcase of a reader Health has no week for.
        public init(
            entryPoint: PaywallEntryPoint,
            presentation: Presentation = .standard
        ) {
            self.init(
                entryPoint: entryPoint,
                presentation: presentation,
                companion: PaywallFeature.tourCompanion(entryPoint: entryPoint, presentation: presentation),
                starterGoal: PaywallFeature.starterGoal()
            )
        }

        /// Seeded with a creature already chosen, which is what a tour that chose one
        /// hands over: the presentation opens on the showcase with the choice in its
        /// tank, on the purchase button, on every funnel event from `paywall_viewed` on,
        /// and in the `Outcome` that starts its tank.
        ///
        /// **Only the new-tank gate opens on the carousel** (`showsCarousel`), whatever is
        /// handed over here. Every other reader has just chosen on the tour's own carousel,
        /// so asking again would be asking a question they have answered, and a second
        /// carousel with nothing preselected would say their answer did not count.
        ///
        /// `starterGoal` defaults to a reader the tour never asked, 5,000 a day.
        init(
            entryPoint: PaywallEntryPoint,
            presentation: Presentation,
            companion: TourCompanion?,
            starterGoal: Int = DailyWalkGoal.starterSteps(for: nil)
        ) {
            self.entryPoint = entryPoint
            self.presentation = presentation
            self.showsCarousel = presentation == .guided && entryPoint == .newTankGate
            self.starterGoal = starterGoal
            self.chosenSpecies = companion?.species
            self.chosenJourneyID = companion?.journeyID
            self.chosenName = companion?.name
            self.tourPlacements = companion?.placements
            self.selectedPlan = .yearly
            self.isLoading = false
            self.isRestoring = false
            self.errorMessage = nil
            self.restoreMessage = nil
            self.entitlement = .notSubscribed
            self.productInfos = [:]
            self.priceLoadState = .loading
            self.legalDocument = nil
            self.offerLegalDocument = nil
            self.step = guidedSteps.first ?? .value
            // The special offer is the whole of that presentation, so it is up from the start.
            self.showsSpecialOffer = presentation == .specialOffer
            self.showsGift = entryPoint == .homeScreenGift
            if self.showsGift { self.step = .plans }
        }

        /// **Why the door is shut**: the moment the gate closed, and nothing
        /// else.
        ///
        /// It used to carry four refinements beside the entry point - the paid
        /// biome, the creature, the Stats card or the colour morph that gated
        /// the user - because the paywall was opened by thirteen different
        /// locked things and which one sold was the question worth asking. The
        /// hard paywall has no locked things: `PremiumGate` makes the app
        /// all-or-nothing, so the only gate left is the door itself and the
        /// entry point already names it.
        ///
        /// `theme`, `species_id`, `card`, `variant_id` and `morph_entry_point`
        /// therefore stop appearing on `paywall_*` events. Rows recorded before
        /// this keep them and keep meaning what they meant; nothing reuses the
        /// names on this funnel.
        ///
        /// The tank in hand still rides every event, merged in beside this by
        /// `funnelProperties(state:)` - and now that the gate names nothing of
        /// its own, `tank_id` / `tank_ordinal` are the only axis the funnel can
        /// be split on. They are also the interesting one: the ordinal is where
        /// grace ends.
        var attribution: [AnalyticsParameterId: AnalyticsValue] {
            [.entryPoint: .string(entryPoint.rawValue)]
        }

        /// Pushes a legal screen on whichever stack is in front: the special offer's while it
        /// is up, the pages' otherwise.
        mutating func pushLegalDocument(_ document: LegalDocument) {
            if showsSpecialOffer {
                offerLegalDocument = document
            } else {
                legalDocument = document
            }
        }

        /// The line beside the prices page's purchase button saying what the tap costs and
        /// when, for the plan picked: the free trial and the year's price, or what the plan
        /// renews at where no free trial is left. `nil` until StoreKit has priced the plan.
        var renewalTerms: RenewalTerms? {
            guard let info = productInfos[selectedPlan] else { return nil }
            switch selectedPlan {
            case .yearly:
                return info.isTrialAvailable ? .yearlyTrial(info.displayPrice) : .yearly(info.displayPrice)
            case .monthly:
                return .monthly(info.displayPrice)
            case .lifetime, .yearlyDiscount:
                return nil
            }
        }

        /// What this presentation hands back once `entitlement` has made the
        /// person premium. One builder for the three ways that happens - a
        /// purchase, a restore and a redeemed code - so none of them can hand
        /// back a creature without the water it was chosen in.
        /// What this paywall hands back when StoreKit turns out to say the reader already pays
        /// while it is up, exactly as a restore would: the creature chosen before it is started,
        /// and the cover comes down. `nil` for a reader who does not pay, and while a purchase or
        /// a restore is running, which report through their own outcome.
        public func outcomeForExistingSubscriber(_ entitlement: Entitlement) -> Outcome? {
            guard entitlement.isPremium, !isLoading, !isRestoring else { return nil }
            return outcome(entitlement)
        }

        func outcome(_ entitlement: Entitlement) -> Outcome {
            Outcome(
                entitlement: entitlement,
                chosenSpecies: chosenSpecies,
                // The water the choice was seen in, and the carousel's for that
                // creature should the choice have arrived without one.
                chosenJourneyID: chosenSpecies.flatMap { chosenJourneyID ?? CreatureCarouselRoster.journeyID(of: $0.id) },
                // A name belongs to the creature it was given to, so it travels only
                // with one.
                chosenName: chosenSpecies == nil ? nil : chosenName,
                // The reader's own answer, so it travels whatever was chosen.
                placements: tourPlacements
            )
        }
    }

    /// A creature the tour chose on its own carousel, handed to the paywall the tour
    /// opens.
    struct TourCompanion: Equatable, Sendable {
        let species: Species
        /// The water the tour swam in once it chose, which is the tank the purchase
        /// starts.
        let journeyID: Journey.ID?
        /// The name the tour gave it, which the tank the purchase starts carries. `nil`
        /// for a tour that chose and never reached its naming page.
        var name: String?
        /// Where the reader said they want it to live, which the tank the purchase starts
        /// acts on with the widget how-to. `nil` for a tour that never reached its
        /// placement page.
        var placements: Set<OnboardingProfile.Placement>?
    }

    /// The companion the tour chose, for the paywalls that follow the tour, and `nil` for
    /// the rest. **Before any paywall the reader has been through the tour and chosen a
    /// creature on its companion page**, so the paywall opens on that choice rather than
    /// asking again:
    ///
    /// - **The tour's own** (`onboarding_completed`): always.
    /// - **The launch gate**, while no tank has been started on this install: a reader who
    ///   finished the tour, closed the app on the paywall and came back meets the same
    ///   creature, in its name. Once a tank has been started the tour's creature has been
    ///   raised, so a lapsed subscriber reopening the app is handed nothing and chooses on
    ///   the theme step after buying.
    /// - **Never the new-tank gate**, whose reader has raised a creature already and chooses
    ///   the next one on its carousel (`State.showsCarousel`).
    ///
    /// **Guided only.** Read from the answers the tour stored (`@Shared(.onboardingProfile)`),
    /// and through the carousel, so only a creature the reader could have tapped there comes
    /// back: an id the catalog has since dropped reads as no choice. The water is the tour's
    /// when it stored one, and the carousel's for that creature when it did not - the same
    /// journey on any tour this build writes.
    static func tourCompanion(entryPoint: PaywallEntryPoint, presentation: Presentation) -> TourCompanion? {
        guard presentation == .guided else { return nil }
        switch entryPoint {
        case .onboardingCompleted:
            break
        case .launchGate:
            guard startsFirstTank() else { return nil }
        case .newTankGate, .resubscribeBanner, .homeScreenGift:
            return nil
        }
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        return tourCompanion(from: profile)
    }

    /// The companion a tour's answers hold, resolved the one way both of its readers need: the
    /// paywall the tour opens, and the hand-off a reader who already pays is owed instead
    /// (`tourHandOff(from:entitlement:)`).
    static func tourCompanion(from profile: OnboardingProfile) -> TourCompanion? {
        guard
            let speciesID = profile.companionSpeciesID,
            let species = CreatureCarouselRoster.species(id: speciesID)
        else { return nil }
        return TourCompanion(
            species: species,
            journeyID: profile.companionJourneyID ?? CreatureCarouselRoster.journeyID(of: speciesID),
            name: profile.companionName.flatMap(tourName),
            placements: profile.placements
        )
    }

    /// What the paywall the tour opens would hand back on a purchase, for a reader who never
    /// meets it: one StoreKit already counts as premium when the tour ends, whom the gate lets
    /// straight through. Nothing else would start the tank of the companion the tour chose and
    /// named, so they would land on the new-tank flow and be asked for it again.
    ///
    /// Built by the paywall's own `State.outcome(_:)` over the presentation the tour would have
    /// opened, so the creature, its water, its name and the places come back exactly as a
    /// purchase hands them back. `nil` when the tour chose no companion, or one the carousel no
    /// longer draws - the paywall would have opened with nobody chosen then, and there is
    /// nothing to hand over.
    public static func tourHandOff(from profile: OnboardingProfile, entitlement: Entitlement) -> Outcome? {
        guard let companion = tourCompanion(from: profile) else { return nil }
        return State(entryPoint: .onboardingCompleted, presentation: .guided, companion: companion)
            .outcome(entitlement)
    }

    /// Whether nobody has started a tank on this install. True on a fresh install; a reader
    /// stopped at the launch or new-tank gate has usually raised creatures before, which is
    /// what decides whether the launch gate follows the tour (`tourCompanion`). Read from the
    /// counter the showcase's plan projects its budget from, which is nought on a reinstall
    /// until CloudKit has brought it back - the gap the tour's plan page shares.
    static func startsFirstTank() -> Bool {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        return lifetimeTanksStarted == 0
    }

    /// The daily goal the tour's answers set (`DailyWalkGoal.starterSteps`), which the showcase
    /// starts the plan from for a reader Health has no week for - the tour's plan page's rule, so
    /// the two cannot show that reader different plans. Read from the tour's answers, as the
    /// companion is; a reader the tour never asked how active their days are - a returning
    /// subscriber, or an install older than the question - gets 5,000.
    static func starterGoal() -> Int {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        return DailyWalkGoal.starterSteps(for: profile.activity)
    }

    /// A name read back from the tour's answers, made into one a creature is allowed to
    /// carry, or `nil` where that leaves nothing. The naming page only ever writes such a
    /// name; this is here because the answers are a file, and what a file holds is not
    /// the page's to promise.
    static func tourName(_ stored: String) -> String? {
        let name = Tank.sanitizedCompanionName(stored).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Purchase / restore failure as a case rather than resolved copy, so the view
    /// can localize it through the environment. A `String` assigned here would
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

    /// What the prices page's purchase button costs and when, for the plan picked. Each case
    /// carries the plan's price as StoreKit formatted it for the reader's storefront, and the
    /// view words it, so the sentence follows the environment's language.
    public enum RenewalTerms: Equatable, Sendable {
        /// "14 days free, then $44.99 a year".
        case yearlyTrial(String)
        /// "$44.99 a year, renews automatically": an Apple ID whose free trial is spent.
        case yearly(String)
        /// "$9.99 a month, renews automatically".
        case monthly(String)

        var text: Text {
            switch self {
            case let .yearlyTrial(price): Text("Paywall.Plans.Terms.Trial \(price)", bundle: .module)
            case let .yearly(price):      Text("Paywall.Plans.Terms.Yearly \(price)", bundle: .module)
            case let .monthly(price):     Text("Paywall.Plans.Terms.Monthly \(price)", bundle: .module)
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case entitlementResolved(Entitlement)
        /// Health answered the read of the reader's last week: the week, when it had enough
        /// in it to say something (`PaywallWeek`), and `nil` when it had not - no access, no
        /// steps, a failed read, or too few recorded days. Always sent, so the showcase knows
        /// the read is over and can draw the plan from the tour's answers instead.
        case weekRead(PaywallWeek?)
        case productsResponse(Result<[SubscriptionProductInfo], Error>)
        case retryProductsTapped
        case planSelected(SubscriptionPlan)
        case subscribeTapped
        /// The special offer's one button: Apple's sheet for the discounted yearly plan, with
        /// the picked card left as it was, so closing the offer returns to the prices as they
        /// stood.
        case specialOfferClaimTapped
        /// The special offer's close button, at its top trailing corner: back to the prices.
        case specialOfferCloseTapped
        /// The gift's "Open my gift": the gift gives way to the special offer.
        case giftOpenTapped
        /// The gift's close button, at its top trailing corner: back to the prices.
        case giftCloseTapped
        case restoreTapped
        /// "Have a code? Redeem it" under Continue on the guided flow's carousel, and "Redeem a
        /// code" in the small print under the prices page's button.
        case redeemCodeTapped
        /// Apple's offer-code sheet closed, whether or not a code went through. Sent by
        /// the view's bridge, the only thing that sees the sheet go.
        case redeemCodeDismissed
        /// The entitlement read back after that sheet closed. Premium means a code went
        /// through, and the paywall closes the way a purchase closes it.
        case redeemCodeResolved(Entitlement)
        case termsTapped
        case privacyTapped
        /// Guided flow only: the button that moves a page on - Continue on the
        /// carousel and the showcase, neither of which buys anything. The only way
        /// forward: there is no swipe.
        case nextTapped
        /// Guided flow only: the back arrow, in the navigation bar on the showcase when the
        /// carousel came before it, and on the prices, to the page before this one. Untracked,
        /// since the arrival reports itself through `stepAppeared` with its direction.
        case backTapped
        /// Guided flow only: a page came on screen, by its button or by the back
        /// arrow. Sent from the view's `onChange(of: step)` so both routes report,
        /// the way onboarding's step arrival does. Analytics only.
        case stepAppeared(GuidedStep)
        /// Guided flow only: the showcase reached a beat with a sound of its own - a stage-up,
        /// or a reaction the creature plays. Untracked: a sound is not a step of the funnel.
        case showcaseSoundCued(PaywallShowcaseSound)
        /// Guided flow only: a scene of the showcase started, by itself or on the reader's
        /// tap. Analytics only: where in the video readers leave.
        case showcaseSceneAppeared(PaywallShowcaseSceneArrival)
        /// The reminder page: a day was picked, two or three days before the trial ends.
        /// Picking the one already picked changes nothing.
        case reminderLeadSelected(TrialReminder.Lead)
        /// The reminder page's "Try 14 days for free". It reads the notification permission:
        /// allowed moves on to the prices, never asked puts up the system prompt, declined puts
        /// up `notificationsOffAlert`. It buys nothing.
        case reminderContinueTapped
        /// The notification permission as the reminder page's button found it.
        case reminderAuthorizationRead(NotificationAuthorization)
        /// The system prompt's answer: `nil` when it could not be shown at all. Moves on to the
        /// prices either way - a reader who says no has answered.
        case reminderPermissionAnswered(Bool?)
        case notificationsOffAlert(PresentationAction<NotificationsOffAlert>)
        /// A purchase that started the free trial has queued the reminder for the day picked,
        /// with notifications allowed or not. Sent before the purchase hands back
        /// (`delegate(.subscribed)`), since the presenter takes the sheet down on that, and the
        /// effects with it. Analytics only.
        case trialReminderQueued(authorized: Bool, lead: TrialReminder.Lead)
        /// The new-tank gate only: a tank on its carousel was tapped, or activated
        /// under VoiceOver, choosing its creature. Tapping another changes the
        /// choice; tapping the chosen one again changes nothing.
        case creatureChosen(Species)
        case purchaseComplete(Result<Entitlement, Error>)
        case restoreComplete(Result<Entitlement, Error>)
        case delegate(Delegate)
    }

    /// The notifications-off word's buttons.
    @CasePathable
    public enum NotificationsOffAlert: Equatable, Hashable, Sendable {
        /// Opens Pixfin's notification settings; the reader comes back to the reminder page.
        case openSettings
        /// Moves on to the prices without notifications.
        case notNow
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The presentation ended with the person premium - a purchase, a
        /// restore or a redeemed code - carrying what the presenter needs next.
        case subscribed(Outcome)
        case dismissed
    }

    /// What a presentation hands back when it ends with the person premium.
    ///
    /// A struct rather than associated values so a test can still assert the
    /// whole payload at once.
    public struct Outcome: Equatable, Sendable {
        /// The entitlement that ended it.
        public let entitlement: Entitlement
        /// The creature chosen before paying - on the tour's companion page, or on
        /// the new-tank gate's carousel - if one was. The presenter starts its tank,
        /// so the creature the person picked before paying is already swimming when
        /// the cover comes down.
        public let chosenSpecies: Species?
        /// The journey that creature's tank swam in on the carousel, so the tank
        /// the presenter starts is the one the person tapped rather than the
        /// creature moved into its theme's default scene. `nil` whenever
        /// `chosenSpecies` is, and the presenter falls back to that default when
        /// it cannot resolve this.
        public let chosenJourneyID: Journey.ID?
        /// The name the tour gave that creature on its naming page, which the tank
        /// the presenter starts carries. `nil` whenever `chosenSpecies` is, and for a
        /// creature chosen on the paywall itself: that tank starts under the pet name
        /// its species suggests.
        public let chosenName: String?
        /// Where the tour's reader said they want their companion to live, on its
        /// placement page. The presenter opens the widget how-to for it once the tank
        /// shows, which is what that page's "We'll show you how" promised. `nil` for
        /// every presentation the tour did not open.
        public let placements: Set<OnboardingProfile.Placement>?

        public init(
            entitlement: Entitlement,
            chosenSpecies: Species? = nil,
            chosenJourneyID: Journey.ID? = nil,
            chosenName: String? = nil,
            placements: Set<OnboardingProfile.Placement>? = nil
        ) {
            self.entitlement = entitlement
            self.chosenSpecies = chosenSpecies
            self.chosenJourneyID = chosenJourneyID
            self.chosenName = chosenName
            self.placements = placements
        }
    }

    @Dependency(\.subscriptionService) var subscriptionService
    @Dependency(\.healthKitService) var healthKitService
    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.soundEffectService) var soundEffectService
    @Dependency(\.openURL) var openURL
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    /// How long to wait before reading the entitlement a second time, when the read
    /// straight after the redemption sheet closed came back free. See
    /// `redeemCodeDismissed`.
    static let redemptionRecheckDelay: Duration = .seconds(1)

    /// Whether a purchase failure opens the special offer: a cancel the reader made at
    /// Apple's sheet, from either plan, every time - while the offer can be priced, and never
    /// over its own purchase, where it is already up.
    ///
    /// **Only a genuine cancel** (`SubscriptionError.cancelled`). A `.storeKitCancelled`
    /// means the sheet never opened, so there is no price the reader declined, and a
    /// discount offered to somebody never shown a price means nothing.
    ///
    /// Shared by the reducer and the analytics map so the two can never disagree about
    /// whether the offer went up.
    static func opensSpecialOffer(after error: Error, state: State) -> Bool {
        (error as? SubscriptionError) == .cancelled
            && !state.isPurchasingSpecialOffer
            && state.specialOffer != nil
    }

    /// The reminder for a free trial ending at `trialEnd`, on the day the reader picked.
    ///
    /// The time of day is the tour's walk time, read from its answers - 10:00 for a reader it
    /// never asked, or who said the time changes day to day. The name is the one the tank the
    /// purchase starts will carry (`Outcome.chosenName`), and nothing for a creature nobody
    /// named: that tank starts under the pet name its species suggests, which the reader never
    /// gave it, so the reminder speaks of "your companion" as the pages before the purchase did.
    static func trialReminder(
        endingAt trialEnd: Date,
        lead: TrialReminder.Lead,
        name: String?,
        now: Date,
        calendar: Calendar = .current
    ) -> TrialReminder? {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        return TrialReminder(
            trialEnd: trialEnd,
            lead: lead,
            walkTime: profile.walkTime,
            name: name,
            now: now,
            calendar: calendar
        )
    }

    /// "Notifications are off": the reminder page's word for a reader who declined notifications
    /// before. Friendly, and never in the way: Not now moves on to the prices.
    static var notificationsOffAlertState: AlertState<NotificationsOffAlert> {
        AlertState {
            TextState("Paywall.Reminder.NotificationsOff.Title", bundle: .module)
        } actions: {
            ButtonState(action: .openSettings) {
                TextState("Paywall.Reminder.NotificationsOff.OpenSettings", bundle: .module)
            }
            ButtonState(role: .cancel, action: .notNow) {
                TextState("Paywall.Reminder.NotificationsOff.NotNow", bundle: .module)
            }
        } message: {
            TextState("Paywall.Reminder.NotificationsOff.Message", bundle: .module)
        }
    }

    /// Pixfin's own notification settings: the page with the switch the reader turned off. A
    /// denial means the app has asked before, so the page exists.
    static var notificationSettingsURL: URL? {
        #if os(iOS)
        URL(string: UIApplication.openNotificationSettingsURLString)
        #else
        nil
        #endif
    }

    /// Whether a price fetch that returned `infos` left this presentation with nothing to draw:
    /// no prices at all, or - on an offer opened directly or through the Home Screen gift -
    /// not the two its card needs, the offer's
    /// and the monthly plan's it strikes through. Either way the retry is what is drawn, rather
    /// than a screen left empty until relaunch.
    static func pricesFailed(
        _ infos: [SubscriptionProductInfo],
        presentation: Presentation,
        entryPoint: PaywallEntryPoint? = nil
    ) -> Bool {
        guard !infos.isEmpty else { return true }
        guard presentation == .specialOffer || entryPoint == .homeScreenGift else { return false }
        let plans = Set(infos.map(\.plan))
        return !plans.contains(.yearlyDiscount) || !plans.contains(.monthly)
    }

    /// The reminder page's way on: the prices, the page after it.
    private static func leaveReminderPage(_ state: inout State, now: @autoclosure () -> Date) -> Effect<Action> {
        guard state.step == .reminder, let next = state.nextGuidedStep else { return .none }
        state.move(to: next, direction: .forward, now: now())
        return .none
    }

    /// The purchase of `plan` through Apple's sheet, reported back as `purchaseComplete`. The
    /// one effect every purchase on the paywall runs: the picked card's and the special
    /// offer's.
    private func purchase(_ plan: SubscriptionPlan) -> Effect<Action> {
        .run { [subscriptionService] send in
            await send(.purchaseComplete(Result {
                try await subscriptionService.purchase(plan: plan)
            }))
        }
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
                // The walking is projected onto the tank a purchase starts next, so
                // the days it promises are the ones that tank will actually ask for:
                // a first tank's budget for a new install, a later one for somebody
                // who has raised creatures before.
                @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
                let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: lifetimeTanksStarted + 1)
                let window = StepPace.window(endingBefore: now, calendar: .current)
                // The reader's own week first, then the localized prices and the entitlement. The week is the first thing the guided
                // flow draws, on its showcase, and Health answers it from the device in
                // moments, where the prices are a StoreKit round trip a page away. It
                // used to come last, behind the prices, when the prices were the first thing
                // on screen and the week only a line under their headline. One sequential
                // effect keeps the action order deterministic. None of them gates the
                // paywall from showing.
                //
                // Direct offers and the Home Screen gift need prices, without a Health read.
                let readsWeek = state.presentation != .specialOffer && state.entryPoint != .homeScreenGift
                return .run { [subscriptionService, healthKitService] send in
                    if readsWeek {
                        let days = try? await healthKitService.dailySteps(from: window.from, to: window.to)
                        await send(.weekRead(days.flatMap { PaywallWeek(dailyCounts: $0, stepsBudget: stepsBudget) }))
                    }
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

            case let .weekRead(week):
                state.hasReadWeek = true
                state.week = week
                return .none

            case .productsResponse(.success(let infos)):
                state.productInfos = Dictionary(
                    infos.map { ($0.plan, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                // An empty result is a soft failure (StoreKit returned nothing) —
                // surface retry rather than stranding the cards on skeletons.
                state.priceLoadState = Self.pricesFailed(
                    infos, presentation: state.presentation, entryPoint: state.entryPoint
                )
                    ? .failed
                    : .loaded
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
                guard !state.isLoading, !state.isRestoring else { return .none }
                // Only a plan the page draws can be picked: Lifetime is still a plan the
                // entitlement knows, and never one this sheet sells. The plan already
                // picked, tapped again, is not a second choice - the check is already on
                // it - so it changes nothing and the analytics map records nothing, on
                // the same guard, as the carousel's creature does.
                guard Self.offeredPlans.contains(plan), state.selectedPlan != plan else { return .none }
                state.selectedPlan = plan
                return .none

            case .subscribeTapped:
                guard !state.isLoading, !state.isRestoring else { return .none }
                state.isLoading = true
                state.errorMessage = nil
                state.restoreMessage = nil
                return purchase(state.selectedPlan)

            case .specialOfferClaimTapped:
                // Only while the offer is up: its button is the only way here, and a tap
                // racing the close must not buy anything.
                guard state.showsSpecialOffer, !state.isLoading, !state.isRestoring else { return .none }
                state.isLoading = true
                state.isPurchasingSpecialOffer = true
                state.errorMessage = nil
                state.restoreMessage = nil
                return purchase(.yearlyDiscount)

            case .giftOpenTapped:
                guard state.showsGift, !state.isLoading else { return .none }
                state.showsGift = false
                state.showsSpecialOffer = true
                return .none

            case .giftCloseTapped:
                guard state.showsGift, !state.isLoading else { return .none }
                if state.entryPoint == .homeScreenGift {
                    return .send(.delegate(.dismissed))
                }
                state.showsGift = false
                return .none

            case .specialOfferCloseTapped:
                // Not while its purchase is under way: Apple's sheet is over it then anyway.
                guard state.showsSpecialOffer, !state.isLoading else { return .none }
                // Opened on its own, from the resubscribe banner, there are no prices under the
                // offer to go back to: the close is the presentation's, and the presenter takes
                // it down. The offer stays drawn while it goes.
                if state.presentation == .specialOffer || state.entryPoint == .homeScreenGift {
                    state.errorMessage = nil
                    return .send(.delegate(.dismissed))
                }
                state.showsSpecialOffer = false
                state.offerLegalDocument = nil
                // A message on the offer was about the offer's own purchase or restore, and
                // goes with it.
                state.errorMessage = nil
                state.restoreMessage = nil
                return .none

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
                return .send(.delegate(.subscribed(state.outcome(entitlement))))

            case .termsTapped:
                state.pushLegalDocument(.terms)
                return .none

            case .privacyTapped:
                state.pushLegalDocument(.privacy)
                return .none

            case .nextTapped:
                // The reminder page moves on by its own button, which asks for notifications.
                guard state.presentation == .guided, state.step != .reminder,
                      let next = state.nextGuidedStep else { return .none }
                state.move(to: next, direction: .forward, now: now)
                return .none

            case .backTapped:
                guard state.presentation == .guided, let previous = state.previousGuidedStep else {
                    return .none
                }
                state.move(to: previous, direction: .back, now: now)
                return .none

            case let .reminderLeadSelected(lead):
                guard state.step == .reminder, state.reminderLead != lead else { return .none }
                state.reminderLead = lead
                return .none

            case .reminderContinueTapped:
                guard state.step == .reminder, !state.isCheckingNotifications else { return .none }
                state.isCheckingNotifications = true
                return .run { [notificationsService] send in
                    await send(.reminderAuthorizationRead(await notificationsService.authorizationStatus()))
                }

            case let .reminderAuthorizationRead(authorization):
                guard state.isCheckingNotifications else { return .none }
                switch authorization {
                case .authorized:
                    state.isCheckingNotifications = false
                    return Self.leaveReminderPage(&state, now: now)
                case .notDetermined:
                    return .run { [notificationsService] send in
                        let granted = try? await notificationsService.requestAuthorization()
                        await send(.reminderPermissionAnswered(granted))
                    }
                case .denied:
                    // iOS will not ask twice, so the way back to notifications is Settings.
                    state.isCheckingNotifications = false
                    state.notificationsOffAlert = Self.notificationsOffAlertState
                    return .none
                }

            case .reminderPermissionAnswered:
                guard state.isCheckingNotifications else { return .none }
                state.isCheckingNotifications = false
                // On to the prices whatever the answer. The reminder is still queued at the
                // purchase, and shows if notifications are on by the day it comes due.
                return Self.leaveReminderPage(&state, now: now)

            case .notificationsOffAlert(.presented(.openSettings)):
                // The reader comes back to this page, and its button reads the permission
                // again: allowed by then, it moves on.
                return .run { [openURL] _ in
                    guard let url = Self.notificationSettingsURL else { return }
                    await openURL(url)
                }

            case .notificationsOffAlert(.presented(.notNow)):
                return Self.leaveReminderPage(&state, now: now)

            case .notificationsOffAlert:
                return .none

            case .trialReminderQueued:
                return .none

            case .stepAppeared:
                return .none

            case .showcaseSceneAppeared:
                return .none

            case let .showcaseSoundCued(sound):
                let name = switch sound {
                case .stageUp: SoundEffectID.stageUp
                case let .reaction(reaction): reaction.soundEffectName
                case .notification: SoundEffectID.notificationAlert
                }
                return .run { [soundEffectService] _ in await soundEffectService.play(name) }

            case let .creatureChosen(species):
                // Only the new-tank gate draws the carousel. The creature already
                // chosen, tapped again, is not a second choice - the ring is already
                // on it - so it changes nothing and the analytics map records
                // nothing, on the same guard.
                guard state.showsCarousel, state.chosenSpecies?.id != species.id else {
                    return .none
                }
                state.chosenSpecies = species
                state.chosenJourneyID = CreatureCarouselRoster.journeyID(of: species.id)
                // A name the tour gave one creature is not carried to another.
                state.chosenName = nil
                return .none

            case .purchaseComplete(.success(let entitlement)):
                guard state.isLoading else { return .none }
                // Read before the flag below goes: it is what says which plan was bought.
                let plan = state.purchasePlan
                state.isLoading = false
                state.isPurchasingSpecialOffer = false
                state.entitlement = entitlement
                guard entitlement.isPremium else { return .none }
                let outcome = state.outcome(entitlement)
                // Only the yearly plan's own free trial, which the reminder page asked about,
                // and only for a reader who picked a day. In this order, so the clock is only
                // read for a purchase that started one.
                guard
                    plan == .yearly,
                    case let .trialActive(until) = entitlement.status,
                    let lead = state.reminderLead,
                    let reminder = Self.trialReminder(
                        endingAt: until,
                        lead: lead,
                        name: outcome.chosenName,
                        now: now
                    )
                else {
                    return .send(.delegate(.subscribed(outcome)))
                }
                // Queued now, and **before** the purchase hands back, not beside it. The
                // presenter takes the sheet down on `.subscribed`, and a presentation's effects
                // go with it, so a reminder queued in parallel could be cancelled half-way and
                // never reported. What it costs is the moment the permission read and the
                // request take; the sheet is already showing the purchase done.
                //
                // Queued whatever the permission, as the walk reminders are: iOS shows it if
                // notifications are on by the time it comes due. `authorized` says whether they
                // were when it was queued. A request that throws reports nothing and holds
                // nothing up - the reader has paid, and there is nothing they could do about it
                // here.
                return .run { [notificationsService] send in
                    let authorized = await notificationsService.authorizationStatus() == .authorized
                    do {
                        try await notificationsService.scheduleTrialReminder(
                            at: reminder.fireDate,
                            title: reminder.title,
                            body: reminder.body
                        )
                        await send(.trialReminderQueued(authorized: authorized, lead: lead))
                    } catch {}
                    await send(.delegate(.subscribed(outcome)))
                }

            case .purchaseComplete(.failure(let error)):
                guard state.isLoading else { return .none }
                // Decided on the state the cancel found, before the flags below change: a
                // cancel over the offer's own purchase must not open it again.
                let opensSpecialOffer = Self.opensSpecialOffer(after: error, state: state)
                state.isLoading = false
                state.isPurchasingSpecialOffer = false
                // A deferred purchase (Ask to Buy / SCA) isn't a failure and
                // isn't actionable on the paywall — the request is in flight
                // and resolves later through the service's `Transaction.updates`
                // listener (which publishes premium app-wide on approval).
                // Approval is asynchronous (a parent may approve minutes or
                // days later), so ask to close rather than stranding the user on
                // a sheet with nothing left to do; the system Ask-to-Buy sheet
                // already confirmed the request was sent.
                //
                // This is the only sender of `.dismissed` left, now that the ✕ is
                // gone - and **the hard gate deliberately refuses it** (see
                // `TankFeature`): a pending purchase has granted nothing, so the
                // cover stays up until the approval actually lands. The ask is
                // kept rather than made conditional because it is this sheet's
                // honest report of its own state; whether that closes anything is
                // the presenter's call, and a softer presentation may yet want it.
                if (error as? SubscriptionError) == .pending {
                    return .send(.delegate(.dismissed))
                }
                // A cancel at Apple's sheet opens the gift, every time, from either plan,
                // and the gift opens the special offer: the yearly plan at its discounted
                // price over the whole paywall. It replaced an offer of the monthly plan,
                // made once, in the timeline's place.
                //
                // `opensSpecialOffer` keys off `.cancelled` specifically, so a
                // `.storeKitCancelled` falls straight through to the message below - and
                // must. That case means the sheet never opened, so there is no price the
                // buyer declined. A cancel over the offer's own purchase falls through
                // too, to the plain message on the offer, which is already up.
                if opensSpecialOffer {
                    state.showsGift = true
                    state.errorMessage = nil
                    return .none
                }
                state.errorMessage = Self.errorMessage(for: error, isRestore: false)
                return .none

            case .restoreComplete(.success(let entitlement)):
                state.isRestoring = false
                state.entitlement = entitlement
                if entitlement.isPremium {
                    return .send(.delegate(.subscribed(state.outcome(entitlement))))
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
        .ifLet(\.$notificationsOffAlert, action: \.notificationsOffAlert)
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
            switch action {
            // `$screen` alone carried no properties, so paywall traffic was a
            // bare count with nothing to segment. This is the impression event:
            // which surface presented it and in which shape, which tank the
            // person was on.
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
                if state.showsGift {
                    return [
                        .screen(.paywallGift),
                        .track(.init(id: .paywallViewed, properties: funnel)),
                        .track(.init(id: .paywallGiftShown, properties: funnel)),
                    ]
                }
                return [
                    // The special offer alone is a screen of its own, and named as the offer is
                    // when it goes up over the prices.
                    .screen(state.presentation == .specialOffer ? .paywallSpecialOffer : .paywall),
                    .track(.init(id: .paywallViewed, properties: funnel)),
                ]

            // These two were the only events on this screen carrying no
            // attribution, which made the one failure mode that can empty the
            // paywall the one thing not splittable by the surface that opened it.
            // A price fetch does not *depend* on the entry point, so the split is
            // not looking for a cause - it is what makes the loss comparable to
            // the funnel it interrupts: a surface's conversion rate is only
            // readable against how often its impressions arrived with no prices at
            // all, and that is a per-surface ratio.
            case let .productsResponse(.success(infos)):
                var properties = funnel
                properties[.productCount] = .int(Set(infos.map(\.plan)).count)
                if Self.pricesFailed(infos, presentation: state.presentation, entryPoint: state.entryPoint) {
                    properties[.failureReason] = .string(infos.isEmpty ? "no_products" : "missing_required_products")
                    return [.track(.init(id: .paywallPricesLoadFailed, properties: properties))]
                }
                return [.track(.init(id: .paywallPricesLoaded, properties: properties))]

            case let .productsResponse(.failure(error)):
                var properties = funnel
                properties[.failureReason] = .string("request_failed")
                properties[.errorCode] = .string(SubscriptionError.analyticsCode(for: error))
                properties[.errorDomain] = .string((error as NSError).domain)
                properties[.errorNumber] = .int((error as NSError).code)
                return [.track(.init(id: .paywallPricesLoadFailed, properties: properties))]

            case .retryProductsTapped:
                // Guarded on the pre-base state so a no-op retry (the control
                // isn't shown unless prices failed) isn't tracked.
                guard state.priceLoadState == .failed else { return [] }
                return [.track(.init(id: .paywallPricesRetryTapped, properties: funnel))]

            // Entry point here too: it sits between the impression and the
            // subscribe tap, which both carry it, so without it the funnel has
            // a hole exactly where "which surface makes people reach for
            // Monthly rather than Yearly" would be answered. Guarded like the
            // reducer, so a plan the page does not sell is never reported picked, and
            // a tap on the card already picked is not reported again: it inflated the
            // per-plan counts with taps that changed nothing.
            case let .planSelected(plan):
                guard !state.isLoading, !state.isRestoring else { return [] }
                guard Self.offeredPlans.contains(plan), state.selectedPlan != plan else { return [] }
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

            // The claim on the special offer is the funnel's subscribe tap, for the plan it
            // buys: the offer's conversion is its taps and purchases against the times it
            // went up (`paywall_special_offer_shown`). Guarded like the reducer.
            case .specialOfferClaimTapped:
                guard state.showsSpecialOffer, !state.isLoading, !state.isRestoring else { return [] }
                return [.track(.init(
                    id: .paywallSubscribeTapped,
                    properties: attributed([.plan: .string(SubscriptionPlan.yearlyDiscount.rawValue)])
                ))]

            // The gift is what a cancel puts up; opening it is the offer's impression, as the
            // cancel itself was before the gift stood in front of the offer. `plan` is the
            // plan cancelled from, which the picked card still is.
            case .giftOpenTapped:
                guard state.showsGift, !state.isLoading else { return [] }
                return [
                    .track(.init(id: .paywallGiftOpened, properties: funnel)),
                    .screen(.paywallSpecialOffer),
                    .track(.init(
                        id: .paywallSpecialOfferShown,
                        properties: attributed([.plan: .string(state.selectedPlan.rawValue)])
                    )),
                ]

            case .giftCloseTapped:
                guard state.showsGift, !state.isLoading else { return [] }
                if state.entryPoint == .homeScreenGift {
                    return [.track(.init(id: .paywallGiftClosed, properties: funnel))]
                }
                return [
                    .track(.init(id: .paywallGiftClosed, properties: funnel)),
                    .screen(.paywall),
                ]

            // The way out of the offer, and the screen it reveals: the close is the outcome a
            // shown offer is weighed against beside its purchase, and the prices are on screen
            // again after it, which `$screen` has to say before anything else is reported.
            case .specialOfferCloseTapped:
                guard state.showsSpecialOffer, !state.isLoading else { return [] }
                // Opened on its own there are no prices to reveal: the screen it closes onto is
                // the presenter's to announce.
                guard state.presentation != .specialOffer, state.entryPoint != .homeScreenGift else {
                    return [.track(.init(id: .paywallSpecialOfferClosed, properties: funnel))]
                }
                return [
                    .track(.init(id: .paywallSpecialOfferClosed, properties: funnel)),
                    .screen(.paywall),
                ]

            // `is_premium` used to ride here and has been dropped. It was read off
            // the entitlement this very success had just produced, so on every
            // real purchase it was `true` - a property that is constant in
            // practice segments nothing, and this one was worse than inert,
            // because `is_premium` means something else entirely on `tank_viewed`
            // (the standing tier of whoever is looking). Property names are global;
            // one that means two things is how a breakdown gets read wrong.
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
            //
            // `plan` is the plan the purchase was for (`State.purchasePlan`): the picked
            // card's, or the special offer's discounted yearly plan.
            case .purchaseComplete(.success):
                guard state.isLoading else { return [] }
                var properties = attributed([.plan: .string(state.purchasePlan.rawValue)])
                // Revenue rides along only when the price fetch landed. Purchase
                // works independently of that fetch (it re-reads the product), so
                // this really can be missing — and an absent property is far
                // better than a 0, which would silently drag every average down.
                if let info = state.productInfos[state.purchasePlan] {
                    properties[.revenue] = .decimal(info.price)
                    properties[.currency] = .string(info.currencyCode)
                }
                return [.track(.init(id: .paywallPurchaseSucceeded, properties: properties))]

            case let .purchaseComplete(.failure(error)):
                guard state.isLoading else { return [] }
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
                // and a dismissal that both named the same entry point.
                var properties = attributed([.plan: .string(state.purchasePlan.rawValue)])
                // `error_code` rides only the genuine failure, exactly as it does on the
                // restore branch below and for the same reason: on a cancel or a deferral it
                // could only repeat what the event id already says. Without it a purchase
                // failure was a bare count, while the restore path two branches down had
                // carried the code all along.
                if id == .paywallPurchaseFailed {
                    properties[.errorCode] = .string(SubscriptionError.analyticsCode(for: error))
                }
                var commands: [AnalyticsCommand] = [.track(.init(id: id, properties: properties))]
                // The impression of the gift, beside the cancel that earned it rather than
                // instead of it: the cancel is the funnel step, the gift is what this
                // presentation did about it. The screen first, since the gift is what is on
                // screen from here, and the cancel before it, since that happened on the
                // prices. Pre-base state, so the same predicate the reducer is about to apply;
                // `plan` is the plan cancelled from. The offer's own impression waits for
                // "Open my gift".
                if Self.opensSpecialOffer(after: error, state: state) {
                    commands.append(.screen(.paywallGift))
                    commands.append(.track(.init(
                        id: .paywallGiftShown,
                        properties: attributed([.plan: .string(state.purchasePlan.rawValue)])
                    )))
                }
                return commands

            // How far into the guided flow a presentation got. `paywall_viewed` already
            // covers the opening page, so this fires for the arrivals after it; a page's
            // button and the back arrow land here the same way, through the view's step
            // change. `direction` is the move that brought the page on, pre-base, since
            // arriving changes nothing: an arrival by the back arrow is a return to a page
            // already counted, so a drop-off curve reads the forward ones.
            case let .stepAppeared(step):
                return [.track(.init(
                    id: .paywallStepViewed,
                    properties: attributed([
                        .step:      .string(step.rawValue),
                        .direction: .string(state.moveDirection.rawValue),
                    ])
                ))]

            // The showcase's drop-off curve, a scene at a time, with the funnel every paywall
            // step carries. Nothing the scene said: its numbers are the reader's walking.
            case let .showcaseSceneAppeared(arrival):
                return [.track(.init(
                    id: .paywallShowcaseSceneViewed,
                    properties: attributed([
                        .scene:     .string(arrival.scene),
                        .position:  .int(arrival.position),
                        .direction: .string(arrival.direction.rawValue),
                        .trigger:   .string(arrival.trigger.rawValue),
                    ])
                ))]

            // The reminder page. `days_before` is the day picked - never the date it falls on,
            // which with the reader's walk time would say when they walk. Every pick, changes of
            // mind included; re-picking the day already picked records nothing, as in the
            // reducer.
            case let .reminderLeadSelected(lead):
                guard state.step == .reminder, state.reminderLead != lead else { return [] }
                return [.track(.init(
                    id: .paywallReminderDayChosen,
                    properties: attributed([.daysBefore: .int(lead.rawValue)])
                ))]

            // Every tap that does something, with the day picked: the preselected two days unless
            // the reader changed it.
            case .reminderContinueTapped:
                guard state.step == .reminder, !state.isCheckingNotifications else { return [] }
                var properties: [AnalyticsParameterId: AnalyticsValue] = [:]
                if let lead = state.reminderLead {
                    properties[.daysBefore] = .int(lead.rawValue)
                }
                return [.track(.init(id: .paywallReminderContinueTapped, properties: attributed(properties)))]

            // The friendly word for a reader who declined before, each time it goes up.
            case .reminderAuthorizationRead(.denied):
                guard state.isCheckingNotifications else { return [] }
                return [.track(.init(id: .paywallNotificationsOffShown, properties: funnel))]

            // The system prompt's answer: how many readers the page brings to allow
            // notifications. `nil`, a prompt that could not be shown, reads as not granted.
            case let .reminderPermissionAnswered(granted):
                guard state.isCheckingNotifications else { return [] }
                return [.track(.init(
                    id: .paywallNotificationsAuthResolved,
                    properties: attributed([.granted: .bool(granted ?? false)])
                ))]

            case .notificationsOffAlert(.presented(.openSettings)):
                return [.track(.init(id: .paywallNotificationsOpenSettingsTapped, properties: funnel))]

            // The reminder a free trial's purchase queued, and whether it will show. It carries
            // the funnel like the purchase beside it. Never the time it is due or the name it
            // says: one is the reader's walk time, which never leaves the device, and the other
            // their own text.
            case let .trialReminderQueued(authorized, lead):
                return [.track(.init(
                    id: .trialReminderQueued,
                    properties: attributed([
                        .authorized: .bool(authorized),
                        .daysBefore: .int(lead.rawValue),
                    ])
                ))]

            // Every choice, changes of mind included - a reader who tries three tanks
            // before settling reports three, and the last one before a purchase is
            // the one the purchase carries. The pre-base funnel still names the
            // previous choice, if there was one; the event's own id wins that
            // collision, since it is the choice this event is about. `position` is
            // the creature's place in the loop, so a pick can be read against how
            // soon that tank drifts past. Guarded like the reducer, so re-tapping the
            // chosen tank records nothing.
            case let .creatureChosen(species):
                guard state.showsCarousel, state.chosenSpecies?.id != species.id else {
                    return []
                }
                var properties: [AnalyticsParameterId: AnalyticsValue] = [.chosenSpeciesId: .string(species.id)]
                if let position = CreatureCarouselRoster.position(of: species.id) {
                    properties[.position] = .int(position)
                }
                return [.track(.init(id: .paywallCreatureChosen, properties: attributed(properties)))]

            // Restoring carries the entry point too, which completes the rule at the top of
            // this map rather than extending it. It is not a step in the purchase funnel, but
            // it IS the other way a session on this sheet resolves, and `restore_succeeded`
            // leaves the user premium exactly as a purchase does - so without it a returning
            // subscriber reads, per surface, as an impression followed by a dismissal, which
            // is indistinguishable from an abandonment.
            //
            // This family is the paywall's alone; onboarding and Settings no longer offer
            // Restore. The entry point separates paywall presentations from each other.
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
            // both. `step` says which of the guided flow's links was used - the carousel's or
            // the one in the prices page's small print (rows from before 2026-11-02 also carry
            // the walk page's) - and is absent on the standard sheet, which has no pages.
            // Guarded like the reducer, so a tap that changes nothing is not counted.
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

            // Never reported, and spelled out so nobody adds it by accident: the week
            // is a HealthKit-derived measurement of the user's walking, and one must
            // not reach a third party - not as a number, not bucketed into which
            // variant the showcase drew, and not as whether there was a week at all.
            case .weekRead:
                return []

            case .termsTapped:
                return [.track(.init(id: .paywallTermsTapped))]

            case .privacyTapped:
                return [.track(.init(id: .paywallPrivacyTapped))]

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
    /// Exposed rather than kept to a case in this reducer because this feature cannot see
    /// any way it is closed any more. It went public when the ✕ was the only thing here
    /// that reported a dismissal and a swipe-down - which arrives as
    /// `PresentationAction.dismiss`, handled by `ifLet` on the **parent** - went
    /// unrecorded: a device log showed six `paywall_viewed` against four
    /// `paywall_dismissed`, the two gaps landing exactly where a swipe restored the screen
    /// underneath. Now that the ✕ is gone and the gate is a full-screen cover, the parent
    /// is the *only* caller, and a hard gate should never reach it at all - it is kept as
    /// the backstop for a future presentation that does let one close, because an
    /// impression with no outcome is the worst thing this funnel can record.
    ///
    /// The payload lives here rather than being rebuilt at each presentation site, so no
    /// two routes can disagree about what they report. Presenters read it from their own
    /// pre-base state, where the sheet is still present.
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
    // Observed once here and passed down to the guided flow's pages, which own
    // every animated control on the sheet. The
    // accessibilityReduceMotion environment value is read-only, so passing it as a
    // value (rather than having the child read the environment) is what lets snapshot
    // tests inject it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<PaywallFeature>) {
        self.store = store
    }

    public var body: some View {
        if store.presentation == .specialOffer {
            // Opened from the tank's resubscribe banner: the offer alone, with nothing under it.
            PaywallSpecialOfferScreen(store: store, reduceMotion: reduceMotion)
                .onLoad { store.send(.onLoad) }
        } else {
            gatedBody
        }
    }

    private var gatedBody: some View {
        let insets = Self.windowSafeArea
        let overlayTransition: AnyTransition = reduceMotion ? .opacity : .move(edge: .bottom)
        let animatedOverlayTransition = overlayTransition.animation(.smooth(duration: PaywallSpecialOfferScreen.moveDuration))
        return ZStack {
            pages(insets: insets)
                // Covered while the gift or the offer is up, so VoiceOver stays on it.
                .accessibilityHidden(store.showsSpecialOffer || store.showsGift)

            // **The gift, in front of the offer**: what a cancel puts up first, the same way the
            // offer goes up. "Open my gift" swaps it for the offer, which rises over it.
            if store.showsGift {
                PaywallGiftScreen(store: store, reduceMotion: reduceMotion)
                    // Move the whole screen together, including its scroll layout.
                    .geometryGroup()
                    .transition(animatedOverlayTransition)
                    .zIndex(1)
            }

            // **The special offer, over everything the paywall draws**, its navigation bar
            // included: in the cover rather than presented from it, so it goes up the moment a
            // cancel lands, while Apple's sheet may still be going down. It rises from the
            // bottom as a modal screen does, and fades under Reduce Motion.
            if store.showsSpecialOffer {
                PaywallSpecialOfferScreen(store: store, reduceMotion: reduceMotion)
                    .geometryGroup()
                    .transition(animatedOverlayTransition)
                    .zIndex(2)
            }
        }
        // On iPad the sheet presents as a centered card; size it to a full page
        // so the prices aren't cramped. No effect on the iPhone bottom sheet,
        // which sizes via detents. Applied here (once) so all paywall entry points
        // inherit it.
        .presentationSizing(.page)
        // Keep redemption handling available, though its links are hidden while no codes
        // are being offered.
        .offerCodeRedemptionSheet(isRequested: store.isPresentingRedeemCode) {
            store.send(.redeemCodeDismissed)
        }
        .onLoad { store.send(.onLoad) }
    }

    /// The paywall's pages, on its own navigation stack.
    private func pages(insets: (top: CGFloat, bottom: CGFloat)) -> some View {
        NavigationStack {
            // Both presentations draw their pages here: the guided flow's carousel, showcase
            // and prices, and the standard sheet's prices alone (`State.guidedSteps`).
            PaywallGuidedContent(
                store: store,
                reduceMotion: reduceMotion,
                statusBarHeight: insets.top,
                homeIndicatorHeight: insets.bottom
            )
                // Its bar holds the back arrow over the water or photograph.
                .sceneOverlayNavigationBarStyle()
                .background(PaywallBackdrop())
                // Open Water is bright in Light mode: text over the scene flips to dark,
                // while the primary buttons set white labels over their own deep-blue fill.
                .sceneOverlayBackdrop(brightInLightMode: true)
                // **No close button, and that is the whole of the "hard" in hard
                // paywall.** A full-screen cover has no dismissal gesture either, so
                // with the ✕ gone there is nothing on this screen that takes the gate
                // down but a purchase.
                //
                // It was drawn and *inert* for one release - the reducer ignored its
                // delegate - which is worse than either state it sits between: a
                // control that visibly does nothing reads as a bug, and a gate that
                // looks closable invites the tap that proves it isn't. The nav bar is
                // kept rather than hidden, holding the back arrow: toolbar visibility set on
                // a stack's root can carry down to what is pushed from it, and the Terms /
                // Privacy screens the footer pushes need the system back chevron to be
                // escapable at all.
                .overlay {
                    if store.isLoading || store.isRestoring {
                        ProgressView()
                            .controlSize(.large)
                            .padding(24)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                // Footer Terms / Privacy push the shared legal screen onto the
                // paywall's own stack - an in-app WebView loading the unlisted
                // rjlabs.app/pixfin pages.
                .navigationDestination(item: $store.legalDocument) { document in
                    LegalDocumentView(document: document)
                }
        }
    }

    /// The safe-area insets of the window the paywall covers. **Its top is the status bar's
    /// height** - 62 pt on an iPhone Pro Max, 50 on a 12 mini, 20 on an SE, 24 on an iPad - where
    /// the prices page's headline never starts above. **Its bottom is the home indicator's strip** -
    /// 34 pt on an iPhone with Face ID, none on an SE, 20 on an iPad - which the prices page's
    /// purchase button stands clear of, as Brainrot's does.
    ///
    /// **Read off the window, because no geometry inside the paywall can say where either is.**
    /// Inside the navigation stack the safe area counts the navigation bar in with the status
    /// bar, and the guided flow's reader, which ignores the safe area to measure the whole
    /// screen, reads both as nothing: the prices page is laid out from the screen's top edge to
    /// its bottom one. An earlier cut reached a fixed 44 pt up past the page's top, reckoning that
    /// the page started under the bar, which on a Pro Max ran the wall under the status bar and
    /// gave it the height for a fourth row.
    ///
    /// A plain read rather than an observed one: the paywall is a full-screen cover, an iPhone
    /// stays in portrait, and an iPad's insets are the same either way up.
    @MainActor
    static var windowSafeArea: (top: CGFloat, bottom: CGFloat) {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        // The scene in front, and any scene during a launch in the background, which builds the
        // views as well.
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
        return (window?.safeAreaInsets.top ?? 0, window?.safeAreaInsets.bottom ?? 0)
        #else
        return (0, 0)
        #endif
    }
}

/// The pages of the sheet: on the guided flow, sell the creature on the new-tank gate, show the
/// reader's walk against their plan, then show the prices - Brainrot's two pages, with the
/// carousel ahead of them on that one gate (`State.guidedSteps`). The standard sheet draws the
/// prices page alone. Marked `internal` so the snapshot suite can render it.
///
/// **One page at a time, moved only by its own button.** It was a paged `TabView` with dots under
/// every page and a swipe between them, and the swipe and the dots went together: a reader moves
/// on by the button that says what the next page is for, as they did through the whole tour
/// before it, and the page ends where its button is instead of above a row of dots it had to
/// leave room for. A page arrives with a horizontal push, a cross-fade under Reduce Motion
/// (`PaywallPushTransition`). Every page but the first carries a back arrow in the navigation
/// bar; Restore sits in the prices page's footer. VoiceOver's
/// focus moves to each page's title as it arrives.
struct PaywallGuidedContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool
    /// How tall the status bar is (`PaywallView.windowSafeArea`): the prices page's headline
    /// never starts above where it ends. The snapshot suites pass their device's top safe-area inset in its place.
    let statusBarHeight: CGFloat
    /// How tall the home indicator's strip is (`PaywallView.windowSafeArea`): the prices page's
    /// purchase button stands clear of it. The snapshot suites pass their device's bottom
    /// safe-area inset in its place.
    let homeIndicatorHeight: CGFloat
    @AccessibilityFocusState private var focusedStep: PaywallFeature.GuidedStep?

    /// How long a move between pages takes: the push, or the cross-fade under Reduce Motion. The
    /// tour's own, so the paywall moves as the pages before it did.
    static let moveDuration: Double = 0.35

    var body: some View {
        // Use the full vertical span for the carousel and the pages' explicit status
        // bar and home indicator padding. Keep the horizontal safe area, including
        // the folded iPhone Duo's column for the system controls.
        GeometryReader { proxy in
            // The page in front, and only that one: keyed by its step, so a move replaces the
            // page rather than updating it in place, and that replacement is what the push
            // animates.
            ZStack {
                page(
                    store.step,
                    screenHeight: proxy.size.height,
                    screenTop: -proxy.safeAreaInsets.top,
                    statusBarBottom: statusBarBottom(in: proxy),
                    homeIndicatorOverlap: homeIndicatorOverlap(in: proxy)
                )
                    .id(store.step)
                    .transition(PaywallPushTransition(
                        store: store,
                        width: proxy.size.width,
                        reduceMotion: reduceMotion
                    ))

            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, proxy.safeAreaInsets.top)
            .padding(.bottom, proxy.safeAreaInsets.bottom)
        }
        .ignoresSafeArea(.container, edges: .vertical)
        // Every move animates: the page pushes, or fades, and the back arrow comes and goes.
        .animation(.smooth(duration: Self.moveDuration), value: store.step)
        // A container of its own, so the root id stays on it: an identifier on a plain stack
        // would be handed down to every element inside and replace their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.guided)
        .toolbar {
            // **In the navigation bar, which the flow keeps and leaves empty** (see `PaywallView`),
            // so the arrow costs the pages no room and sits where a back button is looked for:
            // where the system's own sits on the Terms and Privacy screens pushed from the
            // prices. It stays put while the pages move under it. **Only where there is a page
            // behind** (`State.previousGuidedStep`): never on the first page, where the gate has
            // no way out but a purchase, a restore or a redeemed code.
            //
            // A plain button, which the bar puts in its own glass.
            if store.previousGuidedStep != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.send(.backTapped)
                    } label: {
                        Label {
                            Text("Paywall.Guided.Back", bundle: .module)
                        } icon: {
                            Image(systemName: "chevron.left")
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.Paywall.back)
                }
            }
        }
        // **The bar is kept visible explicitly, because SwiftUI will not show it again on its
        // own.** When a pushed screen pops back to a root with nothing in its bar, SwiftUI hides
        // the bar, and an item added after that goes into a bar that stays hidden. The showcase
        // is that root on the onboarding and launch gates, where it is the first page and has no
        // back arrow: after a trip to Terms or Privacy from its small print, the prices page's
        // toolbar items were neither drawn nor tappable. Visible is what the bar already is
        // before the first push, and the pages ignore the container's safe area, so nothing
        // on them moves.
        .toolbarVisibility(.visible, for: .navigationBar)
        .onChange(of: store.step) { _, newStep in
            // Move VoiceOver focus to the newly shown page's title on page change.
            focusedStep = newStep
        }
        // A second `onChange` rather than a line in the one above, as in onboarding: that one
        // is an accessibility side effect, this one is the funnel's step-arrival signal, and
        // they should be readable apart.
        .onChange(of: store.step) { _, newStep in
            store.send(.stepAppeared(newStep))
        }
    }

    /// Where the status bar ends, measured down from the top of the page in front: its height,
    /// less what the page was padded in by. The reader's own top is the screen's, since it
    /// ignores the safe area, so whatever that padding comes to, the page learns where the bar
    /// ends relative to itself.
    private func statusBarBottom(in proxy: GeometryProxy) -> CGFloat {
        statusBarHeight - proxy.safeAreaInsets.top
    }

    /// How much of the home indicator's strip the page in front runs over at its bottom: the
    /// strip's height, less what the page was padded in by. Nothing where the padding already
    /// keeps the page clear of it.
    private func homeIndicatorOverlap(in proxy: GeometryProxy) -> CGFloat {
        max(0, homeIndicatorHeight - proxy.safeAreaInsets.bottom)
    }

    @ViewBuilder
    private func page(
        _ step: PaywallFeature.GuidedStep,
        screenHeight: CGFloat,
        screenTop: CGFloat,
        statusBarBottom: CGFloat,
        homeIndicatorOverlap: CGFloat
    ) -> some View {
        switch step {
        case .value:
            PaywallGuidedValuePage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                screenHeight: screenHeight
            )
        case .showcase:
            PaywallShowcasePage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                statusBarBottom: statusBarBottom,
                homeIndicatorOverlap: homeIndicatorOverlap
            )
        case .reminder:
            PaywallReminderPage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                statusBarBottom: statusBarBottom,
                homeIndicatorOverlap: homeIndicatorOverlap
            )
        case .plans:
            PaywallPlansPage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                screenTop: screenTop,
                statusBarBottom: statusBarBottom,
                homeIndicatorOverlap: homeIndicatorOverlap
            )
        }
    }
}

/// The move from one page to the next: a horizontal push, and a cross-fade under Reduce Motion.
/// The tour's own (`OnboardingPushTransition`).
///
/// **A full-width push, both pages moving together**, so the one arriving never overlaps the one
/// leaving: both are transparent over the same backdrop, and any overlap would lay one page's
/// text over the other's.
///
/// **It reads the move's direction off the store, when a page leaves as well as when one
/// arrives.** SwiftUI takes a leaving page off with the transition it was last drawn with, and a
/// page is last drawn before the move that removes it - so a page that came in going forward
/// would leave going forward too, even when the back arrow removed it. The store is a reference,
/// so the transition a page was last drawn with still reads the move under way.
struct PaywallPushTransition: Transition {

    let store: StoreOf<PaywallFeature>
    /// How far a page travels: the width of the paywall, so it leaves the screen entirely.
    let width: CGFloat
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(x: reduceMotion ? 0 : offset(for: phase))
            .opacity(reduceMotion && !phase.isIdentity ? 0 : 1)
    }

    private func offset(for phase: TransitionPhase) -> CGFloat {
        // Forward, the next page waits on the right and the one leaving goes left; back, the
        // other way round.
        let ahead = store.moveDirection == .forward ? width : -width
        switch phase {
        case .willAppear: return ahead
        case .identity: return 0
        case .didDisappear: return -ahead
        }
    }
}

/// A link to the Terms or the Privacy Policy, pushing the shared `LegalDocumentView` on the
/// stack in front (`State.pushLegalDocument`). Its colour and underline treatment are the
/// caller's, so each footer can keep the links distinct from its own background.
struct PaywallLegalLink: View {

    let store: StoreOf<PaywallFeature>
    let document: LegalDocument
    let accessibilityIdentifier: String
    var underlined: Bool = false

    var body: some View {
        Button {
            store.send(document == .terms ? .termsTapped : .privacyTapped)
        } label: {
            Text(document == .terms ? "Paywall.Footer.Terms" : "Paywall.Footer.Privacy", bundle: .module)
                .underline(underlined)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// The paywall's small print: underlined, full-contrast Terms, Privacy and Restore links,
/// on one line where they fit and two where they do not. **Under the prices page's purchase
/// button**, below what the tap costs, where App Store Guideline 3.1.2 and California's
/// automatic renewal law want the links, and under the special offer's (2026-11-05). The walk
/// page carried it until 2026-11-02.
struct PaywallSmallPrint: View {

    let store: StoreOf<PaywallFeature>
    /// The links' ids: the prices page's by default; the special offer passes its own, since it
    /// is drawn over the prices page and both are in the tree while it rises.
    var termsIdentifier: String = AccessibilityID.Paywall.terms
    var privacyIdentifier: String = AccessibilityID.Paywall.privacy
    var restoreIdentifier: String = AccessibilityID.Paywall.restore

    /// The page's scale where it is drawn larger (`paywallPageScale`): the standard sheet's
    /// prices on an iPad. The showcase's pinned bar is outside its page's scale, and keeps its
    /// phone size.
    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8 * pageScale) {
                termsLink
                separator
                privacyLink
                separator
                restoreLink
            }
            VStack(spacing: 6 * pageScale) {
                HStack(spacing: 8 * pageScale) {
                    termsLink
                    separator
                    privacyLink
                }
                restoreLink
            }
        }
        .paywallFont(.footnote, weight: .medium)
        .sceneOverlayForegroundStyle()
        .lineLimit(1)
    }

    /// The catalog's, so each language gets its own mark: Japanese writes its own middle dot.
    private var separator: some View {
        Text("Paywall.Footer.Separator", bundle: .module)
            .accessibilityHidden(true)
    }

    private var termsLink: some View {
        PaywallLegalLink(store: store, document: .terms, accessibilityIdentifier: termsIdentifier, underlined: true)
    }

    private var privacyLink: some View {
        PaywallLegalLink(store: store, document: .privacy, accessibilityIdentifier: privacyIdentifier, underlined: true)
    }

    private var restoreLink: some View {
        Button {
            store.send(.restoreTapped)
        } label: {
            Text("Paywall.Plans.Restore", bundle: .module)
                .underline()
        }
        .buttonStyle(.plain)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(restoreIdentifier)
    }
}

/// Page one: the roster is the pitch. Every creature in the catalog drifting past
/// in its own tank (`CreatureCarouselView`), the line "Who will you walk with?"
/// pointing at them, and a short second line saying they can be chosen.
///
/// **The new-tank gate's page, and only its** (`State.showsCarousel`). A reader who has
/// raised a creature and asks for another without a subscription chooses who it will be
/// here, before the showcase draws it. Every other paywall follows the tour, which asked
/// this question on its own companion page, and opens on the showcase with the answer.
///
/// **The headline asks about walking, not about the creatures.** It read "Look
/// who's waiting for you", which made the choice about the pet alone - a reader
/// could get from the first page of the tour to the price without one line saying
/// what the app does for them. Asking who they will walk with keeps the choice and
/// ties it to what they are paying for.
///
/// **One headline, on purpose.** It used to carry a headline, a subtitle explaining
/// the mechanic and a trial line. Everyone who reaches this page has been through
/// onboarding or has raised a creature already, so the mechanic was news to
/// nobody, and the fewer words there are, the more of them get read. Apple's sheet states
/// the free trial.
///
/// **The second line is not a subtitle creeping back.** The tanks became choices -
/// tap one and it is the creature the purchase brings home - and a control nobody
/// is told about is one nobody uses: this app has found that three times over, with
/// the creature long-press, the reminders bell and the Encyclopedia's browse row.
/// So the line says what to do, in six words, and nothing about the mechanic.
private struct PaywallGuidedValuePage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// The height of the screen the paywall fills, measured outside the pages.
    /// The carousel's cells are a third of it.
    let screenHeight: CGFloat

    /// Read here as well as in the carousel, which rounds its cells to whole
    /// pixels, so the row's slot in the stack is exactly as tall as the row.
    @Environment(\.displayScale) private var displayScale

    /// The page's stack spacing - and so the gap the stack leaves between the
    /// carousel and the headline, which the carousel's lift centres against.
    private static let spacing: CGFloat = 24

    /// The coordinate space the page lays itself out in. Its origin is the top of
    /// the page, under the status bar, which is what the carousel centres against.
    private static let coordinateSpace = "PaywallGuidedValuePage"

    var body: some View {
        VStack(spacing: Self.spacing) {
            Spacer()

            // Drawn higher than the stack lays it out, centred in the water between
            // the top of the page and the headline (`CreatureCarouselRoster.lift`). Its
            // place in the stack, and so the headline's, does not move. The geometry
            // is read in the page's own coordinate space, so the row stays put while
            // the page pushes in and out.
            GeometryReader { proxy in
                CreatureCarouselView(
                    screenHeight: screenHeight,
                    reduceMotion: reduceMotion,
                    isActive: store.step == .value,
                    chosenSpeciesID: store.chosenSpecies?.id,
                    accessibilityID: AccessibilityID.Paywall.carousel,
                    onChoose: { store.send(.creatureChosen($0)) }
                )
                .offset(y: CreatureCarouselRoster.lift(
                    laidOutAt: proxy.frame(in: .named(Self.coordinateSpace)),
                    copySpacing: Self.spacing
                ))
            }
            .frame(height: CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale))

            // One block, so the carousel's lift still centres against the headline:
            // the gap the stack leaves above this is the one the lift measures.
            VStack(spacing: 8) {
                Text("Paywall.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .value)

                // Says the tanks can be chosen - see the page's doc. Hidden from
                // VoiceOver, which is told how to choose by the carousel itself:
                // "tap" is the wrong instruction for someone who double-taps.
                Text("Paywall.Choose.Hint", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .accessibilityHidden(true)
            }

            Spacer()

            // The same deep-blue primary action as the walk and plans pages.
            Button {
                store.send(.nextTapped)
            } label: {
                // The creature chosen above arrives on this button the moment it
                // is chosen, and rides on the purchase button on the next page -
                // see `ChosenCreatureLabel`.
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: Text("Paywall.Guided.Continue", bundle: .module),
                    reduceMotion: reduceMotion
                )
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            // The chosen creature in words, for VoiceOver, as on the purchase
            // button. Empty, and so silent, when nothing was chosen.
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.guidedValueNext)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .coordinateSpace(.named(Self.coordinateSpace))
    }
}

// MARK: - Subviews

/// Calm Open Water behind the whole paywall: pale aqua-blue in Light mode, deep navy in
/// Dark, and a soft bubble field concentrated near the edges. The center stays quiet for
/// the showcase's stage and the plan cards. No fish silhouettes, light rays or depth
/// blobs. Applied at the `PaywallView` level, behind every page, so the same scene stays
/// put while the pages push.
/// Marked `internal` rather than `private` so the guided flow's snapshot suite
/// can compose it behind `PaywallGuidedContent` the way `PaywallView` does.
struct PaywallBackdrop: View {

    // Use the shared particle renderer's Reduce Motion behavior.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scene = AmbientScene.openWater
        ZStack {
            // The scene's appearance-aware stops are opaque, so the page beneath the
            // paywall cannot show through. Keep the same water colors as the Gallery.
            TankWaterGradient(palette: scene.palette)

            // Draw particles separately so only the bubbles fade toward the center,
            // keeping the water gradient continuous. Explicitly omit Open Water's rays.
            TankBackgroundView(
                palette: [.clear],
                particle: scene.particle,
                lightRays: nil,
                reduceMotion: reduceMotion,
                showsDepthLayer: false,
                particleOpacity: 0.45
            )
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white.opacity(0.12), location: 0.25),
                            .init(color: .white.opacity(0.12), location: 0.75),
                            .init(color: .white, location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    PaywallView(
        store: Store(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        }
    )
}
