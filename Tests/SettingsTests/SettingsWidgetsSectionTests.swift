import AppDependencies
import Foundation
import Models
import SwiftUI
import Testing

@testable import Settings

/// What the widgets at the top of Settings draw, and when they are drawn again. The picture is
/// the widget's own snapshot, so these pin that it is the tank as it stands, on the day the
/// widgets are drawn for - the day counter and today's walk are the parts with a day in them.
struct SettingsWidgetsSectionTests {

    @Test("the widgets draw the running tank, its steps and today's walk, on the day they are drawn for")
    func drawsTheTankOnItsDay() {
        let tank = Self.goldfish()
        let walk = DailyWalk(day: DayKey(Self.noon), steps: 3_600, goal: 4_800)

        let snapshot = SettingsWidgetsSection.snapshot(
            tank: tank,
            currentLifetimeSteps: 28_000,
            dailyWalk: walk,
            on: Self.noon
        )

        #expect(snapshot.tank == tank)
        #expect(snapshot.currentLifetimeSteps == 28_000)
        // Started four days before: Day 5.
        #expect(snapshot.dayNumber == 5)
        #expect(snapshot.dailyWalk == walk)
    }

    /// Drawn again past midnight with nothing read yet, as the clock below has them drawn: the
    /// day counter moves on, and the walk read yesterday starts the new day with no steps
    /// against the same goal, as the widget's own midnight entry does.
    @Test("past midnight the day counter moves on and today's walk starts again from no steps")
    func turnsTheDayOver() {
        let tomorrow = Self.day(after: Self.noon, adding: 1)
        let walk = DailyWalk(day: DayKey(Self.noon), steps: 3_600, goal: 4_800)

        let snapshot = SettingsWidgetsSection.snapshot(
            tank: Self.goldfish(),
            currentLifetimeSteps: 28_000,
            dailyWalk: walk,
            on: tomorrow
        )

        #expect(snapshot.dayNumber == 6)
        #expect(snapshot.dailyWalk == DailyWalk(day: DayKey(tomorrow), steps: 0, goal: 4_800))
    }

    /// A finished tank's widget says the tank is complete, and a walk would be a goal the
    /// reader has nothing left to walk towards.
    @Test("a finished tank draws no walk")
    func finishedTankDrawsNoWalk() {
        let snapshot = SettingsWidgetsSection.snapshot(
            tank: Self.goldfish(completed: true),
            currentLifetimeSteps: 40_000,
            dailyWalk: DailyWalk(day: DayKey(Self.noon), steps: 3_600, goal: 4_800),
            on: Self.noon
        )

        #expect(snapshot.tank?.isCompleted == true)
        #expect(snapshot.dailyWalk == nil)
    }

    @Test("with no tank the widgets draw the widget's empty state")
    func noTankDrawsTheEmptyWidget() {
        let snapshot = SettingsWidgetsSection.snapshot(
            tank: nil,
            currentLifetimeSteps: 0,
            dailyWalk: nil,
            on: Self.noon
        )

        #expect(snapshot.tank == nil)
        #expect(snapshot.dayNumber == 0)
        #expect(snapshot.dailyWalk == nil)
    }

    /// The first entry is the moment the widgets appear, so they are drawn for today straight
    /// away, and each one after it is a local midnight, where the widget's own timeline turns
    /// its day over.
    @Test("the widgets are drawn as they appear, then again at each local midnight")
    func clockTurnsAtEachMidnight() {
        let entries = Array(SettingsWidgetClock().entries(from: Self.noon, mode: .normal).prefix(3))

        let calendar = Calendar.current
        #expect(entries == [
            Self.noon,
            calendar.startOfDay(for: Self.day(after: Self.noon, adding: 1)),
            calendar.startOfDay(for: Self.day(after: Self.noon, adding: 2)),
        ])
    }

    // MARK: - Fixtures

    /// Noon on September 30, 2026 in the host's calendar, so the days below are the same
    /// whatever the host's time zone.
    private static let noon: Date = {
        let calendar = Calendar.current
        let start = DayKey(year: 2026, month: 9, day: 30).start(in: calendar)
            ?? Date(timeIntervalSinceReferenceDate: 0)
        return calendar.date(byAdding: .hour, value: 12, to: start) ?? start
    }()

    private static func day(after date: Date, adding days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// A goldfish on a first tank, started four days before `noon`.
    private static func goldfish(completed: Bool = false) -> Tank {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        let journey = BundledJourneyRepository().defaultJourney(for: species.theme)
        return Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!,
            startedAt: day(after: noon, adding: -4),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie",
            completedAt: completed ? noon : nil
        )
    }
}
