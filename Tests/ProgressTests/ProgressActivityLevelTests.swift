import Foundation
import Models
import Progression
import Testing

@testable import Progress

/// Covers Activity level as the tab draws it: the paper's five bands and their edges, the reader's
/// last 30 whole days in `StepPace`'s reading, the plan's 8,000 or today's goal, the headline that
/// leads with the plan, and where each number sits on the scale.
///
/// On a pinned calendar: UTC, with Thursday 21 May 2026 as today.
struct ProgressActivityLevelTests {

    // MARK: - The bands

    /// Each threshold opens its band: a step short of it is still the band below.
    @Test(
        "every band's edges",
        arguments: [
            (0, .gettingStarted),
            (4_999, .gettingStarted),
            (5_000, .light),
            (7_499, .light),
            (7_500, .moderate),
            (9_999, .moderate),
            (10_000, .high),
            (12_499, .high),
            (12_500, .veryHigh),
            (40_000, .veryHigh),
        ] as [(Int, ProgressActivityLevel.Band)]
    )
    func bandEdges(steps: Int, band: ProgressActivityLevel.Band) {
        #expect(ProgressActivityLevel.Band(steps: steps) == band)
    }

    /// A count that somehow came in below nothing is still the first band, not a crash.
    @Test("a count below zero is the first band")
    func belowZero() {
        #expect(ProgressActivityLevel.Band(steps: -100) == .gettingStarted)
    }

    /// Each band's range, as the legend says it: the first from nothing, the last with no top, and
    /// every edge one step short of the next band's start.
    @Test("each band's range runs from its threshold to one step short of the next")
    func bandRanges() {
        let bands = ProgressActivityLevel.Band.allCases
        #expect(bands.map(\.lowerBound) == [0, 5_000, 7_500, 10_000, 12_500])
        #expect(bands.map(\.upperBound) == [4_999, 7_499, 9_999, 12_499, nil])
        for band in bands {
            #expect(ProgressActivityLevel.Band(steps: band.lowerBound) == band)
            if let upperBound = band.upperBound {
                #expect(ProgressActivityLevel.Band(steps: upperBound) == band)
                #expect(ProgressActivityLevel.Band(steps: upperBound + 1) > band)
            }
        }
    }

    /// The plan leads to 8,000 a day at least, and 8,000 is moderate activity: so the plan's band is
    /// never lower, which is what lets the card say every headline it can reach with a sentence for
    /// moderate, high and very high alone. A change to the target fails here first.
    @Test("the plan's 8,000 is moderate activity, so the plan's band is never below it")
    func planBandIsModerateAtLeast() {
        #expect(ProgressActivityLevel.Band(steps: WalkPlanProjection.targetSteps) == .moderate)
        for yourSteps in stride(from: 0, through: 20_000, by: 500) {
            let level = ProgressActivityLevel(yourSteps: yourSteps, planSteps: WalkPlanProjection.targetSteps)
            #expect(level.planBand >= .moderate)
            switch level.headline {
            case let .takesYouTo(band), let .keepsYouAt(band):
                #expect(band >= .moderate)
            case .aheadOfYourPlan:
                #expect(level.yourBand > level.planBand)
            }
        }
    }

    // MARK: - The headline

    /// Walking at light activity, with a plan that leads to 8,000: the plan takes the reader up a
    /// band, and the headline says which.
    @Test("a plan in a higher band than the reader's takes them to it")
    func takesYouTo() {
        let level = ProgressActivityLevel(yourSteps: 5_200, planSteps: 8_000)
        #expect(level.yourBand == .light)
        #expect(level.planBand == .moderate)
        #expect(level.headline == .takesYouTo(.moderate))
    }

