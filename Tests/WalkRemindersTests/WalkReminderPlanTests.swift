import AppDependencies
import Foundation
import Models
import Progression
import Testing
@testable import WalkReminders

/// The rolling window of dated walk reminders: which days, which reminders, what each says.
struct WalkReminderPlanTests {

    private static let calendar = Calendar(identifier: .gregorian)

    /// 09:00 on a Sunday.
    private static let now = calendar.date(
        from: DateComponents(year: 2026, month: 5, day: 10, hour: 9, minute: 0)
    )!
    private static let today = DayKey(now, calendar: calendar)

    private static let morning = WalkReminder(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        hour: 8, minute: 0
    )
    private static let lunch = WalkReminder(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
        hour: 12, minute: 30
    )
    private static let off = WalkReminder(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
        hour: 18, minute: 0, isEnabled: false
    )

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    /// A first tank, nothing walked: the first stage line is 10,000 steps away.
    private static let sunny = WalkReminderCompanion(
        name: "Sunny",
        species: goldfish,
        progress: .init(stepDelta: 0, tankOrdinal: 1, growthSegmentsPerBar: 4)
    )

    private static func requests(
        _ reminders: [WalkReminder] = [morning, lunch, off],
        goal: Int = 4_800,
        walk: DailyWalk? = nil,
        companion: WalkReminderCompanion? = sunny
    ) -> [WalkReminderRequest] {
        WalkReminderPlan.requests(
            reminders: reminders,
            goal: goal,
            walk: walk,
            companion: companion,
            attachmentPNG: nil,
            now: now,
            calendar: calendar
        )
    }

    private static func day(of request: WalkReminderRequest) -> DayKey {
        DayKey(year: request.fireDate.year!, month: request.fireDate.month!, day: request.fireDate.day!)
    }

    // MARK: - Window

    @Test("the window shares iOS's queue out over the reminders, between two days and four weeks")
    func windowDays() {
        #expect(WalkReminderPlan.windowDays(enabledCount: 0) == 0)
        #expect(WalkReminderPlan.windowDays(enabledCount: 1) == 28)
        #expect(WalkReminderPlan.windowDays(enabledCount: 2) == 28)
        #expect(WalkReminderPlan.windowDays(enabledCount: 4) == 14)
        #expect(WalkReminderPlan.windowDays(enabledCount: 40) == 2)
    }

    @Test("never more requests than the budget, even with many reminders a day")
    func staysInsideTheBudget() {
        let many = (0..<8).map { WalkReminder(hour: 10 + $0, minute: 0) }
        #expect(Self.requests(many).count <= WalkReminderPlan.pendingBudget)
    }

    @Test("switched-off reminders, and times already past today, are left out")
    func skipsOffAndPast() {
        let requests = Self.requests()
        #expect(!requests.contains { $0.reminderID == Self.off.id })
        // 08:00 has gone by 09:00, so today has only the 12:30.
        let todays = requests.filter { Self.day(of: $0) == Self.today }
        #expect(todays.map(\.reminderID) == [Self.lunch.id])
        #expect(todays.first?.fireDate.hour == 12)
        #expect(todays.first?.fireDate.minute == 30)
        // Every other day has both, in time order.
        #expect(requests.count == 1 + 2 * 27)
        #expect(requests.dropFirst().prefix(2).map(\.reminderID) == [Self.morning.id, Self.lunch.id])
    }

    @Test("each day of a reminder gets its own identifier")
    func identifiersAreUnique() {
        let requests = Self.requests()
        #expect(Set(requests.map(\.identifierSuffix)).count == requests.count)
    }

    // MARK: - Met goal

    @Test("once today's goal is met, today has no reminder")
    func metGoalSkipsToday() {
        let met = DailyWalk(day: Self.today, steps: 5_000, goal: 4_800)
        let requests = Self.requests(walk: met)
        #expect(!requests.contains { Self.day(of: $0) == Self.today })
        #expect(!requests.isEmpty)
    }

