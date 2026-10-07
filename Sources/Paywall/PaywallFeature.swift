import Analytics
import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground
import UIKit

/// Why the hard paywall is in front of the user. Carried on
/// `PaywallFeature.State` and attached to every step of the conversion funnel.
///
/// There is no longer a *surface* that opens the paywall - the freemium gates
/// that used to (a locked theme card, a Gallery cell, a `LockedStatCard`, the
/// crown pill, Settings' premium row, the morph sheet's upsell line) are all
/// gone, because nothing inside the app is locked any more: `PremiumGate` makes
/// "anyone who can see the app has everything" an invariant. So what is left to
/// name is the *moment the door closed*, and there are exactly three of them.
///
/// The parameter stays **required**. A fourth moment would be a change to the
/// gate's policy, and a compile error at the new call site is how that gets
/// noticed rather than silently reported as one of these.
///
/// Raw values are frozen once shipped. `onboarding_completed` keeps its value
/// and its meaning - it was already "the tour has just ended", which is now the
/// first thing the gate decides - so the one series with real history carries
/// through the change rather than restarting.
public enum PaywallEntryPoint: String, Sendable, Hashable, CaseIterable {
    /// A fresh install has finished the tour. The paywall is the last thing it
    /// hands over to, and the app is not reachable past it. It opens on the walk
    /// page, with the companion the tour chose.
    case onboardingCompleted  = "onboarding_completed"
    /// The app opened and the gate said no: an existing user with no tank still
    /// running, or a subscription that has lapsed since the last launch.
    ///
    /// The one entry a user did not ask for in any sense - it is simply what
    /// launching the app now does when nobody is paying - so its conversion rate
    /// is the closest thing to a cold measurement the funnel has.
    ///
    /// It opens on the walk page: with the companion the tour chose while no tank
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
    /// the tour chose, and picks the next one there before the walk page draws it.
    case newTankGate          = "new_tank_gate"
    /// The resubscribe banner on the tank was tapped: a subscriber who has switched renewal off,
    /// on a free trial or a paid plan, still inside the period they have, asked for the 80% off
    /// offer. The only entry point that is not a gate, and the only one whose reader is premium
    /// while the paywall is up, so it opens on the special offer alone
    /// (`Presentation.specialOffer`) and closes like any sheet.
    case resubscribeBanner    = "resubscribe_banner"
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
    /// are different sales - the guided flow walks a reader past the walk page
    /// before any price, the standard sheet opens on the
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

    /// The pages of the guided flow, in order: the carousel, the walk page, then the prices.
    /// Raw values are the analytics `step` property. A presentation shows the ones in
    /// `State.guidedSteps`, which draws the carousel on the new-tank gate alone. The walk page
    /// is on every guided presentation: the first page, and the second on the new-tank gate,
    /// after the carousel. The prices are always last, and there is no way back from them.
    ///
    /// **`value` stays the carousel's, and the walk page has a name of its own.** The walk
    /// page is the value pitch Brainrot opens its paywall on, so `value` would have been the
    /// obvious name for it, but the rows recorded before it name the carousel `value`, and a
    /// frozen name moved to another page would make one series mean two things.
    ///
    /// **Three ids are retired and never reused**: `trial`, a Today / Days 1-6 / Day 7
    /// timeline of the free week, and `trial_offer` and `trial_reminder`, the free week's
    /// offer and the promise of a reminder before it ends, which sat between the walk page
    /// and the prices in the 3.0.0 TestFlight builds. The paywall is two pages now,
    /// Brainrot's shape, and the reminder's promise lives on the prices page as one stop of
    /// its timeline (`State.plansTimeline`). Rows recorded before keep the old values.
    public enum GuidedStep: String, Hashable, CaseIterable, Sendable {
        case value
        case walk
        case plans
    }

    /// Which way the guided flow last moved: forward on a page's own button, back on the
    /// arrow in the navigation bar on every page but the first. The push between pages
    /// slides by it, and `paywall_step_viewed` reports it, so an arrival by the back arrow
    /// can be told from progress. Raw values are the analytics `direction` property, the
    /// tour's own words for its moves.
    public enum MoveDirection: String, Hashable, Sendable {
        case forward
        case back
    }

    /// The three stops under the prices page's plans, where Brainrot quotes a review: what the
    /// picked plan does once the button is tapped (`State.plansTimeline`).
    ///
    /// **A timeline rather than a review, because Pixfin has no review to quote.** The listing
    /// had no ratings at all on 2026-10-01, and the README allows only a real review quoted
    /// word for word. The free week's stops keep the promise the trial reminder page used to
    /// make, in one row; a genuine review can take the slot once there is one.
    enum PlansTimeline: Equatable, Sendable {
        /// The yearly plan's free week: today everything unlocks, in 5 days a reminder - or,
        /// with notifications off, in 6 days the last day to cancel for nothing - and in 7 days
        /// the year's price.
        case freeWeek(remindsYou: Bool)
        /// A plan without a free week: today its price, every period it renews, any day it can
        /// be cancelled in Settings.
        case renewing(Period)