    /// The reader's band and the plan's the same one, whichever number is higher inside it: the plan
    /// keeps them there.
    @Test("a plan in the reader's own band keeps them at it")
    func keepsYouAt() {
        #expect(ProgressActivityLevel(yourSteps: 8_200, planSteps: 9_500).headline == .keepsYouAt(.moderate))
        #expect(ProgressActivityLevel(yourSteps: 9_800, planSteps: 8_000).headline == .keepsYouAt(.moderate))
        #expect(ProgressActivityLevel(yourSteps: 11_000, planSteps: 11_500).headline == .keepsYouAt(.high))
        #expect(ProgressActivityLevel(yourSteps: 14_000, planSteps: 13_000).headline == .keepsYouAt(.veryHigh))
    }

    /// A month walked at very high activity with a slower last week, which sets today's goal in
    /// high: neither of the other headlines is true, so the reader is ahead of their plan.
    @Test("a reader in a higher band than the plan's is ahead of it")
    func aheadOfYourPlan() {
        let level = ProgressActivityLevel(yourSteps: 15_200, planSteps: 11_500)
        #expect(level.yourBand == .veryHigh)
        #expect(level.planBand == .high)
        #expect(level.headline == .aheadOfYourPlan)
        #expect(ProgressActivityLevel(yourSteps: 10_400, planSteps: 8_000).headline == .aheadOfYourPlan)
    }

    // MARK: - From the one read

    /// The last 30 whole days at 5,200 a day and a week that sets today's goal at 5,700: the plan
    /// leads to 8,000, and takes the reader from light to moderate activity.
    @Test("from the one read: the last 30 whole days, and a plan that leads to 8,000")
    func fromTheOneRead() throws {
        let level = try #require(Self.level(days: Array(repeating: 5_200, count: 30) + [1_000]))
        #expect(level.yourSteps == 5_200)
        #expect(level.planSteps == 8_000)
        #expect(level.headline == .takesYouTo(.moderate))
    }

    /// A week at 9,800 a day sets today's goal at 10,300, past the 8,000 the plan leads to: the
    /// plan's number is today's goal, and its band is high activity.
    @Test("a plan goal over 8,000 is the plan's number")
    func planGoalOverTarget() throws {
        let level = try #require(Self.level(days: Array(repeating: 9_000, count: 23) + Array(repeating: 9_800, count: 7) + [0]))
        #expect(level.planSteps == 10_300)
        #expect(level.planBand == .high)
        // 23 days at 9,000 and 7 at 9,800 average 9,187, rounded to 9,200: moderate, a band below.
        #expect(level.yourSteps == 9_200)
        #expect(level.headline == .takesYouTo(.high))
    }

    /// `StepPace`'s reading: at least three days with steps in the last 30 whole days, or no card.
    /// Days before those 30 do not count, and nor does today, however far it has got.
    @Test("fewer than three days with steps in the last 30, and there is no card")
    func tooFewDays() {
        // Two of the 30 days carry steps.
        let two = [6_000, 6_000] + Array(repeating: 0, count: 28)
        #expect(Self.level(days: two + [0]) == nil)
        // Today and the day before the 30 do not help.
        #expect(Self.level(days: [9_000] + two + [9_000]) == nil)
        // Three is enough.
        #expect(Self.level(days: [6_000, 6_000, 6_000] + Array(repeating: 0, count: 27) + [0]) != nil)
        #expect(Self.level(days: []) == nil)
    }

    /// Days with nothing recorded are a phone left on a desk, not a day of no walking: they are left
    /// out of the average rather than counted as nothing.
    @Test("days with nothing recorded are left out of the average")
    func emptyDaysAreLeftOut() throws {
        let days = (0..<30).map { $0.isMultiple(of: 2) ? 7_600 : 0 }
        let level = try #require(Self.level(days: days + [0]))
        #expect(level.yourSteps == 7_600)
        #expect(level.yourBand == .moderate)
    }

    /// The card and Changes' 30-day row read the same 30 days the same way, so they never state two
    /// averages for one month.
    @Test("the reader's number is Changes' 30-day average")
    func matchesChangesThirtyDays() throws {
        let values = (0..<61).map { 4_000 + ($0 * 4_637) % 5_000 }
        let history = Self.history(values)
        let level = try #require(ProgressActivityLevel(history: history, today: Self.today))
        let changes = ProgressChanges(history: history, today: Self.today, startedOn: nil)
        let thirty = try #require(changes.rows.first { $0.period == .days(30) })
        #expect(level.yourSteps == thirty.recentAverage)
    }

