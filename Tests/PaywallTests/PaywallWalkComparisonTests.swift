import Foundation
import Models
import Progression
import Sharing
import Testing

@testable import Paywall

/// What the walk page's card draws from the reader's week or the tour's answers
/// (`PaywallWalkComparison`), and the week it is built from (`PaywallWeek`).
///
/// Every number on the card is arithmetic the app already does - `StepPace`'s average and goal,
/// `WalkPlanProjection`'s rise to 8,000 - so these pin what the card makes of it. The arithmetic
/// itself is tested beside it in `ProgressionTests`.
@MainActor
struct PaywallWalkComparisonTests {

    init() {
        // Without a week the plan starts from the tour's answers, which are persisted, so they
        // are cleared for each test.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0 = OnboardingProfile() }
    }

    /// Six recorded days averaging 4,300 and one with nothing on it.
    private static let ordinaryCounts = [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300]

    private static func week(_ counts: [Int], average: Int, days: Int? = 8) -> PaywallWeek {
        PaywallWeek(counts: counts, pace: StepPace(dailyAverage: average, daysToGrowUp: days))
    }

    // MARK: Where the plan goes

    @Test("a week short of the target rises to it, in about as many weeks as the plan takes")
    func weekShortOfTheTargetRises() {
        // 4,300 a day plans 4,800, which rises 500 a week and reaches 8,000 in 45 days: about
        // six weeks.
        let comparison = PaywallWalkComparison(week: Self.week(Self.ordinaryCounts, average: 4_300), starterGoal: 5_000)
        #expect(comparison.start == .week(counts: Self.ordinaryCounts, average: 4_300))
        #expect(comparison.destination == .rising(weeks: 6))
        #expect(comparison.startSteps == 4_300)
        #expect(comparison.planSteps == 8_000)
        #expect(!comparison.isAlreadyThere)
        #expect(comparison.daysToGrowUp == 8)
    }

    @Test("a plan a few days short of the target says a week, never none")
    func nearTheTargetIsAWeek() {
        // 7,100 a day plans 7,600, which is 400 short: six days of the rise.
        let comparison = PaywallWalkComparison(week: Self.week(Self.ordinaryCounts, average: 7_100), starterGoal: 5_000)
        #expect(comparison.destination == .rising(weeks: 1))
    }

    /// A reader a few hundred steps short, whose goal is past the target from the first day, is
    /// still reaching it: the headline follows what they walk, the column what the plan asks.
    @Test("a goal past the target from the first day holds it, and the reader is still reaching it")
    func goalPastTheTargetHolds() {
        let comparison = PaywallWalkComparison(week: Self.week(Self.ordinaryCounts, average: 7_600), starterGoal: 5_000)
        #expect(comparison.destination == .holding(goal: 8_100))
        #expect(comparison.planSteps == 8_100)
        #expect(!comparison.isAlreadyThere)
    }

    @Test("a reader who already walks the target is told to stay above it")
    func alreadyThere() {
        let comparison = PaywallWalkComparison(
            week: Self.week(Self.ordinaryCounts, average: 11_100, days: 4),
            starterGoal: 5_000
        )
        #expect(comparison.destination == .holding(goal: 11_600))
        #expect(comparison.isAlreadyThere)
    }

    /// Without a week the plan starts at the goal the tour's answers set, its first week drawn at
    /// that goal, and nothing about growing up is promised in days.
    @Test("with no week, the plan starts from the tour's answers")
    func noWeekPlansFromTheAnswers() {
        let comparison = PaywallWalkComparison(week: nil, starterGoal: 5_000)
        #expect(comparison.start == .planned(goal: 5_000))
        // 3,000 short at 500 a week is 42 days: six weeks.
        #expect(comparison.destination == .rising(weeks: 6))
        #expect(comparison.startBars == Array(repeating: 5_000, count: StepPace.windowDays))
        #expect(comparison.daysToGrowUp == nil)

        let active = PaywallWalkComparison(week: nil, starterGoal: 10_000)
        #expect(active.destination == .holding(goal: 10_000))
        #expect(active.isAlreadyThere)
    }

    // MARK: The bars

