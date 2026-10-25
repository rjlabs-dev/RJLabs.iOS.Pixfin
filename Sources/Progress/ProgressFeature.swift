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
/// tank's creature at every stage it has reached ("Your companion"), a week's steps against each
/// day's goal ("Your steps"), how the reader's walking has moved ("Changes") and where it sits on a
/// scale of steps a day ("Activity level"), then the activity calendar, personal bests and tank
/// records. The share button in its navigation bar posts the plan and how it is going as a card
/// (`ProgressShareData`), packed from what those cards draw, through `SharingService`.
///
/// **Every steps card slices one read.** The tab reads the reader's daily steps once, ten
/// years of them (`State.stepHistory`), and cuts the weeks, the periods Changes compares, the
/// 30 days Activity level places, the calendar and the bests from that one series - so no two
/// cards can disagree about a day, moving between weeks or months reads nothing, and the plan's
/// goal on any day is worked out from the same steps (`State.planHistory`). A return reads only
/// the last days again.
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
        /// Today, as of the tab's last load, return or step delivery: the day every card counts
        /// from - the plan's goal, this week, the periods Changes compares, the ring on the
        /// calendar. Each of those moves it, so a tab left open past midnight moves on with the
        /// reader.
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
        /// Whether Activity level's info sheet is up: the bands, their ranges and the paper they
        /// come from. Opened by the card's info button (`activityLevelInfoTapped`), which is
        /// tracked, and closed through the binding, by its close button or a swipe.
        var showsActivityLevelInfo: Bool
        /// Whether the Health access guide is up: how to turn on Steps for Pixfin in iOS
        /// Settings, opened by the connect prompt (`connectAppleHealthTapped`) and closed by its
        /// Go to Settings, its close button or a swipe.
        var showsHealthAccessGuide: Bool
        /// Your steps' week, counted back from this one: `0` this week, up to three weeks ago
        /// (`ProgressSteps.weeksShown`). Moving to another week reads nothing: every week is a
        /// slice of `stepHistory`. Back on this week on a first load, as the calendar is back on
        /// this month; a return keeps the week the reader left it on.
        var stepsWeeksAgo: Int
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
        /// The cards the scroll view last said were half on screen: each card's latest word, both
        /// ways (`cardVisibilityChanged`).
        ///
        /// Kept while the tab is away, since the scroll view need not say anything again when it
        /// comes back: what was on screen when the reader left is what is on screen when they
        /// return, and a card that turned visible while they were away is waiting here for it.
        var visibleCards: Set<ProgressCard>
        /// The cards this visit has reported (`progress_card_viewed`), each at most once, so a
        /// card's reports over `progress_viewed` is the share of visits that reached it.
        ///
        /// A visit is what `progress_viewed` counts: the first load, then each return to the tab.
        /// Each starts with the cards already on screen reported (`cardsOnScreen`), whether or not
        /// the scroll view says so again, and a card that turns visible after that reports once,
        /// the first time.
        var reportedCards: Set<ProgressCard>
        /// Survives view recreation, unlike the view's `onLoad` flag.
        var didLoad = false
        /// Whether the tab is the one on screen: from its load, or a return to it, until it leaves
        /// for another tab (`tabDisappeared`). Not whether the app is in front.
        ///
        /// A card reports only while this holds. `onScrollVisibilityChange` measures against the
        /// scroll view's own bounds rather than the screen, and a read that lands while another tab
        /// is up changes the cards with nobody looking - the paywall found the same with its pages
        /// laid out off-screen. A card that turns visible while the tab is away waits in
        /// `visibleCards` for the next visit, and reports then.
        var isInFront: Bool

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
            self.visibleCards = []
            self.reportedCards = []
            self.isInFront = false
            self.showsHowWeSetIt = false
            self.showsActivityLevelInfo = false
            self.showsHealthAccessGuide = false
            self.stepsWeeksAgo = 0
            self.companionSteps = nil
        }

        // MARK: Slices of the history

        /// "Activity calendar" - the days of the month on show that the history holds.
        var calendarSteps: [DayCount] {
            ProgressFeature.calendarDays(of: stepHistory, monthStart: calendarMonthStart)
        }

        /// "Personal bests" - the all-time steps records: best day, best week, best month, and
        /// which of them the reader set in the last seven days.
        var stepsBests: MetricBests {
            ProgressFeature.metricBests(from: stepHistory, today: today, calendar: .current)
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

        /// "Your steps" - the week on show, each day against its goal, and its average a day.
        var steps: ProgressSteps { steps(from: planHistory) }

        /// "Changes" - how the reader's walking has moved, a row for each period with enough
        /// days to compare.
        var changes: ProgressChanges { changes(from: planHistory) }

        /// "Activity level" - the band the reader's last 30 days are in and the band their plan
        /// leads to. `nil` while those 30 days hold fewer than three with steps, when the card is
        /// not drawn.
        var activityLevel: ProgressActivityLevel? { activityLevel(from: planHistory) }

        // The same from a history built once. Building one is the costly part - a dictionary
        // of every day read, ten years of them - so the tab's body builds it once and draws
        // every card from it (`ProgressScreenContent`).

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

        func steps(from history: WalkPlanHistory) -> ProgressSteps {
            ProgressSteps(history: history, today: today, startedOn: planStartedOn, weeksAgo: stepsWeeksAgo)
        }

        func changes(from history: WalkPlanHistory) -> ProgressChanges {
            ProgressChanges(history: history, today: today, startedOn: planStartedOn)
        }

        func activityLevel(from history: WalkPlanHistory) -> ProgressActivityLevel? {
            ProgressActivityLevel(history: history, today: today)
        }

        /// "Changes" when the tab draws it: only over the plan, and only with something to say. A
        /// period short of three days with steps is not compared, and a card of no rows says
        /// nothing.
        func drawnChanges(from history: WalkPlanHistory) -> ProgressChanges? {
            guard planCards == .plan else { return nil }
            let drawn = changes(from: history)
            return drawn.rows.isEmpty ? nil : drawn
        }

        /// "Activity level" when the tab draws it: only over the plan, and only with a band to
        /// place, which fewer than three of the last thirty days with steps cannot give.
        func drawnActivityLevel(from history: WalkPlanHistory) -> ProgressActivityLevel? {
            guard planCards == .plan else { return nil }
            return activityLevel(from: history)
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

        /// What the cards that draw the plan - Goals met, Your plan and Plan progress, and Your
        /// steps, whose days are measured against it - draw, by what the tab knows about steps.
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

        // MARK: Cards on screen

        /// The cards the tab draws, in the order it draws them: what a card's `position` on
        /// `progress_card_viewed` counts among.
        var drawnCards: [ProgressCard] { drawnCards(from: planHistory) }

        /// The same from a history built once. Your companion needs a tank and nothing else
        /// (`companion(from:)`); Changes and Activity level are the tab's own two conditions
        /// (`drawnChanges(from:)`, `drawnActivityLevel(from:)`), which `ProgressScreenContent`
        /// draws them by.
        func drawnCards(from history: WalkPlanHistory) -> [ProgressCard] {
            ProgressCard.allCases.filter { card in
                switch card {
                case .yourCompanion:
                    currentTank != nil
                case .changes:
                    drawnChanges(from: history) != nil
                case .activityLevel:
                    drawnActivityLevel(from: history) != nil
                case .goalsMet, .yourPlan, .planProgress, .yourSteps,
                     .activityCalendar, .personalBests, .tankRecords:
                    true
                }
            }
        }

        /// The cards the scroll view last said were half on screen, among the cards drawn now,
        /// each with its place among them and in the order they are drawn: what a visit starting
        /// now reports at once.
        ///
        /// A card no longer drawn is left out, whatever the scroll view last said: it was removed,
        /// and a card says nothing on its way out.
        var cardsOnScreen: [(card: ProgressCard, position: Int)] {
            guard !visibleCards.isEmpty else { return [] }
            return drawnCards.enumerated().compactMap { index, card in
                visibleCards.contains(card) ? (card: card, position: index + 1) : nil
            }
        }

        /// Where `card`, turning half visible, reports from: its place among the cards drawn,
        /// 1-based. `nil` when it does not report: the tab is away, the card has already reported
        /// this visit, or it is not drawn.
        func positionToReport(_ card: ProgressCard) -> Int? {
            guard isInFront, !reportedCards.contains(card),
                  let index = drawnCards.firstIndex(of: card)
            else { return nil }
            return index + 1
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

    /// What the cards that draw the plan draw: Goals met, Your plan and Plan progress, Your steps,
    /// whose days are measured against it - and Your companion, whose next stage's day is today's
    /// walk (`State.companionCards`). Changes and Activity level are drawn only over the plan, and
    /// only with something to say: a row, or three days of the last thirty with steps.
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
        /// visit for the connect prompt's count and for the cards' (`State.reportedCards`), and
        /// reads the recent days again in place - the reader has probably walked since they last
        /// looked, and nothing else would tell the tab.
        case tabReappeared
        /// The tab left the screen for another tab. Sent by its view's `.onDisappear`, so cards
        /// that turn visible while it is away wait for the next visit (`State.isInFront`).
        case tabDisappeared
        /// A card crossed half on screen, one way or the other. Sent by every card's
        /// `onScrollVisibilityChange` on both transitions: the depth event
        /// (`progress_card_viewed`) is reported from it, once per card per visit.
        case cardVisibilityChanged(ProgressCard, isVisible: Bool)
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
        /// The first load again, loading states and all, without the screen announcement, and
        /// inside the visit it happens in rather than starting one. Reached from a denied →
        /// readable flip, and from a return to a tab whose load found Health's store locked:
        /// either way the tab holds no history worth keeping, so the whole of it is read again.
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
        /// The hard gate shut while this tab was the one on screen. Sent by the app root, which
        /// brings the Tank tab forward because the paywall's cover goes up only over that tab.
        /// Closes whichever sheet is up, so this reducer rather than SwiftUI says what is on
        /// screen as the cover goes up, and reports nothing: nothing behind the sheet is revealed.
        case hardGateShut

        case shareTapped
        case connectAppleHealthTapped
        /// The Health access guide's Go to Settings: takes the guide down, and the view opens
        /// Settings.
        case healthAccessGuideGoToSettingsTapped
        /// The connect prompt is in front of someone for the first time in this visit to the
        /// tab. Analytics only, sent by the reducer once it has marked the count, which the
        /// analytics closure could not do: it runs before the reducer (see
        /// `State.connectPromptReported`).
        case connectPromptAppeared
        /// Your steps' week menu chose a week, counted back from this one. It carries the week
        /// rather than going through the binding reducer so the analytics can report the week it
        /// lands on: the analytics closure runs before the reducer, while the state still holds
        /// the week being left.
        case stepsWeekPicked(Int)
        /// Activity level's info button: opens the sheet of bands, their ranges and their source.
        case activityLevelInfoTapped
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

    /// A card half on screen for the first time in a visit: which card, its place among the cards
    /// drawn, and the standing tier, so the depth splits the way `progress_viewed`, its
    /// denominator, does. Nothing about what the card says: its numbers are Health measurements
    /// of the reader.
    static func cardViewedCommand(_ card: ProgressCard, position: Int, state: State) -> AnalyticsCommand {
        .track(.init(
            id: .progressCardViewed,
            properties: [
                .progressCard: .string(card.rawValue),
                .position: .int(position),
                .isPremium: .bool(state.entitlement.isPremium),
            ]
        ))
    }

    /// The cards a visit starting now reports at once, in the order they are drawn.
    static func cardsOnScreenCommands(state: State) -> [AnalyticsCommand] {
        state.cardsOnScreen.map { cardViewedCommand($0.card, position: $0.position, state: state) }
    }

    /// A visit starts - the tab's first load, or a return to it: the tab is in front, and the
    /// cards on screen count for this visit at once (`State.cardsOnScreen`), whether or not the
    /// scroll view says so again. The analytics closure reports them from the same derivation,
    /// reading the state before this runs, so the two cannot disagree about which were reported.
    private static func beginVisit(_ state: inout State) {
        let onScreen = Set(state.cardsOnScreen.map { $0.card })
        // A card no longer drawn is not on screen, whatever the scroll view last said.
        state.visibleCards = onScreen
        state.reportedCards = onScreen
        state.isInFront = true
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                guard !state.didLoad else { return .none }
                state.didLoad = true
                // The first visit. Its load is `.task`-backed, so the scroll view can report the
                // cards at the top before it arrives; they count for this visit here.
                Self.beginVisit(&state)
                return load(&state, inPlace: false)

            case .reload:
                // The same visit, read again: no card reports because of it.
                return load(&state, inPlace: false)

            case .tabReappeared:
                guard !state.isInFront else { return .none }
                // A new visit, so the prompt's count starts over - and a prompt that is already
                // up is in front of someone again the moment the tab is, which is when it counts.
                // The cards start over too, the ones on screen counted at once. The visit begins
                // before anything else here moves the state, which is the state the analytics
                // closure reported the cards from. Sequenced rather than inlined into the merge:
                // both take `&state`.
                Self.beginVisit(&state)
                state.connectPromptReported = false
                let impression = Self.connectPromptImpression(&state)
                let refresh = refreshOnReturn(&state)
                return .merge(impression, refresh)

            case .tabDisappeared:
                // What turns visible from here on waits in `visibleCards` for the next visit.
                state.isInFront = false
                return .none

            // See the action. The tab's own disappearance follows from the view, as for any
            // switch away from it.
            case .hardGateShut:
                state.showsActivityLevelInfo = false
                state.showsHealthAccessGuide = false
                return .none

            case let .cardVisibilityChanged(card, isVisible):
                guard isVisible else {
                    state.visibleCards.remove(card)
                    return .none
                }
                // Read from the derivation the analytics closure reports from, so the two never
                // disagree about which cards were reported.
                if state.positionToReport(card) != nil {
                    state.reportedCards.insert(card)
                }
                state.visibleCards.insert(card)
                return .none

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
                // Render the plan's card and present the share sheet, packed from what the cards
                // above draw (`shareData(from:)`), so the card says what the screen does. Refused
                // while there is no plan to post: the button is disabled then, so only a tap
                // already on its way as the plan went - the Connect prompt going up under it - can
                // land here. Fire-and-forget - no follow-up action; analytics is tracked in the
                // `.analytics` modifier.
                guard let data = state.shareData(from: state.planHistory) else { return .none }
                return .run { [sharingService] _ in
                    await sharingService.share(.progressSummary(data))
                }

            case .connectAppleHealthTapped:
                // Puts up the guide to the switch in iOS Settings; the analytics closure records
                // the tap as `progress_connect_health_tapped`.
                state.showsHealthAccessGuide = true
                return .none

            case .healthAccessGuideGoToSettingsTapped:
                // The view opens Settings; the return to the foreground re-reads access
                // (`refreshStepsAccess`), as it did after a trip to Health.
                state.showsHealthAccessGuide = false
                return .none

            case .connectPromptAppeared:
                // Reported, not acted on - `connectPromptImpression` has already marked the count.
                return .none

            case let .stepsWeekPicked(weeksAgo):
                // A slice of the history, like a month on the calendar: the week is on screen the
                // moment it is chosen.
                state.stepsWeeksAgo = ProgressSteps.clamped(weeksAgo: weeksAgo)
                return .none

            case .activityLevelInfoTapped:
                // The sheet closes through the binding, by its close button or a swipe.
                state.showsActivityLevelInfo = true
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
            // The visit, then the cards already on screen for it, in the order they are drawn: a
            // depth profile read against the visits has to find them after the visit they count
            // for.
            case .onLoad:
                guard !state.didLoad else { return [] }
                return [.screen(.progress), Self.viewedCommand(state: state)]
                    + Self.cardsOnScreenCommands(state: state)

            // The track without the screen: the app root announces `$screen: progress` for a tab
            // that comes back, and this re-reports what is on it - Settings' pattern - with the
            // cards on screen after it, as the first load reports them. The connect prompt's
            // impression deliberately does not pair with it: it counts once per visit, and the
            // reducer sends it after this when the return owes it.
            case .tabReappeared:
                guard !state.isInFront else { return [] }
                return [Self.viewedCommand(state: state)] + Self.cardsOnScreenCommands(state: state)

            // Guarded on the state before the reducer marks the card, so the reducer's own
            // bookkeeping is what makes this once per card per visit, and the view sends every
            // transition without deduplicating anything itself - as the paywall's benefit rows did.
            case let .cardVisibilityChanged(card, isVisible):
                guard isVisible, let position = state.positionToReport(card) else { return [] }
                return [Self.cardViewedCommand(card, position: position, state: state)]

            // The connect prompt's impression, once per visit (see
            // `progress_connect_health_viewed`). The reducer decides when, and sends this,
            // because the count has to remember that it happened.
            case .connectPromptAppeared:
                return [Self.connectHealthCommand(.progressConnectHealthViewed, state: state)]

            case .connectAppleHealthTapped:
                return [Self.connectHealthCommand(.progressConnectHealthTapped, state: state)]

            case .healthAccessGuideGoToSettingsTapped:
                return [Self.connectHealthCommand(.progressHealthGuideSettingsTapped, state: state)]

            // A tap that shares, and nothing about what it shares: the card's numbers are Health
            // measurements of the reader. A tap refused for want of a plan posts nothing, and
            // reports nothing.
            case .shareTapped:
                guard state.canShare else { return [] }
                return [.track(.init(
                    id: .progressShareTapped,
                    properties: [.isPremium: .bool(state.entitlement.isPremium)]
                ))]

            // The week the menu lands on. The state here still holds the week being left, so a
            // choice of the week already on show - which moves nothing - reports nothing.
            case let .stepsWeekPicked(weeksAgo):
                let landed = ProgressSteps.clamped(weeksAgo: weeksAgo)
                guard landed != state.stepsWeeksAgo else { return [] }
                return [.track(.init(
                    id: .progressStepsWeekChanged,
                    properties: [.weeksAgo: .int(landed)]
                ))]

            // The sheet opened, and nothing about the reader: their band is a measurement of
            // them, read from Health, so it rides no event.
            case .activityLevelInfoTapped:
                return [.track(.init(id: .progressActivityLevelInfoOpened))]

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
    /// card's loading state and put Your steps on this week and the calendar on this month. A
    /// return to a tab that is already drawn (`inPlace`) does none of that: the cards keep what
    /// they have until the new numbers land, and the week and the month stay wherever the reader
    /// left them. Dimming every card under a spinner whenever somebody comes back to the tab
    /// would make a glance at it a wait.
    private func load(_ state: inout State, inPlace: Bool) -> Effect<Action> {
        state.today = DayKey(now, calendar: .current)
        if !inPlace {
            state.isLoadingSteps = true
            state.stepsWeeksAgo = 0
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

    /// Derives the steps records from the all-time daily series - best single day, best rolling
    /// 7-day total, and best calendar month - and which of them are new on `today`
    /// (`isNewRecord`), from the same series.
    ///
    /// There is no streak. It was the longest run of days at 10,000 steps or more, and the
    /// onboarding tour promises the reader there are no streaks to lose.
    static func metricBests(from series: [DayCount], today: DayKey, calendar: Calendar) -> MetricBests {
        let day = bestDay(series)
        let week = bestWeek(series)
        let month = bestMonth(series)
        let records: [(MetricBests.Period, PersonalBest?)] = [(.day, day), (.week, week), (.month, month)]
        let newRecords = records.compactMap { period, record -> MetricBests.Period? in
            guard let record,
                  let window = recordWindow(period, startingOn: record.day, calendar: calendar),
                  isNewRecord(window: window, in: series, today: today, calendar: calendar)
            else { return nil }
            return period
        }
        return MetricBests(bestDay: day, bestWeek: week, bestMonth: month, newRecords: Set(newRecords))
    }

    /// How recently a record must have been set to be new: its window ended in the last seven
    /// days, today included.
    static let newRecordDays = 7

    /// How many days with steps the history must hold before a record's window for the record to
    /// be new. Without it a new phone, or somebody's first weeks on a phone with no history, would
    /// call every record new: with nothing before them, the first days walked are all bests.
    static let newRecordHistoryDays = 28

    /// Whether a record held over `window` is one the reader has just set, on `today`: its window
    /// ended within the last seven days, today included, and `series` holds at least 28 days with
    /// steps before the window starts.
    ///
    /// A window still running ends today, which is how the month in progress counts: up to today.
    /// A window that starts after today - a clock set back - is not new.
    ///
    /// The rule sees only where the record sits, never what it beat, so nothing about it is kept:
    /// a tag seven days old simply goes, and a record beaten again just moves. A tie keeps the older
    /// record (`bestDay`, `bestWeek`, `bestMonth`), because equalling a record is not setting one.
    static func isNewRecord(
        window: ClosedRange<DayKey>,
        in series: [DayCount],
        today: DayKey,
        calendar: Calendar
    ) -> Bool {
        let end = min(window.upperBound, today)
        guard window.lowerBound <= end,
              let firstRecentDay = today.adding(days: 1 - newRecordDays, in: calendar),
              end >= firstRecentDay
        else { return false }
        let daysWithStepsBefore = series.reduce(0) { count, entry in
            entry.day < window.lowerBound && entry.count > 0 ? count + 1 : count
        }
        return daysWithStepsBefore >= newRecordHistoryDays
    }

    /// The days a record over `period` was set across, from `first`, its day: the day itself; the
    /// seven days from a week's first; a month from its first to its last. `nil` only for a day
    /// the calendar cannot place.
    static func recordWindow(
        _ period: MetricBests.Period,
        startingOn first: DayKey,
        calendar: Calendar
    ) -> ClosedRange<DayKey>? {
        let lastDay: DayKey?
        switch period {
        case .day:
            lastDay = first
        case .week:
            lastDay = first.adding(days: 6, in: calendar)
        case .month:
            lastDay = first.start(in: calendar)
                .flatMap { calendar.dateInterval(of: .month, for: $0) }
                .flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) }
                .map { DayKey($0, calendar: calendar) }
        }
        // A range whose ends are reversed would trap, and only a calendar that cannot place the
        // day could produce one.
        guard let last = lastDay, first <= last else { return nil }
        return first...last
    }

    /// Highest single-day value, or nil if there was no activity. Of two equal days the earlier
    /// holds the record.
    static func bestDay(_ series: [DayCount]) -> PersonalBest? {
        guard let best = series.max(by: { lhs, rhs in
            lhs.count != rhs.count ? lhs.count < rhs.count : lhs.day > rhs.day
        }), best.count > 0 else {
            return nil
        }
        return PersonalBest(value: best.count, day: best.day)
    }

    /// Highest total over any 7-consecutive-day window (or the whole series if
    /// it's shorter than 7 days); the record's day is the window's first day.
    /// nil if there was no activity. Of two equal windows the earlier holds the
    /// record: the series is oldest first, and only a higher total moves it.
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
    /// daily average - so a partial current month simply totals less rather
    /// than needing normalization.)
    ///
    /// Of two equal months the earlier holds the record. The totals are a
    /// dictionary, whose order is arbitrary, so the comparison picks the earlier
    /// month itself: left to the order, a tie went to either, and a month that
    /// only equalled the record could be tagged as setting it.
    static func bestMonth(_ series: [DayCount]) -> PersonalBest? {
        var totals: [DayKey: Int] = [:]
        for entry in series {
            let monthKey = DayKey(year: entry.day.year, month: entry.day.month, day: 1)
            totals[monthKey, default: 0] += entry.count
        }
        guard let best = totals.max(by: { lhs, rhs in
            lhs.value != rhs.value ? lhs.value < rhs.value : lhs.key > rhs.key
        }), best.value > 0 else {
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
            // Leaving for another tab takes this view off screen without tearing it down, so
            // `.onLoad` never fires again: the return is `tabReappeared`, sent by the app root.
            .onDisappear { store.send(.tabDisappeared) }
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
    @Environment(\.openURL) private var openURL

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
                    // Nothing to post without a plan: with the Connect prompt up, and for the
                    // moment the first read takes.
                    .disabled(!store.canShare)
                    .accessibilityLabel(Text("Progress.Share", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Progress.share)
                }
            }
        }
        // Activity level's bands, their ranges and the paper they come from.
        .sheet(isPresented: $store.showsActivityLevelInfo) {
            ActivityLevelInfoSheet()
        }
        // How to turn on Steps in iOS Settings, from any card's connect prompt.
        .sheet(isPresented: $store.showsHealthAccessGuide) {
            HealthAccessGuideSheet {
                store.send(.healthAccessGuideGoToSettingsTapped)
                if let url = HealthAccessGuideSheet.settingsURL {
                    openURL(url)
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
///
/// Every card tells the store when it is half on screen of the `ScrollView` around it
/// (`reportsVisibility`), for the depth event. What that records changes nothing drawn, so the
/// snapshots, which render this without the scroll view, are unaffected.
struct ProgressScreenContent: View {

    /// The widest the card column grows. The sheet this tab replaced was page-sized on iPad,
    /// and a tab root spans the whole display: a card stretched across a thousand points is a
    /// chart with its bars an inch apart and its labels at opposite ends of the screen.
    static let maxColumnWidth: CGFloat = 720

    @Bindable var store: StoreOf<ProgressFeature>

    var body: some View {
        // Worked out once for every card that draws the plan, from one build of its history.
        let state = store.state
        let history = state.planHistory
        let plan = state.plan(from: history)
        let planCards = state.planCards
        // The cards in `ProgressCard`'s order, which a card's `position` is read from: a card moved
        // here moves there too.
        VStack(alignment: .leading, spacing: 24) {
            GoalsMetCard(
                goalsMet: state.goalsMet(from: history),
                content: planCards,
                today: state.today,
                onConnectHealth: openAppleHealth
            )
            .reportsVisibility(of: .goalsMet, to: store)
            YourPlanCard(
                plan: plan,
                content: planCards,
                showsHowWeSetIt: $store.showsHowWeSetIt,
                onConnectHealth: openAppleHealth
            )
            .reportsVisibility(of: .yourPlan, to: store)
            PlanProgressCard(plan: plan, content: planCards, onConnectHealth: openAppleHealth)
                .reportsVisibility(of: .planProgress, to: store)
            // No card with no tank: the Home tab is on the theme step, and there is no creature.
            if let companion = state.companion(from: history) {
                CompanionCard(
                    companion: companion,
                    content: state.companionCards,
                    onConnectHealth: openAppleHealth
                )
                .reportsVisibility(of: .yourCompanion, to: store)
            }
            YourStepsCard(
                steps: state.steps(from: history),
                content: planCards,
                weeksAgo: $store.stepsWeeksAgo.sending(\.stepsWeekPicked),
                reduceMotion: state.reduceMotion,
                onConnectHealth: openAppleHealth
            )
            .reportsVisibility(of: .yourSteps, to: store)
            // Only over the plan, and only with something to say - the conditions the depth event
            // counts positions by (`State.drawnCards`).
            if let changes = state.drawnChanges(from: history) {
                ChangesCard(changes: changes)
                    .reportsVisibility(of: .changes, to: store)
            }
            if let level = state.drawnActivityLevel(from: history) {
                ActivityLevelCard(level: level) {
                    store.send(.activityLevelInfoTapped)
                }
                .reportsVisibility(of: .activityLevel, to: store)
            }
            calendarCard(goalsMet: state.calendarGoalsMet(from: history))
                .reportsVisibility(of: .activityCalendar, to: store)
            personalBestsCard
                .reportsVisibility(of: .personalBests, to: store)
            tankRecordsCard
                .reportsVisibility(of: .tankRecords, to: store)
        }
        .frame(maxWidth: Self.maxColumnWidth)
        .padding(16)
        // Centres the capped column on iPad. On a phone the column is the full width anyway.
        .frame(maxWidth: .infinity)
    }

    /// A card's title, inside the card at its top, drawn as the other cards draw theirs, and a
    /// header so VoiceOver can jump between cards. These three had their title above the card,
    /// in a larger type, until every card on the tab had one inside.
    private func cardTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The "Activity calendar" card - a month heatmap of daily steps, with the days that met
    /// their goal marked.
    private func calendarCard(goalsMet: Set<DayKey>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            cardTitle("Progress.Calendar.Title")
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
            // of the history already read. The title stays undimmed, as the
            // other cards' do while they wait.
            .opacity(store.isLoadingSteps ? 0.4 : 1)
            .overlay {
                if store.isLoadingSteps {
                    ProgressView()
                }
            }
        }
        .statCardSurface()
    }

    /// The "Personal bests" card - all-time steps records (best day, best week, best month).
    private var personalBestsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            cardTitle("Progress.PersonalBests.Title")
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
        }
        .statCardSurface()
    }

    /// The "Tank records" card - lifetime achievements across the archived roster.
    /// Derived from `galleryRecords` (no fetch).
    private var tankRecordsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            cardTitle("Progress.TankRecords.Title")
            TankRecordsView(records: ProgressFeature.tankRecords(from: store.galleryRecords))
        }
        .statCardSurface()
    }

    /// Puts up the Health access guide and logs the tap. Shared by every steps surface that
    /// can hit a denied read.
    private func openAppleHealth() {
        store.send(.connectAppleHealthTapped)
    }
}

// MARK: - Shared pieces

/// "Steps need Apple Health", with a button to the Health app: what every steps card draws in
/// place of its numbers when steps cannot be read. A denied read returns no data, so without it a
/// card would draw a week of zeros as though nothing had been walked.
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
    /// Tells the tab each time `card` crosses half on screen, both ways, for the depth event
    /// (`progress_card_viewed`).
    ///
    /// **Visibility rather than `.onAppear`**, as the paywall's benefit rows did it: the cards sit
    /// in a plain `VStack`, built on the first layout pass whether or not anyone scrolls, so every
    /// card would "appear" at once. Half on screen counts as seen, the threshold those rows used:
    /// lower would count a card peeking over the fold. **Both ways**, because the tab has to know what is
    /// on screen when somebody comes back to it, not only what has been; the reducer's bookkeeping
    /// is what makes a card report once a visit.
    @MainActor
    fileprivate func reportsVisibility(
        of card: ProgressCard,
        to store: StoreOf<ProgressFeature>
    ) -> some View {
        onScrollVisibilityChange(threshold: 0.5) { isVisible in
            store.send(.cardVisibilityChanged(card, isVisible: isVisible))
        }
    }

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
