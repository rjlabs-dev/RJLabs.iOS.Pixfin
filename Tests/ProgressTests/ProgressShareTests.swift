import AppDependencies
import Foundation
import Models
import Progression
import SharedUI
import Testing

@testable import Progress

/// Covers what the Progress tab's Share posts (`ProgressFeature.shareData(plan:goalsMet:changes:
/// companion:)`): the numbers its own cards draw, packed for the card - and nothing the reader would
/// not want posted in their name, which is never a drop and never a zero.
///
/// On a pinned calendar: UTC, with Thursday 21 May 2026 as today.
struct ProgressShareTests {

    // MARK: - Your plan

    /// Today's goal is the number Your plan leads with, and the bar the one Your plan draws: from the
    /// goal on the plan's first day to 8,000, filled as far as the tab fills it.
    @Test("the goal and the bar are Your plan's")
    func goalAndBarAreYourPlans() {
        // A week at 4,300 a day set the plan's first goal at 4,800; a week at 5,500 since takes
        // today's to 6,000 - 1,200 of the 3,200 to 8,000.
        let values = Self.week(4_300) + Self.week(5_500) + [1_000]
        let (share, plan) = Self.share(values, startedOn: Self.may(14))

        #expect(share.goal == 6_000)
        #expect(share.goal == plan.todayGoal)
        #expect(!plan.startedAtOrPastTarget)
        #expect(share.bar == ProgressShareData.Bar.fromStart(start: 4_800, target: WalkPlanProjection.targetSteps, fraction: 0.375))
        #expect(plan.barFraction == 0.375)
    }

    /// Before the plan's first day is known - the first seconds of a first launch - the tab's bar
    /// waits, and so does the card's: the goal is carried, and nothing that needs the start.
    @Test("before the plan's first day is known: the goal, and no bar")
    func noBarBeforeTheStartIsKnown() {
        let (share, _) = Self.share(Self.week(4_300) + [1_000], startedOn: nil)
        #expect(share.goal == 4_800)
        #expect(share.bar == nil)
        #expect(share.goalsMet == nil)
        #expect(share.rise == nil)
    }

    /// A plan that started past 8,000 never had a way to go, so the tab draws today's goal against
    /// the target on a scale rather than a bar from its start - which would read "Start: 10,300"
    /// under its left end and "Target: 8,000" under its right, a fall - and the card draws what the
    /// tab does.
    @Test("a start already past 8,000: today's goal against the target, as the tab draws it")
    func barOfAStartPastTheTarget() {
        // A week at 9,800 a day set the plan's first goal at 10,300; a week at 9,100 since takes
        // today's to 9,600.
        let values = Self.week(9_800) + Self.week(9_100) + [4_000]
        let (share, plan) = Self.share(values, startedOn: Self.may(14))
        #expect(plan.start?.goal == 10_300)
        #expect(plan.startedAtOrPastTarget)
        #expect(plan.todayGoal == 9_600)
        #expect(share.bar == ProgressShareData.Bar.againstTarget(goal: plan.todayGoal, target: WalkPlanProjection.targetSteps))
    }

    /// A plan that started short of 8,000 and has climbed past it still had a way to go, and went
    /// it: the card keeps the bar from its start, full, as the tab does.
    @Test("a plan that climbed past 8,000 keeps its bar from the start, full")
    func barOfAPlanThatClimbedPastTheTarget() {
        // A week at 6,300 a day set the plan's first goal at 6,800; a week at 9,000 since takes
        // today's to 9,500.
        let values = Self.week(6_300) + Self.week(9_000) + [4_000]
        let (share, plan) = Self.share(values, startedOn: Self.may(14))
        #expect(!plan.startedAtOrPastTarget)
        #expect(plan.todayGoal == 9_500)
        #expect(share.bar == ProgressShareData.Bar.fromStart(start: 6_800, target: WalkPlanProjection.targetSteps, fraction: 1.0))
    }

    // MARK: - The rise

