import AppDependencies
import Foundation
import Models
import Testing

@testable import AppRoot

/// Regression: every background step delivery reloaded the home-screen widget two or three
/// times (HealthSync's own reload, then one per distribution of the count and of the walk),
/// spending WidgetKit's daily budget on step counts until the widget's own reloads, which
/// fetch its weather, were turned down. The throttle lets one numbers-only reload through
/// per half hour in the background, and any change to how the widget looks at once.
struct WidgetReloadThrottleTests {

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!

    private static let tank = Tank(
        id: UUID(uuidString: "EEEE0000-0000-0000-0000-000000000001")!,
        startedAt: Date(timeIntervalSince1970: 0),
        tankStartStepsSnapshot: 0,
        tankOrdinal: 1,
        companionSpecies: goldfish,
        journeyID: "freshwater-drift",
        growthSegmentsPerBar: 4,
        stepsSegmentsPerBar: 5,
        companionName: "Goldie",
        completedAt: nil
    )

    private static let start = Date(timeIntervalSince1970: 10_000)

    private static func snapshot(steps: Int, walk: DailyWalk? = nil, tank: Tank? = tank) -> WatchTankSnapshot {
        WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dailyWalk: walk,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: start
        )
    }

    @Test("in the background, more steps reload once per half hour")
    func backgroundStepsAreThrottled() {
        var throttle = WidgetReloadThrottle()
        let initialReload = throttle.shouldReload(Self.snapshot(steps: 100), isBackground: true, now: Self.start)
        #expect(initialReload)
        let reloadAfterOneMinute = throttle.shouldReload(
            Self.snapshot(steps: 200), isBackground: true, now: Self.start.addingTimeInterval(60)
        )
        #expect(!reloadAfterOneMinute)
        let reloadAfterTwentyNineMinutes = throttle.shouldReload(
            Self.snapshot(steps: 300), isBackground: true, now: Self.start.addingTimeInterval(29 * 60)
        )
        #expect(!reloadAfterTwentyNineMinutes)
        let reloadAfterThirtyMinutes = throttle.shouldReload(
            Self.snapshot(steps: 400), isBackground: true, now: Self.start.addingTimeInterval(30 * 60)
        )
        #expect(reloadAfterThirtyMinutes)
    }

    @Test("in the foreground every distribution reloads, and does not count as a background reload")
    func foregroundAlwaysReloads() {
        var throttle = WidgetReloadThrottle()
        let initialReload = throttle.shouldReload(Self.snapshot(steps: 100), isBackground: false, now: Self.start)
        #expect(initialReload)
        let nextReload = throttle.shouldReload(
            Self.snapshot(steps: 200), isBackground: false, now: Self.start.addingTimeInterval(1)
        )
        #expect(nextReload)
        #expect(throttle.lastBackgroundReload == nil)
    }

    @Test("a change to how the widget looks reloads at once, even inside the half hour")
    func lookChangesReload() {
        var throttle = WidgetReloadThrottle()
        let walk = DailyWalk(day: DayKey(Self.start), steps: 900, goal: 1_000)
        let initialReload = throttle.shouldReload(Self.snapshot(steps: 900, walk: walk), isBackground: true, now: Self.start)
        #expect(initialReload)
        let met = DailyWalk(day: DayKey(Self.start), steps: 1_000, goal: 1_000)
        let reloadOnGoalMet = throttle.shouldReload(
            Self.snapshot(steps: 1_000, walk: met), isBackground: true, now: Self.start.addingTimeInterval(60)
        )
        #expect(reloadOnGoalMet)
        let reloadOnTankRemoval = throttle.shouldReload(
            Self.snapshot(steps: 1_000, walk: met, tank: nil), isBackground: true, now: Self.start.addingTimeInterval(120)
        )
        #expect(reloadOnTankRemoval)
    }

    @Test("a clock turned back does not hold the widget until it catches up")
    func clockTurnedBack() {
        var throttle = WidgetReloadThrottle()
        let initialReload = throttle.shouldReload(Self.snapshot(steps: 100), isBackground: true, now: Self.start)
        #expect(initialReload)
        let reloadAfterClockChange = throttle.shouldReload(
            Self.snapshot(steps: 200), isBackground: true, now: Self.start.addingTimeInterval(-60)
        )
        #expect(reloadAfterClockChange)
    }
}
