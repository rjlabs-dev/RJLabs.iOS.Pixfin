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

/// The rows of the paywall's benefit list, **in the order they are drawn**.
///
/// The order is the case order, so there is exactly one place it lives: the list
/// is built by mapping `allCases`, and `position` on the analytics event is the
/// index. It has moved four times already (the morph row from fifth to fourth,
/// the whole set reordered when it replaced the comparison cards, every row below
/// the biomes up three when the journeys, colour-morph and unlimited-roster rows
/// went, and everything down a place or two when walking took the top and the
/// widget and watch came back), which is why nothing gets to keep a second copy of
/// it.
///
/// **`journeys`, `morphs` and `roster` are retired rather than free.** The roster
/// row sold an uncapped gallery against the free tier's three-creature cap, and
/// the hard paywall left no free tier for a cap to exist in - so it was a benefit
/// measured against nothing a reader could have. The journeys and colour-morph
/// rows went by product call. Their analytics values stay in the rows recorded
/// before; nothing reuses the names.
///
/// **Walking leads, and the creature follows it.** The list opens on what the
/// reader is paying for - walking more, every day - rather than on the creature,
/// which is how the app gets them there. Species used to lead, on the argument that
/// the named-creature collection is the product's moat. That argument says what
/// makes Pixfin different from every other step app, not what anybody buys one
/// for, and a list that never named the second read as a pet for sale. Species
/// comes straight after, as the reason the walking sticks.
///
/// **The widget and watch are back, and the reason they went is gone.** They were
/// the headline of the old Free comparison card (widget, Apple Watch and iCloud
/// sync, free forever) and left with it, on the argument that a paywall listing
/// what the reader already has spends its best rows on something it is not
/// selling. The hard paywall inverted that: nothing is free any more, so they are
/// part of what the subscription buys, and they are the most practical part of it.
///
/// A colour-morph row, if one ever comes back, sits below species and biomes:
/// morphs justify the subscription and never the other way round.
///
/// **The indie-developer row closes the list, and nothing goes below it.** It is
/// the one row that is not something the subscription unlocks: everything above
/// it is what the money buys, and this is who it goes to. Last is the only place
/// that reads as a sign-off rather than as another feature.
///
/// Raw values are the analytics `benefit` property, so they are frozen once
/// shipped - the same rule `PaywallEntryPoint` is under.
public enum PaywallBenefit: String, Sendable, Hashable, CaseIterable {
    case walking
    case species
    case widgetAndWatch = "widget_and_watch"
    case themes
    case encyclopedias
    case stats
    case indieDeveloper = "indie_developer"

    /// 1-based place in the list, for the scroll-depth curve.
    var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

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
    /// are different sales - the guided flow walks a reader past the roster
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
    /// the free week and its reminder, then prices, after the creatures on the new-tank
    /// gate - and it is what all
    /// three of the hard gate's moments use: value before price is the whole
    /// design of a screen somebody cannot walk past, and there is no longer a
    /// reader who arrived already knowing what they were being sold.
    ///
    /// `.standard`, the single scrollable screen that opened on the prices, is
    /// what the freemium gates used: a user who had just hit a lock wanted the
    /// price and nothing else. No entry point constructs it any more, so it
    /// survives as the shape rather than a live route - the view still draws it
    /// and the analytics property still reports it, which is what keeps the
    /// historical series readable. It stays the *default* on `State.init`
    /// deliberately, so the shape and its tests do not rot; every production
    /// call site passes `.guided` explicitly. Fixed at presentation, like the
    /// entry point: a sheet never changes shape while it is up.
    /// Raw values are the analytics `presentation` property, so they are frozen
    /// once shipped - the same rule every other analytics-bearing enum here is
    /// under.
    public enum Presentation: String, Hashable, Sendable {
        case standard
        case guided
    }

    /// The pages of the guided flow, in order: the carousel, the walk page, the trial
    /// offer, the trial reminder, then the prices. Raw values are the analytics `step`
    /// property. A presentation shows the ones in `State.guidedSteps`, which draws the
    /// carousel on the new-tank gate alone and both trial pages only while the trial is on
    /// offer. The walk page is on every presentation: the first page, and the second on the
    /// new-tank gate, after the carousel.
    ///
    /// **`value` stays the carousel's, and the walk page has a name of its own.** The walk
    /// page is the value pitch Brainrot opens its paywall on, so `value` would have been the
    /// obvious name for it, but the rows recorded before it name the carousel `value`, and a
    /// frozen name moved to another page would make one series mean two things.
    ///
    /// **There was a trial page before, `trial`** - a Today / Days 1-6 / Day 7
    /// timeline of the free week between the carousel and the prices - removed by
    /// product call. The trial offer and the trial reminder are different pages under
    /// names of their own, `trial_offer` and `trial_reminder`: the old value stays in
    /// the rows recorded before, and nothing reuses it. The reminder page's timeline
    /// is not that one coming back: it states when the reminder comes, which is a
    /// promise the app now keeps, where the old one only described the week.
    public enum GuidedStep: String, Hashable, CaseIterable, Sendable {
        case value
        case walk
        case trialOffer = "trial_offer"
        case trialReminder = "trial_reminder"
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

    /// What the prices page's hero says (`PaywallPlansHero`): the free week while the yearly
    /// plan's trial is on offer, and walking with the companion once this Apple ID has used it -
    /// by the name the tour gave it, or without one.
    ///
    /// **Only a name the tour gave, never the species'.** A species name is a common noun, which
    /// needs an article that agrees with it in five of the nine languages, so a reader who chose
    /// on the new-tank gate's carousel - or whose tour chose nobody - gets the line without a
    /// name at all.
    enum PlansHeadline: Equatable, Sendable {
        /// "Start your free week with Pip", or "Start your free week".
        case freeWeek(name: String?)
        /// "Walk with Pip", or "Walk with your companion".
        case walkWith(name: String?)
    }

    /// Page one's betta, which the pages drawing the reader's companion draw when nobody has
    /// been chosen: the tour's own creature, and so the companion a reader who never chose one
    /// has already met. Read through the carousel, so it comes with the water its carousel tank
    /// is drawn in.
    static let standInSpeciesID: Species.ID = "betta"

