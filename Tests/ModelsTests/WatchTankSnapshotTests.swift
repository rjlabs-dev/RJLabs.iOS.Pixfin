import Foundation
import Testing

@testable import Models

/// Covers the `WatchTankSnapshot.make` factory - the shared phone-side day-counter
/// derivation reused by `WatchSyncFeature` (phone → watch) and the iOS widget
/// timeline provider - and the snapshot's wire format, which still has to read a
/// snapshot cached by an older build. A UTC calendar pins the day math so the
/// assertions don't flake across time zones.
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

    private static func tank(startDay: Int, stepsSnapshot: Int = 0) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: TimeInterval(startDay) * 86_400),
            tankStartStepsSnapshot: stepsSnapshot,
            tankOrdinal: 1,
            companionSpecies: species
        )
    }

    /// Day 3 at 01:00 UTC.
    private static let now = Date(timeIntervalSince1970: 3 * 86_400 + 3_600)

    /// A snapshot with a tank and non-zero counters, so a field dropped on the wire shows up.
    private static func snapshot() -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 12_000,
            creaturesRaised: 2,
            daysActive: 5,
            now: Self.now,
            calendar: Self.utc
        )
    }

    private static func jsonObject(_ snapshot: WatchTankSnapshot) throws -> [String: Any] {
        try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any]
        )
    }

    @Test("no tank → dayNumber 0, counters pass through")
    func emptyTank() {
        let snapshot = WatchTankSnapshot.make(
            tank: nil,
            currentLifetimeSteps: 9_000,
            creaturesRaised: 4,
            daysActive: 7,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.tank == nil)
        #expect(snapshot.dayNumber == 0)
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
            creaturesRaised: 0,
            daysActive: 0,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.dayNumber == 1)
    }

    // MARK: - tankStepDelta

    /// One definition of the steps bar's numerator for every glance surface, so the wrist,
    /// the complication and the widget cannot disagree about it.
    @Test("tankStepDelta is the walk since the tank's snapshot, floored at zero, and zero with no tank")
    func tankStepDeltaIsThePerTankWalk() {
        func delta(tank: Tank?, steps: Int) -> Int {
            WatchTankSnapshot(
                tank: tank,
                currentLifetimeSteps: steps,
                dayNumber: 1,
                creaturesRaised: 0,
                daysActive: 0,
                generatedAt: Self.now
            ).tankStepDelta
        }

        #expect(delta(tank: Self.tank(startDay: 0), steps: 12_000) == 12_000)
        // A (legacy) non-zero snapshot is subtracted, exactly as the phone does.
        #expect(delta(tank: Self.tank(startDay: 0, stepsSnapshot: 40_000), steps: 45_000) == 5_000)
        // A snapshot ahead of the live counter can't go negative.
        #expect(delta(tank: Self.tank(startDay: 0, stepsSnapshot: 40_000), steps: 30_000) == 0)
        // No tank means no bar, whatever the device counter says.
        #expect(delta(tank: nil, steps: 9_000) == 0)
    }

    // MARK: - Retired keys

    /// Two counts an older build wrote have been removed. Removing a key is safe where
    /// renaming one is not: nothing on the wire is required that this type no longer has,
    /// so a snapshot cached by that build still reads here, and one written now simply
    /// carries neither.
    @Test("a snapshot carrying the retired counts still decodes, and is written back without them)")
    func retiredCountsDecodeAndAreDropped() throws {
        let original = Self.snapshot()
        var json = try Self.jsonObject(original)
        json["tankWaterLogCount"] = 9
        json["todayWaterCount"] = 2

        let decoded = try JSONDecoder().decode(
            WatchTankSnapshot.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded == original)

        for snapshot in [Self.snapshot(), WatchTankSnapshot.empty] {
            let reencoded = try Self.jsonObject(snapshot)
            #expect(reencoded["tankWaterLogCount"] == nil)
            #expect(reencoded["todayWaterCount"] == nil)
        }
    }
}
