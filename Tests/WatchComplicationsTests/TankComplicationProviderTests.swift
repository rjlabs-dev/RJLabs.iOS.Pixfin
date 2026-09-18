import Foundation
import Models
import Testing

@testable import WatchComplications

/// Covers the complication provider's re-projection of the cached snapshot onto
/// a timeline entry's date, and the day boundary the timeline schedules against.
///
/// `WatchTankSnapshot.dayNumber` and `todayWaterCount` are baked in by the phone
/// at push time, and the phone pushes on gameplay change - nothing changes at
/// midnight. So a complication rendering the stored snapshot verbatim showed
/// yesterday's day counter and yesterday's count until the next water log or
/// step delivery, which can be most of a day. Each entry recomputes both for its
/// own date; the per-tank cumulative `tankWaterLogCount` (the bar) rides through
/// unchanged, because the user is not logging while a future entry renders.
///
/// The provider reads `WatchSnapshotStore` - a file in a shared App Group
/// container no dependency override can reach, so a test that seeded it would be
/// writing global state an unrelated bundle then inherits. The re-projection is
/// therefore exercised through the static `entry(from:at:)` it is split out into,
/// with the stored snapshot handed in directly. Fixed calendars pin the day math
/// so nothing flakes across time zones.
struct TankComplicationProviderTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    /// Started at the top of day 0 UTC, so the day counter is the UTC day index
    /// plus one.
    private static let tank = Tank(
        startedAt: Date(timeIntervalSince1970: 0),
        tankStartStepsSnapshot: 0,
        tankOrdinal: 1,
        companionSpecies: species
    )

    /// 23:00 UTC on day 3 - the phone's last push before the roll.
    private static let beforeMidnight = Date(timeIntervalSince1970: 3 * 86_400 + 23 * 3_600)

    /// 00:00 UTC on day 4 - the entry the timeline schedules at the boundary.
    private static let afterMidnight = Date(timeIntervalSince1970: 4 * 86_400)

    /// What the phone cached at `beforeMidnight`: day 4 of the tank, three logs
    /// today, six credited toward the bar.
    private static var stored: WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: tank,
            currentLifetimeSteps: 20_000,
            tankWaterLogCount: 6,
            todayWaterCount: 3,
            creaturesRaised: 1,
            daysActive: 4,
            now: beforeMidnight,
            calendar: utc
        )
    }

    // MARK: - Re-projection

    @Test("past midnight: the day counter advances, today's count resets, the bar carries forward")
    func dayRollAdvancesDayAndResetsTodayCount() {
        let stored = Self.stored
        // What the phone baked in, an hour before the roll.
        #expect(stored.dayNumber == 4)
        #expect(stored.todayWaterCount == 3)

        let entry = TankComplicationProvider.entry(
            from: stored,
            at: Self.afterMidnight,
            calendar: Self.utc
        )

        #expect(entry.date == Self.afterMidnight)
        #expect(entry.snapshot.dayNumber == 5)
        #expect(entry.snapshot.todayWaterCount == 0)
        // The bar is per-tank cumulative rather than day-scoped, so it must not
        // reset with the day - that would walk the creature's stage backwards.
        #expect(entry.snapshot.tankWaterLogCount == 6)
        // Everything the clock has no bearing on rides through untouched.
        #expect(entry.snapshot.tank == stored.tank)
        #expect(entry.snapshot.currentLifetimeSteps == 20_000)
        #expect(entry.snapshot.creaturesRaised == 1)
        #expect(entry.snapshot.daysActive == 4)
    }

    @Test("an entry on the snapshot's own day leaves both day-scoped readings alone")
    func sameDayEntryIsUnchanged() {
        let entry = TankComplicationProvider.entry(
            from: Self.stored,
            at: Self.beforeMidnight.addingTimeInterval(30 * 60),
            calendar: Self.utc
        )
        #expect(entry.snapshot.dayNumber == 4)
        #expect(entry.snapshot.todayWaterCount == 3)
        #expect(entry.snapshot.tankWaterLogCount == 6)
    }

    @Test("a snapshot several days stale lands on the right day, not one day on")
    func staleSnapshotAdvancesByTheWholeGap() {
        // Day 6, 23:00 UTC: three days of no sync at all, which is the state a
        // wrist left out of range ends up in.
        let threeDaysOn = Self.beforeMidnight.addingTimeInterval(3 * 86_400)
        let entry = TankComplicationProvider.entry(
            from: Self.stored,
            at: threeDaysOn,
            calendar: Self.utc
        )
        #expect(entry.snapshot.dayNumber == 7)
        #expect(entry.snapshot.todayWaterCount == 0)
    }

    @Test("no tank: the day counter stays 0 rather than being invented")
    func noTankStaysEmpty() {
        let entry = TankComplicationProvider.entry(
            from: .empty,
            at: Self.afterMidnight,
            calendar: Self.utc
        )
        #expect(entry.snapshot.tank == nil)
        #expect(entry.snapshot.dayNumber == 0)
        #expect(entry.snapshot.todayWaterCount == 0)
    }

    // MARK: - The scheduled boundary

    @Test("the next local midnight is the first instant of the following day")
    func nextLocalMidnightIsTheDayBoundary() {
        let boundary = TankComplicationProvider.nextLocalMidnight(
            after: Self.beforeMidnight,
            calendar: Self.utc
        )
        #expect(boundary == Self.afterMidnight)
        // A second earlier is still the snapshot's own day, so this is the
        // boundary itself rather than merely some later instant.
        #expect(Self.utc.isDate(boundary.addingTimeInterval(-1), inSameDayAs: Self.beforeMidnight))
        #expect(!Self.utc.isDate(boundary, inSameDayAs: Self.beforeMidnight))
    }

    @Test("the boundary follows the zone's own day start, not a 24-hour clock")
    func nextLocalMidnightHandlesASkippedMidnight() {
        // Santiago springs forward at 24:00 on 2026-09-06, so that day has no
        // 00:00 at all - it begins at 01:00 -03:00, one hour after 23:00 -04:00
        // the evening before. Naive `+ 86_400` arithmetic would schedule the
        // roll-over a whole day late.
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = TimeZone(identifier: "America/Santiago")!
        let evening = Date(timeIntervalSince1970: 1_788_663_600)

        let boundary = TankComplicationProvider.nextLocalMidnight(after: evening, calendar: santiago)

        #expect(boundary == Date(timeIntervalSince1970: 1_788_667_200))
        // The discriminating assertion: the next day starts an hour on, not a
        // day on, so anything reaching for a fixed 86,400 fails here.
        #expect(boundary.timeIntervalSince(evening) == 3_600)
        #expect(!santiago.isDate(boundary, inSameDayAs: evening))
        #expect(santiago.isDate(boundary.addingTimeInterval(-1), inSameDayAs: evening))
    }
}