        enum Period: Equatable, Sendable {
            case month
            case year
        }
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
        /// with on its own companion page, so every other gate opens on the walk page with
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
        /// The walk page's headline says it, and so does the reminder a free week's purchase
        /// queues. Never reported - it is the reader's own text.
        var chosenName: String?
        /// Where the tour's reader said they want their companion to live, on its placement
        /// page, handed back in `Outcome` so the tank the purchase starts can open the widget
        /// how-to that page promised. It comes with the tour's companion (`TourCompanion`),
        /// so it is `nil` wherever that is: the new-tank gate, a launch gate after a tank has
        /// been started, and a tour that never asked.
        ///
        /// **The reader's, not the creature's**, so unlike `chosenName` it stays whatever is
        /// chosen here. Nothing on the paywall draws it.
        var tourPlacements: Set<OnboardingProfile.Placement>?
        /// The reader's own last week of steps, read from Health on `.onLoad`: `nil` until
        /// that read lands, and for good when there is nothing honest to say
        /// (`PaywallWeek`). The walk page draws it beside the plan it sets.
        var week: PaywallWeek?
        /// Whether Health has answered the week's read, with a week or without one. The walk
        /// page draws its comparison as a placeholder until it has, so its first frame is never
        /// a plan the reader's week is a moment from replacing.
        var hasReadWeek = false
        /// The plan the week sets and what it would mean for the next companion: `week`'s, when
        /// there is one.
        var stepPace: StepPace? { week?.pace }
        /// The daily goal the tour's answers set, which the walk page starts the plan from when
        /// Health has no week to give: how active the reader said their days are
        /// (`DailyWalkGoal.starterSteps`), or 5,000 for a reader the tour never asked. Read once,
        /// at presentation. Never reported - it is an answer about the reader's body.
        let starterGoal: Int
        /// Whether notifications are allowed, read on the guided flow's `.onLoad` for the
        /// prices page's timeline, whose reminder only shows while they are. `nil` until the
        /// read lands, and on the standard sheet, which no gate opens and which keeps the
        /// optimistic answer (`plansTimeline`).
        var notificationAuthorization: NotificationAuthorization?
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

        /// The special offer is up (`PaywallSpecialOfferScreen`): the reader reached Apple's
        /// payment sheet and backed out, and the yearly plan at its discounted price now covers
        /// the whole paywall. It goes up after **every** such cancel, from either plan - it is
        /// not a one-off, which is why nothing on it says "one time" - and its close button
        /// takes it down, back to the prices.
        var showsSpecialOffer: Bool = false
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

        /// Whether the yearly plan's free week is offered, which the prices page's timeline is the
        /// one place to say.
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

        /// What the prices page's timeline says - see `PlansTimeline`. The free week while the
        /// yearly plan is picked and its trial is on offer, and otherwise how the picked plan
        /// renews, so a reader who picks Monthly is never shown a free week it does not have.
        ///
        /// **The reminder stop says what the app will do, so it follows the permission.** The
        /// reminder is queued whatever the answer and shows only if notifications are on when
        /// it comes due, so once the read has said they are not - never asked, or declined -
        /// the stop names the last day to cancel for nothing instead of a reminder that would
        /// never appear. Before the read lands it promises the reminder, which is what most
        /// readers get: the tour's reminders page is where they allow notifications.
        var plansTimeline: PlansTimeline {
            plansTimeline(for: selectedPlan)
        }

        /// The timeline `plan` would show if it were picked. The page lays out every offered
        /// plan's, hidden behind the picked one, so the slot keeps the tallest one's height and
        /// picking a plan changes the words and nothing else on the page.
        func plansTimeline(for plan: SubscriptionPlan) -> PlansTimeline {
            guard plan == .yearly, showsTrial else {
                return .renewing(plan == .monthly ? .month : .year)
            }
            let remindsYou = notificationAuthorization.map { $0 == .authorized } ?? true
            return .freeWeek(remindsYou: remindsYou)
        }

        /// The creature the walk page draws for the reader's companion: the one chosen - on the
        /// tour's companion page or on the new-tank gate's carousel - or page one's betta when
        /// nobody has been (`PaywallFeature.standInSpeciesID`). `nil` only for a catalog that
        /// has lost both, which draws no tank.
        ///
        /// The prices page's wall draws `chosenSpecies` instead, with no stand-in: a creature
        /// held still in the middle of the wall is somebody the reader picked, and with nobody
        /// picked the whole wall drifts.
        var drawnCompanion: Species? {
            chosenSpecies ?? CreatureCarouselRoster.species(id: PaywallFeature.standInSpeciesID)
        }

        /// The yearly plan's price a month - "$3.75" for $44.99 - drawn as the yearly card's
        /// big figure, or `nil` until the yearly product lands.
        ///
        /// **The big figure, with the billed amount under the plan's name, by product call.**
        /// The plan cards copy Brainrot's, which were A/B tested at length: a big price per
        /// period beside "12mo • $44.99". Apple's guidance asks for the billed amount to be the
        /// most prominent price, so this is the one thing on the page App Review could flag;
        /// if it does, the fix is swapping the two figures' sizes, not the layout.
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

        /// The plan the purchase in flight buys: the special offer's discounted yearly plan
        /// while the offer's own purchase is under way, and the picked card's otherwise. What
        /// the purchase reports, and what decides its trial reminder.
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
        /// gate, the walk page, then the prices. The standard sheet, which opens straight on
        /// the prices, has them alone.
        public var guidedSteps: [GuidedStep] {
            guard presentation == .guided else { return [.plans] }
            return GuidedStep.allCases.filter { page in
                switch page {
                case .value: showsCarousel
                case .walk:  true
                case .plans: true
                }
            }
        }

        /// The page after the current one on this presentation, or `nil` on the
        /// last.
        var nextGuidedStep: GuidedStep? {
            guard let index = guidedSteps.firstIndex(of: step) else { return nil }
            let next = guidedSteps.index(after: index)
            return next < guidedSteps.endIndex ? guidedSteps[next] : nil
        }