    @Test("a walk met yesterday does not skip today")
    func yesterdaysMetWalkDoesNotSkipToday() {
        let yesterday = DayKey(Self.calendar.date(byAdding: .day, value: -1, to: Self.now)!, calendar: Self.calendar)
        let requests = Self.requests(walk: DailyWalk(day: yesterday, steps: 9_000, goal: 4_800))
        #expect(requests.contains { Self.day(of: $0) == Self.today })
    }

    // MARK: - Words

    @Test("today's reminder says what today's walk buys; later days' state the goal; only the title names the creature")
    func projectionOnlyToday() {
        let walk = DailyWalk(day: Self.today, steps: 1_200, goal: 4_800)
        let requests = Self.requests(walk: walk)
        let today = requests.first { Self.day(of: $0) == Self.today }
        let later = requests.first { Self.day(of: $0) != Self.today }

        // 3,600 left today and 6,400 after it: two more days at the goal.
        #expect(today?.body == WalkReminderPlan.body(
            goal: 4_800,
            companion: Self.sunny,
            projection: DailyWalkProjection(milestone: .nextStage, daysFromToday: 2),
            now: Self.now,
            calendar: Self.calendar
        ))
        #expect(later?.body == WalkReminderPlan.body(
            goal: 4_800,
            companion: Self.sunny,
            projection: nil,
            now: Self.now,
            calendar: Self.calendar
        ))
        #expect(today?.body != later?.body)
        // The name is the title's: said once, never again in the body, which carries the steps.
        #expect(today?.title == WalkReminderPlan.title(companion: Self.sunny))
        #expect(today?.title.contains("Sunny") == true)
        #expect(today?.body.contains("Sunny") == false)
        #expect(today?.body.contains(4_800.formatted()) == true)
        #expect(later?.body.contains("Sunny") == false)
        #expect(later?.body.contains(4_800.formatted()) == true)
    }

    @Test("with no companion, the reminders keep the unnamed words")
    func noCompanionKeepsTheUnnamedWords() {
        let request = Self.requests(companion: nil).first
        #expect(request?.title == WalkRemindersFeature.notificationTitle)
        #expect(request?.body == WalkRemindersFeature.notificationBody(goal: 4_800))
    }

    @Test("a companion with no tank to project on states the goal, with no stage line")
    func companionWithoutProgress() {
        let named = WalkReminderCompanion(name: "Sunny", species: Self.goldfish)
        let request = Self.requests(companion: named).first
        #expect(request?.body == WalkReminderPlan.body(
            goal: 4_800, companion: named, projection: nil, now: Self.now, calendar: Self.calendar
        ))
    }

    @Test("a finished tank speaks for nobody")
    func finishedTankHasNoCompanion() {
        let tank = Tank(
            startedAt: Self.now,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.goldfish,
            journeyID: "",
            growthSegmentsPerBar: 4,
            companionName: "Sunny",
            completedAt: Self.now
        )
        #expect(WalkReminderCompanion(tank: tank, lifetimeSteps: 40_000) == nil)
        #expect(WalkReminderCompanion(tank: nil, lifetimeSteps: 0) == nil)
    }

    // MARK: - Signature

    @Test("the signature ignores steps that move nothing, and changes when the goal is met")
    func signature() {
        let early = DailyWalk(day: Self.today, steps: 1_200, goal: 4_800)
        let aBitLater = DailyWalk(day: Self.today, steps: 1_300, goal: 4_800)
        let met = DailyWalk(day: Self.today, steps: 4_900, goal: 4_800)
        func signature(_ walk: DailyWalk) -> WalkReminderPlan.Signature {
            WalkReminderPlan.signature(goal: 4_800, walk: walk, companion: Self.sunny, now: Self.now, calendar: Self.calendar)
        }
        #expect(signature(early) == signature(aBitLater))
        #expect(signature(early) != signature(met))
    }
}

extension WalkReminderPlanTests {

    @Test("with no goal yet, a named reminder takes the goal-free body")
    func namedWithoutAGoal() {
        let request = Self.requests(goal: 0).first
        #expect(request?.body == WalkRemindersFeature.notificationBody(goal: 0))
        #expect(request?.title.contains("Sunny") == true)
    }
}