    /// A yearly price as twelve months of it - "$2.50" for $29.99 - formatted by the product's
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
        /// Whether the tank a free week would start is the reader's first: nobody has
        /// started one on this install. The trial offer says "your first tank" or "your
        /// next tank" by it when it has no name to say - a reader stopped at a later gate
        /// has raised creatures before. Read once, at presentation.
        let startsFirstTank: Bool
        /// The guided flow's current page, which starts on the first of
        /// `guidedSteps`. Meaningless under `.standard`, where nothing reads it.
        var step: GuidedStep = .value
        /// Which way the flow last moved (`MoveDirection`): forward until the back arrow is
        /// tapped, and forward again on the next page's button, or when a withdrawn trial
        /// page moves the reader on.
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
        /// The two trial pages say it, and so does the reminder a free week's purchase queues.
        /// Never reported - it is the reader's own text.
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
        /// (`PaywallWeek`). The walk page draws it beside the plan it sets, and the prices
        /// page's hero says that plan under its headline.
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
        /// trial reminder page, whose reminder only shows while they are. `nil` until the
        /// read lands, and on the standard sheet, which has no such page.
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
        /// Which benefit rows have already been seen, for the life of this
        /// presentation. Scrolling back up and down again is the same reader
        /// seeing the same row, so each fires once.
        ///
        /// **Recorded the moment a row reports itself, on both presentations.** The guided
        /// flow used to hold a row that reported itself before the prices page arrived and
        /// flush it on arrival, because a paged `TabView` laid that page out off-screen beside
        /// the one in front, and its top rows said they were visible two pages early. The
        /// guided flow draws only the page in front now, so a row can only report itself from
        /// a page the reader is looking at, and the hold went with the pager.
        var viewedBenefits: Set<PaywallBenefit> = []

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

        /// Whether the yearly plan's free-trial copy renders: the plan row's
        /// caption, the CTA's relief line, and the guided flow's two trial pages.
        /// Every mention withdraws together.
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

        /// Whether the trial reminder page says "As long as notifications are on": only
        /// once the read has said they are not - never asked, or declined - since the
        /// reminder is queued either way and shows only if they are on when it comes due.
        /// Nothing before the read lands, which is well before the reader reaches the page:
        /// the tour's page 16 is where most readers allow them, so the line is the
        /// exception rather than a caveat everybody reads.
        var showsNotificationsOffCaption: Bool {
            guard let notificationAuthorization else { return false }
            return notificationAuthorization != .authorized
        }

        /// What the prices page's hero says - see `PlansHeadline`. It follows `showsTrial`,
        /// as every mention of the free week does, so an Apple ID that has used its week is
        /// never invited to start one.
        var plansHeadline: PlansHeadline {
            showsTrial ? .freeWeek(name: chosenName) : .walkWith(name: chosenName)
        }

        /// The creature the walk page, the trial offer and the prices page's hero draw for the
        /// reader's companion: the one chosen - on the tour's companion page or on the new-tank
        /// gate's carousel - or page one's betta when nobody has been
        /// (`PaywallFeature.standInSpeciesID`). `nil` only for a catalog that has lost both,
        /// which draws no tank.
        var drawnCompanion: Species? {
            chosenSpecies ?? CreatureCarouselRoster.species(id: PaywallFeature.standInSpeciesID)
        }

        /// What twelve months at the monthly rate would cost - the struck-through figure on
        /// the yearly row.
        ///
        /// **Derived from the fetched product, never written down.** Prices differ by
        /// storefront (and Apple re-prices tiers), so a literal would be wrong in most of the
        /// world within a release or two. It multiplies StoreKit's numeric `price` by twelve;
        /// it never parses `displayPrice`, which is already formatted in the buyer's locale and
        /// would mean undoing a decimal comma to get a number back.
        ///
        /// `nil` until the monthly product lands, so the row shows no comparison rather than a
        /// made-up one - which also covers the price-fetch failure and the loading skeleton for
        /// free.
        ///
        /// **It formats with StoreKit's own `priceFormatStyle`, not `.currency(code:)`.** That
        /// style carries the *storefront's* locale; building one from the code alone falls back
        /// to the device's, which formats the storefront's currency with the wrong conventions -
        /// a US-storefront price on a European device came out `US$59,88` beside StoreKit's own
        /// `$29.99`, disagreeing on both the symbol and the decimal separator in a row whose
        /// whole job is comparing two numbers.
        var yearlyComparisonPrice: String? {
            guard let monthly = productInfos[.monthly] else { return nil }
            return (monthly.price * 12).formatted(monthly.priceFormatStyle)
        }

        /// The yearly plan's price a month - "$2.50" for $29.99 - on the line under its price,
        /// or `nil` until the yearly product lands.
        ///
        /// **Under the billed price, and smaller than it.** Apple's guidance for subscriptions
        /// wants the amount actually billed to be the most prominent price, with a per-month
        /// figure subordinate to it, so the row keeps "$29.99 / year" as its figure and puts
        /// this beneath. It is the honest comparison besides: the Monthly row directly above
        /// states its own price a month.
        ///
        /// Composed by `PaywallFeature.monthlyEquivalent(of:)`, through the product's own style,
        /// for `yearlyComparisonPrice`'s reason.
        var yearlyPerMonthPrice: String? {
            productInfos[.yearly].map(PaywallFeature.monthlyEquivalent(of:))
        }

