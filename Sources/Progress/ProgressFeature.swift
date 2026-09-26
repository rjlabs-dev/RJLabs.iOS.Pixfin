import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI

/// The Progress tab, second in the tab bar: the goals the reader has met ("Goals met", with this
/// week a day at a time), their plan ("Your plan", and "Plan progress" charting it), the running
/// tank's creature at every stage it has reached ("Your companion"), the rolling-7-day steps chart,
/// then the monthly average, the activity calendar, personal bests and tank records. The share
/// button in its navigation bar renders a summary card through `SharingService`.
///
/// **Every steps card slices one read.** The tab reads the reader's daily steps once, ten
/// years of them (`State.stepHistory`), and cuts the week, the months, the calendar and the
/// bests from that one series - so no two cards can disagree about a day, moving between
/// months reads nothing, and the plan's goal on any day is worked out from the same steps
/// (`State.planHistory`). A return reads only the last days again.
///
/// **Your companion reads the tank's own days beside it** (`State.companionSteps`): the same days
/// from the moment the tank started, so its first holds only what the tank saw. The history's first
/// day of a tank is the whole of that day, and a stage cannot have been reached before the tank
/// existed.
///
/// Every chart is steps, gated on readable steps. A probe that reads no steps, or a thrown
/// read, falls back to a "Connect Apple Health" prompt that opens the Health app - except
/// when the read could not open Health's store at all, which waits for the next return
/// rather than prompting.
///
/// It was a sheet called Stats until the tab replaced it, reached from an unlabelled chart
/// pill on the tank. A pill with no word on it is a door few people find, and a tab carries
/// its name on every screen.
@Reducer
public struct ProgressFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        /// The reader's steps, one entry a day and oldest first, from ten years back through
        /// the day of the read (`allTimeWindow`): the tab's one Health read. Every card is a
        /// slice of it rather than a read of its own.
        ///
        /// Read whole on the first load, on a reload, and whenever it no longer runs through
        /// `today` - a return on a new day. Any other return, and a step delivery while the
        /// tab is in front, reads only the last eight days again and puts them in place of
        /// what it held for them (`merge(_:into:)`): those are the only days a walk, or a
        /// Watch syncing late, can still move, and ten years is a lot to read for a glance.
        var stepHistory: [DayCount]
        /// A read of the whole history is on its way, and every steps card draws its loading
        /// state until it lands: the first load, and a reload. A load that found Health's
        /// store locked leaves it set, so the cards wait rather than prompt.
        var isLoadingSteps: Bool
        var stepsAccess: StepsAccess
        /// Today, as of the tab's last load, return or step delivery: the last day of the
        /// weekly chart, the ring on the calendar, and the month the monthly averages count
        /// back from. Each of those moves it, so a tab left open past midnight moves on with
        /// the reader.
        var today: DayKey
        var reduceMotion: Bool
        /// App-wide premium entitlement - written only by `SubscriptionService`. Read here
        /// for analytics alone, where `is_premium` means the standing tier. Nothing on the
        /// tab is locked: anyone who can open it already has everything (`PremiumGate`).
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Archived-tank roster - drives the "Tank records" card. In memory already (no
        /// fetch); the card derives its records on the fly.
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        /// The reader's answers to the onboarding tour, read for one of them: how active they
        /// said their days are, which sets the plan's goal on a day whose week before it has
        /// too little in it (`DailyWalkGoal.starterSteps(for:)`). Read and never written: the
        /// tour is the one writer.
        @SharedReader(.onboardingProfile) var onboardingProfile: OnboardingProfile
        /// The day the reader's plan started: where Your plan's bar and Plan progress's line
        /// begin, and where Goals met starts counting. Seated once by the app root when the
        /// launch restore has answered, and never written here. `nil` until then - the first
        /// seconds of a first launch - when the bar, the line and the count wait and the rest
        /// of the plan does not.
        ///
        /// A day and never a number: the goal it had is worked out again from the steps, by the
        /// arithmetic that set it (`WalkPlanHistory`).
        @SharedReader(.planStartedOn) var planStartedOn: DayKey?
        /// The running tank, whose creature Your companion draws: `nil` while the Home tab is on the
        /// new-tank flow's theme step, when the card is not drawn. Read and never written here.
        @SharedReader(.currentTank) var currentTank: Tank?
        /// The tank's live count, its steps since it started (HealthSync writes it on every step
        /// delivery): what decides today's stage on Your companion, as it decides the stage the tank
        /// draws, and what the next stage's day is projected from.
        @SharedReader(.currentLifetimeSteps) var lifetimeSteps: Int
        /// The running tank's days, which Your companion dates its stages from: one entry a day from
        /// the moment the tank started, its first holding only what the tank saw. Read beside the
        /// history whenever the tab reads its steps, and kept with the tank it was read for, so a
        /// tank started since the last read waits for its own.
        var companionSteps: CompanionSteps?
        /// Whether Your plan's "How we set it" is open. Not tracked, as on the plan page.
        var showsHowWeSetIt: Bool
        /// "Activity calendar" - the first day of the month on show. Moving to another month
        /// reads nothing: every month is a slice of `stepHistory`.
        var calendarMonthStart: Date
        /// Whether this visit to the tab has counted the connect prompt's impression.
        ///
        /// Once per visit. A return to the tab starts a new one (`tabReappeared` clears
        /// this), and nothing else does: a trip to the Health app and straight back comes back
        /// to a prompt already counted, and the reload that return runs is the same visit too.
        /// The tank's prompt counts appearances instead, because `tank_id` dedupes them, and
        /// nothing on this tab could.
        ///
        /// It was once per presentation while this screen was a sheet, a rule written against
        /// locked cards whose paywalls revealed the sheet over and over - one visit was worth
        /// six impressions on a device log. A tab is visited far more often than that sheet was
        /// ever opened, so a visit is the unit that keeps the count readable against
        /// `progress_viewed`.
        var connectPromptReported: Bool

        public init() {
            // Seed with Date() - every load puts `today` at @Dependency(\.date.now), so
            // callers never see this initial value on screen. Tests construct State() and
            // immediately send .onLoad under a controlled clock.
            let calendar = Calendar.current
            let todayStart = calendar.startOfDay(for: Date())
            self.stepHistory = []
            self.isLoadingSteps = false
            self.stepsAccess = .unknown
            self.today = DayKey(todayStart, calendar: calendar)
            self.reduceMotion = false
            self.calendarMonthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
            self.connectPromptReported = false
            self.showsHowWeSetIt = false
            self.companionSteps = nil
        }

        // MARK: Slices of the history

        /// The weekly chart's first day: six days before `today`.
        var windowStart: Date { ProgressFeature.weekWindow(through: today).from }

        /// The weekly chart's end, exclusive: the start of the day after `today`.
        var windowEnd: Date { ProgressFeature.weekWindow(through: today).to }

        /// "Weekly activity" - the seven days to `today`, oldest first.
        var weekSteps: [DayCount] {
            ProgressFeature.days(from: windowStart, to: windowEnd, of: stepHistory)
        }

        /// "Monthly average" - daily-average steps for each of the twelve months to `today`'s.
        var monthlySteps: [MonthAverage] {
            ProgressFeature.monthlyAverages(of: stepHistory, through: today)
        }

        /// "Activity calendar" - the days of the month on show that the history holds.
        var calendarSteps: [DayCount] {
            ProgressFeature.calendarDays(of: stepHistory, monthStart: calendarMonthStart)
        }

        /// "Personal bests" - the all-time steps records: best day, best week, best month.
        var stepsBests: MetricBests {
            ProgressFeature.metricBests(from: stepHistory)
        }

        /// The plan over time, read from the same steps: the goal on any day, set exactly the
        /// way the tank sets today's, and whether each day met it.
        var planHistory: WalkPlanHistory {
            WalkPlanHistory(
                dailyCounts: stepHistory,
                activity: onboardingProfile.activity,
                calendar: .current
            )
        }

        /// "Your plan" and "Plan progress" - today's goal, where the plan started, where it goes
        /// and how far it has come - from the one read and the plan's first day.
        var plan: ProgressPlan { plan(from: planHistory) }

        /// "Goals met" - how many days since the plan started met their goal, and this week a
        /// day at a time. `nil` until the plan's first day is known, when the card waits.
        var goalsMet: ProgressGoalsMet? { goalsMet(from: planHistory) }

        /// "Activity calendar" - the days of the month on show that met their goal, from the
        /// plan's first day on. None until that day is known.
        var calendarGoalsMet: Set<DayKey> { calendarGoalsMet(from: planHistory) }

        // The same three from a history built once. Building one is the costly part - a
        // dictionary of every day read, ten years of them - so the tab's body builds it once
        // and draws every card from it (`ProgressScreenContent`).

        func plan(from history: WalkPlanHistory) -> ProgressPlan {
            ProgressPlan(history: history, today: today, startedOn: planStartedOn)
        }

        func goalsMet(from history: WalkPlanHistory) -> ProgressGoalsMet? {
            planStartedOn.map { ProgressGoalsMet(history: history, today: today, startedOn: $0) }
        }

        func calendarGoalsMet(from history: WalkPlanHistory) -> Set<DayKey> {
            guard let planStartedOn else { return [] }
            return ProgressFeature.goalsMet(
                inMonthStarting: calendarMonthStart,
                of: history,
                from: min(planStartedOn, today),
                through: today
            )
        }

        /// "Your companion" - the running tank's creature, today's stage and its ladder, each stage
        /// it has reached dated from the tank's own days. `nil` with no tank, when the card is not
        /// drawn.
        var companion: ProgressCompanion? { companion(from: planHistory) }

        /// The same from a history built once, for today's walk, which says when the next stage
        /// arrives: the walk the tank draws under its steps bar, set by the same arithmetic.
        func companion(from history: WalkPlanHistory) -> ProgressCompanion? {
            guard let tank = currentTank else { return nil }
            return ProgressCompanion(
                tank: tank,
                dailySteps: companionSteps.flatMap { $0.tankID == tank.id ? $0.days : nil },
                stepDelta: max(0, lifetimeSteps - tank.tankStartStepsSnapshot),
                walk: DailyWalk(day: today, steps: history.steps(on: today), goal: history.goal(on: today)),
                today: today,
                daysToComplete: galleryRecords.first { $0.tankID == tank.id }?.daysToComplete,
                calendar: history.calendar
            )
        }

        /// What the cards that draw the plan - Goals met, Your plan and Plan progress - draw, by
        /// what the tab knows about steps.
        var planCards: PlanCards {
            switch stepsAccess {
            case .denied:
                return .connectPrompt
            case .unknown:
                return .waiting
            // A locked store found on a return keeps what the tab already drew; found on a load,
            // it leaves the read on its way, and the cards wait with it.
            case .granted, .unavailable:
                return isLoadingSteps ? .waiting : .plan
            }
        }

        /// What Your companion draws: what the plan's cards draw, since its next stage's day is
        /// today's walk, except that its ladder also waits for the tank's own days - the first
        /// load's, or a newer tank's than the days the tab holds.
        var companionCards: PlanCards {
            guard planCards == .plan else { return planCards }
            guard let tank = currentTank, companionSteps?.tankID == tank.id else { return .waiting }
            return .plan
        }
    }

    /// The running tank's days, and the tank they were read for.
    struct CompanionSteps: Equatable, Sendable {
        /// The tank the days were read for. A tank started since is not described by them.
        let tankID: UUID
        /// One entry a day from the tank's start, oldest first, the first day holding only what
        /// the tank saw (`HealthKitService.dailySteps(since:to:)`).
        let days: [DayCount]
    }

    /// What the cards that draw the plan draw: Goals met, Your plan and Plan progress - and Your
    /// companion, whose next stage's day is today's walk (`State.companionCards`).
    public enum PlanCards: Equatable, Sendable {
        /// The Connect prompt in place of the plan's numbers, as every steps card draws it: with
        /// no steps to read there is no plan to state.
        case connectPrompt
        /// Their loading state: the read is on its way, or has not been asked for yet. The
        /// numbers from an empty history would be the starter goal, not the reader's plan.
        case waiting
        /// The plan, from the read.
        case plan
    }

    /// HealthKit access state for the steps charts. `granted` covers both
    /// "got samples" and "got an empty array while steps are readable" - an
    /// empty chart is not the Connect prompt. `denied` covers both
    /// "the probe read no steps" and "a steps read threw" - no steps access looks
    /// like no data to the user, and the Connect prompt is friendlier than an
    /// error alert.
    public enum StepsAccess: Equatable, Sendable {
        /// Not probed yet: the tab has never loaded, or its first load's probe is still in
        /// flight.
        case unknown
        case granted
        case denied
        /// Asked, and Health's store could not be opened - the device was locked -
        /// so the answer is neither granted nor denied. Draws like a load still in
        /// flight rather than the prompt, which would send someone to fix a
        /// permission that may well be on, and the next return reloads the tab.
        ///
        /// Apart from `unknown` because the two differ in what a return should do:
        /// an `unknown` tab already has a probe on its way, or has never been opened,
        /// and an `unavailable` one has nothing coming until something asks again.
        case unavailable

        /// What an answer about steps access draws on this tab.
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

        case onLoad
        /// The tab became visible again, after its first visit.
        ///
        /// Its view event re-fires alongside the `$screen` the app root announces, so the two
        /// count the same visits rather than one counting visits and the other app launches:
        /// `.onLoad` is `@State`-backed and a tab view is never torn down. It also starts a new
        /// visit for the connect prompt's count, and reads the recent days again in place - the
        /// reader has probably walked since they last looked, and nothing else would tell the
        /// tab.
        case tabReappeared
        /// Re-read steps access after the app returns to the foreground or the onboarding
        /// replay closes - the two moments a permission can change under a running process.
        /// Sent by the app root beside HealthSync's and Settings' own re-reads, whichever tab
        /// is showing, since the Connect prompt sends the reader to the Health app and
        /// straight back.
        ///
        /// Cheap by construction. A tab showing the prompt asks once and reloads only when the
        /// answer has changed; a tab whose load found Health's store locked reloads outright;
        /// a tab with readable steps reads its recent days again in place, since a return from
        /// the background is usually a return from a walk. A tab never opened does nothing.
        case refreshStepsAccess
        case stepsAccessRefreshed(StepsReadAccess)
        /// The first load again, loading states and all, without the screen announcement.
        /// Reached from a denied → readable flip, and from a return to a tab whose load found
        /// Health's store locked: either way the tab holds no history worth keeping, so the
        /// whole of it is read again.
        case reload
        case stepsAuthChecked(StepsReadAccess)
        /// A read of the whole history landed.
        case historyLoaded(Result<[DayCount], Error>)
        /// A read of the last eight days landed, to put in place of what the history held for
        /// them.
        case recentStepsLoaded(Result<[DayCount], Error>)
        /// A read of the running tank's days landed, for Your companion: the tank it was read for,
        /// and its steps a day since it started.
        case companionStepsLoaded(tankID: UUID, Result<[DayCount], Error>)
        /// HealthKit delivered steps while the tab was selected and the app in front. Sent by
        /// the app root, which is the one reducer that sees both the delivery and which tab is
        /// showing. The reader is walking with the tab open, so it reads the days that moved.
        case stepsDelivered

        case shareTapped
        case connectAppleHealthTapped
        /// The connect prompt is in front of someone for the first time in this visit to the
        /// tab. Analytics only, sent by the reducer once it has marked the count, which the
        /// analytics closure could not do: it runs before the reducer (see
        /// `State.connectPromptReported`).
        case connectPromptAppeared
        case calendarPreviousMonthTapped
        case calendarNextMonthTapped
        case reduceMotionChanged(Bool)
    }

    // MARK: Dependencies

    @Dependency(\.healthKitService)    var healthKitService
    @Dependency(\.sharingService)      var sharingService
    @Dependency(\.date.now)            var now

    private enum CancelID: Hashable, Sendable {
        /// A read of the step history, whole or its last days. Each one cancels the one before
        /// it, since the newer read is the one worth having.
        case stepsRead
        /// A read of the running tank's days, which goes out beside every read of the history and
        /// likewise gives way to the next one.
        case companionRead
    }

    // MARK: Body

    /// The tab's view event, with the standing tier. Nothing on the tab is locked any more,
    /// so the tier no longer changes what it shows; it rides along so the tab's numbers split
    /// by tier the way `tank_viewed`, which they are read against, does.
    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .progressViewed,
            properties: [.isPremium: .bool(state.entitlement.isPremium)]
        ))
    }

    /// The connect prompt's impression, when this visit owes one: the prompt drawn and
    /// nothing counted yet. Returned as its own action for the analytics to map, because the
    /// count remembers and the analytics closure, which runs before the reducer, cannot write
    /// down that it counted.
    ///
    /// Called from every place the prompt can come into view: the steps check and a failed
    /// steps read, which put it up, and a return to the tab, which puts a prompt already up in
    /// front of someone again.
    private static func connectPromptImpression(_ state: inout State) -> Effect<Action> {
        guard state.stepsAccess == .denied, !state.connectPromptReported else {
            return .none
        }
        state.connectPromptReported = true
        return .send(.connectPromptAppeared)
    }

    /// The prompt's tap and its impression share one payload, so the tap rate splits the way
    /// its denominator does.
    static func connectHealthCommand(_ id: AnalyticsEventId, state: State) -> AnalyticsCommand {
        .track(.init(id: id, properties: [.isPremium: .bool(state.entitlement.isPremium)]))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad, .reload:
                return load(&state, inPlace: false)

            case .tabReappeared:
                // A new visit, so the prompt's count starts over - and a prompt that is already
                // up is in front of someone again the moment the tab is, which is when it counts.
                // Sequenced rather than inlined into the merge: both take `&state`.
                state.connectPromptReported = false
                let impression = Self.connectPromptImpression(&state)
                let refresh = refreshOnReturn(&state)
                return .merge(impression, refresh)

            case .refreshStepsAccess:
                return refreshOnReturn(&state)

            case let .stepsAccessRefreshed(stepsAccess):
                // Still unreadable is the common answer - the user opened Health and changed
                // nothing - and it costs one read rather than a reload. A locked store answers
                // nothing, so the prompt keeps the denial it last had.
                guard stepsAccess == .readable, state.stepsAccess == .denied else { return .none }
                return .send(.reload)

            case let .stepsAuthChecked(stepsAccess):
                // `stepsAccess` is `HealthKitService.stepsReadAccess()` - a real
                // steps read, the only positive signal Apple gives a read-only type.
                //
                // What the answer draws comes from `StepsAccess(answer:)`, the mapping a failed
                // steps read shares. An answer that puts the prompt up may owe this visit's
                // impression of it.
                state.stepsAccess = StepsAccess(answer: stepsAccess)
                switch stepsAccess {
                case .readable:
                    return readSteps(state)
                case .notReadable:
                    state.isLoadingSteps = false
                    return Self.connectPromptImpression(&state)
                case .unknown:
                    // Health's store was locked, so the read answered nothing. The cards keep
                    // their loading states rather than the prompt, and the next return reloads.
                    return .none
                }

            case let .historyLoaded(.success(counts)):
                state.isLoadingSteps = false
                state.stepHistory = counts
                return .none

            case let .recentStepsLoaded(.success(counts)):
                state.stepHistory = Self.merge(counts, into: state.stepHistory)
                return .none

            case let .companionStepsLoaded(tankID, .success(days)):
                // Kept with the tank it was read for: the card draws it only while that tank is the
                // one running.
                state.companionSteps = CompanionSteps(tankID: tankID, days: days)
                return .none

            case let .historyLoaded(.failure(error)),
                 let .recentStepsLoaded(.failure(error)),
                 let .companionStepsLoaded(_, .failure(error)):
                // Classified the way a probe answers, through the same mapping the probe's
                // own answer takes. A read that failed because the store locked between the
                // probe and this read is the same open question as a locked probe, not a
                // denial, so it waits the same way: the cards keep what they had.
                //
                // The tank's days are a read of the same steps as the history, so they fail the
                // same way and for the same reasons, and one rule answers both.
                state.stepsAccess = StepsAccess(answer: StepsReadAccess(readFailure: error))
                guard state.stepsAccess == .denied else { return .none }
                // Silent fallback. A failed read looks like no access from the user's POV -
                // the Connect prompt is the friendlier surface than an error alert.
                state.isLoadingSteps = false
                return Self.connectPromptImpression(&state)

            case .stepsDelivered:
                // Only over a history the tab has drawn and can keep fresh: a delivery before
                // the first read, or while a read of the whole of it is on its way, has nothing
                // to add. A delivery after midnight moves the tab on to the new day, and the
                // read that follows is the whole history, as a return on a new day's is.
                guard state.stepsAccess == .granted, !state.isLoadingSteps else { return .none }
                state.today = DayKey(now, calendar: .current)
                return readSteps(state)

            case .shareTapped:
                // Render the summary card and present the share sheet: the week's steps and the
                // all-time records. The records used to be a subscriber's only; everyone who can
                // open the tab has premium, so they ride along for both tiers, and a reader with
                // none yet shares the week on its own. Fire-and-forget - no follow-up action;
                // analytics is tracked in the `.analytics` modifier.
                let records = Self.shareRecords(stepsBests: state.stepsBests, galleryRecords: state.galleryRecords)
                return .run { [steps = state.weekSteps, start = state.windowStart, end = state.windowEnd, records, sharingService] _ in
                    await sharingService.share(.statsSummary(StatsShareData(
                        steps: steps,
                        windowStart: start,
                        windowEnd: end,
                        records: records
                    )))
                }

            case .connectAppleHealthTapped:
                // State-free: the view opens the Health app via `@Environment(\.openURL)`,
                // and the analytics closure records the tap as `progress_connect_health_tapped`.
                return .none

            case .connectPromptAppeared:
                // Reported, not acted on - `connectPromptImpression` has already marked the count.
                return .none

            case .calendarPreviousMonthTapped:
                // A slice of the history, so the month is on screen the moment it is chosen.
                state.calendarMonthStart = Calendar.current.date(
                    byAdding: .month, value: -1, to: state.calendarMonthStart
                ) ?? state.calendarMonthStart
                return .none

            case .calendarNextMonthTapped:
                let next = Calendar.current.date(byAdding: .month, value: 1, to: state.calendarMonthStart) ?? state.calendarMonthStart
                // Never navigate past the current month (no future data).
                guard next <= Self.startOfMonth(now) else { return .none }
                state.calendarMonthStart = next
                return .none

            case let .reduceMotionChanged(value):
                state.reduceMotion = value
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.progress), Self.viewedCommand(state: state)]

            // The track without the screen: the app root announces `$screen: progress` for a tab
            // that comes back, and this re-reports what is on it - Settings' pattern. The
            // connect prompt's impression deliberately does not pair with it: it counts once per
            // visit, and the reducer sends it after this when the return owes it.
            case .tabReappeared:
                return [Self.viewedCommand(state: state)]

            // The connect prompt's impression, once per visit (see
            // `progress_connect_health_viewed`). The reducer decides when, and sends this,
            // because the count has to remember that it happened.
            case .connectPromptAppeared:
                return [Self.connectHealthCommand(.progressConnectHealthViewed, state: state)]

            case .connectAppleHealthTapped:
                return [Self.connectHealthCommand(.progressConnectHealthTapped, state: state)]

            case .shareTapped:
                return [.track(.init(
                    id: .progressShareTapped,
                    properties: [.isPremium: .bool(state.entitlement.isPremium)]
                ))]

            default:
                return []
            }
        }
    }

    // MARK: Loading

    /// A load: `today` moved to now, then steps access probed, and the history read on a
    /// readable answer (`readSteps`).
    ///
    /// The first load, and a reload after a tab that had nothing usable to draw, show every
    /// card's loading state and put the calendar on this month. A return to a tab that is
    /// already drawn (`inPlace`) does neither: the cards keep what they have until the new
    /// numbers land, and the calendar stays on whichever month the reader left it on. Dimming
    /// every card under a spinner whenever somebody comes back to the tab would make a glance
    /// at it a wait.
    private func load(_ state: inout State, inPlace: Bool) -> Effect<Action> {
        state.today = DayKey(now, calendar: .current)
        if !inPlace {
            state.isLoadingSteps = true
            state.calendarMonthStart = Self.startOfMonth(now)
        }
        return .run { [healthKitService] send in
            await send(.stepsAuthChecked(healthKitService.stepsReadAccess()))
        }
    }

    /// What a return reads - to the tab, or to the foreground - by what the tab last knew
    /// about steps access.
    private func refreshOnReturn(_ state: inout State) -> Effect<Action> {
        switch state.stepsAccess {
        case .denied:
            // The prompt is up, so the reader may just have fixed it in Health.
            return .run { [healthKitService] send in
                await send(.stepsAccessRefreshed(healthKitService.stepsReadAccess()))
            }
        case .unavailable:
            // The load found Health's store locked, so the tab holds no answer about steps -
            // and the whole load is what has to run again, not just the probe.
            return .send(.reload)
        case .granted:
            // The reader has probably walked since the cards were drawn.
            return load(&state, inPlace: true)
        case .unknown:
            // Never opened, or its first load's probe is still on its way.
            return .none
        }
    }

    /// Reads the steps every card draws from: the history, and beside it the running tank's own
    /// days for Your companion.
    private func readSteps(_ state: State) -> Effect<Action> {
        .merge(readHistory(state), readCompanion(state))
    }

    /// Reads the history: all of it, or only its last days.
    ///
    /// All of it while the cards wait on it (a first load, a reload) and whenever the history
    /// does not run through `today` - a return, or a delivery, on a new day - since a new day
    /// moves every card's window. Otherwise the last eight days (`recentWindow`), which are
    /// the only days a return or a delivery can have moved.
    ///
    /// A recent read therefore only ever starts once a whole one has landed, so it can never
    /// cancel one: each read cancels the one before it, and a whole read may cancel a recent
    /// one, which is fine, since it reads those days too.
    private func readHistory(_ state: State) -> Effect<Action> {
        if state.isLoadingSteps || state.stepHistory.last?.day != state.today {
            let window = Self.allTimeWindow(now: now)
            return .run { [healthKitService] send in
                await send(.historyLoaded(Result {
                    try await healthKitService.dailySteps(from: window.from, to: window.to)
                }))
            }
            .cancellable(id: CancelID.stepsRead, cancelInFlight: true)
        }
        let window = Self.recentWindow(now: now)
        return .run { [healthKitService] send in
            await send(.recentStepsLoaded(Result {
                try await healthKitService.dailySteps(from: window.from, to: window.to)
            }))
        }
        .cancellable(id: CancelID.stepsRead, cancelInFlight: true)
    }

    /// Reads the running tank's days for Your companion, whole every time: a tank runs for days
    /// rather than years, so there is nothing worth merging. Nothing with no tank, when the card is
    /// not drawn.
    private func readCompanion(_ state: State) -> Effect<Action> {
        guard let tank = state.currentTank else { return .none }
        let window = Self.companionWindow(for: tank, now: now)
        return .run { [healthKitService, tankID = tank.id] send in
            await send(.companionStepsLoaded(tankID: tankID, Result {
                try await healthKitService.dailySteps(since: window.since, to: window.to)
            }))
        }
        .cancellable(id: CancelID.companionRead, cancelInFlight: true)
    }

    /// What Your companion reads: the tank's days from the moment it started through today, or
    /// through the day a completed one finished, since nothing after that dates a stage. `to` is
    /// the start of the day after.
    static func companionWindow(for tank: Tank, now: Date) -> (since: Date, to: Date) {
        let calendar = Calendar.current
        let lastDay = calendar.startOfDay(for: max(tank.completedAt ?? now, tank.startedAt))
        let to = calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay
        return (tank.startedAt, to)
    }

    /// "All-time", bounded by a generous 10-year lookback so the per-day query
    /// stays sane - it covers essentially all HealthKit step history that
    /// matters. `to` is the start of tomorrow so today is included.
    static func allTimeWindow(now: Date) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        let from = calendar.date(byAdding: .year, value: -10, to: todayStart) ?? todayStart
        return (from, to)
    }

    /// What a return reads again: the week before today, which today's goal is set from, and
    /// today - the window the tank reads today's walk from (`DailyWalk.window(endingAt:
    /// calendar:)`). Those are the days a walk, or a Watch syncing late, can still move.
    static func recentWindow(now: Date) -> (from: Date, to: Date) {
        DailyWalk.window(endingAt: now, calendar: .current)
    }

    /// `recent` put in place of what `history` held for its days: every day before its first
    /// kept as it was read, and the rest replaced by it. `recent` is one entry a day, oldest
    /// first, and runs through today, so the history comes out that way too - with a day it
    /// did not hold yet added on the end. An empty read changes nothing.
    static func merge(_ recent: [DayCount], into history: [DayCount]) -> [DayCount] {
        guard let first = recent.first?.day else { return history }
        return Array(history.prefix { $0.day < first }) + recent
    }

    // MARK: Slicing the history

    /// The weekly chart's half-open window: the six days before `today`, and `today`.
    static func weekWindow(through today: DayKey) -> (from: Date, to: Date) {
        let calendar = Calendar.current
        let todayStart = today.start(in: calendar) ?? calendar.startOfDay(for: Date())
        let from = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        return (from, to)
    }

    /// One entry for each day from `start` up to `end`, oldest first, read from `history`.
    ///
    /// A day the history does not hold reads as none walked. Only ever today, and only for the
    /// moment between a return on a new day and its read landing: the history runs through the
    /// day it was read on. A history with nothing in it - nothing read yet - gives no days at
    /// all, so a chart with no read behind it draws no bars rather than a week of zeros.
    static func days(from start: Date, to end: Date, of history: [DayCount]) -> [DayCount] {
        guard !history.isEmpty else { return [] }
        let calendar = Calendar.current
        let first = DayKey(start, calendar: calendar)
        // The window is at the end of the history, so its newest days are all it needs.
        let held = Dictionary(
            history.reversed().prefix { $0.day >= first }.map { ($0.day, $0.count) },
            uniquingKeysWith: { newest, _ in newest }
        )
        var days: [DayCount] = []
        var cursor = calendar.startOfDay(for: start)
        while cursor < end {
            let day = DayKey(cursor, calendar: calendar)
            days.append(DayCount(day: day, count: held[day] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }

    /// Daily-average steps for each of the twelve calendar months through `today`'s, oldest
    /// first, worked out from the history under the contract the retired monthly Health read
    /// kept: a month's total over its days elapsed - every day of a past month, and the days
    /// so far of this one, today included - so the latest bar is the running pace rather than
    /// a month dragged down by days that have not happened. A month the history does not
    /// reach averages zero.
    ///
    /// Nothing when the history has nothing in it, which the card draws as "not enough
    /// history" - what it drew when the old read came back empty.
    static func monthlyAverages(of history: [DayCount], through today: DayKey) -> [MonthAverage] {
        let calendar = Calendar.current
        guard !history.isEmpty,
              let todayStart = today.start(in: calendar),
              let end = calendar.date(byAdding: .day, value: 1, to: todayStart),
              let thisMonth = calendar.dateInterval(of: .month, for: todayStart)?.start,
              let start = calendar.date(byAdding: .month, value: -11, to: thisMonth)
        else { return [] }

        let window = DayKey(start, calendar: calendar)...today
        var totals: [DayKey: Int] = [:]
        for entry in history where window.contains(entry.day) {
            totals[DayKey(year: entry.day.year, month: entry.day.month, day: 1), default: 0] += entry.count
        }

        var averages: [MonthAverage] = []
        var cursor = start
        while cursor < end {
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            let days = calendar.dateComponents([.day], from: cursor, to: min(next, end)).day ?? 0
            let month = DayKey(cursor, calendar: calendar)
            let total = totals[month] ?? 0
            averages.append(MonthAverage(
                month: month,
                value: Int((Double(total) / Double(max(1, days))).rounded())
            ))
            cursor = next
        }
        return averages
    }

    /// The days of the month starting `monthStart` that `history` holds, oldest first. A day it
    /// does not hold - one still to come - is left out, and the calendar draws it blank.
    static func calendarDays(of history: [DayCount], monthStart: Date) -> [DayCount] {
        let month = DayKey(monthStart, calendar: .current)
        return history.filter { $0.day.year == month.year && $0.day.month == month.month }
    }

    /// The days of the month starting `monthStart` that met their goal, counted from `from`
    /// through `through` - the plan's first day and today - so a month before the plan, or one
    /// still to come, marks none.
    static func goalsMet(
        inMonthStarting monthStart: Date,
        of history: WalkPlanHistory,
        from: DayKey,
        through: DayKey
    ) -> Set<DayKey> {
        let calendar = history.calendar
        guard let month = calendar.dateInterval(of: .month, for: monthStart),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end)
        else { return [] }
        let first = max(DayKey(month.start, calendar: calendar), from)
        let last = min(DayKey(lastDay, calendar: calendar), through)
        guard first <= last else { return [] }
        return Set(history.daysMeetingGoal(from: first, through: last))
    }

    /// Start of the calendar month containing `now`.
    static func startOfMonth(_ now: Date) -> Date {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        return calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
    }

    // MARK: Personal bests

    /// Derives the steps records from the all-time daily series: best single day, best
    /// rolling 7-day total, and best calendar month.
    ///
    /// There is no streak. It was the longest run of days at 10,000 steps or more, and the
    /// onboarding tour promises the reader there are no streaks to lose.
    static func metricBests(from series: [DayCount]) -> MetricBests {
        MetricBests(
            bestDay: bestDay(series),
            bestWeek: bestWeek(series),
            bestMonth: bestMonth(series)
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
    /// daily-average like the Monthly-average card - so a partial current month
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

    /// The all-time records for the share card - best steps day, fastest tank,
    /// most-raised species. Each is included only when it exists, so a reader with
    /// no records yet still shares the weekly chart on its own. Labels + value formats
    /// reuse the tab's own catalog.
    static func shareRecords(stepsBests: MetricBests, galleryRecords: [GalleryRecord]) -> [ShareStatRecord] {
        var records: [ShareStatRecord] = []

        if let bestDay = stepsBests.bestDay, bestDay.value > 0 {
            records.append(ShareStatRecord(
                label: String(localized: "Progress.PersonalBests.BestDay", bundle: .module),
                value: String(localized: "Progress.TankRecords.Steps \(bestDay.value.formatted())", bundle: .module)
            ))
        }

        let tank = tankRecords(from: galleryRecords)
        if let fastest = tank.fastestTank {
            records.append(ShareStatRecord(
                label: String(localized: "Progress.TankRecords.Fastest", bundle: .module),
                value: String(localized: "Progress.TankRecords.DayCount \(fastest.value)", bundle: .module)
            ))
        }
        if let species = tank.topSpecies {
            records.append(ShareStatRecord(
                label: String(localized: "Progress.TankRecords.TopSpecies", bundle: .module),
                value: species.species.displayName
            ))
        }

        return records
    }
}

// MARK: - View

/// The Progress tab's root, mounted by the app screen's `TabView`.
///
/// `ProgressTabView` rather than `ProgressView`: a type of that name in this module would
/// shadow SwiftUI's spinner, which the cards' loading overlays call by name.
public struct ProgressTabView: View {

    @Bindable var store: StoreOf<ProgressFeature>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<ProgressFeature>) {
        self.store = store
    }

    public var body: some View {
        ProgressContent(store: store)
            .onLoad { store.send(.onLoad) }
            .onChange(of: reduceMotion, initial: true) { _, new in
                store.send(.reduceMotionChanged(new))
            }
    }
}

/// The tab's chrome - the NavigationStack, the scrolling container, and the share button in
/// the navigation bar. The scrollable body itself lives in `ProgressScreenContent` so
/// snapshot tests can render the full height directly (a `ScrollView` clips to the viewport,
/// hiding the below-the-fold cards). No `.onLoad` / reduce-motion observer here (those live
/// on `ProgressTabView`), so it renders against any pre-set State. `internal` so
/// `@testable import Progress` exposes it.
///
/// No close button: this is a tab root, and the tab bar is the way off it.
struct ProgressContent: View {

    @Bindable var store: StoreOf<ProgressFeature>

    var body: some View {
        NavigationStack {
            ScrollView {
                ProgressScreenContent(store: store)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Progress.root)
            .navigationTitle(Text("Progress.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.shareTapped)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Progress.Share", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Progress.share)
                }
            }
        }
    }
}

/// The scrollable Progress content - the full vertical stack of cards, extracted
/// from `ProgressContent`'s chrome so snapshot tests render it via
/// `.image(layout: .sizeThatFits)` at full height rather than the
/// viewport-clipped `ScrollView`. `internal` so `@testable import Progress`
/// exposes it.
struct ProgressScreenContent: View {

    /// The widest the card column grows. The sheet this tab replaced was page-sized on iPad,
    /// and a tab root spans the whole display: a card stretched across a thousand points is a
    /// chart with its bars an inch apart and its labels at opposite ends of the screen.
    static let maxColumnWidth: CGFloat = 720

    @Bindable var store: StoreOf<ProgressFeature>
    @Environment(\.openURL) private var openURL

    var body: some View {
        // Worked out once for every card that draws the plan, from one build of its history.
        let state = store.state
        let history = state.planHistory
        let plan = state.plan(from: history)
        let planCards = state.planCards
        VStack(alignment: .leading, spacing: 24) {
            GoalsMetCard(
                goalsMet: state.goalsMet(from: history),
                content: planCards,
                today: state.today,
                onConnectHealth: openAppleHealth
            )
            YourPlanCard(
                plan: plan,
                content: planCards,
                showsHowWeSetIt: $store.showsHowWeSetIt,
                onConnectHealth: openAppleHealth
            )
            PlanProgressCard(plan: plan, content: planCards, onConnectHealth: openAppleHealth)
            // No card with no tank: the Home tab is on the theme step, and there is no creature.
            if let companion = state.companion(from: history) {
                CompanionCard(
                    companion: companion,
                    content: state.companionCards,
                    onConnectHealth: openAppleHealth
                )
            }
            weeklySection
            monthlySection
            calendarSection(goalsMet: state.calendarGoalsMet(from: history))
            personalBestsSection
            tankRecordsSection
        }
        .frame(maxWidth: Self.maxColumnWidth)
        .padding(16)
        // Centres the capped column on iPad. On a phone the column is the full width anyway.
        .frame(maxWidth: .infinity)
    }

    /// Section header above a card - bold, left-aligned, and an accessibility header so
    /// VoiceOver can jump between sections.
    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.title2.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var weeklySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.Weekly.Title")
            weeklyCard
        }
    }

    /// The "Monthly average" section - daily-average steps per month for the trailing 12
    /// months.
    private var monthlySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.Monthly.Title")
            monthlyCard
        }
    }

    /// The weekly card: the date-range header over the steps chart, inside one
    /// material panel.
    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            dateRangeHeader
            stepsHalf
        }
        .statCardSurface()
    }

    private var monthlyCard: some View {
        // Worked out from the history once for the header and the chart both.
        let months = store.monthlySteps
        return VStack(alignment: .leading, spacing: 16) {
            monthRangeHeader(months)
            // Same denied-fallback as the weekly steps half - without it the
            // monthly steps chart just renders all-zero bars over a denied
            // read instead of telling the user how to connect.
            if store.stepsAccess == .denied {
                stepsConnectPrompt
            } else {
                StatChartSection(
                    title: "Progress.Steps.Title",
                    summary: Self.monthlyAverageSummary(months),
                    bars: months.map { StatBar(day: $0.month, value: $0.value) },
                    axisFormat: .dateTime.month(.abbreviated),
                    accessibilityFormat: .dateTime.month(.wide).year(),
                    isLoading: store.isLoadingSteps,
                    emptyMessage: "Progress.Monthly.Empty",
                    reduceMotion: store.reduceMotion
                )
            }
        }
        .statCardSurface()
    }

    /// The "Activity calendar" section - a month heatmap of daily steps, with the days that met
    /// their goal marked.
    private func calendarSection(goalsMet: Set<DayKey>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.Calendar.Title")
            calendarCard(goalsMet: goalsMet)
        }
    }

    private func calendarCard(goalsMet: Set<DayKey>) -> some View {
        ActivityCalendarView(
            monthStart: store.calendarMonthStart,
            today: store.today,
            days: store.calendarSteps,
            goalsMet: goalsMet,
            onPreviousMonth: { store.send(.calendarPreviousMonthTapped) },
            onNextMonth: { store.send(.calendarNextMonthTapped) },
            // Denied → the heatmap is replaced by the Connect prompt.
            stepsDenied: store.stepsAccess == .denied,
            onConnectHealth: openAppleHealth
        )
        // Dim + overlay a spinner while the history loads, rather than
        // swapping the whole card for a fixed-height ProgressView. Keeping
        // the grid laid out means the card height doesn't collapse and
        // expand when the read lands, so the outer ScrollView's offset
        // stays put. Moving between months loads nothing: each is a slice
        // of the history already read.
        .opacity(store.isLoadingSteps ? 0.4 : 1)
        .overlay {
            if store.isLoadingSteps {
                ProgressView()
            }
        }
        .statCardSurface()
    }

    /// The "Personal bests" section - all-time steps records (best day, best week, best
    /// month).
    private var personalBestsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.PersonalBests.Title")
            personalBestsCard
        }
    }

    private var personalBestsCard: some View {
        PersonalBestsView(
            steps: store.stepsBests,
            stepsDenied: store.stepsAccess == .denied,
            onConnectHealth: openAppleHealth
        )
        // Same stable-height loading treatment as the calendar: dim + a
        // spinner overlay while the history loads, rather than swapping the
        // card for a fixed-height placeholder.
        .opacity(store.isLoadingSteps ? 0.4 : 1)
        .overlay {
            if store.isLoadingSteps {
                ProgressView()
            }
        }
        .statCardSurface()
    }

    /// The "Tank records" section - lifetime achievements across the archived roster.
    /// Derived from `galleryRecords` (no fetch).
    private var tankRecordsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.TankRecords.Title")
            TankRecordsView(records: ProgressFeature.tankRecords(from: store.galleryRecords))
                .statCardSurface()
        }
    }

    /// "Jul 2025 – Jun 2026" above the monthly chart - the period header
    /// (mirrors the weekly `dateRangeHeader`), derived from the monthly
    /// averages. Hidden until there are some.
    @ViewBuilder
    private func monthRangeHeader(_ months: [MonthAverage]) -> some View {
        if let first = months.first?.month, let last = months.last?.month {
            Text("Progress.DateRange \(Self.monthLabel(first)) \(Self.monthLabel(last))", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var dateRangeHeader: some View {
        Text(
            "Progress.DateRange \(store.windowStart.formatted(.dateTime.month(.abbreviated).day())) \(displayEnd.formatted(.dateTime.month(.abbreviated).day()))",
            bundle: .module
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Display end-of-window is the last day inclusive - `windowEnd` is
    /// exclusive (`startOfDay(tomorrow)`), so the user-facing range reads
    /// "May 13 – May 19" while the window is `[May 13, May 20)`.
    private var displayEnd: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: store.windowEnd) ?? store.windowEnd
    }

    /// Opens the Health app (where the Steps toggle lives) and logs the tap.
    /// Shared by every steps surface that can hit a denied read.
    private func openAppleHealth() {
        store.send(.connectAppleHealthTapped)
        if let url = URL(string: "x-apple-health://") {
            openURL(url)
        }
    }

    /// The steps Connect-Apple-Health prompt - shown wherever a steps surface
    /// can't read (weekly, monthly average, activity calendar, personal bests).
    private var stepsConnectPrompt: some View {
        ConnectAppleHealthPrompt(onConnect: openAppleHealth)
    }

    @ViewBuilder
    private var stepsHalf: some View {
        switch store.stepsAccess {
        case .denied:
            stepsConnectPrompt
        // `.unavailable` on a load keeps `isLoadingSteps` set, so it draws as a load still
        // in flight: neither a chart it has no data for nor a prompt it has no reason for.
        // On a return it keeps the week it already drew.
        case .unknown, .unavailable, .granted:
            let week = store.weekSteps
            StatChartSection(
                title: "Progress.Steps.Title",
                summary: Self.weeklySummary(week),
                bars: week.map { StatBar(day: $0.day, value: $0.count) },
                axisFormat: .dateTime.weekday(.abbreviated),
                accessibilityFormat: .dateTime.weekday(.wide).month(.wide).day(),
                isLoading: store.isLoadingSteps,
                emptyMessage: nil,
                reduceMotion: store.reduceMotion
            )
        }
    }

    // MARK: Summary builders

    /// "Total 25,000 ÷ 7 days = Avg 3,571" for a weekly metric, or nil when
    /// there's no data yet (so the section hides the line rather than render a
    /// degenerate "0 ÷ 0" formula). Round-to-nearest, not truncation.
    private static func weeklySummary(_ data: [DayCount]) -> Text? {
        guard !data.isEmpty else { return nil }
        let total = data.reduce(0) { $0 + $1.count }
        let average = Int((Double(total) / Double(data.count)).rounded())
        return Text(
            "Progress.SummaryLine \(total.formatted()) \(data.count.formatted()) \(average.formatted())",
            bundle: .module
        )
    }

    /// "avg 10,745" - the mean of a monthly metric's per-month daily-averages,
    /// or nil when there's no data. The period range is shown once in
    /// `monthRangeHeader`, so each section's summary is just the average.
    private static func monthlyAverageSummary(_ averages: [MonthAverage]) -> Text? {
        guard !averages.isEmpty else { return nil }
        let total = averages.reduce(0) { $0 + $1.value }
        let average = Int((Double(total) / Double(averages.count)).rounded())
        return Text("Progress.Monthly.Avg \(average.formatted())", bundle: .module)
    }

    private static func monthLabel(_ key: DayKey?) -> String {
        guard let key, let date = StatBar.date(for: key) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }
}

// MARK: - Shared stat chart

/// One bar in a chart - a day or a month, the `Date` it plots at, and the value.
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

/// One metric's chart section - shared by the weekly card and the monthly
/// card so both use the exact same layout: an optional title, a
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
    /// history"). Weekly passes nil - its window is always zero-filled.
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
    /// the verbose date as the VoiceOver label. No emphasis - these bars are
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
            Text("Progress.ConnectHealth.Title", bundle: .module)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Progress.ConnectHealth.Message", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onConnect) {
                Text("Progress.ConnectHealth.CTA", bundle: .module)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 12)
            }
            .glassProminentButtonStyle()
            .controlSize(.regular)
            .padding(.top, 4)
            .accessibilityIdentifier(AccessibilityID.Progress.connectHealth)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

extension View {
    /// The shared card panel: padded content on a rounded `.regularMaterial` surface.
    /// Used by every card on the tab so they read alike.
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