        /// The page before the current one on this presentation, which the back arrow
        /// returns to, or `nil` where the bar draws no arrow: on the first page, where there
        /// is nothing behind it and the gate has no way out but a purchase, and on the
        /// prices, by product call. The prices end the flow as Brainrot's do: a reader who has
        /// seen the plans goes forward or nowhere.
        ///
        /// A consequence worth knowing: on the new-tank gate, the creature chosen on the
        /// carousel is fixed once the prices are up, so the walk page's arrow is the last way
        /// back to change it.
        var previousGuidedStep: GuidedStep? {
            guard step != .plans,
                  let index = guidedSteps.firstIndex(of: step),
                  index > guidedSteps.startIndex
            else { return nil }
            return guidedSteps[guidedSteps.index(before: index)]
        }

        /// What the walk page draws: the reader's week beside their plan, or the plan from
        /// the tour's answers when Health had no week (`PaywallWalkComparison`).
        var walkComparison: PaywallWalkComparison {
            PaywallWalkComparison(week: week, starterGoal: starterGoal)
        }

        /// `speciesCount` is defaulted rather than fixed so a test can still
        /// pin it to a known number and prove the walk page's collection row is not
        /// carrying a literal.
        ///
        /// **The companion the tour chose is read here**, for the one presentation
        /// the tour opens (`PaywallFeature.tourCompanion`), so every way the gate
        /// seats a paywall gets it without any presenter having to know about it.
        /// So is the goal the tour's answers set (`PaywallFeature.starterGoal()`),
        /// for the walk page of a reader Health has no week for.
        public init(
            entryPoint: PaywallEntryPoint,
            presentation: Presentation = .standard,
            speciesCount: Int = BundledSpeciesRepository.catalogCount
        ) {
            self.init(
                entryPoint: entryPoint,
                presentation: presentation,
                companion: PaywallFeature.tourCompanion(entryPoint: entryPoint, presentation: presentation),
                speciesCount: speciesCount,
                starterGoal: PaywallFeature.starterGoal()
            )
        }