        /// The guided flow's pages for this presentation, in order, each shown only
        /// while its condition holds: the carousel when `showsCarousel`, the walk page
        /// always, the trial offer and the trial reminder while `showsTrial`, and the
        /// prices always. Meaningless under `.standard`.
        ///
        /// **Worked out rather than fixed at presentation, because the trial pages
        /// can go.** They open optimistic, as every mention of the trial does, and the
        /// product fetch is the moment StoreKit can say this Apple ID has used its
        /// trial; `leaveWithdrawnStep()` moves on a reader who was standing on one.
        public var guidedSteps: [GuidedStep] {
            GuidedStep.allCases.filter { page in
                switch page {
                case .value:         showsCarousel
                case .walk:          true
                case .trialOffer:    showsTrial
                case .trialReminder: showsTrial
                case .plans:         true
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
        /// returns to, or `nil` on the first - which draws no arrow, since there is
        /// nothing behind it and the gate has no way out but a purchase.
        var previousGuidedStep: GuidedStep? {
            guard let index = guidedSteps.firstIndex(of: step), index > guidedSteps.startIndex else {
                return nil
            }
            return guidedSteps[guidedSteps.index(before: index)]
        }

        /// What the walk page draws: the reader's week beside their plan, or the plan from
        /// the tour's answers when Health had no week (`PaywallWalkComparison`).
        var walkComparison: PaywallWalkComparison {
            PaywallWalkComparison(week: week, starterGoal: starterGoal)
        }

        /// Moves a reader standing on a page this presentation no longer shows onto
        /// the next one it does, in the same update that withdrew it - forward, so the
        /// page they are moved to slides in the way a Continue would bring it.
        ///
        /// The two trial pages are the only ones that can go while a presentation is
        /// up, and a flow left on a page it no longer has would draw nothing it can
        /// move on from. On the carousel and the walk page the withdrawal goes unseen -
        /// the reader's Continue simply leads to the prices sooner. A reader quick
        /// enough to have tapped on to a trial page before the fetch lands sees it until
        /// then, and is moved on to the prices: the one correction the optimism exists
        /// to make.
        mutating func leaveWithdrawnStep() {
            guard presentation == .guided else { return }
            let shown = guidedSteps
            let current = step
            guard !shown.contains(current) else { return }
            moveDirection = .forward
            step = GuidedStep.allCases
                .drop { $0 != current }
                .first { shown.contains($0) } ?? shown.last ?? .plans
        }

        /// `speciesCount` is defaulted rather than fixed so a test can still
        /// pin it to a known number and prove the feature list is not carrying
        /// a literal.
        ///
        /// **The companion the tour chose is read here**, for the one presentation
        /// the tour opens (`PaywallFeature.tourCompanion`), so every way the gate
        /// seats a paywall gets it without any presenter having to know about it.
        /// So is whether the tank a free week starts would be the reader's first
        /// (`PaywallFeature.startsFirstTank()`), for the trial offer's line, and the
        /// goal the tour's answers set (`PaywallFeature.starterGoal()`), for the walk
        /// page of a reader Health has no week for.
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
                startsFirstTank: PaywallFeature.startsFirstTank(),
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
            startsFirstTank: Bool = true,
            starterGoal: Int = DailyWalkGoal.starterSteps(for: nil)
        ) {
            self.speciesCount = speciesCount
            self.entryPoint = entryPoint
            self.presentation = presentation
            self.showsCarousel = presentation == .guided && entryPoint == .newTankGate
            self.startsFirstTank = startsFirstTank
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
        case .newTankGate:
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

    /// Whether nobody has started a tank on this install, so the tank a free week starts
    /// would be the reader's first. True on a fresh install; a reader stopped at the launch
    /// or new-tank gate has usually raised creatures before. Read from the counter the
    /// prices page's plan projects its budget from, which is nought on a reinstall until
    /// CloudKit has brought it back - the gap the tour's plan page shares.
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
        /// A benefit row scrolled into view. Sent by the view on the transition
        /// into visibility, and reduced to nothing but the seen-set - the event is
        /// the whole point of the action.
        case benefitViewed(PaywallBenefit)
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
        /// The offer's own button: switch to monthly and go straight to the
        /// payment sheet, so accepting is one tap rather than pick-then-tap.
        case recoveryAccepted
        case restoreTapped
        /// "Have a code? Redeem it" - under Continue on the guided flow's carousel and walk
        /// page, and under Restore on both presentations.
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
        /// carousel and the walk page, "Try it free" on the trial offer and "Continue
        /// for free" on the trial reminder, none of which buys anything. The only way
        /// forward: there is no swipe.
        case nextTapped
        /// Guided flow only: the back arrow, in the navigation bar on every page but
        /// the first, to the page before this one. Untracked, since the arrival reports
        /// itself through `stepAppeared` with its direction.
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
        /// trial reminder page's caption. Never reported.
        case notificationAuthorizationResolved(NotificationAuthorization)
        case purchaseComplete(Result<Entitlement, Error>)
        /// A purchase that started the free week has queued the reminder the trial
        /// reminder page promised, with notifications allowed or not. Sent before the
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
        /// creature chosen on the paywall itself: that tank starts under its species
        /// name.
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

    /// When the free week a purchase just started ends, or `nil` when it started none: a
    /// yearly purchase whose entitlement is the free week, and only that. A code redeemed for
    /// a free month reads as a trial too, but never arrives through a purchase, and a
    /// reminder saying the free *week* ends would be wrong for it.
    static func freeWeekEnd(of entitlement: Entitlement, plan: SubscriptionPlan) -> Date? {
        guard plan == .yearly, case let .trialActive(until) = entitlement.status else { return nil }
        return until
    }

    /// The reminder for a free week ending at `trialEnd`.
    ///
    /// The time of day is the tour's walk time, read from its answers - 10:00 for a reader it
    /// never asked, or who said the time changes day to day. The name is the one the tank the
    /// purchase starts will carry (`Outcome.chosenName`), and nothing for a creature nobody
    /// named: that tank starts under the pet name its species suggests, which the reader never
    /// gave it, so the reminder speaks of "your companion" as the pages before the purchase did.
    static func trialReminder(
        endingAt trialEnd: Date,
        name: String?,
        now: Date,
        calendar: Calendar = .current
    ) -> TrialReminder? {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        return TrialReminder(trialEnd: trialEnd, walkTime: profile.walkTime, name: name, now: now, calendar: calendar)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case let .benefitViewed(benefit):
                // Pure bookkeeping - the analytics closure below reads the pre-base
                // set and is the only consumer.
                state.viewedBenefits.insert(benefit)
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
                // Only the guided flow has the trial reminder page whose caption this
                // answers, so only it asks - and the dependency is only reached there.
                let notifications: (any NotificationsService)? = state.presentation == .guided
                    ? notificationsService
                    : nil
                // The reader's own week first, then the localized prices, the entitlement
                // and whether notifications are on. The week is the first thing the guided
                // flow draws, on its walk page, and Health answers it from the device in
                // moments, where the prices are a StoreKit round trip two pages away. It
                // used to come last, behind the prices, when the prices were the first thing
                // on screen and the week only a line under their headline. One sequential
                // effect keeps the action order deterministic. None of them gates the
                // paywall from showing.
                return .run { [subscriptionService, healthKitService, notifications] send in
                    let days = try? await healthKitService.dailySteps(from: window.from, to: window.to)
                    await send(.weekRead(days.flatMap { PaywallWeek(dailyCounts: $0, stepsBudget: stepsBudget) }))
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
                state.priceLoadState = infos.isEmpty ? .failed : .loaded
                // The moment StoreKit can say the trial is used up, which takes the
                // trial pages out of the flow - and a reader standing on one moves on
                // in this same update, before the flow can be left on a page it no
                // longer has.
                state.leaveWithdrawnStep()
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
                state.isLoading = false
                state.entitlement = entitlement
                guard entitlement.isPremium else { return .none }
                let outcome = state.outcome(entitlement)
                // In this order, so the clock is only read for a purchase that started a
                // free week.
                guard
                    let trialEnd = Self.freeWeekEnd(of: entitlement, plan: state.selectedPlan),
                    let reminder = Self.trialReminder(endingAt: trialEnd, name: outcome.chosenName, now: now)
                else {
                    return .send(.delegate(.subscribed(outcome)))
                }
                // The free week just started, so the reminder the trial reminder page
                // promised is queued now - and **before** the purchase hands back, not
                // beside it. The presenter takes the sheet down on `.subscribed`, and a
                // presentation's effects go with it, so a reminder queued in parallel
                // could be cancelled half-way and never reported. What it costs is the
                // moment the permission read and the request take; the sheet is already
                // showing the purchase done.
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
                state.isLoading = false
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
                    .screen(.paywall),
                    .track(.init(id: .paywallViewed, properties: funnel)),
                ]

            // Guarded on the pre-base set, so the reducer's own bookkeeping is what
            // makes this once-per-row and the view can send on every transition into
            // visibility without deduplicating anything itself.
            //
            // `presentation` arrives through `attributed`, as it does on every other step.
            // This event carried it first, written in here, because the rows are on both
            // presentations and a reader reaches them in a different frame of mind on each;
            // the whole funnel carries it now for the same reason.
            case let .benefitViewed(benefit):
                guard !state.viewedBenefits.contains(benefit) else { return [] }
                return [.track(.init(
                    id: .paywallBenefitViewed,
                    properties: attributed([
                        .benefit:  .string(benefit.rawValue),
                        .position: .int(benefit.position),
                    ])
                ))]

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
                var properties = attributed([.plan: .string(state.selectedPlan.rawValue)])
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
                // and a dismissal that both named the same entry point.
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
            // both. `step` says which of the guided flow's links was used - the carousel's,
            // the walk page's, or the one under Restore - and is absent on the standard
            // sheet, which has no pages. Guarded like the reducer, so a tap that changes
            // nothing is not counted.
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
    // Observed once here and passed down to the purchase bar and the guided
    // flow, which own every animated control on the sheet. The
    // accessibilityReduceMotion environment value is read-only, so passing it as a
    // value (rather than having the child read the environment) is what lets snapshot
    // tests inject it - mirrors the tank's own pulsed CTA.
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
                            PaywallScreenContent(store: store, reduceMotion: reduceMotion)
                        }
                        .accessibilityIdentifier(AccessibilityID.Paywall.root)

                        PaywallPurchaseBar(store: store, reduceMotion: reduceMotion)
                    }
                    // The old hero block went and this title replaced it: the
                    // sheet's framing costs one 44pt bar instead of a third of the
                    // viewport. It names the product rather than the benefit,
                    // because a 17pt inline title beside a close button has about
                    // 278pt on a phone and no value proposition survives that in
                    // the long locales - the benefit is in the hero band over the
                    // prices, which is a band rather than a block, and the rows
                    // under them.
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
                        // Its bar holds the back arrow after the first page, over the same
                        // water, so it declares the same over-water chrome as the standard
                        // sheet's title.
                        .sceneOverlayNavigationBarStyle()
                }
            }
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
            // kept rather than hidden, holding nothing but the guided flow's back
            // arrow: toolbar visibility set on a stack's root can carry down to
            // what is pushed from it, and the Terms / Privacy screens the footer
            // pushes need the system back chevron to be escapable at all.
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
    /// Stills the hero's water. Observed once by `PaywallView` and passed down as a
    /// value, as the purchase bar's is.
    let reduceMotion: Bool
    /// The guided flow's focus, which the hero's headline takes when the prices page
    /// arrives. `nil` on the standard sheet, which has no pages.
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding?