    /// Both columns are drawn against one scale, the tallest thing either draws, so a day walked
    /// past the plan still fits and the two columns read against each other.
    @Test("the bars share one scale: the plan, or a bigger day")
    func barsShareOneScale() {
        let rising = PaywallWalkComparison(week: Self.week(Self.ordinaryCounts, average: 4_300), starterGoal: 5_000)
        #expect(rising.startBars == Self.ordinaryCounts)
        #expect(rising.planBars == Array(repeating: 8_000, count: StepPace.windowDays))
        #expect(rising.barScale == 8_000)

        let bigDay = [3_000, 12_000, 6_000, 7_000, 8_000, 9_000, 8_200]
        let busy = PaywallWalkComparison(week: Self.week(bigDay, average: 7_600), starterGoal: 5_000)
        #expect(busy.barScale == 12_000)
    }

    @Test("a bar is its share of the scale, never taller than full and never shorter than the stub")
    func barHeights() {
        let full = PaywallWalkBars.Metrics.height
        #expect(PaywallWalkBars.height(for: 4_000, scale: 8_000) == full / 2)
        #expect(PaywallWalkBars.height(for: 8_000, scale: 8_000) == full)
        #expect(PaywallWalkBars.height(for: 16_000, scale: 8_000) == full)
        #expect(PaywallWalkBars.height(for: 0, scale: 8_000) == PaywallWalkBars.Metrics.minimumHeight)
    }

    /// The companion's tank sits between the card's two columns, so the tank's size is the
    /// columns' width. On a 375 pt phone, the narrowest the app runs on, each keeps room for a
    /// week of bars narrowed as far as they go; on a 390 pt one, for the week at full width.
    @Test("a week of bars fits beside the tank: narrowed on a 375 pt phone, full width from 390 pt")
    func barsFitBesideTheTank() {
        let days = CGFloat(StepPace.windowDays)
        let gaps = (days - 1) * PaywallWalkBars.Metrics.spacing
        let narrowest = days * PaywallWalkBars.Metrics.minimumWidth + gaps
        let fullWidth = days * PaywallWalkBars.Metrics.width + gaps

        #expect(Self.columnRoom(onScreenWidth: 375) >= narrowest)
        #expect(Self.columnRoom(onScreenWidth: 390) >= fullWidth)
    }

    /// The room inside one of the card's columns on a phone `width` wide: the page's margins,
    /// the card's padding, the tank between the columns and each column's own margins taken off.
    private static func columnRoom(onScreenWidth width: CGFloat) -> CGFloat {
        typealias Card = PaywallWalkComparisonCard.Metrics
        let card = width - 2 * PaywallWalkPage.Metrics.horizontalMargin
        let columns = card - 2 * Card.padding - Card.tankSide
        return columns / 2 - 2 * Card.columnPadding
    }

    // MARK: The week

    @Test("a week keeps its days, the empty one included, and the pace they set")
    func weekKeepsItsDays() throws {
        let week = try #require(PaywallWeek(dailyCounts: stepWeek(Self.ordinaryCounts), stepsBudget: 40_000))
        #expect(week.counts == Self.ordinaryCounts)
        // A first tank's 40,000 steps at the 4,800 a day that 4,300 plans.
        #expect(week.pace == StepPace(dailyAverage: 4_300, daysToGrowUp: 8))
    }

    @Test("too few days make no week")
    func tooFewDaysMakeNoWeek() {
        #expect(PaywallWeek(dailyCounts: stepWeek([0, 0, 0, 0, 0, 6_000, 7_000]), stepsBudget: 40_000) == nil)
        #expect(PaywallWeek(dailyCounts: [], stepsBudget: 40_000) == nil)
    }

    // MARK: The starting goal

    /// Read when the paywall is presented, from how active the reader said their days are: the
    /// tank's own starting goal (`DailyWalkGoal.starterSteps`), so the plan the walk page shows
    /// without a week is the one the tank sets on its first day. Not parameterized: the answers
    /// are persisted, and the cases of one parameterized test share them.
    @Test("without a week the plan starts from the tour's activity answer, or 5,000 unasked")
    func starterGoalReadsTheTour() {
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 5_000)

        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.activity = .sitting }
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 3_500)

        $profile.withLock { $0.activity = .very }
        let state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(state.starterGoal == 10_000)
        #expect(state.walkComparison.start == .planned(goal: 10_000))
        #expect(state.walkComparison.isAlreadyThere)
    }
}

/// A week of step counts, oldest first, ending just before a fixed moment. Only the counts
/// matter here; the days are there because `DayCount` carries one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}