    /// A plan a week old, walked at 5,500 a day after a week at 4,300: Changes' since-start row is
    /// up 1,200 a day, and the card says so.
    @Test("a since-start row that went up is the card's rise")
    func riseFromARowThatWentUp() throws {
        let values = Self.week(4_300) + Self.week(5_500) + [1_000]
        let (share, _) = Self.share(values, startedOn: Self.may(14))
        let changes = Self.changes(values, startedOn: Self.may(14))

        #expect(try #require(changes.sincePlanStarted).direction == .up)
        #expect(share.rise == 1_200)
        #expect(share.rise == changes.sincePlanStarted?.difference)
    }

    /// A drop is stated plainly on the tab, in secondary ink, and never on a card someone posts; nor
    /// is no change, which is nothing to post. The row is there in both cases - the card leaves it.
    @Test("a since-start row that fell, or did not move, is no rise", arguments: [(5_500, 4_300), (5_000, 5_000)])
    func noRiseFromARowThatDidNotGoUp(before: Int, after: Int) throws {
        let values = Self.week(before) + Self.week(after) + [1_000]
        let changes = Self.changes(values, startedOn: Self.may(14))
        #expect(changes.sincePlanStarted != nil)
        #expect(Self.share(values, startedOn: Self.may(14)).share.rise == nil)
    }

    /// Until the plan is a week old there is no since-start row, and no rise with it.
    @Test("a plan under a week old has no rise")
    func noRiseBeforeThePlanIsAWeekOld() {
        let values = Self.week(4_300) + Self.week(5_500) + [1_000]
        let changes = Self.changes(values, startedOn: Self.may(18))
        #expect(changes.sincePlanStarted == nil)
        #expect(Self.share(values, startedOn: Self.may(18)).share.rise == nil)
    }

    // MARK: - Goals met

    /// No goal met yet is a zero, and a zero is not a thing to post: the tab says what earns the first
    /// one instead, and the card leaves Goals met out.
    @Test("no goal met yet: no Goals met on the card")
    func noGoalsMetBeforeTheFirst() {
        let (share, _) = Self.share(Self.week(4_300) + [2_000], startedOn: Self.today)
        #expect(share.goalsMet == nil)
    }

    /// Once one is met, the count and this week come as Goals met draws them: each day's ring as full
    /// as the card's, the check on a day that met its goal, and today marked.
    @Test("Goals met: the count, and this week's rings as the tab draws them")
    func goalsMetAsTheTabDrawsThem() throws {
        // A week at 4,300 a day sets a goal of 4,800. The plan started on Monday: 6,000 met it, 2,400
        // on Tuesday went 48% of the way to its 5,000, 3,000 on Wednesday fell short of its 4,800, and
        // today's 5,000 meets its 4,600.
        let values = Self.week(4_300) + [6_000, 2_400, 3_000, 5_000]
        let startedOn = Self.may(18)
        let history = Self.history(values)
        let model = ProgressGoalsMet(history: history, today: Self.today, startedOn: startedOn)
        let goalsMet = try #require(Self.share(values, startedOn: startedOn).share.goalsMet)

        #expect(goalsMet.count == model.count)
        #expect(goalsMet.count == 2)
        #expect(goalsMet.week.map(\.day) == model.week.map(\.day))
        #expect(goalsMet.week.map(\.fraction) == model.week.map(\.fraction))
        #expect(goalsMet.week.map(\.isMet) == model.week.map(\.isMet))
        #expect(goalsMet.week.map(\.isToday) == model.week.map(\.isToday))

        let today = try #require(goalsMet.week.first { $0.isToday })
        #expect(today.day == Self.today)
        #expect(today.isMet)
        #expect(today.fraction == 1.0)
        let tuesday = try #require(goalsMet.week.first { $0.day == Self.may(19) })
        #expect(!tuesday.isMet)
        #expect(tuesday.fraction == 0.48)
        // The days still to come fill nothing.
        #expect(goalsMet.week.filter { $0.day > Self.today }.allSatisfy { $0.fraction == 0.0 && !$0.isMet })
    }

    // MARK: - Your companion