    /// **The companion, then the prices, justification under them, and the CTA
    /// pinned outside this view entirely.** Both presentations draw all of it: the guided flow's
    /// last page used to drop the benefit rows, on the reasoning that its first
    /// two pages had already made the pitch and repeating it under the prices is
    /// what value-before-price exists to avoid. What that actually produced was a
    /// screen of prices over half a viewport of empty water, and a reader who
    /// moved past the pitch pages with nothing to come back to. The rows are the
    /// only answer on either presentation to *"what am I buying?"*, so both get
    /// them.
    ///
    /// It used to open on a full-bleed hero - a `largeTitle` headline plus a
    /// two-line subhead - and the cost of that was the whole screen: the plan
    /// rows sat below a comparison table and a preview grid, so a user arrived
    /// at an emotional claim and had to scroll past everything the sheet knows
    /// to reach a price or a button. That hero went, and the purchase controls
    /// live in `PaywallPurchaseBar` where they can be pinned.
    ///
    /// **The hero is back as a band** (`PaywallPlansHero`): the reader's
    /// companion in its tank beside a headline in its name - "Start your free
    /// week with Pip" - and the plan the reader will walk, from the walking card
    /// that stood here before. Beside rather than above, so it costs about the
    /// tank's height and all three plan rows stay above the pinned bar on an
    /// SE-sized phone. The gap under it is tighter than the page's other
    /// sections', because the band and the prices are one statement: this
    /// companion, at these prices.
    ///
    /// **Three plan rows in one stack, Yearly in the middle.** Lifetime used to
    /// sit under a "Prefer to pay once?" header and Yearly used to lead; the
    /// recommended plan's hierarchy now comes from the centre position and from
    /// being the only row that is pre-selected, accent-bordered, badged and
    /// carrying a struck comparison, rather than from a heading and an ordinal.
    ///
    /// **Restore comes directly under the prices**, which looks like a
    /// demotion of the feature list and is the opposite: a returning user who
    /// just reinstalled needs exactly one control on this screen and should not
    /// have to read a pitch aimed at somebody who has never paid to find it.
    /// Apple wants it prominent; above the fold is prominent - from a 6.1-inch
    /// phone up, now that the hero stands over the prices. The redeem link sits
    /// directly under it for the same reason: someone who was given a code is the
    /// other person who should not be reading prices to find their way in.
    ///
    /// **The auto-renewal disclosure stays in the scroll rather than riding the
    /// pinned bar.** It runs to four lines in the long locales, which would take
    /// a third of a phone's height away from the thing the screen sells. What
    /// the bar carries instead is the one-line relief copy - the consumer-facing
    /// half of the same terms - and the three facts Apple requires on a purchase
    /// screen (plan name, price, period) stay at the top of it, directly under a
    /// hero band that costs about a tank's height.
    ///
    /// **The reader's own walking stays above the prices**, as the hero's plan
    /// lines, when Health has a week of it to give: it answers the question every
    /// price below it is weighed against - what this would actually do for them.
    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 20) {
                PaywallPlansHero(
                    species: store.drawnCompanion,
                    headline: store.plansHeadline,
                    pace: store.stepPace,
                    name: store.chosenName,
                    reduceMotion: reduceMotion,
                    focusedStep: focusedStep
                )
                subscriptionPlanCards
            }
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
        // Less over the hero than under the footer: every point the band starts lower
        // is a point of the Lifetime row pushed under the pinned bar on a small phone.
        .padding(.top, 16)
        .padding(.bottom, 24)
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
    /// **The Free card went with it, and its headline has since come back as a
    /// row.** It listed what stayed free forever - home-screen widget, Apple Watch,
    /// iCloud sync - and a paywall listing what the reader already has spends its
    /// best rows on something it is not selling. The hard paywall ended the free
    /// tier, so the widget and the watch are now things the subscription buys, and
    /// they have a row of their own.
    ///
    /// **Order lives on `PaywallBenefit`**, whose case order is the render order
    /// and the analytics `position` alike - walking first because it is what the
    /// reader is paying for, the creature second because it is how the walking
    /// sticks. That type's doc carries the rule; this view just draws what it is
    /// handed.
    ///
    /// Each row reports itself the first time it scrolls into view, which is how
    /// far down the sheet anyone actually gets.
    ///
    /// **No header.** It had one - "By subscribing you'll also unlock:", in
    /// uppercase - and the rows already say what they are, so it was a line to
    /// read before the content rather than a label the content needed.
    private var benefitRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(benefits) { benefit in
                PaywallBenefitRow(
                    content: benefit.content,
                    title: Text(benefit.titleKey, bundle: .module),
                    detail: benefit.detail
                )
                .accessibilityIdentifier(Self.accessibilityID(for: benefit.id))
                // How far down the sheet a reader actually travels, one row at a
                // time. **Visibility rather than `.onAppear`**: the list is a
                // plain `VStack`, not a lazy one, so every row is created on the
                // first layout pass and would "appear" at once whether or not
                // anyone scrolled - `.onAppear` here would report every row seen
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

    /// The list's two UI-test anchors. The first row stands in for the section as a
    /// whole, which the header used to; the indie-developer row is the one a test
    /// checks the list runs to. The rows between carry none - they are not
    /// interactive, and their content is covered by snapshot baselines.
    ///
    /// On the row rather than the `VStack` around them: a container's identifier
    /// overwrites its descendants'. Each row is a combined accessibility element, so
    /// it holds the identifier itself.
    private static func accessibilityID(for benefit: PaywallBenefit) -> String {
        if benefit == .indieDeveloper { return AccessibilityID.Paywall.indieDeveloper }
        if benefit == PaywallBenefit.allCases.first { return AccessibilityID.Paywall.benefits }
        return ""
    }

    private var benefits: [PaywallBenefitSpec] {
        let creatures = PaywallShowcase.speciesSprites
        // Mapped over `PaywallBenefit.allCases` rather than written in order here,
        // so the order lives in exactly one place - the enum's case order, which is
        // also what the analytics `position` indexes into. An exhaustive switch
        // means a row added to the enum is a compile error until it is drawn.
        //
        // Each row's art is a real preview - creature sprites, the theme palettes,
        // a chart motif, the steps bar, a widget - rather than a bare SF Symbol,
        // because "show, don't tell" is the strongest thing this screen has and the
        // creatures are the product's moat. The indie-developer row is the one
        // exception, and its case says why. The tile is small, so a row's art is
        // **one** sprite, or at most a 2x2: a 3x3 renders at eleven points a cell
        // and is mush.
        return PaywallBenefit.allCases.map { benefit in
            switch benefit {
            // What the reader is paying for, so it leads. Its tile is the app's one
            // mechanic in miniature: somebody walking over a steps bar partway full.
            case .walking:
                return .init(
                    id: benefit,
                    content: .walking,
                    titleKey: "Paywall.Benefit.Walking.Title",
                    detail: Text("Paywall.Benefit.Walking.Body", bundle: .module)
                )

            case .species:
                return .init(
                    id: benefit,
                    content: .creatures(Array(creatures.prefix(1)), columns: 1),
                    titleKey: "Paywall.Benefit.Species.Title",
                    detail: Text("Paywall.Benefit.Species.Body \(store.speciesCount)", bundle: .module)
                )

            // A widget tile with a creature on the theme water the real widget draws,
            // and a watch beside it - the two places the walking shows up without the
            // app being opened.
            case .widgetAndWatch:
                return .init(
                    id: benefit,
                    content: .glance(PaywallShowcase.glanceSprite, theme: .freshwater),
                    titleKey: "Paywall.Benefit.WidgetAndWatch.Title",
                    detail: Text("Paywall.Benefit.WidgetAndWatch.Body", bundle: .module)
                )

            // Every biome, Freshwater included: nothing is free any more, so the
            // strip draws one band per theme, in the order the sentence beside it
            // lists them.
            case .themes:
                return .init(
                    id: benefit,
                    content: .gradientBands(SpeciesTheme.allCases.map(\.galleryGradientColors)),
                    titleKey: "Paywall.Benefit.Themes.Title",
                    detail: Text("Paywall.Benefit.Themes.Body", bundle: .module)
                )

            case .encyclopedias:
                return .init(
                    id: benefit,
                    content: .creatures(Array(creatures.dropFirst().prefix(1)), columns: 1),
                    titleKey: "Paywall.Benefit.Encyclopedias.Title",
                    detail: Text("Paywall.Benefit.Encyclopedias.Body", bundle: .module)
                )

            case .stats:
                return .init(
                    id: benefit,
                    content: .miniBars,
                    titleKey: "Paywall.Benefit.Stats.Title",
                    detail: Text("Paywall.Benefit.Stats.Body", bundle: .module)
                )

            // The one tile that is a symbol rather than a preview, and the one row
            // that is not something the subscription unlocks - the two go together.
            // There is nothing in the app to show for "who the money goes to", so the
            // honest picture is the heart.
            case .indieDeveloper:
                return .init(
                    id: benefit,
                    content: .heart,
                    titleKey: "Paywall.Benefit.IndieDeveloper.Title",
                    detail: Text("Paywall.Benefit.IndieDeveloper.Body", bundle: .module)
                )
            }
        }
    }

    /// The composed figures - the struck comparison and the price a month - are the
    /// yearly row's alone, and are worked out on `State` from StoreKit's numbers
    /// (`yearlyComparisonPrice`, `yearlyPerMonthPrice`).
    private var subscriptionPlanCards: some View {
        VStack(spacing: 10) {
            ForEach([SubscriptionPlan.monthly, .yearly, .lifetime], id: \.self) { plan in
                PlanCard(
                    plan: plan,
                    displayPrice: store.productInfos[plan]?.displayPrice,
                    comparisonPrice: plan == .yearly ? store.yearlyComparisonPrice : nil,
                    perMonthPrice: plan == .yearly ? store.yearlyPerMonthPrice : nil,
                    showsTrial: store.showsTrial,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }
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

    var body: some View {
        VStack(spacing: 12) {
            feedbackArea
            recoveryCard
            primaryAction
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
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
            // including the guided flow's Continue button - a flow whose
            // pages disagreed about what a primary button looks like is worse
            // than either answer on its own. Outside it nothing does: onboarding's
            // Next, the empty tank's Create and the new-tank flow's steps sit on
            // screens where the water *is* the content, and a control that recedes
            // into it is correct there.
            Button {
                store.send(.subscribeTapped)
            } label: {
                // The plain label beside the companion chosen before the prices - on the
                // tour, or on the new-tank gate's carousel - so the purchase is about
                // someone in particular without naming them in it - see
                // `ChosenCreatureLabel`.
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: Text(primaryCTAKey, bundle: .module),
                    reduceMotion: reduceMotion
                )
            }
            .glassButtonStyle(tint: .accentColor)
            // Green over accent-blue, which is the contrast a pulse wants. Tinting
            // it to the accent would make the halo the same hue as the button and
            // leave it invisible, and this is the app-wide standard preset besides.
            .attentionPulse(reduceMotion: reduceMotion)
            .disabled(store.isLoading || store.isRestoring)
            // The creature the button carries, in words, for VoiceOver: the disc is
            // decorative. Empty, and so silent, when nothing was chosen.
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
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

    /// **The button says what the tap does, and nothing else.** "Start my free
    /// week" while the yearly plan's trial is on offer, "Subscribe" on a recurring
    /// plan without one, and "Buy Lifetime access" on Lifetime.
    ///
    /// It carried the feeling for a release - "Bring my companion home", and on
    /// Lifetime "Give my companion a forever home" - and that was the problem with
    /// it: a label that names an emotional moment says nothing about what the
    /// person gets or what happens when they tap, and on the one button that costs
    /// money that is the only thing it has to say. The feeling lives on the first
    /// page, where the reader chooses a companion, and the chosen creature still
    /// rides this button as a picture. Before that the label was "Unlock every
    /// creature", and "Start free trial" before that.
    ///
    /// **The trial label follows `showsTrial`, exactly as the plan row and the
    /// relief line do**, so an Apple ID that has used its free week is never
    /// offered one on the button while the row above has already withdrawn it.
    private var primaryCTAKey: LocalizedStringKey {
        switch store.selectedPlan {
        case .yearly:   return store.showsTrial ? "Paywall.CTA.Subscribe.Trial" : "Paywall.CTA.Subscribe.Recurring"
        case .monthly:  return "Paywall.CTA.Subscribe.Recurring"
        case .lifetime: return "Paywall.CTA.Subscribe.Lifetime"
        }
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

/// The bundled-catalog showcase the benefit rows' tiles draw from. Fixed content,
/// not user data, so one instance for the file.
///
/// The guided flow's opening page used to draw a 3×3 of these creatures too. It
/// runs the whole roster past in a carousel now (`CreatureCarouselRoster`), so this is
/// the benefit rows' alone - the prices page's, and the walk page's collection row.
enum PaywallShowcase {

    /// One bundled-catalog instance for resolving the benefit rows' fixed
    /// showcase creatures (not dynamic user data).
    static let speciesRepo = BundledSpeciesRepository()

    /// The creatures the benefit rows' tiles show, sliced by position: the first
    /// is the species row's single sprite and the second the encyclopedias
    /// row's. Chosen for square-cell fit - compact, round shapes, measured by
    /// hero aspect ratio; a long body like the viperfish's (2.6:1) shrinks to
    /// nothing in a 48pt tile.
    static let species: [Species] = [
        "octopus",
        "giant-squid",
    ].compactMap { speciesRepo.species(id: $0) }

    /// `species` as tile cells, which the benefit rows slice.
    static let speciesSprites: [PaywallSpriteSpec] = species.map { PaywallSpriteSpec(species: $0) }

    /// The creature in the widget-and-watch tile: the betta, which is what the tour's
    /// home-screen page puts on its widget, so the tile is a widget the reader has
    /// already seen. Freshwater's water behind it, for the same reason.
    static let glanceSprite: PaywallSpriteSpec? = speciesRepo.species(id: "betta").map {
        PaywallSpriteSpec(species: $0)
    }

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

/// The guided shape of the sheet: sell the creature, show the reader's walk against their plan,
/// offer the free week, promise the reminder before it ends, then show the prices - leaving the
/// carousel out after a tour that chose its companion on its own page, and both trial pages out
/// where the free week cannot be started (`State.guidedSteps`). The `.plans` page is the standard
/// content under the same purchase bar, so the two shapes share every card, every price line and
/// the CTA. Marked `internal` so the snapshot suite can render it, as it does
/// `PaywallScreenContent`.
///
/// **One page at a time, moved only by its own button, and back by the arrow.** It was a paged
/// `TabView` with dots under every page and a swipe between them, and the swipe and the dots went
/// together: a reader moves on by the button that says what the next page is for, as they did
/// through the whole tour before it, and the page ends where its button is instead of above a row
/// of dots it had to leave room for. A page arrives with a horizontal push, a cross-fade under
/// Reduce Motion (`PaywallPushTransition`), and every page but the first carries a back arrow in
/// the navigation bar. VoiceOver's focus moves to each page's title as it arrives.
struct PaywallGuidedContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool
    @AccessibilityFocusState private var focusedStep: PaywallFeature.GuidedStep?

    /// How long a move between pages takes: the push, or the cross-fade under Reduce Motion. The
    /// tour's own, so the paywall moves as the pages before it did.
    static let moveDuration: Double = 0.35

    var body: some View {
        // The carousel is sized off the height of the whole screen the paywall fills, so this
        // reader ignores the container's safe area to measure all of it, and pads the pages back
        // in by exactly the insets it ignored.
        GeometryReader { proxy in
            // The page in front, and only that one: keyed by its step, so a move replaces the
            // page rather than updating it in place, and that replacement is what the push
            // animates.
            ZStack {
                page(store.step, screenHeight: proxy.size.height)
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
            // prices. It stays put while the pages move under it. **Not on the first page**:
            // there is nothing behind it, and the gate has no way out but a purchase, a restore
            // or a redeemed code.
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

    @ViewBuilder
    private func page(_ step: PaywallFeature.GuidedStep, screenHeight: CGFloat) -> some View {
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
                screenHeight: screenHeight
            )
        case .trialOffer:
            PaywallTrialOfferPage(
                store: store,
                focusedStep: $focusedStep,
                reduceMotion: reduceMotion,
                screenHeight: screenHeight
            )
        case .trialReminder:
            PaywallTrialReminderPage(store: store, focusedStep: $focusedStep)
        case .plans:
            // The standard sheet exactly, under the same pinned bar. The scroll view stops at
            // the bar rather than running under it, for the reason the standard sheet composes
            // a VStack. The hero's headline is this page's title, so it is what takes
            // VoiceOver's focus on arrival.
            VStack(spacing: 0) {
                ScrollView {
                    PaywallScreenContent(store: store, reduceMotion: reduceMotion, focusedStep: $focusedStep)
                }

                PaywallPurchaseBar(store: store, reduceMotion: reduceMotion)
            }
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

/// "Have a code? Redeem it" - opens Apple's offer-code sheet. Drawn in three places,
/// under Continue on the carousel and on the walk page and under Restore, and styled
/// like Restore so they read as the same kind of control: a quiet way in for
/// someone who should not be paying here. A text link rather than a button with
/// weight of its own, so it does not suggest a discount to anyone without a code.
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
/// nobody, and the fewer words there are, the more of them get read. The trial has
/// a page to itself after the walk page (`PaywallTrialOfferPage`), and is promised again
/// on the prices page, on the yearly plan's row and in the line under the purchase
/// button.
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

                // On this page as well as under Restore, because the first page is where
                // most people leave: of the first twelve real installs to see this flow after
                // onboarding, when it opened here, seven closed it before reaching the plans.
                // Anyone holding a code is shown this flow, since it only skips people who are
                // already premium, so a link on the last page alone would miss most of them.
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
/// backdrop: an opaque system-background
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

enum PaywallTileContent {
    /// A grid of creature hero sprites. The prices page's rows draw one; the walk
    /// page's collection row draws a 2×2, which is the cap.
    case creatures([PaywallSpriteSpec], columns: Int)
    /// Stacked lit theme bands, one per biome.
    case gradientBands([[Color]])
    /// A decorative bar motif for the advanced-stats tile.
    case miniBars
    /// Somebody walking over a steps bar partway full, for the walking row.
    case walking
    /// A creature's first stage and its last, for the walk page's growing row.
    case growth(Species)
    /// A small widget with a creature on it and a watch beside it, on the water
    /// of `theme`, for the widget-and-watch rows. `nil` falls back to the
    /// widget's water alone.
    case glance(PaywallSpriteSpec?, theme: SpeciesTheme)
    /// A heart, for the indie-developer row - the only row with nothing in the app
    /// to preview.
    case heart
}

/// One cell of a `PaywallCreatureGrid`: a species, in its own colouring.
struct PaywallSpriteSpec: Identifiable {
    let species: Species

    var id: String { species.id }
}

private struct PaywallBenefitSpec: Identifiable {
    let id: PaywallBenefit
    let content: PaywallTileContent
    let titleKey: LocalizedStringKey
    /// Already a `Text` rather than a key, because the species row interpolates
    /// a catalog count - read from the bundled catalog so no number on this
    /// screen can drift from its source.
    let detail: Text
}

/// One benefit: a 60pt preview tile, its name, and a sentence.
///
/// The tile is where the old "A peek at what's inside" grid's art went, so the
/// row carries both halves of what used to be two sections. Its art is capped at
/// one sprite or a 2×2 for a reason the grid did not have: 48pt of drawable area
/// puts a 3×3 at eleven points a cell.
///
/// **The walk page draws its three rows with it too**, at a 52pt tile, so the two
/// pages' rows are one kind of thing. Its title is a `Text` rather than a key for
/// that page, whose rows name the reader's companion.
struct PaywallBenefitRow: View {

    let content: PaywallTileContent
    let title: Text
    let detail: Text
    /// The tile's side, the tile's own 6pt padding included.
    var tileSide: CGFloat = 60

    var body: some View {
        HStack(spacing: 12) {
            tile

            VStack(alignment: .leading, spacing: 2) {
                title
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
            .frame(width: tileSide, height: tileSide)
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
        case .miniBars:
            PaywallMiniBars()
        case .walking:
            PaywallWalkingTile()
        case let .growth(species):
            PaywallGrowthTile(species: species)
        case let .glance(sprite, theme):
            PaywallGlanceTile(sprite: sprite, theme: theme)
        case .heart:
            Image(systemName: "heart.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.pink)
                // Inset past the tile's own padding, so the heart sits at about the
                // size of a single creature sprite rather than filling the tile.
                .padding(8)
        }
    }
}

/// A grid of creature hero sprites - the "show, don't tell" preview of the
/// species roster and the encyclopedias. Falls back to a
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

/// Stacked underwater-scene bands, one per biome - the biomes row's tile. Each
/// band lifts a real palette out of a flat swatch with a surface light + drifting
/// bubbles, so it reads as a lit scene rather than a dull rectangle.
private struct PaywallGradientBands: View {

    let bands: [[Color]]

    var body: some View {
        // 3pt gaps where the four-band strip had 4pt. Five bands at 4pt would be
        // 6.4pt each in the tile's 48pt; at 3pt they are 7.2pt, which keeps the
        // band-to-gap proportion the strip had with four.
        VStack(spacing: 3) {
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

/// The walking row's tile: a walking figure over a steps bar partway full - the
/// tank's own bar, which is the one thing walking fills. Decorative, not the
/// reader's data; their own numbers are in the hero over the prices.
private struct PaywallWalkingTile: View {

    var body: some View {
        VStack(spacing: 5) {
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
            .frame(height: 6)
        }
        .padding(.horizontal, 3)
    }
}

/// The widget-and-watch rows' tile: a widget - a creature on the theme water the
/// real widget draws - with a watch beside it. Drawn rather than rendered from the
/// widget's own view, which lives in a target this leaf does not link, and at 48pt
/// a picture of a widget is all the tile can hold anyway.
///
/// **The water is the creature's biome's**: Freshwater's behind the prices page's
/// betta, and on the walk page the companion's own, so the tile is the widget that
/// reader would really place.
private struct PaywallGlanceTile: View {

    let sprite: PaywallSpriteSpec?
    let theme: SpeciesTheme

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // The widget, inset from the corner the watch sits in so the two read as
            // two things rather than one.
            ThemeBackdrop(theme)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay { creature.padding(5) }
                .padding(.trailing, 9)
                .padding(.bottom, 9)

            Image(systemName: "applewatch")
                .resizable()
                .scaledToFit()
                .frame(width: 15, height: 15)
                .foregroundStyle(.primary)
                .padding(3)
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
    /// The yearly price a month - "$2.50" - on the line under the yearly price.
    /// `nil` on every other plan, and on yearly until its product has been
    /// fetched. Composed from StoreKit's numbers, like `comparisonPrice`.
    let perMonthPrice: String?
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
    /// **The yearly card carries the free week across its top** while it is on
    /// offer (`trialStrip`), and under its price what it comes to a month - see
    /// `priceBlock`.
    ///
    /// **The badge has three placements and `ViewThatFits` picks** (`BadgePlacement`).
    /// Inline, the reference arrangement, needs the title, the struck comparison, the
    /// badge and the price side by side: by estimate a 6.9-inch phone has room for it
    /// in English, Spanish and Chinese, a 6.3-inch one in Japanese, and no phone in
    /// German, French, Italian or Portuguese. Beside the title is the second choice,
    /// and what most phones get: the shorter languages on every phone, the four long
    /// ones from a 6.3-inch phone up. Under the caption is the floor, which the long
    /// languages take on the narrower phones. The radio stays left and the price
    /// right in all three, so the row never stops reading as a plan row.
    ///
    /// **The struck comparison is in the fit query, and that is a fix.** It was taken
    /// out of it with the caption, but the caption wraps and the comparison cannot -
    /// it is `fixedSize`, a price may not wrap - so the query chose the inline
    /// arrangement on a 375 pt phone with the comparison 25 pt wider than the column
    /// it was put in, and it ran under the badge. The price a month widened the price
    /// column by another 16 pt, which would have done the same on the commonest
    /// phones. The caption stays out of the query (`idealWidth: 0`): it is meant to
    /// wrap, and the title and the comparison, which must not, are what the query
    /// should measure.
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                // Holds the strip's room inside the card, so the row sits under it -
                // the strip itself is drawn over the button, below.
                if showsTrialStrip {
                    trialStrip
                        .hidden()
                        .accessibilityHidden(true)
                }

                ViewThatFits(in: .horizontal) {
                    row(.inline)
                    row(.besideTitle)
                    row(.underCaption)
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The selected row takes an accent wash *under* the glass, which is
            // where a selection tint belongs. The snapshot / Reduce-Transparency
            // fallback replaces that whole layer with an opaque fill and so hides
            // it - acceptable, and not a coverage regression, because the 2pt
            // accent border below is the appearance-independent cue and is what
            // the baselines have always shown.
            .background {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.12 : 0))
            }
            // Liquid Glass card (iOS 26); the selection stroke overlay below
            // marks the chosen plan.
            .glassSurface(in: RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous), interactive: true)
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected ? 2 : 0.5
                    )
            }
            // Full-card hit region — the glass fill (unlike the old opaque
            // material background) isn't hit-testable across the empty part of
            // the full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        // On the button itself, before the strip's overlay: an identifier on the two
        // together would be handed down and replace the strip's.
        .accessibilityIdentifier(AccessibilityID.Paywall.plan(plan))
        // Announce selection as a trait (VoiceOver: "…, selected") rather than reading the
        // decorative circle glyph, which is hidden above.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        // **Over the button rather than inside it**, so the strip is an element of its own
        // that a test can find by its id: a button reads its whole label as one element, and
        // an identifier inside it is lost. Taps fall through to the button, so the whole card
        // still selects the plan and its glass still answers the press. Like the selection
        // stroke, it is drawn over the glass rather than in it, so that press moves the card
        // under it and not the strip.
        .overlay(alignment: .top) {
            if showsTrialStrip {
                trialStrip
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(AccessibilityID.Paywall.plansTrialStrip)
                    // Read before the row it heads.
                    .accessibilitySortPriority(1)
            }
        }
    }

    private static let cornerRadius: CGFloat = 16

    /// Where the saving badge sits - see `body`. Rows without a badge draw the same
    /// in all three, so the first always fits.
    private enum BadgePlacement {
        /// Between the leading column and the price, centred on the row.
        case inline
        /// On the title's line.
        case besideTitle
        /// Under the caption.
        case underCaption
    }

    private func row(_ placement: BadgePlacement) -> some View {
        // No `Spacer` between the columns: the caption is greedy, so the leading
        // column already absorbs the slack, and a Spacer would only add another
        // of the HStack's gaps to the width the fit query has to clear.
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                if placement == .besideTitle, let badgeKey {
                    HStack(spacing: 8) {
                        title
                        badge(badgeKey)
                    }
                } else {
                    title
                }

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

                if placement == .underCaption, let badgeKey {
                    badge(badgeKey)
                }
            }

            if placement == .inline, let badgeKey {
                badge(badgeKey)
            }

            priceBlock
        }
    }

    private var title: some View {
        Text(titleKey, bundle: .module)
            .font(.title3.bold())
            .foregroundStyle(.primary)
            // Naturally sized and unwrappable, so it is one of the things the fit
            // query is actually asking about. It still truncates in the floor
            // arrangement, which is the floor rather than a bug.
            .lineLimit(1)
    }

    /// Whether this card carries the free week across its top: the yearly plan, while
    /// the trial is on offer.
    private var showsTrialStrip: Bool {
        plan == .yearly && showsTrial
    }

    /// "7 DAYS FREE" across the top of the yearly card - the reference app's strip, in the
    /// accent where it draws black, so it reads as the card's own rather than as a banner
    /// laid over it. It is what carries the free week on the row now, which is why the
    /// caption under the plan's name says how it is billed instead.
    ///
    /// **Uppercased by the view, not in the catalog**, so VoiceOver reads the words rather
    /// than letters. The accent whether or not the card is selected, as the saving badge
    /// is: it says what the plan offers, not which plan is picked.
    private var trialStrip: some View {
        Text("Paywall.Plan.Yearly.TrialStrip", bundle: .module)
            .font(.caption.bold())
            .textCase(.uppercase)
            .kerning(0.6)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.vertical, 5)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: Self.cornerRadius,
                    topTrailingRadius: Self.cornerRadius,
                    style: .continuous
                )
                .fill(Color.accentColor)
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
    /// may not do - and, for that reason, measured by the fit query (`body`).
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
            .frame(maxWidth: .infinity, alignment: .leading)
            // One phrase rather than two numerals and a hidden glyph. It says the
            // actual price first, because that is the one a listener needs.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("Paywall.Plan.Yearly.CompareAccessibility \(displayPrice) \(comparisonPrice)", bundle: .module)
            )
        }
    }

    /// The price and its period, right-aligned, and on the yearly row what the year
    /// comes to a month. `fixedSize` horizontally because this is the one thing in the
    /// row that may never compress or wrap - a truncated price is worse than a
    /// truncated anything else here.
    ///
    /// **The billed price stays the larger figure.** Apple's guidance for
    /// subscriptions wants the amount actually billed to be the most prominent price,
    /// with a per-month figure subordinate, so "$2.50 / month" sits under "/ year" in
    /// the footnote size rather than taking the price's place, as the reference app's
    /// row does.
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

            if let perMonthPrice {
                Text("Paywall.Plan.Yearly.PerMonth \(perMonthPrice)", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 2)
                    // "/ month" is read as "slash month" too.
                    .accessibilityLabel(
                        Text("Paywall.Plan.Yearly.PerMonth.Accessibility \(perMonthPrice)", bundle: .module)
                    )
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
            // and the arrangement fallbacks exist so it never has to.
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

    /// The one-line term under the plan's name. **The yearly row's says how it is
    /// billed, trial or not**: it said "7-day free trial." while the trial was on offer,
    /// and the strip across the card's top says that now - "7 DAYS FREE" over "7-day free
    /// trial." was the same words twice, one line apart. The row still carries its trial on
    /// its own, in the strip, and drops it the moment StoreKit says the Apple ID is no longer
    /// eligible, exactly as every other mention does.
    private var captionKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Caption"
        case .yearly:   return "Paywall.Plan.Yearly.Caption"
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
        store: Store(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        }
    )
}
