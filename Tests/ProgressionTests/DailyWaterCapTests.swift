import Foundation
import Models
import Testing

@testable import Progression

/// Covers the daily water cap - the rule that at most four water logs a
/// calendar day count toward a tank's progression.
///
/// The cap exists to spread the creature's growth across the tank's life, not
/// to police anyone: logs past it still persist, still mirror to HealthKit and
/// still show in Stats. Only the *credited* count stops moving, and only these
/// two functions decide that, so every surface downstream inherits the rule
/// from here.
struct DailyWaterCapTests {

    // Fixed timezone: the cap is a calendar-day rule, so a test whose day
    // boundaries move with the machine's region is a test that passes by luck.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static let day1 = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14 22:13 UTC
    private static let startOfDay1 = calendar.startOfDay(for: day1)

    /// `count` logs on the day `dayOffset` days after `startOfDay1`, a MINUTE
    /// apart from 08:00.
    ///
    /// Minutes, not hours, and the difference is the whole point of the suite:
    /// the case the cap exists for is a couple of dozen logs in one sitting, and
    /// at hourly spacing 22 of them run to 05:00 the next morning - so a test
    /// asserting "one day is capped at four" would silently be measuring two
    /// days and expecting eight. Spacing tight enough that the largest count
    /// here still lands inside its own day is what keeps the fixture honest.
    private static func logs(_ count: Int, dayOffset: Int) -> [HydrationEntry] {
        let dayStart = calendar.date(byAdding: .day, value: dayOffset, to: startOfDay1)!
        let eight = calendar.date(byAdding: .hour, value: 8, to: dayStart)!
        return (0..<count).map { index in
            HydrationEntry(
                loggedAt: calendar.date(byAdding: .minute, value: index, to: eight)!
            )
        }
    }

    // MARK: - creditedWaterLogCount

    @Test("an uncapped tank credits every log it holds")
    func uncappedCreditsEverything() {
        let log = Self.logs(22, dayOffset: 0)

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: nil,
            tankOrdinal: 3,
            calendar: Self.calendar
        )