    /// The creature at today's stage, by the tank's live count - a first goldfish at 22,000 of its
    /// 40,000 is the juvenile - in the colours it wears, under the name the reader gave it.
    @Test("the creature at today's stage, in its colours, under its name")
    func companionAtTodaysStage() throws {
        let tank = Self.tank(variantID: "shubunkin")
        let (share, _) = Self.share(Self.week(4_300) + [1_000], startedOn: Self.today, tank: tank, stepDelta: 22_000)
        let companion = try #require(share.companion)
        #expect(companion == .init(name: "Goldie", species: tank.companionSpecies, stageIndex: 2, variantID: "shubunkin"))
    }

    /// A tank grown up and waiting for "Start a new tank" is the grown creature, whatever the count
    /// says now; with no tank - the Home tab on the theme step - there is no creature to post.
    @Test("a completed tank is the grown creature, and no tank is none")
    func companionOfACompletedTankAndOfNone() throws {
        let completed = Self.tank(completed: true)
        let (share, _) = Self.share(Self.week(4_300) + [1_000], startedOn: Self.today, tank: completed, stepDelta: 3_000)
        #expect(try #require(share.companion).stageIndex == completed.companionSpecies.stageCount - 1)

        #expect(Self.share(Self.week(4_300) + [1_000], startedOn: Self.today).share.companion == nil)
    }
}

// MARK: - Fixtures

extension ProgressShareTests {

    /// Thursday, 21 May 2026.
    private static let today = DayKey(year: 2026, month: 5, day: 21)

    private static func may(_ day: Int) -> DayKey {
        DayKey(year: 2026, month: 5, day: day)
    }

    /// Gregorian in UTC, its weeks starting on Monday, so this week runs from the 18th.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Seven days at `steps` a day.
    private static func week(_ steps: Int) -> [Int] {
        Array(repeating: steps, count: 7)
    }

    /// `values`, one a day, oldest first, the last one today.
    private static func history(_ values: [Int]) -> WalkPlanHistory {
        let counts = values.enumerated().compactMap { offset, count -> DayCount? in
            today.adding(days: offset - (values.count - 1), in: calendar).map { DayCount(day: $0, count: count) }
        }
        return WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
    }

    private static func changes(_ values: [Int], startedOn: DayKey?) -> ProgressChanges {
        ProgressChanges(history: history(values), today: today, startedOn: startedOn)
    }

    /// What Share posts over `values` for a plan that started on `startedOn` (`nil`: not known yet),
    /// with `tank` running at `stepDelta` steps - and the plan it was packed from.
    private static func share(
        _ values: [Int],
        startedOn: DayKey?,
        tank: Tank? = nil,
        stepDelta: Int = 0
    ) -> (share: ProgressShareData, plan: ProgressPlan) {
        let history = history(values)
        let plan = ProgressPlan(history: history, today: today, startedOn: startedOn)
        let companion = tank.map {
            ProgressCompanion(
                tank: $0,
                dailySteps: nil,
                stepDelta: stepDelta,
                walk: plan.walk,
                today: today,
                daysToComplete: nil,
                calendar: calendar
            )
        }
        let share = ProgressFeature.shareData(
            plan: plan,
            goalsMet: startedOn.map { ProgressGoalsMet(history: history, today: today, startedOn: $0) },
            changes: ProgressChanges(history: history, today: today, startedOn: startedOn),
            companion: companion
        )
        return (share, plan)
    }

    /// A first tank's goldfish named Goldie, started on the 18th and, when `completed`, grown up on
    /// the 20th.
    private static func tank(variantID: String? = nil, completed: Bool = false) -> Tank {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        let startedAt = may(18).start(in: calendar) ?? Date(timeIntervalSince1970: 0)
        let completedAt = completed ? may(20).start(in: calendar) : nil
        return Tank(
            id: UUID(uuidString: "5A4E0000-0000-0000-0000-000000000008")!,
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            companionName: "Goldie",
            completedAt: completedAt,
            variantID: variantID
        )
    }
}
