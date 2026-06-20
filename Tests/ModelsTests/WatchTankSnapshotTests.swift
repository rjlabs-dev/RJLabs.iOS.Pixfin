import Foundation
import Testing

@testable import Models

/// Covers the `WatchTankSnapshot.make` factory — the shared phone-side day-counter
/// derivation reused by `WatchSyncFeature` (phone → watch) and the iOS widget
/// timeline provider. The water counts are passed in (each caller derives them
/// from the lifetime log), so `make` just carries them through. A UTC calendar
/// pins the day math so the assertions don't flake across time zones.
struct WatchTankSnapshotTests {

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

    private static func tank(startDay: Int) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: TimeInterval(startDay) * 86_400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species
        )
    }

    /// Day 3 at 01:00 UTC.
    private static let now = Date(timeIntervalSince1970: 3 * 86_400 + 3_600)

    @Test("no tank → dayNumber 0, no today count, counters pass through")
    func emptyTank() {
        let snapshot = WatchTankSnapshot.make(
            tank: nil,
            currentLifetimeSteps: 9_000,
            tankWaterLogCount: 0,
            todayWaterCount: 0,
            creaturesRaised: 4,
            daysActive: 7,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.tank == nil)
        #expect(snapshot.dayNumber == 0)
        #expect(snapshot.todayWaterCount == 0)
        #expect(snapshot.currentLifetimeSteps == 9_000)
        #expect(snapshot.creaturesRaised == 4)
        #expect(snapshot.daysActive == 7)
        #expect(snapshot.generatedAt == Self.now)
    }

    @Test("tank started 3 calendar days before now → Day 4")
    func dayNumberCountsCalendarDays() {
        let snapshot = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 0,
            tankWaterLogCount: 0,
            todayWaterCount: 0,
            creaturesRaised: 0,
            daysActive: 0,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.dayNumber == 4)
    }

    @Test("tank started today → Day 1")
    func dayNumberFirstDay() {
        let snapshot = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 3),
            currentLifetimeSteps: 0,
            tankWaterLogCount: 0,
            todayWaterCount: 0,
            creaturesRaised: 0,
            daysActive: 0,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.dayNumber == 1)
    }

    @Test("make carries the precomputed water counts through verbatim")
    func waterCountsPassThrough() {
        // The caller derives these from the lifetime log (the watch/widget can't
        // read it across the device/process boundary); `make` just carries them.
        let snapshot = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 0,
            tankWaterLogCount: 9,
            todayWaterCount: 2,
            creaturesRaised: 0,
            daysActive: 0,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.tankWaterLogCount == 9)
        #expect(snapshot.todayWaterCount == 2)
    }
}
