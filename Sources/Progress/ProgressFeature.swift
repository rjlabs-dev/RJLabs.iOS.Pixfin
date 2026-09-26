import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// The Progress tab, second in the tab bar: the lifetime days-active figure over the
/// rolling-7-day steps chart, then the monthly average, the activity calendar, personal
/// bests and tank records. The share button in its navigation bar renders a summary card
/// through `SharingService`.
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

        var dailySteps: [DayCount]
        var isLoadingSteps: Bool
        var stepsAccess: StepsAccess
        var windowStart: Date
        var windowEnd: Date
        var reduceMotion: Bool
        /// App-wide premium entitlement - written only by `SubscriptionService`. Read here
        /// for analytics alone, where `is_premium` means the standing tier. Nothing on the
        /// tab is locked: anyone who can open it already has everything (`PremiumGate`).
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Archived-tank roster - drives the "Tank records" card. In memory already (no
        /// fetch); the card derives its records on the fly.
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        /// Lifetime calendar days with tracked activity - the figure the tab opens on. It was
        /// printed on the tank's quick-stat pill that opened the old Stats sheet, and moved
        /// into that sheet when the pills lost their captions: an uncaptioned number beside a
        /// day counter reading "Day 1" was two different facts wearing the same digit. In
        /// memory already, like the roster above, so the header needs no fetch.
        @Shared(.daysActive) var daysActive: Set<DayKey>
        /// "Monthly average" - daily-average steps per month for the trailing 12 months.
        var monthlySteps: [MonthAverage]
        var isLoadingMonthlySteps: Bool
        /// "Activity calendar" - a month heatmap of daily steps.
        var calendarMonthStart: Date
        var calendarToday: DayKey
        var calendarSteps: [DayCount]
        var isLoadingCalendar: Bool
        /// "Personal bests" - all-time steps records: best day, best week, best month.
        var stepsBests: MetricBests
        var isLoadingPersonalBests: Bool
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
            // Seed with Date() - the reducer recomputes from @Dependency(\.date.now) when
            // .onLoad fires, so callers never see this initial value on screen. Tests
            // construct State() and immediately send .onLoad under a controlled clock.
            let calendar = Calendar.current
            let todayStart = calendar.startOfDay(for: Date())
            self.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            self.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            self.dailySteps     = []
            self.isLoadingSteps = false
            self.stepsAccess    = .unknown
            self.reduceMotion   = false
            self.monthlySteps = []
            self.isLoadingMonthlySteps = false
            self.calendarMonthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
            self.calendarToday = DayKey(todayStart, calendar: calendar)
            self.calendarSteps = []
            self.isLoadingCalendar = false
            self.stepsBests = .empty
            self.isLoadingPersonalBests = false
            self.connectPromptReported = false
        }
    }

    /// HealthKit access state for the steps charts. `granted` covers both
    /// "got samples" and "got an empty array while steps are readable" - an
    /// empty chart is not the Connect prompt. `denied` covers both
    /// "the probe read no steps" and "dailySteps threw" - no steps access looks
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
        /// visit for the connect prompt's count, and reads the cards again in place - the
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
        /// a tab with readable steps reads its cards again in place, since a return from the
        /// background is usually a return from a walk. A tab never opened does nothing.
        case refreshStepsAccess
        case stepsAccessRefreshed(StepsReadAccess)
        /// The `.onLoad` fetches again, loading states and all, without the screen
        /// announcement. Reached from a denied → readable flip, and from a return to a tab
        /// whose load found Health's store locked: either way every steps-backed card loaded
        /// nothing usable, so re-fetching the weekly chart alone would leave the others empty.
        case reload
        case stepsAuthChecked(StepsReadAccess)
        case loadStepsCompleted(Result<[DayCount], Error>)
        case loadMonthlyStepsCompleted(Result<[MonthAverage], Error>)
        case loadCalendarStepsCompleted(Result<[DayCount], Error>)
        case loadPersonalBestStepsCompleted(Result<[DayCount], Error>)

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
                    // return reloads it.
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
                // surface than an error alert.
                state.isLoadingSteps = false
                return Self.connectPromptImpression(&state)

            case .loadMonthlyStepsCompleted(.success(let averages)):
                state.isLoadingMonthlySteps = false
                state.monthlySteps = averages
                return .none

            case .loadMonthlyStepsCompleted(.failure):
                // A failed read just leaves the chart empty (the card shows its empty
                // state). No alert.
                state.isLoadingMonthlySteps = false
                return .none

            case .loadCalendarStepsCompleted(.success(let counts)):
                state.calendarSteps = counts
                state.isLoadingCalendar = false
                return .none

            case .loadCalendarStepsCompleted(.failure):
                state.isLoadingCalendar = false
                return .none

            case .loadPersonalBestStepsCompleted(.success(let counts)):
                state.isLoadingPersonalBests = false
                state.stepsBests = Self.metricBests(from: counts)
                return .none

            case .loadPersonalBestStepsCompleted(.failure):
                // Denied / failed read - leave records empty; the card shows
                // the Connect prompt (driven by the shared stepsAccess).
                state.isLoadingPersonalBests = false
                state.stepsBests = .empty
                return .none

            case .shareTapped:
                // Render the summary card and present the share sheet: the week's steps and the
                // all-time records. The records used to be a subscriber's only; everyone who can
                // open the tab has premium, so they ride along for both tiers, and a reader with
                // none yet shares the week on its own. Fire-and-forget - no follow-up action;
                // analytics is tracked in the `.analytics` modifier.
                let records = Self.shareRecords(stepsBests: state.stepsBests, galleryRecords: state.galleryRecords)
                return .run { [steps = state.dailySteps, start = state.windowStart, end = state.windowEnd, records, sharingService] _ in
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
                let previous = Calendar.current.date(byAdding: .month, value: -1, to: state.calendarMonthStart) ?? state.calendarMonthStart
                state.calendarMonthStart = previous
                state.isLoadingCalendar = true
                return calendarEffect(monthStart: previous)

            case .calendarNextMonthTapped:
                let next = Calendar.current.date(byAdding: .month, value: 1, to: state.calendarMonthStart) ?? state.calendarMonthStart
                // Never navigate past the current month (no future data).
                guard next <= Self.startOfMonth(now) else { return .none }
                state.calendarMonthStart = next
                state.isLoadingCalendar = true
                return calendarEffect(monthStart: next)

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

    /// Every card's reads.
    ///
    /// The first load, and a reload after a tab that had nothing usable to draw, show each
    /// card's loading state and put the calendar on this month. A return to a tab that is
    /// already drawn (`inPlace`) does neither: the cards keep what they have until the new
    /// numbers land, and the calendar stays on whichever month the reader left it on. Dimming
    /// every card under a spinner whenever somebody comes back to the tab would make a glance
    /// at it a wait, and moving the calendar would draw the old month's days into the new
    /// month's grid until its read landed.
    private func load(_ state: inout State, inPlace: Bool) -> Effect<Action> {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        state.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        state.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        // The calendar's ring moves to today whichever month it is showing.
        state.calendarToday = DayKey(todayStart, calendar: calendar)
        if !inPlace {
            state.isLoadingSteps = true
            state.isLoadingMonthlySteps = true
            state.isLoadingCalendar = true
            state.isLoadingPersonalBests = true
            state.calendarMonthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
        }
        return .merge(
            .run { [healthKitService] send in
                await send(.stepsAuthChecked(healthKitService.stepsReadAccess()))
            },
            loadMonthlyStepsEffect(),
            calendarEffect(monthStart: state.calendarMonthStart),
            // The all-time daily steps series; its completion derives best day / week / month.
            loadPersonalBestStepsEffect()
        )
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
            // The load found Health's store locked, so nothing on the steps side holds an
            // answer - every card's read failed against the same store - and the whole load is
            // what has to run again, not just the probe.
            return .send(.reload)
        case .granted:
            // The reader has probably walked since the cards were drawn.
            return load(&state, inPlace: true)
        case .unknown:
            // Never opened, or its first load's probe is still on its way.
            return .none
        }
    }

    /// "Monthly average" steps fetch for the trailing 12 months - an
    /// `HKStatisticsCollectionQuery` at `.month` granularity.
    private func loadMonthlyStepsEffect() -> Effect<Action> {
        let (from, to) = Self.monthlyWindow(now: now)
        return .run { [healthKitService] send in
            await send(.loadMonthlyStepsCompleted(Result {
                try await healthKitService.monthlyAverageSteps(from: from, to: to)
            }))
        }
    }

    /// The trailing-12-months window: from the start of the month 11 months
    /// before the current month, to the start of tomorrow - so the current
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

    /// Activity-calendar fetch for `monthStart` - daily steps (HealthKit) over
    /// the month window.
    private func calendarEffect(monthStart: Date) -> Effect<Action> {
        let (from, to) = Self.calendarWindow(monthStart: monthStart, now: now)
        return .run { [healthKitService] send in
            await send(.loadCalendarStepsCompleted(Result {
                try await healthKitService.dailySteps(from: from, to: to)
            }))
        }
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

    /// All-time daily-steps fetch for the personal-bests card.
    private func loadPersonalBestStepsEffect() -> Effect<Action> {
        let (from, to) = Self.allTimeWindow(now: now)
        return .run { [healthKitService] send in
            await send(.loadPersonalBestStepsCompleted(Result {
                try await healthKitService.dailySteps(from: from, to: to)
            }))
        }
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
        VStack(alignment: .leading, spacing: 24) {
            daysActiveHeader
            weeklySection
            monthlySection
            calendarSection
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

    /// Lifetime days active, opening the tab.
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
        Text("Progress.DaysActive \(store.daysActive.count)", bundle: .module)
            .font(.title.weight(.bold).monospacedDigit())
            // The longest phrase in the catalog is German's, and Dynamic Type can still
            // outgrow the card - wrap before scaling, and only scale as a last resort.
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .statCardSurface()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AccessibilityID.Progress.daysActive)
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
        VStack(alignment: .leading, spacing: 16) {
            monthRangeHeader
            // Same denied-fallback as the weekly steps half - without it the
            // monthly steps chart just renders all-zero bars over a denied
            // read instead of telling the user how to connect.
            if store.stepsAccess == .denied {
                stepsConnectPrompt
            } else {
                StatChartSection(
                    title: "Progress.Steps.Title",
                    summary: Self.monthlyAverageSummary(store.monthlySteps),
                    bars: store.monthlySteps.map { StatBar(day: $0.month, value: $0.value) },
                    axisFormat: .dateTime.month(.abbreviated),
                    accessibilityFormat: .dateTime.month(.wide).year(),
                    isLoading: store.isLoadingMonthlySteps,
                    emptyMessage: "Progress.Monthly.Empty",
                    reduceMotion: store.reduceMotion
                )
            }
        }
        .statCardSurface()
    }

    /// The "Activity calendar" section - a month heatmap of daily steps.
    private var calendarSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Progress.Calendar.Title")
            calendarCard
        }
    }

    private var calendarCard: some View {
        ActivityCalendarView(
            monthStart: store.calendarMonthStart,
            today: store.calendarToday,
            days: store.calendarSteps,
            onPreviousMonth: { store.send(.calendarPreviousMonthTapped) },
            onNextMonth: { store.send(.calendarNextMonthTapped) },
            // Denied → the heatmap is replaced by the Connect prompt.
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
        // spinner overlay while the all-time series loads, rather than
        // swapping the card for a fixed-height placeholder.
        .opacity(store.isLoadingPersonalBests ? 0.4 : 1)
        .overlay {
            if store.isLoadingPersonalBests {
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
    /// (mirrors the weekly `dateRangeHeader`), derived from the loaded monthly
    /// series. Hidden until data arrives.
    @ViewBuilder
    private var monthRangeHeader: some View {
        let months = store.monthlySteps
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
    /// "May 13 – May 19" while the query window is `[May 13, May 20)`.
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
        // `.unavailable` keeps `isLoadingSteps` set, so it draws as a load still in
        // flight: neither a chart it has no data for nor a prompt it has no reason for.
        case .unknown, .unavailable, .granted:
            StatChartSection(
                title: "Progress.Steps.Title",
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

private extension View {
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