        #expect(credited == 22)
    }

    /// The case the cap was written for: 22 logs in one sitting used to take a
    /// creature from hatchling to mature in a single session.
    @Test("a day's logs past the cap are not credited")
    func oneDayIsCappedAtFour() {
        let log = Self.logs(22, dayOffset: 0)

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            tankOrdinal: 3,
            calendar: Self.calendar
        )

        #expect(credited == 4)
    }

    @Test("the cap is per calendar day, so days accumulate independently")
    func daysAccumulate() {
        // 6 on day one, 2 on day two, 9 on day three: 4 + 2 + 4.
        let log = Self.logs(6, dayOffset: 0) + Self.logs(2, dayOffset: 1) + Self.logs(9, dayOffset: 2)

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            tankOrdinal: 3,
            calendar: Self.calendar
        )

        #expect(credited == 10)
    }

    /// A hard cap with no rollover and no banking: a quiet day is not a credit
    /// balance the next day can spend. Deliberately rejected - it doesn't
    /// shorten the tank (4N either way) and imports a catch-up frame the app
    /// avoids everywhere else.
    @Test("a missed day grants nothing extra to the next one")
    func noRollover() {
        // Nothing on day one, eight on day two.
        let log = Self.logs(8, dayOffset: 1)

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            tankOrdinal: 3,
            calendar: Self.calendar
        )

        #expect(credited == 4)
    }

    @Test("logs from before the tank started are not this tank's to credit")
    func earlierLogsExcluded() {
        let previousTank = Self.logs(4, dayOffset: 0)
        let thisTank = Self.logs(3, dayOffset: 1)
        let start = Self.calendar.date(byAdding: .day, value: 1, to: Self.startOfDay1)!

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: previousTank + thisTank,
            since: start,
            dailyCap: 4,
            tankOrdinal: 3,
            calendar: Self.calendar
        )

        #expect(credited == 3)
    }

    @Test("an empty log credits nothing, capped or not")
    func emptyLog() {
        for cap in [nil, 4] as [Int?] {
            #expect(ProgressionBudgets.creditedWaterLogCount(
                hydrationLog: [],
                since: Self.startOfDay1,
                dailyCap: cap,
                tankOrdinal: 3,
                calendar: Self.calendar
            ) == 0)
        }
    }

    // MARK: - The water-budget bound

    /// The second bound, and not the daily cap. Nothing stops a user logging
    /// past a full water bar - every logging path guards only on
    /// `!tank.isCompleted`, and completion is AND-gated on steps, so the
    /// "creature mature, water bar full, steps partial" state accepts logs
    /// indefinitely. Unclamped, the bar's readout runs past its own denominator.
    @Test("the credited count never exceeds the tank's water budget")
    func creditedNeverExceedsBudget() {
        // Six days at the cap is 24 credited against tank #1's budget of 15.
        let log = (0..<6).flatMap { Self.logs(4, dayOffset: $0) }

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            tankOrdinal: 1,
            calendar: Self.calendar
        )

        #expect(credited == ProgressionBudgets.waterLogsBudget(forTankOrdinal: 1))
        #expect(credited == 15)
    }

    /// The bound applies to a tank started before the daily cap shipped too -
    /// that one has no per-day limit at all, so it is the case that overruns
    /// the budget fastest.
    @Test("an uncapped tank is bounded by the budget even so")
    func uncappedTankStillBoundedByBudget() {
        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: Self.logs(40, dayOffset: 0),
            since: Self.startOfDay1,
            dailyCap: nil,
            tankOrdinal: 1,
            calendar: Self.calendar
        )

        #expect(credited == 15)
    }

    /// Clamping cannot walk a creature backwards, which is the only way this
    /// bound could do harm: the segment function floors at `segments` for any
    /// count at or above the budget, so clamped and unclamped resolve alike.
    @Test(
        "clamping to the budget resolves to the same terminal segment",
        arguments: [15, 16, 24, 99]
    )
    func clampedAndUnclampedShareTheTerminalSegment(logCount: Int) {
        let budget = ProgressionBudgets.waterLogsBudget(forTankOrdinal: 1)
        let unclamped = ProgressionBudgets.waterSegment(
            logCount: logCount, tankOrdinal: 1, segmentsPerBar: 4
        )
        let clamped = ProgressionBudgets.waterSegment(
            logCount: min(logCount, budget), tankOrdinal: 1, segmentsPerBar: 4
        )

        #expect(unclamped == clamped)
        #expect(clamped == 4)
    }

    /// Each ordinal is bounded by its own budget, not a shared constant.
    @Test(
        "the bound follows the ordinal ramp",
        arguments: [(1, 15), (2, 23), (3, 30), (9, 30)]
    )
    func boundFollowsTheRamp(ordinal: Int, budget: Int) {
        // Enough days at the cap to overrun every budget in the ramp.
        let log = (0..<12).flatMap { Self.logs(4, dayOffset: $0) }

        let credited = ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            tankOrdinal: ordinal,
            calendar: Self.calendar
        )

        #expect(credited == budget)
    }

    // MARK: - todayWaterCapState

    @Test("an uncapped tank has no cap state to report")
    func uncappedHasNoState() {
        let state = ProgressionBudgets.todayWaterCapState(
            hydrationLog: Self.logs(9, dayOffset: 0),
            since: Self.startOfDay1,
            dailyCap: nil,
            now: Self.day1,
            calendar: Self.calendar
        )

        #expect(state == nil)
    }

    /// The notice appears at the log that *reaches* the cap, not after one that
    /// overshot it - so it lands as "today's water is in" rather than as a
    /// correction, and no unmet target is ever on screen.
    @Test(
        "isReached turns on at the fourth log of the day and stays on",
        arguments: [(0, false), (1, false), (3, false), (4, true), (7, true)]
    )
    func isReachedCrossesAtTheCap(loggedToday: Int, expected: Bool) {
        let state = ProgressionBudgets.todayWaterCapState(
            hydrationLog: Self.logs(loggedToday, dayOffset: 0),
            since: Self.startOfDay1,
            dailyCap: 4,
            now: Self.day1,
            calendar: Self.calendar
        )

        #expect(state?.isReached == expected)
        #expect(state?.loggedToday == loggedToday)
        #expect(state?.credited == min(loggedToday, 4))
    }

    /// A log is always the latest of its day, so its position in the day *is*
    /// the day's count once it has been persisted - the fourth counts, the
    /// fifth does not. This is what the `counted_toward_tank` analytics
    /// property reads.
    @Test(
        "countedTowardTank describes the log that just landed",
        arguments: [(1, true), (4, true), (5, false), (12, false)]
    )
    func countedTowardTank(loggedToday: Int, expected: Bool) {
        let state = ProgressionBudgets.todayWaterCapState(
            hydrationLog: Self.logs(loggedToday, dayOffset: 0),
            since: Self.startOfDay1,
            dailyCap: 4,
            now: Self.day1,
            calendar: Self.calendar
        )

        #expect(state?.countedTowardTank == expected)
    }

    @Test("yesterday's logs don't count toward today's allowance")
    func yesterdayIsNotToday() {
        let log = Self.logs(4, dayOffset: 0) + Self.logs(1, dayOffset: 1)
        let today = Self.calendar.date(byAdding: .day, value: 1, to: Self.day1)!

        let state = ProgressionBudgets.todayWaterCapState(
            hydrationLog: log,
            since: Self.startOfDay1,
            dailyCap: 4,
            now: today,
            calendar: Self.calendar
        )

        #expect(state?.loggedToday == 1)
        #expect(state?.isReached == false)
    }

    /// A tank started mid-morning does not own the glass its owner drank at
    /// breakfast, so the day filter alone would over-count its first day.
    @Test("a tank started today ignores earlier logs from the same day")
    func tankStartedMidDay() {
        let log = Self.logs(6, dayOffset: 0)
        // The tank starts at the 5th entry's timestamp, so the four before it
        // belong to whatever came earlier that day. Read off the fixture rather
        // than written as a wall-clock hour, which would silently stop lining up
        // if the helper's spacing changed.
        let start = log[4].loggedAt

        let state = ProgressionBudgets.todayWaterCapState(
            hydrationLog: log,
            since: start,
            dailyCap: 4,
            now: Self.day1,
            calendar: Self.calendar
        )

        // Only the last two entries belong to this tank.
        #expect(state?.loggedToday == 2)
        #expect(state?.isReached == false)
    }

    // MARK: - The shipped constant

    /// Four, not five. The `waterLogsBudget` ramp encodes "three a day", so
    /// four leaves a real drinker headroom while keeping water the gentle gate;
    /// five would push the step pace needed to avoid an early-maturing creature
    /// from 8,000/day to 10,000/day, which most people don't walk.
    @Test("the shipped cap sits above the ramp's implied daily pace")
    func capIsAboveTargetPace() {
        #expect(ProgressionBudgets.defaultDailyWaterLogCap == 4)

        // Target pace on the steady-state tank: 30 logs over 10 days.
        let targetPerDay = ProgressionBudgets.waterLogsBudget(forTankOrdinal: 3) / 10
        #expect(ProgressionBudgets.defaultDailyWaterLogCap > targetPerDay)
    }
}