    // MARK: - The scale

    /// Five equal segments: the first band's 5,000 steps across its own, every other band's 2,500
    /// across its own, and the last band's first 2,500, past which a number sits at the end.
    @Test(
        "where a number sits on the scale",
        arguments: [
            (0, .gettingStarted, 0.0),
            (2_500, .gettingStarted, 0.5),
            (5_000, .light, 0.0),
            (6_250, .light, 0.5),
            (8_000, .moderate, 0.2),
            (12_499, .high, 0.9996),
            (12_500, .veryHigh, 0.0),
            (13_750, .veryHigh, 0.5),
            (15_000, .veryHigh, 1.0),
            (30_000, .veryHigh, 1.0),
        ] as [(Int, ProgressActivityLevel.Band, Double)]
    )
    func scalePoint(steps: Int, band: ProgressActivityLevel.Band, fraction: Double) {
        let point = ProgressActivityLevel.scalePoint(of: steps)
        #expect(point.band == band)
        #expect(abs(point.fraction - fraction) < 0.000_1)
    }

    /// The same place as a share of the whole scale runs from 0 to 1 without a jump at any band's
    /// edge: a step either side of a threshold sits beside it.
    @Test("the scale runs from 0 to 1 without a jump at a band's edge")
    func scalePositions() {
        // Float literals throughout: `#expect` types each side on its own, and a bare integer
        // literal beside a `Double` never compares equal.
        #expect(ProgressActivityLevel.scalePosition(of: 0) == 0.0)
        #expect(ProgressActivityLevel.scalePosition(of: 5_000) == 0.2)
        #expect(ProgressActivityLevel.scalePosition(of: 12_500) == 0.8)
        #expect(ProgressActivityLevel.scalePosition(of: 20_000) == 1.0)
        for threshold in ProgressActivityLevel.Band.thresholds {
            let before = ProgressActivityLevel.scalePosition(of: threshold - 1)
            let at = ProgressActivityLevel.scalePosition(of: threshold)
            #expect(before < at)
            #expect(at - before < 0.001)
        }
    }

    /// A marker is placed on the segments, not on the whole width: a band's first step points at
    /// the start of its segment, past the gap before it, and the last band's end is the scale's end.
    @Test("a marker's offset is counted on the segments, past the gaps between them")
    func markerOffsets() {
        let width: CGFloat = 311
        let spacing: CGFloat = 3
        let segment = (width - 4 * spacing) / 5
        func offset(_ band: ProgressActivityLevel.Band, _ fraction: Double) -> CGFloat {
            ProgressActivityLevel.offset(of: .init(band: band, fraction: fraction), width: width, spacing: spacing)
        }
        #expect(abs(offset(.gettingStarted, 0)) < 0.001)
        #expect(abs(offset(.gettingStarted, 1) - segment) < 0.001)
        #expect(abs(offset(.light, 0) - (segment + spacing)) < 0.001)
        #expect(abs(offset(.moderate, 0.5) - (2 * (segment + spacing) + segment / 2)) < 0.001)
        #expect(abs(offset(.veryHigh, 1) - width) < 0.001)
    }
}

// MARK: - Fixtures

extension ProgressActivityLevelTests {

    /// Thursday, 21 May 2026.
    private static let today = DayKey(year: 2026, month: 5, day: 21)

    /// Gregorian in UTC.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// `values`, one a day, oldest first, the last one today.
    private static func history(_ values: [Int]) -> WalkPlanHistory {
        let counts = values.enumerated().compactMap { offset, count -> DayCount? in
            today.adding(days: offset - (values.count - 1), in: calendar).map { DayCount(day: $0, count: count) }
        }
        return WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
    }

    /// The card over `values`, one a day, oldest first, the last one today.
    private static func level(days values: [Int]) -> ProgressActivityLevel? {
        ProgressActivityLevel(history: history(values), today: today)
    }
}
