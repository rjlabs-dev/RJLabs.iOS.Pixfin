import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Paywall
import SharedUI
import SwiftUI

/// Weekly stats — rolling-7-day daily steps + daily water-log counts shown
/// as two stacked bar charts inside a single card, each with its own 7-day
/// average. Presented as a sheet
/// from the Home tab's Stats pill. Single entry point; the share
/// button renders a weekly-summary card through `SharingService`.
///
/// Steps half: gated on readable steps. A probe that reads no steps, or a
/// thrown read, falls back to a "Connect Apple Health" prompt that
/// opens the Health app - except when the read could not open Health's
/// store at all, which waits for the next return rather than prompting.
/// Water half: always renders from `HydrationRepository.dailyCounts(from:to:)`
/// regardless of HealthKit state.
@Reducer
public struct StatsFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        var dailySteps: [DayCount]
        var dailyWater: [DayCount]
        var isLoadingSteps: Bool
        var isLoadingWater: Bool
        var stepsAccess: StepsAccess
        var windowStart: Date
        var windowEnd: Date
        var errorAlert: ErrorAlert.State
        var reduceMotion: Bool
        /// App-wide premium entitlement — written only by `SubscriptionService`;
        /// Stats reads it to gate the premium cards (Monthly average, and the
        /// locked cards to come).
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Archived-tank roster — drives the premium "Tank records" card. In
        /// memory already (no fetch); the card derives its records on the fly.
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        /// Lifetime calendar days with tracked activity - the figure the screen
        /// opens on. It used to be printed on the tank's quick-stat pill that opens
        /// this screen, and moved here when the pills lost their captions: an
        /// uncaptioned number beside a day counter reading "Day 1" was two different
        /// facts wearing the same digit. In memory already, like the roster above,
        /// so the header needs no fetch.
        @Shared(.daysActive) var daysActive: Set<DayKey>
        /// Premium "Monthly average" data — daily-average steps and water logs
        /// per month for the trailing 12 months. Only fetched for subscribers;
        /// empty otherwise.
        var monthlySteps: [MonthAverage]
        var monthlyWater: [MonthAverage]
        var isLoadingMonthlySteps: Bool
        var isLoadingMonthlyWater: Bool
        /// Premium "Activity calendar" — a month heatmap. Both metrics for the
        /// displayed month are fetched so the Steps/Water toggle is instant; the
        /// toggle itself is a binding (no fetch). Only fetched for subscribers.
        var calendarMetric: CalendarMetric
        var calendarMonthStart: Date
        var calendarToday: DayKey
        var calendarSteps: [DayCount]
        var calendarWater: [DayCount]
        var isLoadingCalendar: Bool
        /// Premium "Personal bests" — all-time records per metric (best day,
        /// best week, longest + current streak). Fetched only for subscribers.
        var stepsBests: MetricBests
        var waterBests: MetricBests
        var isLoadingPersonalBestsSteps: Bool
        var isLoadingPersonalBestsWater: Bool
        /// One loading overlay covers the whole card until both metrics land.
        var isLoadingPersonalBests: Bool { isLoadingPersonalBestsSteps || isLoadingPersonalBestsWater }
        /// Premium "Steps & water" — average water logs on active days (hit the
        /// step goal) vs quieter days, over the last 90 days. Fetched only for
        /// subscribers.
        var stepsWaterComparison: StepsWaterComparison
        var isLoadingStepsWater: Bool
        /// The subscription paywall, presented from a locked card's Unlock CTA.
        @Presents var paywall: PaywallFeature.State?
        /// Whether this presentation of the sheet has counted the connect prompt's impression.
        ///
        /// Once per presentation rather than once per appearance, because of the locked cards.
        /// Each Unlock opens the paywall over this screen and each close reveals the screen
        /// again, so counting appearances made one visit worth as many impressions as paywalls
        /// it closed - a device log recorded six for a single visit - and put that inflation on
        /// the free users working through the locks rather than spreading it evenly. The tank's
        /// prompt can count appearances because `tank_id` dedupes them; nothing on this screen
        /// could.
        ///
        /// Never reset: the tank builds a fresh `State` for every presentation.
        var connectPromptReported: Bool

        public init() {
            // Seed with Date() — the reducer recomputes from
            // @Dependency(\.date.now) when .onLoad fires, so callers
            // never see this initial value on screen. Tests construct
            // State() and immediately send .onLoad under a controlled
            // clock.
            let calendar = Calendar.current
            let todayStart = calendar.startOfDay(for: Date())
            self.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            self.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            self.dailySteps     = []
            self.dailyWater     = []
            self.isLoadingSteps = false
            self.isLoadingWater = false
            self.stepsAccess    = .unknown
            self.errorAlert     = ErrorAlert.State()
            self.reduceMotion   = false
            self.monthlySteps = []
            self.monthlyWater = []
            self.isLoadingMonthlySteps = false
            self.isLoadingMonthlyWater = false
            self.calendarMetric = .steps
            self.calendarMonthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
            self.calendarToday = DayKey(todayStart, calendar: calendar)
            self.calendarSteps = []
            self.calendarWater = []
            self.isLoadingCalendar = false
            self.stepsBests = .empty
            self.waterBests = .empty
            self.isLoadingPersonalBestsSteps = false
            self.isLoadingPersonalBestsWater = false
            self.stepsWaterComparison = .empty
            self.isLoadingStepsWater = false
            self.connectPromptReported = false
        }
    }

    /// HealthKit access state for the steps half. `granted` covers both
    /// "got samples" and "got an empty array while steps are readable" — an
    /// empty chart is not the Connect prompt. `denied` covers both
    /// "the probe read no steps" (steps-read is off, regardless of water-write)
    /// and "dailySteps threw" - no steps access looks like no data to the user,
    /// and the Connect prompt is friendlier than an error alert.
    public enum StepsAccess: Equatable, Sendable {
        /// Not probed yet: the load's own probe is still in flight.
        case unknown
        case granted
        case denied
        /// Asked, and Health's store could not be opened - the device was locked -
        /// so the answer is neither granted nor denied. Draws like a load still in
        /// flight rather than the prompt, which would send someone to fix a
        /// permission that may well be on, and the next return to the foreground
        /// reloads the screen.
        ///
        /// Apart from `unknown` because the two differ in what a return should do:
        /// an `unknown` screen already has a probe on its way, and an `unavailable`
        /// one has nothing coming until something asks again.
        case unavailable

        /// What an answer about steps access draws on this screen.
        ///
        /// The one statement of which answers become the Connect prompt, shared by the two
        /// places an answer lands: the steps check, and a failed steps read. Two copies of the
        /// mapping could disagree about exactly the answers the prompt's impression is counted
        /// on.
        ///
        /// A failed steps read comes through `StepsReadAccess(readFailure:)`, which classifies
        /// the throw the way a probe answers: a locked store is `unknown`, anything else
        /// `notReadable`.
        init(answer: StepsReadAccess) {
            switch answer {
            case .readable:    self = .granted
            case .notReadable: self = .denied
            case .unknown:     self = .unavailable
            }
        }
    }

    // MARK: Action

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)

        case onLoad
        /// Re-probe steps access after the app returns to the foreground: the sheet
        /// loaded once, and its Connect prompt sends the user to the Health app and
        /// straight back to it. Cheap by construction - it asks only while the prompt
        /// is showing, and reloads only when the answer has changed. A screen whose
        /// load found Health's store locked reloads outright.
        case refreshStepsAccess
        case stepsAccessRefreshed(StepsReadAccess)
        /// The `.onLoad` fetches again, without the screen announcement. Reached from a
        /// denied → readable flip, and from a return to a screen whose load found
        /// Health's store locked: either way every steps-backed card loaded nothing
        /// usable, so re-fetching the weekly chart alone would leave the premium
        /// cards showing it.
        case reload
        case stepsAuthChecked(StepsReadAccess)
        case loadStepsCompleted(Result<[DayCount], Error>)
        case loadWaterCompleted(Result<[DayCount], Error>)
        case loadMonthlyStepsCompleted(Result<[MonthAverage], Error>)
        case loadMonthlyWaterCompleted(Result<[DayCount], Error>)
        case loadCalendarStepsCompleted(Result<[DayCount], Error>)
        case loadCalendarWaterCompleted(Result<[DayCount], Error>)
        case loadPersonalBestStepsCompleted(Result<[DayCount], Error>)
        case loadPersonalBestWaterCompleted(Result<[DayCount], Error>)
        case loadStepsWaterCompleted(Result<StepsWaterComparison, Error>)

        case closeTapped
        case shareTapped
        case connectAppleHealthTapped
        /// The connect prompt is in front of someone for the first time in this presentation
        /// of the sheet. Analytics only, sent by the reducer once it has marked the count, which
        /// the analytics closure could not do: it runs before the reducer (see
        /// `State.connectPromptReported`).
        case connectPromptAppeared
        /// Which premium card's Unlock CTA was tapped. It names the card on
        /// `stats_unlock_tapped` AND becomes the paywall's `lockedStatsCard`, so
        /// the tap and the presentation it opens report the same five tokens out
        /// of one enum. `PaywallStatsCard` rather than a local type because
        /// `Paywall` is a leaf that imports no feature target and so cannot be
        /// handed this screen's own vocabulary.
        case unlockTapped(PaywallStatsCard)
        case calendarPreviousMonthTapped
        case calendarNextMonthTapped
        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on the
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        case reduceMotionChanged(Bool)

        case paywall(PresentationAction<PaywallFeature.Action>)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    // MARK: Dependencies

    @Dependency(\.healthKitService)    var healthKitService
    @Dependency(\.hydrationRepository) var hydrationRepository
    @Dependency(\.sharingService)      var sharingService
    @Dependency(\.date.now)            var now

    // MARK: Body

    /// Tier decides what this screen *is*: one free card over five locked ones, or six live
    /// ones. Without it on the impression, `stats_unlock_tapped` is a count with no
    /// denominator that can distinguish the audience that could tap from the one that
    /// could not.
    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .statsViewed,
            properties: [.isPremium: .bool(state.entitlement.isPremium)]
        ))
    }

    /// The connect prompt's impression, when this presentation of the sheet owes one: the prompt
    /// drawn, no paywall covering it, and nothing counted yet. Returned as its own action for
    /// the analytics to map, because the count remembers and the analytics closure, which runs
    /// before the reducer, cannot write down that it counted.
    ///
    /// Called from every place the prompt can come into view: the steps check and a failed
    /// steps read, which put it up, and the reveal after a paywall closes, which is the first
    /// time a prompt that went up behind that paywall is in front of anyone. Every later reveal
    /// finds it counted, which is what keeps a visit through five locked cards to one.
    private static func connectPromptImpression(_ state: inout State) -> Effect<Action> {
        guard state.stepsAccess == .denied, state.paywall == nil, !state.connectPromptReported else {
            return .none
        }
        state.connectPromptReported = true
        return .send(.connectPromptAppeared)
    }

    /// The prompt's tap and its impression share one payload, so the tap rate splits the way
    /// its denominator does. `is_premium` because the tier decides how many cards draw the
    /// prompt: a free user's premium cards are locked, so theirs is one card, where a
    /// subscriber's is up to five.
    static func connectHealthCommand(_ id: AnalyticsEventId, state: State) -> AnalyticsCommand {
        .track(.init(id: id, properties: [.isPremium: .bool(state.entitlement.isPremium)]))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad, .reload:
                let calendar = Calendar.current
                let todayStart = calendar.startOfDay(for: now)
                let windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
                let windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
                state.windowStart   = windowStart
                state.windowEnd     = windowEnd
                state.isLoadingSteps = true
                state.isLoadingWater = true

                var effects: [Effect<Action>] = [
                    .run { [healthKitService] send in
                        await send(.stepsAuthChecked(healthKitService.stepsReadAccess()))
                    },
                    .run { [hydrationRepository, windowStart, windowEnd] send in
                        await send(.loadWaterCompleted(Result {
                            try await hydrationRepository.dailyCounts(
                                from: windowStart,
                                to: windowEnd
                            )
                        }))
                    },
                ]
                // Monthly average is a premium card — only the subscriber path
                // fetches it; free users see a locked placeholder, so there's
                // nothing to fetch. Steps + water are two parallel loads.
                if state.entitlement.isPremium {
                    state.isLoadingMonthlySteps = true
                    state.isLoadingMonthlyWater = true
                    effects.append(loadMonthlyStepsEffect())
                    effects.append(loadMonthlyWaterEffect())

                    // Activity calendar — current month, both metrics (so the
                    // Steps/Water toggle is instant). `calendarToday` rings today.
                    let monthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
                    state.calendarMonthStart = monthStart
                    state.calendarToday = DayKey(todayStart, calendar: calendar)
                    state.isLoadingCalendar = true
                    effects.append(contentsOf: calendarEffects(monthStart: monthStart))

                    // Personal bests — two all-time daily series (steps + water);
                    // each completion derives best day / best week / streak.
                    state.isLoadingPersonalBestsSteps = true
                    state.isLoadingPersonalBestsWater = true
                    effects.append(loadPersonalBestStepsEffect())
                    effects.append(loadPersonalBestWaterEffect())

                    // Steps & water — pairs the last 90 days and buckets average
                    // water by activity level (one effect: both series + compute).
                    state.isLoadingStepsWater = true
                    effects.append(loadStepsWaterEffect())
                }
                return .merge(effects)

            case .refreshStepsAccess:
                switch state.stepsAccess {
                case .denied:
                    // The prompt is up, so the user may just have fixed it in Health.
                    return .run { [healthKitService] send in
                        await send(.stepsAccessRefreshed(healthKitService.stepsReadAccess()))
                    }
                case .unavailable:
                    // The load found Health's store locked, so nothing on the steps side
                    // holds an answer - the premium cards' reads failed against the same
                    // locked store - and the whole load is what has to run again, not
                    // just the probe.
                    return .send(.reload)
                case .unknown, .granted:
                    // A granted screen has nothing to gain, and an unknown one has its
                    // launch probe still in flight.
                    return .none
                }

            case let .stepsAccessRefreshed(stepsAccess):
                // Still unreadable is the common answer - the user opened Health and
                // changed nothing - and it costs one read rather than a reload. A locked
                // store answers nothing, so the prompt keeps the denial it last had.
                guard stepsAccess == .readable, state.stepsAccess == .denied else { return .none }
                return .send(.reload)

            case let .stepsAuthChecked(stepsAccess):
                // `stepsAccess` is `HealthKitService.stepsReadAccess()` - a
                // real steps read, NOT the dietaryWater write proxy. The card
                // must reflect steps access specifically: a user can grant
                // water-write while denying steps-read (independent toggles in
                // Health), so the write permission can't stand in for it.
                //
                // What the answer draws comes from `StepsAccess(answer:)`, the mapping a failed
                // steps read shares. An answer that puts the prompt up may owe this
                // presentation's impression of it.
                state.stepsAccess = StepsAccess(answer: stepsAccess)
                switch stepsAccess {
                case .readable:
                    return .run { [healthKitService, from = state.windowStart, to = state.windowEnd] send in
                        await send(.loadStepsCompleted(Result {
                            try await healthKitService.dailySteps(from: from, to: to)
                        }))
                    }
                case .notReadable:
                    state.isLoadingSteps = false
                    return Self.connectPromptImpression(&state)
                case .unknown:
                    // Health's store was locked, so the read answered nothing. The steps
                    // half keeps its loading state rather than the prompt, and the next
                    // return to the foreground reloads it.
                    return .none
                }

            case .loadStepsCompleted(.success(let counts)):
                state.isLoadingSteps = false
                state.dailySteps = counts
                return .none

            case let .loadStepsCompleted(.failure(error)):
                // Classified the way a probe answers, through the same mapping the probe's
                // own answer takes. A read that failed because the store locked between the
                // probe and this fetch is the same open question as a locked probe, not a
                // denial, so it waits the same way, with `isLoadingSteps` still set.
                state.stepsAccess = StepsAccess(answer: StepsReadAccess(readFailure: error))
                guard state.stepsAccess == .denied else { return .none }
                // Silent fallback. A failed read looks like no access from
                // the user's POV - the Connect prompt is the friendlier
                // surface than an error alert. Water-side failures get the
                // alert because there's no authorization layer to blame.
                state.isLoadingSteps = false
                return Self.connectPromptImpression(&state)

            case .loadWaterCompleted(.success(let counts)):
                state.isLoadingWater = false
                state.dailyWater = counts
                return .none

            case .loadWaterCompleted(.failure):
                state.isLoadingWater = false
                return .send(.errorAlert(.show(
                    title: StatsFeature.errorTitle,
                    message: StatsFeature.waterLoadFailedMessage
                )))

            case .loadMonthlyStepsCompleted(.success(let averages)):
                state.isLoadingMonthlySteps = false
                state.monthlySteps = averages
                return .none

            case .loadMonthlyStepsCompleted(.failure):
                // Premium-only secondary chart; a failed read just leaves it
                // empty (the card shows its empty state). No alert.
                state.isLoadingMonthlySteps = false
                return .none

            case .loadMonthlyWaterCompleted(.success(let daily)):
                // Aggregate the 12-month daily counts into one daily-average per
                // month (mirrors the steps side's HealthKit aggregation).
                state.isLoadingMonthlyWater = false
                state.monthlyWater = Self.monthlyWaterAverages(fromDaily: daily)
                return .none

            case .loadMonthlyWaterCompleted(.failure):
                state.isLoadingMonthlyWater = false
                return .none

            case .loadCalendarStepsCompleted(.success(let counts)):
                state.calendarSteps = counts
                state.isLoadingCalendar = false
                return .none

            case .loadCalendarStepsCompleted(.failure):
                state.isLoadingCalendar = false
                return .none

            case .loadCalendarWaterCompleted(.success(let counts)):
                state.calendarWater = counts
                state.isLoadingCalendar = false
                return .none

            case .loadCalendarWaterCompleted(.failure):
                state.isLoadingCalendar = false
                return .none

            case .loadPersonalBestStepsCompleted(.success(let counts)):
                state.isLoadingPersonalBestsSteps = false
                state.stepsBests = Self.metricBests(
                    from: counts,
                    streakThreshold: Self.stepsStreakThreshold,
                    now: now
                )
                return .none

            case .loadPersonalBestStepsCompleted(.failure):
                // Denied / failed read — leave records empty; the steps half
                // shows the Connect prompt (driven by the shared stepsAccess).
                state.isLoadingPersonalBestsSteps = false
                state.stepsBests = .empty
                return .none

            case .loadPersonalBestWaterCompleted(.success(let counts)):
                state.isLoadingPersonalBestsWater = false
                state.waterBests = Self.metricBests(
                    from: counts,
                    streakThreshold: Self.waterStreakThreshold,
                    now: now
                )
                return .none

            case .loadPersonalBestWaterCompleted(.failure):
                state.isLoadingPersonalBestsWater = false
                return .none

            case .loadStepsWaterCompleted(.success(let comparison)):
                state.isLoadingStepsWater = false
                state.stepsWaterComparison = comparison
                return .none

            case .loadStepsWaterCompleted(.failure):
                // Usually a denied steps read (the buckets are step ranges) —
                // the card shows the Connect prompt via the shared stepsAccess.
                state.isLoadingStepsWater = false
                return .none

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .shareTapped:
                // Render the stats summary card and present the share sheet.
                // Free users share the weekly-only card; subscribers also get
                // the all-time records section. Fire-and-forget — no follow-up
                // action; analytics is tracked in the `.analytics` modifier.
                let records = state.entitlement.isPremium
                    ? Self.shareRecords(stepsBests: state.stepsBests, galleryRecords: state.galleryRecords)
                    : []
                return .run { [steps = state.dailySteps, water = state.dailyWater, start = state.windowStart, end = state.windowEnd, records, sharingService] _ in
                    await sharingService.share(.statsSummary(StatsShareData(
                        steps: steps,
                        water: water,
                        windowStart: start,
                        windowEnd: end,
                        records: records
                    )))
                }

            case .connectAppleHealthTapped:
                // State-free: the view opens the Health app via `@Environment(\.openURL)`,
                // and the analytics closure records the tap as `stats_connect_health_tapped`.
                return .none

            case .connectPromptAppeared:
                // Reported, not acted on - `connectPromptImpression` has already marked the count.
                return .none

            case let .unlockTapped(card):
                // The card rides the presentation, not just the tap: it is the gate,
                // exactly as a locked biome is on the theme-picker route, so every
                // `paywall_*` event from here can be split by which card sent the
                // user. Without it the impression is a count of paywall views from
                // "the Stats screen" and which of the five locked cards converts is
                // unanswerable - `stats_unlock_tapped` names the card a moment
                // earlier on a different event, and nothing can stitch the two
                // together, because analytics runs with person profiles off.
                state.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: card)
                return .none

            case .calendarPreviousMonthTapped:
                let previous = Calendar.current.date(byAdding: .month, value: -1, to: state.calendarMonthStart) ?? state.calendarMonthStart
                state.calendarMonthStart = previous
                state.isLoadingCalendar = true
                return .merge(calendarEffects(monthStart: previous))

            case .calendarNextMonthTapped:
                let next = Calendar.current.date(byAdding: .month, value: 1, to: state.calendarMonthStart) ?? state.calendarMonthStart
                // Never navigate past the current month (no future data).
                guard next <= Self.startOfMonth(now) else { return .none }
                state.calendarMonthStart = next
                state.isLoadingCalendar = true
                return .merge(calendarEffects(monthStart: next))

            case let .reduceMotionChanged(value):
                state.reduceMotion = value
                return .none

            case .paywall(.presented(.delegate(.subscribed))):
                // The new entitlement is already written to
                // @Shared(.iapEntitlements) by SubscriptionService, so
                // `entitlement.isPremium` is now true — dismiss the paywall and
                // fetch the monthly data the user just unlocked.
                state.paywall = nil
                state.isLoadingMonthlySteps = true
                state.isLoadingMonthlyWater = true
                let monthStart = Self.startOfMonth(now)
                state.calendarMonthStart = monthStart
                state.calendarToday = DayKey(Calendar.current.startOfDay(for: now), calendar: .current)
                state.isLoadingCalendar = true
                state.isLoadingPersonalBestsSteps = true
                state.isLoadingPersonalBestsWater = true
                state.isLoadingStepsWater = true
                return .merge(
                    [
                        loadMonthlyStepsEffect(),
                        loadMonthlyWaterEffect(),
                        loadPersonalBestStepsEffect(),
                        loadPersonalBestWaterEffect(),
                        loadStepsWaterEffect(),
                        .send(.screenReappeared),
                    ] + calendarEffects(monthStart: monthStart)
                )

            case .paywall(.presented(.delegate(.dismissed))):
                state.paywall = nil
                return .send(.screenReappeared)

            // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
            // nothing to clear - only the announcement is owed.
            case .paywall(.dismiss):
                return .send(.screenReappeared)

            // A reveal can be the first time the connect prompt is in front of anyone - one that
            // went up while the paywall covered the screen - so it may owe this presentation's
            // impression. Every reveal after that finds it counted.
            case .screenReappeared:
                return Self.connectPromptImpression(&state)

            case .paywall:
                return .none

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        // `.analytics` last, so its map runs before every reducer under it - including the
        // presentation reducer above. On `.paywall(.dismiss)` that is what leaves the sheet
        // still in state for the dismissal event to read its entry point from; with the two
        // the other way round the swipe would report nothing. The other three presenters
        // compose in this order already.
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.stats), Self.viewedCommand(state: state)]

            // The connect prompt's impression, once per presentation of the sheet (see
            // `stats_connect_health_viewed`). The reducer decides when, and sends this, because
            // the count has to remember that it happened.
            case .connectPromptAppeared:
                return [Self.connectHealthCommand(.statsConnectHealthViewed, state: state)]

            case .connectAppleHealthTapped:
                return [Self.connectHealthCommand(.statsConnectHealthTapped, state: state)]

            // Tier, because the card is tier-adaptive: a free share is the
            // weekly chart alone, a subscriber's also carries the all-time
            // records section. Without it the two are one undifferentiated
            // count of "a stats card was shared" - and which card people think
            // is worth posting is the whole question. Mirrors
            // `gallery_roster_share_tapped`, whose own share is capped by tier.
            case .shareTapped:
                return [.track(.init(
                    id: .statsShareTapped,
                    properties: [.isPremium: .bool(state.entitlement.isPremium)]
                ))]
            // A sheet closing reveals this screen again, so announce it again.
            //
            // PostHog derives `$screen_name` from the most recent `$screen` event and stamps
            // it onto everything that follows, so without this every event recorded after a
            // sheet closes is attributed to the sheet. That is not theoretical: three
            // `settings_*` events from the App Review session on 2026-08-30 arrived carrying
            // `screen: paywall`, minutes after the paywall had gone.
            //
            // The cases below mirror, exactly, the ones the reducer nils the presentation on,
            // plus `.dismiss` for the interactive swipe that `ifLet` handles on its behalf.
            // Keep the two lists in step: a route that closes a sheet without appearing here
            // silently resumes the bug, which is why each is covered by a test case.
                // The gesture path. `.closeTapped` covers the ✕; a swipe-down never reaches
                // the paywall at all, so without this every swipe was an impression with no
                // dismissal. Read from pre-base state, where the sheet is still present, and
                // emitted on this action rather than on the follow-up so it lands while
                // `$screen_name` still reads `paywall`.
            case .paywall(.dismiss):
                guard let paywall = state.paywall else { return [] }
                return [PaywallFeature.dismissedCommand(state: paywall)]

            // The track without the screen on the reveal path, and with it on load: the view
            // event has to fire wherever the screen does, or the two stop counting the same
            // thing. Every other screen with a view event already pairs this way. The connect
            // prompt's impression deliberately does not pair with it: that counts once per
            // presentation, and the reducer sends it after these when a reveal owes it.
            case .screenReappeared:
                return [.screen(.stats), Self.viewedCommand(state: state)]

            case let .unlockTapped(card):
                return [.track(.init(
                    id: .statsUnlockTapped,
                    properties: [.card: .string(card.rawValue)]
                ))]
            default:
                return []
            }
        }
    }

    /// Premium "Monthly average" steps fetch for the trailing 12 months — an
    /// `HKStatisticsCollectionQuery` at `.month` granularity.
    private func loadMonthlyStepsEffect() -> Effect<Action> {
        let (from, to) = Self.monthlyWindow(now: now)
        return .run { [healthKitService] send in
            await send(.loadMonthlyStepsCompleted(Result {
                try await healthKitService.monthlyAverageSteps(from: from, to: to)
            }))
        }
    }

    /// Premium "Monthly average" water fetch for the trailing 12 months. The
    /// repository has the raw log locally, so we reuse `dailyCounts` over the
    /// window and aggregate per-month in `loadMonthlyWaterCompleted`.
    private func loadMonthlyWaterEffect() -> Effect<Action> {
        let (from, to) = Self.monthlyWindow(now: now)
        return .run { [hydrationRepository] send in
            await send(.loadMonthlyWaterCompleted(Result {
                try await hydrationRepository.dailyCounts(from: from, to: to)
            }))
        }
    }

    /// Aggregates a window of daily water-log counts into one daily-average per
    /// month: for each calendar month present, the month's total ÷ the number
    /// of days present (full month for past months, days-so-far for the current
    /// one — the window already excludes future days). Oldest month first.
    static func monthlyWaterAverages(fromDaily daily: [DayCount]) -> [MonthAverage] {
        var order: [DayKey] = []
        var totals: [DayKey: Int] = [:]
        var dayCounts: [DayKey: Int] = [:]
        for entry in daily {
            let monthKey = DayKey(year: entry.day.year, month: entry.day.month, day: 1)
            if dayCounts[monthKey] == nil { order.append(monthKey) }
            totals[monthKey, default: 0] += entry.count
            dayCounts[monthKey, default: 0] += 1
        }
        return order.map { key in
            let average = Int((Double(totals[key] ?? 0) / Double(max(1, dayCounts[key] ?? 1))).rounded())
            return MonthAverage(month: key, value: average)
        }
    }

    /// The trailing-12-months window: from the start of the month 11 months
    /// before the current month, to the start of tomorrow — so the current
    /// partial month's average divides by days-so-far, matching the live
    /// query's bucket clamp.
    static func monthlyWindow(now: Date) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        let startOfThisMonth = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
        let from = calendar.date(byAdding: .month, value: -11, to: startOfThisMonth) ?? startOfThisMonth
        return (from, to)
    }

    /// Activity-calendar fetch for `monthStart` — steps (HealthKit) + water
    /// (HydrationRepository) over the month window. Two parallel loads so the
    /// Steps/Water toggle has both metrics ready.
    private func calendarEffects(monthStart: Date) -> [Effect<Action>] {
        let (from, to) = Self.calendarWindow(monthStart: monthStart, now: now)
        return [
            .run { [healthKitService] send in
                await send(.loadCalendarStepsCompleted(Result {
                    try await healthKitService.dailySteps(from: from, to: to)
                }))
            },
            .run { [hydrationRepository] send in
                await send(.loadCalendarWaterCompleted(Result {
                    try await hydrationRepository.dailyCounts(from: from, to: to)
                }))
            },
        ]
    }

    /// The displayed month's window, clamped so we never query future days:
    /// `[monthStart, min(start of next month, start of tomorrow))`. Future days
    /// therefore return no `DayCount` and render as blank cells.
    static func calendarWindow(monthStart: Date, now: Date) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return (monthStart, min(nextMonth, tomorrow))
    }

    /// Start of the calendar month containing `now`.
    static func startOfMonth(_ now: Date) -> Date {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        return calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
    }

    // MARK: Personal bests

    /// Steps at/above which a day counts toward the steps streak — the daily
    /// target pace, so a streak reads as "days in a row you hit your goal".
    static let stepsStreakThreshold = 10_000
    /// Water logs at/above which a day counts toward the water streak — set to
    /// 1 so any day the user logged water at all extends the streak. Logging is
    /// the habit, so simply showing up counts; a gentler bar than the steps goal.
    static let waterStreakThreshold = 1

    /// All-time daily-steps fetch for the personal-bests card.
    private func loadPersonalBestStepsEffect() -> Effect<Action> {
        let (from, to) = Self.allTimeWindow(now: now)
        return .run { [healthKitService] send in
            await send(.loadPersonalBestStepsCompleted(Result {
                try await healthKitService.dailySteps(from: from, to: to)
            }))
        }
    }

    /// All-time daily-water fetch for the personal-bests card.
    private func loadPersonalBestWaterEffect() -> Effect<Action> {
        let (from, to) = Self.allTimeWindow(now: now)
        return .run { [hydrationRepository] send in
            await send(.loadPersonalBestWaterCompleted(Result {
                try await hydrationRepository.dailyCounts(from: from, to: to)
            }))
        }
    }

    /// "All-time", bounded by a generous 10-year lookback so the per-day query
    /// stays sane — it covers essentially all HealthKit step history that
    /// matters, and the bucketed water counts walk it cheaply. `to` is the
    /// start of tomorrow so today is included.
    static func allTimeWindow(now: Date) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        let from = calendar.date(byAdding: .year, value: -10, to: todayStart) ?? todayStart
        return (from, to)
    }

    /// Derives a metric's records from its all-time daily series: best single
    /// day, best rolling 7-day total, and longest + current streak of days at
    /// or above `streakThreshold`.
    static func metricBests(from series: [DayCount], streakThreshold: Int, now: Date) -> MetricBests {
        MetricBests(
            bestDay: bestDay(series),
            bestWeek: bestWeek(series),
            bestMonth: bestMonth(series),
            streak: streak(series, threshold: streakThreshold, now: now)
        )
    }

    /// Highest single-day value, or nil if there was no activity.
    static func bestDay(_ series: [DayCount]) -> PersonalBest? {
        guard let best = series.max(by: { $0.count < $1.count }), best.count > 0 else {
            return nil
        }
        return PersonalBest(value: best.count, day: best.day)
    }

    /// Highest total over any 7-consecutive-day window (or the whole series if
    /// it's shorter than 7 days); the record's day is the window's first day.
    /// nil if there was no activity.
    static func bestWeek(_ series: [DayCount]) -> PersonalBest? {
        guard !series.isEmpty else { return nil }
        let window = min(7, series.count)
        var running = 0
        for i in 0..<window { running += series[i].count }
        var bestSum = running
        var bestStart = 0
        var i = window
        while i < series.count {
            running += series[i].count - series[i - window].count
            if running > bestSum {
                bestSum = running
                bestStart = i - window + 1
            }
            i += 1
        }
        guard bestSum > 0 else { return nil }
        return PersonalBest(value: bestSum, day: series[bestStart].day)
    }

    /// Highest total over any single calendar month; the record's day is the
    /// first of that month. nil if there was no activity. (A raw total, not a
    /// daily-average like the Monthly-average card — so a partial current month
    /// simply totals less rather than needing normalization.)
    static func bestMonth(_ series: [DayCount]) -> PersonalBest? {
        var totals: [DayKey: Int] = [:]
        for entry in series {
            let monthKey = DayKey(year: entry.day.year, month: entry.day.month, day: 1)
            totals[monthKey, default: 0] += entry.count
        }
        guard let best = totals.max(by: { $0.value < $1.value }), best.value > 0 else {
            return nil
        }
        return PersonalBest(value: best.value, day: best.key)
    }

    /// Longest run of consecutive days at/above `threshold`, plus the run still
    /// going. The current run counts back from the last day; if that day is
    /// today and hasn't hit the threshold yet, it's treated as pending (skipped)
    /// rather than as a break — opening the app mid-day never zeroes a streak.
    static func streak(_ series: [DayCount], threshold: Int, now: Date) -> StreakRecord {
        var longest = 0
        var longestStart: DayKey?
        var longestEnd: DayKey?
        var run = 0
        var runStart: DayKey?
        for entry in series {
            if entry.count >= threshold {
                if run == 0 { runStart = entry.day }
                run += 1
                if run > longest {
                    longest = run
                    longestStart = runStart
                    longestEnd = entry.day
                }
            } else {
                run = 0
                runStart = nil
            }
        }

        let todayKey = DayKey(now, calendar: .current)
        var index = series.count - 1
        if index >= 0, series[index].day == todayKey, series[index].count < threshold {
            index -= 1
        }
        var current = 0
        while index >= 0, series[index].count >= threshold {
            current += 1
            index -= 1
        }
        return StreakRecord(
            longest: longest,
            current: current,
            longestStart: longestStart,
            longestEnd: longestEnd
        )
    }

    // MARK: Steps & water

    /// Last-90-days fetch for the activity↔hydration card. Steps + water load
    /// concurrently and are paired + bucketed in one go, so the card lands in a
    /// single completion (it needs both series together, unlike the per-metric
    /// cards).
    private func loadStepsWaterEffect() -> Effect<Action> {
        let (from, to) = Self.stepsWaterWindow(now: now)
        return .run { [healthKitService, hydrationRepository] send in
            await send(.loadStepsWaterCompleted(Result {
                async let steps = healthKitService.dailySteps(from: from, to: to)
                async let water = hydrationRepository.dailyCounts(from: from, to: to)
                return Self.stepsWaterComparison(
                    steps: try await steps,
                    water: try await water,
                    goal: Self.stepsStreakThreshold
                )
            }))
        }
    }

    /// Rolling last 90 days: `[startOfDay(now) − 89, start of tomorrow)`.
    static func stepsWaterWindow(now: Date) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        let from = calendar.date(byAdding: .day, value: -89, to: todayStart) ?? todayStart
        return (from, to)
    }

    /// Pairs each day's steps with its water count and splits days into "active"
    /// (steps ≥ `goal`) vs "quieter", averaging water in each group. Fully-empty
    /// days (0 steps AND 0 logs — pre-install / phone-off) are skipped so they
    /// don't drag the quiet average down.
    static func stepsWaterComparison(steps: [DayCount], water: [DayCount], goal: Int) -> StepsWaterComparison {
        var waterByDay: [DayKey: Int] = [:]
        for entry in water { waterByDay[entry.day] = entry.count }

        var activeSum = 0, activeCount = 0
        var quietSum = 0, quietCount = 0
        for entry in steps {
            let waterCount = waterByDay[entry.day] ?? 0
            if entry.count == 0, waterCount == 0 { continue }
            if entry.count >= goal {
                activeSum += waterCount
                activeCount += 1
            } else {
                quietSum += waterCount
                quietCount += 1
            }
        }

        return StepsWaterComparison(
            activeAverage: activeCount > 0 ? Double(activeSum) / Double(activeCount) : 0,
            quietAverage: quietCount > 0 ? Double(quietSum) / Double(quietCount) : 0,
            activeDayCount: activeCount,
            quietDayCount: quietCount
        )
    }

    // MARK: Tank records

    /// Derives the lifetime tank records from the archived roster: fastest tank
    /// (fewest days), most creatures completed in a calendar month, biggest tank
    /// (most steps), and most-raised species. All nil for an empty roster.
    static func tankRecords(from records: [GalleryRecord]) -> TankRecords {
        guard !records.isEmpty else { return .empty }

        let fastest = records.min { $0.daysToComplete < $1.daysToComplete }
        let biggest = records.max { $0.totalSteps < $1.totalSteps }

        let calendar = Calendar.current
        var monthCounts: [DayKey: Int] = [:]
        for record in records {
            let key = DayKey(
                year: calendar.component(.year, from: record.completedAt),
                month: calendar.component(.month, from: record.completedAt),
                day: 1
            )
            monthCounts[key, default: 0] += 1
        }
        let topMonth = monthCounts.max { $0.value < $1.value }

        // Keep a representative Species per id so the winner can resolve its
        // display name (the record shows "Giant squid", not "giant-squid").
        var speciesCounts: [String: (species: Species, count: Int)] = [:]
        for record in records {
            let existing = speciesCounts[record.species.id]
            speciesCounts[record.species.id] = (record.species, (existing?.count ?? 0) + 1)
        }
        let topSpecies = speciesCounts.values.max { $0.count < $1.count }

        return TankRecords(
            fastestTank: fastest.map {
                .init(value: $0.daysToComplete, creatureName: $0.creatureName)
            },
            biggestTank: biggest.map {
                .init(value: $0.totalSteps, creatureName: $0.creatureName)
            },
            mostInMonth: topMonth.map { .init(month: $0.key, count: $0.value) },
            topSpecies: topSpecies.map { .init(species: $0.species, count: $0.count) }
        )
    }

    /// The all-time records for the premium stats share card — best steps day,
    /// fastest tank, most-raised species. Each is included only when it exists,
    /// so a brand-new subscriber with no records still shares the weekly-only
    /// card. Labels + value formats reuse the in-app Stats catalog.
    static func shareRecords(stepsBests: MetricBests, galleryRecords: [GalleryRecord]) -> [ShareStatRecord] {
        var records: [ShareStatRecord] = []

        if let bestDay = stepsBests.bestDay, bestDay.value > 0 {
            records.append(ShareStatRecord(
                label: String(localized: "Stats.PersonalBests.BestDay", bundle: .module),
                value: String(localized: "Stats.TankRecords.Steps \(bestDay.value.formatted())", bundle: .module)
            ))
        }

        let tank = tankRecords(from: galleryRecords)
        if let fastest = tank.fastestTank {
            records.append(ShareStatRecord(
                label: String(localized: "Stats.TankRecords.Fastest", bundle: .module),
                value: String(localized: "Stats.PersonalBests.DayCount \(fastest.value)", bundle: .module)
            ))
        }
        if let species = tank.topSpecies {
            records.append(ShareStatRecord(
                label: String(localized: "Stats.TankRecords.TopSpecies", bundle: .module),
                value: species.species.displayName
            ))
        }

        return records
    }
}