        /// Seeded with a creature already chosen, which is what a tour that chose one
        /// hands over: the presentation opens on the walk page with the choice in its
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
            speciesCount: Int = BundledSpeciesRepository.catalogCount,
            starterGoal: Int = DailyWalkGoal.starterSteps(for: nil)
        ) {
            self.speciesCount = speciesCount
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
            self.step = guidedSteps.first ?? .value
            // The special offer is the whole of that presentation, so it is up from the start.
            self.showsSpecialOffer = presentation == .specialOffer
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

        /// What this presentation hands back once `entitlement` has made the
        /// person premium. One builder for the three ways that happens - a
        /// purchase, a restore and a redeemed code - so none of them can hand
        /// back a creature without the water it was chosen in.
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
        case .newTankGate, .resubscribeBanner:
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
    /// counter the walk page's plan projects its budget from, which is nought on a reinstall
    /// until CloudKit has brought it back - the gap the tour's plan page shares.
    static func startsFirstTank() -> Bool {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        return lifetimeTanksStarted == 0
    }

    /// The daily goal the tour's answers set (`DailyWalkGoal.starterSteps`), which the walk page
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

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case entitlementResolved(Entitlement)
        /// Health answered the read of the reader's last week: the week, when it had enough
        /// in it to say something (`PaywallWeek`), and `nil` when it had not - no access, no
        /// steps, a failed read, or too few recorded days. Always sent, so the walk page knows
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
        case restoreTapped
        /// "Have a code? Redeem it" under Continue on the guided flow's carousel, and "Redeem a
        /// code" in the small print, on the walk page or under the standard sheet's prices.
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
        /// carousel and the walk page, neither of which buys anything. The only way
        /// forward: there is no swipe.
        case nextTapped
        /// Guided flow only: the back arrow, in the navigation bar on the walk page when
        /// the carousel came before it, to the page before this one. Untracked, since the
        /// arrival reports itself through `stepAppeared` with its direction.
        case backTapped
        /// Guided flow only: a page came on screen, by its button or by the back
        /// arrow. Sent from the view's `onChange(of: step)` so both routes report,
        /// the way onboarding's step arrival does. Analytics only.
        case stepAppeared(GuidedStep)
        /// The new-tank gate only: a tank on its carousel was tapped, or activated
        /// under VoiceOver, choosing its creature. Tapping another changes the
        /// choice; tapping the chosen one again changes nothing.
        case creatureChosen(Species)
        /// Whether notifications are allowed, read on the guided flow's `.onLoad` for the
        /// prices page's timeline (`State.plansTimeline`). Never reported.
        case notificationAuthorizationResolved(NotificationAuthorization)
        case purchaseComplete(Result<Entitlement, Error>)
        /// A purchase that started the free week has queued the reminder the prices page's
        /// timeline promised, with notifications allowed or not. Sent before the
        /// purchase hands back (`delegate(.subscribed)`), since the presenter takes the
        /// sheet down on that, and the effects with it. Analytics only.
        case trialReminderScheduled(authorized: Bool)
        case restoreComplete(Result<Entitlement, Error>)
        case delegate(Delegate)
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

    /// When the free trial a purchase just started ends, and which trial it is, or `nil` when
    /// it started none: a purchase of one of the two yearly products whose entitlement is
    /// their trial - the yearly plan's free week, or the special offer's three days - and only
    /// that. A code redeemed for a free month reads as a trial too, but never arrives through
    /// a purchase, and a reminder about a free week would be wrong for it.
    static func freeTrial(
        of entitlement: Entitlement,
        plan: SubscriptionPlan
    ) -> (end: Date, trial: TrialReminder.Trial)? {
        guard case let .trialActive(until) = entitlement.status else { return nil }
        switch plan {
        case .yearly:              return (until, .week)
        case .yearlyDiscount:      return (until, .threeDays)
        case .monthly, .lifetime:  return nil
        }
    }

    /// The reminder for a free trial ending at `trialEnd`.
    ///
    /// The time of day is the tour's walk time, read from its answers - 10:00 for a reader it
    /// never asked, or who said the time changes day to day. The name is the one the tank the
    /// purchase starts will carry (`Outcome.chosenName`), and nothing for a creature nobody
    /// named: that tank starts under the pet name its species suggests, which the reader never
    /// gave it, so the reminder speaks of "your companion" as the pages before the purchase did.
    static func trialReminder(
        endingAt trialEnd: Date,
        trial: TrialReminder.Trial,
        name: String?,
        now: Date,
        calendar: Calendar = .current
    ) -> TrialReminder? {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        return TrialReminder(
            trialEnd: trialEnd,
            walkTime: profile.walkTime,
            name: name,
            trial: trial,
            now: now,
            calendar: calendar
        )
    }

    /// Whether a price fetch that returned `infos` left this presentation with nothing to draw:
    /// no prices at all, or - on the special offer alone - not the two its card needs, the offer's
    /// and the monthly plan's it strikes through. Either way the retry is what is drawn, rather
    /// than a screen left empty until relaunch.
    static func pricesFailed(_ infos: [SubscriptionProductInfo], presentation: Presentation) -> Bool {
        guard !infos.isEmpty else { return true }
        guard presentation == .specialOffer else { return false }
        let plans = Set(infos.map(\.plan))
        return !plans.contains(.yearlyDiscount) || !plans.contains(.monthly)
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
                // The prices page's timeline promises a reminder only while this says
                // notifications are on. Only the guided flow asks - the standard sheet, which
                // no gate opens, keeps the optimistic answer - and the dependency is only
                // reached there.
                let notifications: (any NotificationsService)? = state.presentation == .guided
                    ? notificationsService
                    : nil
                // The reader's own week first, then the localized prices, the entitlement
                // and whether notifications are on. The week is the first thing the guided
                // flow draws, on its walk page, and Health answers it from the device in
                // moments, where the prices are a StoreKit round trip a page away. It
                // used to come last, behind the prices, when the prices were the first thing
                // on screen and the week only a line under their headline. One sequential
                // effect keeps the action order deterministic. None of them gates the
                // paywall from showing.
                //
                // The special offer alone draws no week, so it reads none: its prices are the
                // whole of what it draws.
                let readsWeek = state.presentation != .specialOffer
                return .run { [subscriptionService, healthKitService, notifications] send in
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
                    if let notifications {
                        await send(.notificationAuthorizationResolved(
                            await notifications.authorizationStatus()
                        ))
                    }
                }

            case .entitlementResolved(let entitlement):
                state.entitlement = entitlement
                return .none

            case let .weekRead(week):
                state.hasReadWeek = true
                state.week = week
                return .none

            case let .notificationAuthorizationResolved(authorization):
                state.notificationAuthorization = authorization
                return .none

            case .productsResponse(.success(let infos)):
                state.productInfos = Dictionary(
                    infos.map { ($0.plan, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                // An empty result is a soft failure (StoreKit returned nothing) —
                // surface retry rather than stranding the cards on skeletons.
                state.priceLoadState = Self.pricesFailed(infos, presentation: state.presentation)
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

            case .specialOfferCloseTapped:
                // Not while its purchase is under way: Apple's sheet is over it then anyway.
                guard state.showsSpecialOffer, !state.isLoading else { return .none }
                // Opened on its own, from the resubscribe banner, there are no prices under the
                // offer to go back to: the close is the presentation's, and the presenter takes
                // it down. The offer stays drawn while it goes.
                if state.presentation == .specialOffer {
                    state.errorMessage = nil
                    return .send(.delegate(.dismissed))
                }
                state.showsSpecialOffer = false
                // A message on the offer was about the offer's own purchase, and goes with it.
                state.errorMessage = nil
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
                state.legalDocument = .terms
                return .none

            case .privacyTapped:
                state.legalDocument = .privacy
                return .none

            case .nextTapped:
                guard state.presentation == .guided, let next = state.nextGuidedStep else { return .none }
                state.moveDirection = .forward
                state.step = next
                return .none

            case .backTapped:
                guard state.presentation == .guided, let previous = state.previousGuidedStep else {
                    return .none
                }
                state.moveDirection = .back
                state.step = previous
                return .none

            case .stepAppeared:
                return .none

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
                // Read before the flag below goes: it is what says which plan was bought.
                let plan = state.purchasePlan
                state.isLoading = false
                state.isPurchasingSpecialOffer = false
                state.entitlement = entitlement
                guard entitlement.isPremium else { return .none }
                let outcome = state.outcome(entitlement)
                // In this order, so the clock is only read for a purchase that started a
                // free trial.
                guard
                    let trial = Self.freeTrial(of: entitlement, plan: plan),
                    let reminder = Self.trialReminder(
                        endingAt: trial.end,
                        trial: trial.trial,
                        name: outcome.chosenName,
                        now: now
                    )
                else {
                    return .send(.delegate(.subscribed(outcome)))
                }
                // The free trial just started, so the reminder - the one the prices page's
                // timeline promised, for the free week - is queued now, and **before** the
                // purchase hands back, not beside it. The presenter takes the sheet down on
                // `.subscribed`, and a presentation's effects go with it, so a reminder
                // queued in parallel could be cancelled half-way and never reported. What it
                // costs is the moment the permission read and the request take; the sheet is
                // already showing the purchase done.
                //
                // Queued whatever the permission, as the walk reminders are: iOS shows it
                // if notifications are on by the time it comes due. `authorized` says
                // whether they were when it was queued. A request that throws reports
                // nothing and holds nothing up - the reader has paid, and there is nothing
                // they could do about it here.
                return .run { [notificationsService] send in
                    let authorized = await notificationsService.authorizationStatus() == .authorized
                    do {
                        try await notificationsService.scheduleTrialReminder(
                            at: reminder.fireDate,
                            title: reminder.title,
                            body: reminder.body
                        )
                        await send(.trialReminderScheduled(authorized: authorized))
                    } catch {}
                    await send(.delegate(.subscribed(outcome)))
                }

            case .trialReminderScheduled:
                return .none

            case .purchaseComplete(.failure(let error)):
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
                // A cancel at Apple's sheet opens the special offer, every time, from
                // either plan: the yearly plan at its discounted price over the whole
                // paywall. It replaced an offer of the monthly plan, made once, in the
                // timeline's place.
                //
                // `opensSpecialOffer` keys off `.cancelled` specifically, so a
                // `.storeKitCancelled` falls straight through to the message below - and
                // must. That case means the sheet never opened, so there is no price the
                // buyer declined. A cancel over the offer's own purchase falls through
                // too, to the plain message on the offer, which is already up.
                if opensSpecialOffer {
                    state.showsSpecialOffer = true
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
                // An empty result is a soft failure (StoreKit returned nothing),
                // so it counts toward the same price-load-failure signal.
                return Self.pricesFailed(infos, presentation: state.presentation)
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
            // Monthly rather than Yearly" would be answered. Guarded like the
            // reducer, so a plan the page does not sell is never reported picked, and
            // a tap on the card already picked is not reported again: it inflated the
            // per-plan counts with taps that changed nothing.
            case let .planSelected(plan):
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

            // The way out of the offer, and the screen it reveals: the close is the outcome a
            // shown offer is weighed against beside its purchase, and the prices are on screen
            // again after it, which `$screen` has to say before anything else is reported.
            case .specialOfferCloseTapped:
                guard state.showsSpecialOffer, !state.isLoading else { return [] }
                // Opened on its own there are no prices to reveal: the screen it closes onto is
                // the presenter's to announce.
                guard state.presentation != .specialOffer else {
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
                // The impression of the offer, beside the cancel that earned it rather than
                // instead of it: the cancel is the funnel step, the offer is what this
                // presentation did about it. The screen first, since the offer is what is on
                // screen from here, and the cancel before it, since that happened on the
                // prices. Pre-base state, so the same predicate the reducer is about to apply;
                // `plan` is the plan cancelled from.
                if Self.opensSpecialOffer(after: error, state: state) {
                    commands.append(.screen(.paywallSpecialOffer))
                    commands.append(.track(.init(
                        id: .paywallSpecialOfferShown,
                        properties: attributed([.plan: .string(state.purchasePlan.rawValue)])
                    )))
                }
                return commands

            // The reminder a free week's purchase queued, and whether it will show. It
            // carries the funnel like the purchase beside it, so "how many free weeks can
            // the reminder reach" splits by gate and channel the way the purchases do.
            // Never the time it is due or the name it says: one is the reader's walk time,
            // which never leaves the device, and the other their own text.
            case let .trialReminderScheduled(authorized):
                return [.track(.init(
                    id: .trialReminderScheduled,
                    properties: attributed([.authorized: .bool(authorized)])
                ))]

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
            // Note this family is the paywall's alone: the tour's first page reports its
            // restore as `onboarding_restore_*` (and Settings' Restore Purchases row, while
            // it existed, as `settings_restore_*`), so these rows never mix two surfaces and
            // the entry point is separating paywall presentations from each other.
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
            // the one in the walk page's small print; rows from before the small print moved
            // also carry the prices' - and is absent on the standard sheet, which has no pages.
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
            // variant the walk page drew, and not as whether there was a week at all.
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
        return ZStack {
            pages(insets: insets)
                // Covered while the offer is up, so VoiceOver stays on the offer.
                .accessibilityHidden(store.showsSpecialOffer)

            // **The special offer, over everything the paywall draws**, its navigation bar
            // included: in the cover rather than presented from it, so it goes up the moment a
            // cancel lands, while Apple's sheet may still be going down. It rises from the
            // bottom as a modal screen does, and fades under Reduce Motion.
            if store.showsSpecialOffer {
                PaywallSpecialOfferScreen(store: store, reduceMotion: reduceMotion)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                    .zIndex(1)
            }
        }
        .animation(.smooth(duration: PaywallSpecialOfferScreen.moveDuration), value: store.showsSpecialOffer)
        // On iPad the sheet presents as a centered card; size it to a full page
        // so the prices aren't cramped. No effect on the iPhone bottom sheet,
        // which sizes via detents. Applied here (once) so all paywall entry points
        // inherit it.
        .presentationSizing(.page)
        // Apple's offer-code sheet, over the paywall. Every redeem link drives the one
        // flag, so the carousel's, the walk page's and the standard sheet's share this.
        .offerCodeRedemptionSheet(isRequested: store.isPresentingRedeemCode) {
            store.send(.redeemCodeDismissed)
        }
        .onLoad { store.send(.onLoad) }
    }

    /// The paywall's pages, on its own navigation stack.
    private func pages(insets: (top: CGFloat, bottom: CGFloat)) -> some View {
        NavigationStack {
            // Both presentations draw their pages here: the guided flow's carousel, walk page
            // and prices, and the standard sheet's prices alone (`State.guidedSteps`).
            PaywallGuidedContent(
                store: store,
                reduceMotion: reduceMotion,
                statusBarHeight: insets.top,
                homeIndicatorHeight: insets.bottom
            )
                // Its bar holds the back arrow on the walk page after the carousel, and Restore
                // on the prices, over the same water, so it declares the over-water chrome.
                .sceneOverlayNavigationBarStyle()
                .background(PaywallBackdrop())
                // The reef scene is bright in Light mode, so declare it: the over-water
                // glass CTA's label flips to dark in Light mode (and stays white in Dark)
                // instead of washing out on the pale turquoise.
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
                // kept rather than hidden, holding nothing but the walk page's back
                // arrow and the prices page's Restore: toolbar visibility set on a
                // stack's root can carry down to what is pushed from it, and the Terms /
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
    /// the prices page's wall of creatures starts. **Its bottom is the home indicator's strip** -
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

/// The bundled-catalog showcase the walk page's collection row draws from. Fixed content,
/// not user data, so one instance for the file.
///
/// The prices page's benefit rows drew from it too, until the prices became Brainrot's two
/// cards under a wall of every creature (`CreatureWall`).
enum PaywallShowcase {

    /// One bundled-catalog instance for resolving the collection row's fixed
    /// showcase creatures (not dynamic user data).
    static let speciesRepo = BundledSpeciesRepository()

    /// The creatures the walk page's collection row draws in its 2×2, from four biomes and four
    /// animal classes, so the tile reads as a collection rather than four of one thing. One more
    /// than the tile holds, so a reader whose companion is one of them still sees four others.
    static let collectionCandidates: [Species] = [
        "clownfish",
        "jellyfish",
        "poison-frog",
        "japanese-pond-turtle",
        "goldfish",
    ].compactMap { speciesRepo.species(id: $0) }

    /// The collection row's four, leaving out the reader's own companion: the row's point is the
    /// creatures still to raise, and the companion is already on the page twice.
    static func collectionSprites(excluding speciesID: Species.ID?) -> [PaywallSpriteSpec] {
        collectionCandidates
            .filter { $0.id != speciesID }
            .prefix(4)
            .map { PaywallSpriteSpec(species: $0) }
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
/// (`PaywallPushTransition`). The walk page carries a back arrow in the navigation bar when the
/// carousel came before it; the prices carry Restore there instead, and no way back. VoiceOver's
/// focus moves to each page's title as it arrives.
struct PaywallGuidedContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool
    /// How tall the status bar is (`PaywallView.windowSafeArea`): the prices page's wall starts
    /// where it ends. The snapshot suites pass their device's top safe-area inset in its place.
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
        // The carousel is sized off the height of the whole screen the paywall fills, so this
        // reader ignores the container's safe area to measure all of it, and pads the pages back
        // in by the insets it reports. Inside the navigation stack those come to nothing, so the
        // pages run from the screen's top edge to its bottom one, which is why the prices page
        // is told where the status bar ends and how much of the home indicator's strip it
        // covers (`statusBarBottom(in:)`, `homeIndicatorOverlap(in:)`) rather than finding out.
        GeometryReader { proxy in
            // The page in front, and only that one: keyed by its step, so a move replaces the
            // page rather than updating it in place, and that replacement is what the push
            // animates.
            ZStack {
                page(
                    store.step,
                    screenHeight: proxy.size.height,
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
            .padding(proxy.safeAreaInsets)
        }
        .ignoresSafeArea(.container)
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
            // no way out but a purchase, a restore or a redeemed code, and never on the prices.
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
            // **Restore at the bar's trailing end, on the prices**, over the wall of creatures.
            // For a returning subscriber it is the way out, so it sits in the bar rather than in
            // the small print. It stood at the leading end, Brainrot's top-left, until a product
            // call moved it across; the leading end stays empty, with no way back from here.
            if store.step == .plans {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.restoreTapped)
                    } label: {
                        Text("Paywall.Plans.Restore", bundle: .module)
                    }
                    .disabled(store.isLoading || store.isRestoring)
                    .accessibilityIdentifier(AccessibilityID.Paywall.restore)
                }
            }
        }
        // **The bar is kept visible explicitly, because SwiftUI will not show it again on its
        // own.** When a pushed screen pops back to a root with nothing in its bar, SwiftUI hides
        // the bar, and an item added after that goes into a bar that stays hidden. The walk page
        // is that root on the onboarding and launch gates, where it is the first page and has no
        // back arrow: after a trip to Terms or Privacy from its small print, the prices page's
        // Restore was neither drawn nor tappable. Visible is what the bar already is before the
        // first push, and the pages ignore the container's safe area, so nothing on them moves.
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
        case .walk:
            PaywallWalkPage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                screenHeight: screenHeight,
                statusBarBottom: statusBarBottom
            )
        case .plans:
            PaywallPlansPage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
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

/// "Have a code? Redeem it" - opens Apple's offer-code sheet. Drawn under Continue on the
/// carousel; the walk page has its own, shorter, in its small print (`PaywallSmallPrint`). A
/// text link rather than a button with weight of its own, so it does not suggest a discount to
/// anyone without a code.
struct PaywallRedeemCodeButton: View {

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

/// The paywall's small print: Terms, Privacy and a code, on one line where it fits and two where
/// it does not. **On the walk page, under its Continue**, rather than under the prices: every
/// gate passes through the walk page on its way to the purchase button, so the links Apple asks
/// the purchase flow for - working links to the Terms and the Privacy Policy - are met before the
/// price, and the prices page ends on its button as Brainrot's does. The standard sheet, which
/// draws the prices alone, carries it under them.
///
/// The terms of the plans need no paragraph here: Apple asks for each plan's name, length and
/// price where it is sold, which the plan cards carry.
struct PaywallSmallPrint: View {

    let store: StoreOf<PaywallFeature>
    /// The redeem link's: the walk page's and the standard sheet's are told apart, since both
    /// pages can be in the tree while the flow moves between them.
    let redeemAccessibilityIdentifier: String

    /// The page's scale where it is drawn larger (`paywallPageScale`): the standard sheet's
    /// prices on an iPad. The walk page's pinned bar is outside its page's scale, and keeps its
    /// phone size.
    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8 * pageScale) {
                termsLink
                separator
                privacyLink
                separator
                redeemLink
            }
            VStack(spacing: 6 * pageScale) {
                HStack(spacing: 8 * pageScale) {
                    termsLink
                    separator
                    privacyLink
                }
                redeemLink
            }
        }
        .paywallFont(.footnote)
        .lineLimit(1)
    }

    /// The catalog's, so each language gets its own mark: Japanese writes its own middle dot.
    private var separator: some View {
        Text("Paywall.Footer.Separator", bundle: .module)
            .sceneOverlayForegroundStyle(secondary: true)
            .accessibilityHidden(true)
    }

    private var termsLink: some View {
        Button {
            store.send(.termsTapped)
        } label: {
            Text("Paywall.Footer.Terms", bundle: .module)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityIdentifier(AccessibilityID.Paywall.terms)
    }

    private var privacyLink: some View {
        Button {
            store.send(.privacyTapped)
        } label: {
            Text("Paywall.Footer.Privacy", bundle: .module)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityIdentifier(AccessibilityID.Paywall.privacy)
    }

    /// Apple's offer-code sheet: a quiet link, so it does not hint to everyone else that a
    /// discount exists.
    private var redeemLink: some View {
        Button {
            store.send(.redeemCodeTapped)
        } label: {
            Text("Paywall.Footer.RedeemCode", bundle: .module)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(redeemAccessibilityIdentifier)
    }
}

/// Page one: the roster is the pitch. Every creature in the catalog drifting past
/// in its own tank (`CreatureCarouselView`), the line "Who will you walk with?"
/// pointing at them, and a short second line saying they can be chosen.
///
/// **The new-tank gate's page, and only its** (`State.showsCarousel`). A reader who has
/// raised a creature and asks for another without a subscription chooses who it will be
/// here, before the walk page draws it. Every other paywall follows the tour, which asked
/// this question on its own companion page, and opens on the walk page with the answer.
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
/// nobody, and the fewer words there are, the more of them get read. The free week is
/// on the prices page, in its timeline.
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

            // Accent-tinted, like the purchase CTA the flow ends on. The
            // boundary for the tint is the **screen**, not the button's role:
            // everything inside the paywall presentation takes it, and the rest
            // of the app's over-water CTAs stay clear. Untinted, this was the
            // same washed-out capsule the purchase button was - clear glass takes
            // its colour from the reef behind it - and a flow whose pages
            // disagreed about what a primary button looks like is worse than
            // either answer.
            VStack(spacing: 16) {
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
                .glassButtonStyle(tint: .accentColor)
                // The chosen creature in words, for VoiceOver, as on the purchase
                // button. Empty, and so silent, when nothing was chosen.
                .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
                .accessibilityIdentifier(AccessibilityID.Paywall.guidedValueNext)

                // On this page as well as in the walk page's small print, because the first
                // page is where most people leave: of the first twelve real installs to see this
                // flow after onboarding, when it opened here, seven closed it before reaching the
                // plans. Anyone holding a code is shown this flow, since it only skips people who
                // are already premium, so a link on a later page alone would miss most of them.
                PaywallRedeemCodeButton(
                    store: store,
                    accessibilityIdentifier: AccessibilityID.Paywall.guidedRedeemCode
                )
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .coordinateSpace(.named(Self.coordinateSpace))
    }
}

// MARK: - Subviews

/// Soft depth wash behind the whole paywall. The paywall is the one screen
/// deliberately *not* over the live water scene, so this is a lightweight bespoke
/// backdrop: an opaque system-background floor with the reef's water over it, richest
/// at the top and eased under the words below. It stays light enough that the dark/white
/// text reads unchanged in both appearances, and it gives the glass cards some color to
/// refract, so they read as glass rather than flat panels over plain white. Applied at
/// the `PaywallView` level, behind every page, so it stays put while the pages push.
/// Marked `internal` rather than `private` so the guided flow's snapshot suite
/// can compose it behind `PaywallGuidedContent` the way `PaywallView` does.
struct PaywallBackdrop: View {

    // Respect Reduce Motion: TankBackgroundView freezes its bubble drift + parallax
    // when this is set. View-only animation input, so read it here directly.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The Tropical Reef Swim journey scene (turquoise gradient + rising bubble
    /// particles), resolved once from the bundled catalog - pure in-app data, the
    /// same way the walk page's collection row resolves its showcase species.
    private static let reefSwim = BundledJourneyRepository().defaultJourney(for: .tropicalReef)

    var body: some View {
        ZStack {
            // Opaque floor - nothing behind the sheet ever bleeds through, so the
            // plans and the small print stay fully legible.
            Rectangle().fill(.background)

            // The live reef-swim scene (turquoise gradient + swimming bubbles),
            // full-screen behind the sheet. The mask holds its alpha below 1
            // everywhere - richest at the top, eased (but still present) under the
            // words - so the bright turquoise never overwhelms the text: the glass
            // cards frost the scene beneath them, and the bare headline, timeline
            // and small print stay legible over the knocked-back wash.
            // progress 0.6 picks the keyframe (the hue) the new-tank pickers
            // render at; the particles are the standard at any progress. Tune the
            // stops to taste (raise all three toward 1 for a fully uniform, more
            // immersive fill).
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

/// What a walk page row's tile draws.
enum PaywallTileContent {
    /// A grid of creature hero sprites: the collection row's 2×2, which is the cap.
    case creatures([PaywallSpriteSpec], columns: Int)
    /// Somebody walking over a steps bar partway full, for a growing row with no creature to
    /// draw.
    case walking
    /// A creature's first stage and its last, for the walk page's growing row.
    case growth(Species)
    /// A small widget with a creature on it and a watch beside it, on the water
    /// of `theme`, for the widget-and-watch row. `nil` falls back to the
    /// widget's water alone.
    case glance(PaywallSpriteSpec?, theme: SpeciesTheme)
}

/// One cell of a `PaywallCreatureGrid`: a species, in its own colouring.
struct PaywallSpriteSpec: Identifiable {
    let species: Species

    var id: String { species.id }
}

/// One of the walk page's rows: a preview tile, its name, and a sentence.
///
/// Its art is capped at a 2×2 because 48pt of drawable area puts a 3×3 at eleven
/// points a cell. Its title is a `Text` rather than a key, because the rows name the
/// reader's companion. The prices page drew its benefit list with it until the prices
/// became Brainrot's two cards; the name stayed.
///
/// Every size is the walk page's scale times its own (`paywallPageScale`), its type
/// included: larger on an iPad, the tile's side with them, which the page hands in.
struct PaywallBenefitRow: View {

    let content: PaywallTileContent
    let title: Text
    let detail: Text
    /// The tile's side, the tile's own padding included.
    var tileSide: CGFloat = 60

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        HStack(spacing: 12 * pageScale) {
            tile

            VStack(alignment: .leading, spacing: 2 * pageScale) {
                title
                    .foregroundStyle(.primary)
                    .paywallFont(.subheadline, weight: .semibold)
                    .fixedSize(horizontal: false, vertical: true)

                detail
                    .foregroundStyle(.secondary)
                    .paywallFont(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12 * pageScale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16 * pageScale, style: .continuous))
        // Title and sentence read as one phrase, and the art is decorative - the
        // words carry every word of the meaning.
        .accessibilityElement(children: .combine)
    }

    private var tile: some View {
        tileContent
            .padding(6 * pageScale)
            .frame(width: tileSide, height: tileSide)
            .background {
                RoundedRectangle(cornerRadius: 12 * pageScale, style: .continuous)
                    .fill(.tertiary)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var tileContent: some View {
        switch content {
        case let .creatures(sprites, columns):
            PaywallCreatureGrid(sprites: sprites, columns: columns)
        case .walking:
            PaywallWalkingTile()
        case let .growth(species):
            PaywallGrowthTile(species: species)
        case let .glance(sprite, theme):
            PaywallGlanceTile(sprite: sprite, theme: theme)
        }
    }
}

/// A grid of creature hero sprites - the "show, don't tell" preview of the
/// collection on the walk page's last row. Falls back to a species' SF Symbol
/// when its hero imageset hasn't shipped.
private struct PaywallCreatureGrid: View {

    let sprites: [PaywallSpriteSpec]
    let columns: Int

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        let gutter = 4 * pageScale
        let cols = Array(repeating: GridItem(.flexible(), spacing: gutter), count: columns)
        let rows = max(1, (sprites.count + columns - 1) / columns)
        LazyVGrid(columns: cols, spacing: gutter) {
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
        // is square - every shipped one is (1×1), and the error is
        // sub-pixel for anything close to it.
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
    }

    @ViewBuilder
    private func sprite(for spec: PaywallSpriteSpec) -> some View {
        if let art = spec.species.image(.hero) {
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

/// The walking row's tile: a walking figure over a steps bar partway full - the
/// tank's own bar, which is the one thing walking fills. Decorative, not the
/// reader's data; their own numbers are on the walk page's card.
private struct PaywallWalkingTile: View {

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        VStack(spacing: 5 * pageScale) {
            Image(systemName: "figure.walk")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.accentColor.opacity(0.25))
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * 0.65)
                }
            }
            .frame(height: 6 * pageScale)
        }
        .padding(.horizontal, 3 * pageScale)
    }
}

/// The widget-and-watch row's tile: a widget - a creature on the theme water the
/// real widget draws - with a watch beside it. Drawn rather than rendered from the
/// widget's own view, which lives in a target this leaf does not link, and at 48pt
/// a picture of a widget is all the tile can hold anyway.
///
/// **The water is the creature's biome's**: the companion's own, so the tile is the widget
/// that reader would really place.
private struct PaywallGlanceTile: View {

    let sprite: PaywallSpriteSpec?
    let theme: SpeciesTheme

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // The widget, inset from the corner the watch sits in so the two read as
            // two things rather than one.
            ThemeBackdrop(theme)
                .clipShape(RoundedRectangle(cornerRadius: 9 * pageScale, style: .continuous))
                .overlay { creature.padding(5 * pageScale) }
                .padding(.trailing, 9 * pageScale)
                .padding(.bottom, 9 * pageScale)

            Image(systemName: "applewatch")
                .resizable()
                .scaledToFit()
                .frame(width: 15 * pageScale, height: 15 * pageScale)
                .foregroundStyle(.primary)
                .padding(3 * pageScale)
                .background(Circle().fill(.background))
        }
    }

    @ViewBuilder
    private var creature: some View {
        if let sprite, let art = sprite.species.image(.hero) {
            art.resizable().scaledToFit()
        } else if let sprite {
            Image(systemName: sprite.species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white)
        }
    }
}

#Preview {
    PaywallView(
        store: Store(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        }
    )
}