// MARK: - Localized constants exposed for tests

extension StatsFeature {

    public static let errorTitle = TextState("Stats.Error.Title", bundle: .module)
    public static let waterLoadFailedMessage = TextState("Stats.Error.WaterLoadFailed", bundle: .module)
}

// MARK: - View

public struct StatsView: View {

    @Bindable var store: StoreOf<StatsFeature>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<StatsFeature>) {
        self.store = store
    }

    public var body: some View {
        StatsContent(store: store)
            .onLoad { store.send(.onLoad) }
            .onChange(of: reduceMotion, initial: true) { _, new in
                store.send(.reduceMotionChanged(new))
            }
            // iPad: full-page card instead of the small default sheet (iPhone unaffected).
            .presentationSizing(.page)
    }
}

/// The Stats sheet chrome — the NavigationStack, the scrolling container, and
/// the toolbar / error alert / paywall sheet. The scrollable body itself lives
/// in `StatsScreenContent` so snapshot tests can render the full height directly
/// (a `ScrollView` clips to the viewport, hiding the below-the-fold cards).
/// No `.onLoad` / reduce-motion observer here (those live on `StatsView`), so it
/// renders against any pre-set State. `internal` so `@testable import Stats`
/// exposes it.
struct StatsContent: View {

    @Bindable var store: StoreOf<StatsFeature>

    var body: some View {
        NavigationStack {
            ScrollView {
                StatsScreenContent(store: store)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Stats.root)
            .navigationTitle(Text("Stats.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Stats.close)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.shareTapped)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Stats.Share", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Stats.share)
                }
            }
            .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        }
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { childStore in
            PaywallView(store: childStore)
        }
    }
}

/// The scrollable Stats content — the full vertical stack of cards, extracted
/// from `StatsContent`'s chrome so snapshot tests render it via
/// `.image(layout: .sizeThatFits)` at full height rather than the
/// viewport-clipped `ScrollView`. `internal` so `@testable import Stats`
/// exposes it.
struct StatsScreenContent: View {

    @Bindable var store: StoreOf<StatsFeature>
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            daysActiveHeader
            weeklySection
            monthlySection
            calendarSection
            personalBestsSection
            stepsWaterSection
            tankRecordsSection
        }
        .padding(16)
    }

    /// Section header above a stats card — bold, left-aligned, and an
    /// accessibility header so VoiceOver can jump between sections. Reused
    /// as more titled cards (monthly, calendar, …) stack below it.
    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.title2.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// Lifetime days active, opening the screen.
    ///
    /// No section title: the line is its own heading, and a "Days active" title over a
    /// card reading "Days active" is the same word twice. It sits above the weekly card
    /// rather than inside it because the scopes differ - this is every day since
    /// install, that card is the last seven - and a lifetime figure inside a seven-day
    /// panel would be read as part of the week.
    ///
    /// **One phrase, not a value over a caption.** The first cut split them, big number
    /// above a fixed "Days active" label, on the reasoning that a running phrase needs
    /// plural inflection everywhere while a category caption needs none. That is exactly
    /// backwards: the caption sits directly under the number and is read with it, so on
    /// a fresh install it read "1 / Days active". Inflection was never avoidable - only
    /// hidden - and the fix is to put the number inside the string so the plural rule
    /// has something to select on.
    ///
    /// Keeping it a single localized format string is also what makes the CJK catalogs
    /// right: they do not pluralise and do not lead with the number, so `ja` and both
    /// `zh` render the label first and the count after it. A split layout would have
    /// pinned number-then-noun in all nine.
    private var daysActiveHeader: some View {
        Text("Stats.DaysActive \(store.daysActive.count)", bundle: .module)
            .font(.title.weight(.bold).monospacedDigit())
            // The longest phrase in the catalog is German's, and Dynamic Type can still
            // outgrow the card - wrap before scaling, and only scale as a last resort.
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .statCardSurface()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AccessibilityID.Stats.daysActive)
    }

    private var weeklySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.Weekly.Title")
            weeklyCard
        }
    }

    /// The premium "Monthly average" section — daily-average steps and water
    /// per month for the trailing 12 months. Locked behind a placeholder +
    /// Unlock CTA for non-subscribers; the live charts for subscribers.
    private var monthlySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.Monthly.Title")
            monthlyCard
        }
    }

    /// The weekly card: the date-range header plus the steps and water charts
    /// stacked inside one material panel, split by a hairline divider.
    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            dateRangeHeader
            stepsHalf
            Divider()
            waterHalf
        }
        .statCardSurface()
    }

    @ViewBuilder
    private var monthlyCard: some View {
        if store.entitlement.isPremium {
            VStack(alignment: .leading, spacing: 16) {
                monthRangeHeader
                // Same denied-fallback as the weekly steps half — without it the
                // monthly steps chart just renders all-zero bars over a denied
                // read instead of telling the user how to connect.
                if store.stepsAccess == .denied {
                    stepsConnectPrompt
                } else {
                    StatChartSection(
                        title: "Stats.Steps.Title",
                        summary: Self.monthlyAverageSummary(store.monthlySteps),
                        bars: store.monthlySteps.map { StatBar(day: $0.month, value: $0.value) },
                        axisFormat: .dateTime.month(.abbreviated),
                        accessibilityFormat: .dateTime.month(.wide).year(),
                        isLoading: store.isLoadingMonthlySteps,
                        emptyMessage: "Stats.Monthly.Empty",
                        reduceMotion: store.reduceMotion
                    )
                }
                Divider()
                StatChartSection(
                    title: "Stats.Water.Title",
                    summary: Self.monthlyAverageSummary(store.monthlyWater),
                    bars: store.monthlyWater.map { StatBar(day: $0.month, value: $0.value) },
                    axisFormat: .dateTime.month(.abbreviated),
                    accessibilityFormat: .dateTime.month(.wide).year(),
                    isLoading: store.isLoadingMonthlyWater,
                    emptyMessage: "Stats.Monthly.Empty",
                    reduceMotion: store.reduceMotion
                )
            }
            .statCardSurface()
        } else {
            LockedStatCard(unlockAccessibilityID: AccessibilityID.Stats.monthlyUnlock) {
                store.send(.unlockTapped(.monthlyAverage))
            }
            .statCardSurface()
        }
    }

    /// The premium "Activity calendar" section — a month heatmap of the chosen
    /// metric. Locked behind a placeholder + Unlock CTA for non-subscribers.
    private var calendarSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.Calendar.Title")
            calendarCard
        }
    }

    @ViewBuilder
    private var calendarCard: some View {
        if store.entitlement.isPremium {
            ActivityCalendarView(
                metric: $store.calendarMetric,
                monthStart: store.calendarMonthStart,
                today: store.calendarToday,
                days: store.calendarMetric == .steps ? store.calendarSteps : store.calendarWater,
                onPreviousMonth: { store.send(.calendarPreviousMonthTapped) },
                onNextMonth: { store.send(.calendarNextMonthTapped) },
                // Steps selected + denied → the heatmap is replaced by the
                // Connect prompt (the toggle stays, so Water is still reachable).
                stepsDenied: store.stepsAccess == .denied,
                onConnectHealth: openAppleHealth
            )
            // Dim + overlay a spinner while a month's data loads, rather than
            // swapping the whole card for a fixed-height ProgressView. Keeping
            // the grid laid out means the card height doesn't collapse and
            // expand on month navigation, so the outer ScrollView's offset
            // stays put (it was jumping to the bottom on each month switch).
            .opacity(store.isLoadingCalendar ? 0.4 : 1)
            .overlay {
                if store.isLoadingCalendar {
                    ProgressView()
                }
            }
            .statCardSurface()
        } else {
            LockedStatCard(unlockAccessibilityID: AccessibilityID.Stats.calendarUnlock) {
                store.send(.unlockTapped(.activityCalendar))
            }
            .statCardSurface()
        }
    }

    /// The premium "Personal bests" section — all-time records (best day, best
    /// week, longest + current streak) for steps and water. Locked behind a
    /// placeholder + Unlock CTA for non-subscribers.
    private var personalBestsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.PersonalBests.Title")
            personalBestsCard
        }
    }

    @ViewBuilder
    private var personalBestsCard: some View {
        if store.entitlement.isPremium {
            PersonalBestsView(
                steps: store.stepsBests,
                water: store.waterBests,
                stepsGoal: StatsFeature.stepsStreakThreshold,
                waterGoal: StatsFeature.waterStreakThreshold,
                stepsDenied: store.stepsAccess == .denied,
                onConnectHealth: openAppleHealth
            )
            // Same stable-height loading treatment as the calendar: dim + a
            // spinner overlay while either metric's all-time series loads,
            // rather than swapping the card for a fixed-height placeholder.
            .opacity(store.isLoadingPersonalBests ? 0.4 : 1)
            .overlay {
                if store.isLoadingPersonalBests {
                    ProgressView()
                }
            }
            .statCardSurface()
        } else {
            LockedStatCard(unlockAccessibilityID: AccessibilityID.Stats.personalBestsUnlock) {
                store.send(.unlockTapped(.personalBests))
            }
            .statCardSurface()
        }
    }

    /// The premium "Steps & water" section — average water logs per activity
    /// level over the last 90 days. Locked behind a placeholder + Unlock CTA for
    /// non-subscribers.
    private var stepsWaterSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.StepsWater.Title")
            stepsWaterCard
        }
    }

    @ViewBuilder
    private var stepsWaterCard: some View {
        if store.entitlement.isPremium {
            StepsWaterView(
                comparison: store.stepsWaterComparison,
                stepsDenied: store.stepsAccess == .denied,
                onConnectHealth: openAppleHealth
            )
            .opacity(store.isLoadingStepsWater ? 0.4 : 1)
            .overlay {
                if store.isLoadingStepsWater {
                    ProgressView()
                }
            }
            .statCardSurface()
        } else {
            LockedStatCard(unlockAccessibilityID: AccessibilityID.Stats.stepsWaterUnlock) {
                store.send(.unlockTapped(.stepsWater))
            }
            .statCardSurface()
        }
    }

    /// The premium "Tank records" section — lifetime achievements across the
    /// archived roster. Derived from `galleryRecords` (no fetch). Locked behind
    /// a placeholder + Unlock CTA for non-subscribers.
    private var tankRecordsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Stats.TankRecords.Title")
            tankRecordsCard
        }
    }

    @ViewBuilder
    private var tankRecordsCard: some View {
        if store.entitlement.isPremium {
            TankRecordsView(records: StatsFeature.tankRecords(from: store.galleryRecords))
                .statCardSurface()
        } else {
            LockedStatCard(unlockAccessibilityID: AccessibilityID.Stats.tankRecordsUnlock) {
                store.send(.unlockTapped(.tankRecords))
            }
            .statCardSurface()
        }
    }

    /// "Jul 2025 – Jun 2026" above the monthly charts — the shared period
    /// header (mirrors the weekly `dateRangeHeader`), derived from whichever
    /// monthly series has loaded. Hidden until data arrives.
    @ViewBuilder
    private var monthRangeHeader: some View {
        let months = store.monthlySteps.isEmpty ? store.monthlyWater : store.monthlySteps
        if let first = months.first?.month, let last = months.last?.month {
            Text("Stats.DateRange \(Self.monthLabel(first)) \(Self.monthLabel(last))", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var dateRangeHeader: some View {
        Text(
            "Stats.DateRange \(store.windowStart.formatted(.dateTime.month(.abbreviated).day())) \(displayEnd.formatted(.dateTime.month(.abbreviated).day()))",
            bundle: .module
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Display end-of-window is the last day inclusive — `windowEnd` is
    /// exclusive (`startOfDay(tomorrow)`), so the user-facing range reads
    /// "May 13 – May 19" while the query window is `[May 13, May 20)`.
    private var displayEnd: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: store.windowEnd) ?? store.windowEnd
    }

    /// Opens the Health app (where the Steps/Water toggles live) and logs the
    /// tap. Shared by every steps surface that can hit a denied read.
    private func openAppleHealth() {
        store.send(.connectAppleHealthTapped)
        if let url = URL(string: "x-apple-health://") {
            openURL(url)
        }
    }

    /// The steps Connect-Apple-Health prompt — shown wherever a steps surface
    /// can't read (weekly, monthly average, activity calendar).
    private var stepsConnectPrompt: some View {
        ConnectAppleHealthPrompt(onConnect: openAppleHealth)
    }

    @ViewBuilder
    private var stepsHalf: some View {
        switch store.stepsAccess {
        case .denied:
            stepsConnectPrompt
        // `.unavailable` keeps `isLoadingSteps` set, so it draws as a load still in
        // flight: neither a chart it has no data for nor a prompt it has no reason for.
        case .unknown, .unavailable, .granted:
            StatChartSection(
                title: "Stats.Steps.Title",
                summary: Self.weeklySummary(store.dailySteps),
                bars: store.dailySteps.map { StatBar(day: $0.day, value: $0.count) },
                axisFormat: .dateTime.weekday(.abbreviated),
                accessibilityFormat: .dateTime.weekday(.wide).month(.wide).day(),
                isLoading: store.isLoadingSteps,
                emptyMessage: nil,
                reduceMotion: store.reduceMotion
            )
        }
    }

    private var waterHalf: some View {
        StatChartSection(
            title: "Stats.Water.Title",
            summary: Self.weeklySummary(store.dailyWater),
            bars: store.dailyWater.map { StatBar(day: $0.day, value: $0.count) },
            axisFormat: .dateTime.weekday(.abbreviated),
            accessibilityFormat: .dateTime.weekday(.wide).month(.wide).day(),
            isLoading: store.isLoadingWater,
            emptyMessage: nil,
            reduceMotion: store.reduceMotion
        )
    }

    // MARK: Summary builders

    /// "Total 25,000 ÷ 7 days = Avg 3,571" for a weekly metric, or nil when
    /// there's no data yet (so the section hides the line rather than render a
    /// degenerate "0 ÷ 0" formula). Round-to-nearest, not truncation: a single
    /// 6-log water day in a 7-day window reads "Avg 1", not "Avg 0".
    private static func weeklySummary(_ data: [DayCount]) -> Text? {
        guard !data.isEmpty else { return nil }
        let total = data.reduce(0) { $0 + $1.count }
        let average = Int((Double(total) / Double(data.count)).rounded())
        return Text(
            "Stats.SummaryLine \(total.formatted()) \(data.count.formatted()) \(average.formatted())",
            bundle: .module
        )
    }

    /// "avg 10,745" — the mean of a monthly metric's per-month daily-averages,
    /// or nil when there's no data. The period range is shown once in
    /// `monthRangeHeader`, so each section's summary is just the average.
    private static func monthlyAverageSummary(_ averages: [MonthAverage]) -> Text? {
        guard !averages.isEmpty else { return nil }
        let total = averages.reduce(0) { $0 + $1.value }
        let average = Int((Double(total) / Double(averages.count)).rounded())
        return Text("Stats.Monthly.Avg \(average.formatted())", bundle: .module)
    }

    private static func monthLabel(_ key: DayKey?) -> String {
        guard let key, let date = StatBar.date(for: key) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }
}

// MARK: - Shared stat chart

/// One bar in a stats chart — a day or a month, the `Date` it plots at, and
/// the value.
struct StatBar: Identifiable, Equatable {
    let id: DayKey
    let date: Date
    let value: Int

    init(day: DayKey, value: Int) {
        self.id = day
        self.value = value
        self.date = Self.date(for: day) ?? .distantPast
    }

    /// `DayKey` → `Date` (start of its day or month). View-layer helper;
    /// `Calendar.current` is correct since the chart renders in the user's locale.
    static func date(for key: DayKey) -> Date? {
        var components = DateComponents()
        components.year = key.year
        components.month = key.month
        components.day = key.day
        return Calendar.current.date(from: components)
    }
}

/// One metric's chart section — shared by the weekly card (steps + water) and
/// the monthly card so both use the exact same layout: an optional title, a
/// summary line, and the shared `BarChartView` (value annotation per bar +
/// abbreviated period labels, scrollable, anchored to the latest bar). The same
/// `BarChartView` backs the gallery's per-tank breakdown, so every bar chart in
/// the app renders identically. No card chrome of its own; the parent card
/// supplies the material panel.
struct StatChartSection: View {

    let title: LocalizedStringKey?
    let summary: Text?
    let bars: [StatBar]
    /// Abbreviated visual x-axis label ("Fri" / "Jul").
    let axisFormat: Date.FormatStyle
    /// Verbose VoiceOver label ("Friday, June 19" / "June 2026").
    let accessibilityFormat: Date.FormatStyle
    let isLoading: Bool
    /// Shown when `bars` is empty and this is non-nil (monthly's "not enough
    /// history"). Weekly passes nil — its window is always zero-filled.
    let emptyMessage: LocalizedStringKey?
    let reduceMotion: Bool

    private static let chartHeight: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title {
                Text(title, bundle: .module)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            if let summary {
                summary
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: Self.chartHeight, maxHeight: Self.chartHeight)
            } else if bars.isEmpty, let emptyMessage {
                Text(emptyMessage, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: Self.chartHeight, maxHeight: Self.chartHeight)
            } else {
                BarChartView(
                    items: barItems,
                    scrollAnchor: .trailing,
                    height: Self.chartHeight,
                    animates: !reduceMotion
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Maps each `StatBar` to a `BarChartItem`: the value's number as the top
    /// annotation (hidden for 0), the abbreviated date as the axis label, and
    /// the verbose date as the VoiceOver label. No emphasis — stats bars are
    /// uniform.
    private var barItems: [BarChartItem] {
        bars.enumerated().map { index, bar in
            BarChartItem(
                id: index,
                value: bar.value,
                valueLabel: bar.value > 0 ? bar.value.formatted() : "",
                axisLabel: bar.date.formatted(axisFormat),
                accessibilityLabel: bar.date.formatted(accessibilityFormat)
            )
        }
    }
}

struct ConnectAppleHealthPrompt: View {

    let onConnect: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 48, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text("Stats.ConnectHealth.Title", bundle: .module)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Stats.ConnectHealth.Message", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onConnect) {
                Text("Stats.ConnectHealth.CTA", bundle: .module)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 12)
            }
            .glassProminentButtonStyle()
            .controlSize(.regular)
            .padding(.top, 4)
            .accessibilityIdentifier(AccessibilityID.Stats.connectHealth)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

// MARK: - Locked premium card

/// A premium-only stats card shown to non-subscribers: dimmed decorative bars
/// behind a "Premium graphs" lock and an Unlock CTA that opens the paywall.
/// Generic over which card it gates — reused as more premium cards land.
struct LockedStatCard: View {

    let unlockAccessibilityID: String
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            placeholderBars
                .opacity(0.18)
                .accessibilityHidden(true)
            overlay
        }
    }

    private var placeholderBars: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(Self.heights.enumerated()), id: \.offset) { _, height in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.tint)
                    .frame(height: 160 * height)
            }
        }
        .frame(height: 160, alignment: .bottom)
        .frame(maxWidth: .infinity)
    }

    private var overlay: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Stats.Premium.Title", bundle: .module)
                .font(.headline)
            Text("Stats.Premium.Message", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onUnlock) {
                Label {
                    Text("Stats.Premium.CTA", bundle: .module)
                } icon: {
                    Image(systemName: "chart.bar.fill")
                }
                .font(.body.weight(.semibold))
                .padding(.horizontal, 12)
            }
            .glassProminentButtonStyle()
            .controlSize(.regular)
            .padding(.top, 4)
            .accessibilityIdentifier(unlockAccessibilityID)
        }
        .padding(.vertical, 8)
    }

    private static let heights: [CGFloat] = [
        0.35, 0.42, 0.38, 0.5, 0.46, 0.4, 0.55, 0.6, 0.5, 0.7, 0.78, 0.66,
    ]
}

private extension View {
    /// The shared stats-card panel: padded content on a rounded
    /// `.regularMaterial` surface. Used by the weekly card, the premium
    /// monthly chart, and the locked placeholder so every card reads alike.
    func statCardSurface() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.regularMaterial)
            }
    }
}
