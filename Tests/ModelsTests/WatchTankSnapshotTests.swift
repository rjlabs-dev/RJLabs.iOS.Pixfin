import Foundation
import Testing

@testable import Models

/// Covers the `WatchTankSnapshot.make` factory - the shared phone-side projection of
/// the day counter and today's walk, reused by `WatchSyncFeature` (phone → watch) and
/// both glance timeline providers - and the snapshot's wire format, which still has to
/// read a snapshot cached by an older build. A UTC calendar pins the day math so the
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

    private static func tank(startDay: Int, stepsSnapshot: Int = 0, completedAt: Date? = nil) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: TimeInterval(startDay) * 86_400),
            tankStartStepsSnapshot: stepsSnapshot,
            tankOrdinal: 1,
            companionSpecies: species,
            completedAt: completedAt
        )
    }

    /// Day 3 at 01:00 UTC.
    private static let now = Date(timeIntervalSince1970: 3 * 86_400 + 3_600)

    /// The day of `now`, and the one after it.
    private static let today = DayKey(now, calendar: utc)
    private static let tomorrow = DayKey(now.addingTimeInterval(86_400), calendar: utc)

    /// Today's walk as the phone read it at `now`: part of the way to its goal.
    private static let walk = DailyWalk(day: today, steps: 2_900, goal: 4_800)

    /// A snapshot with a tank, today's walk and non-zero counters, so a field dropped on the
    /// wire shows up.
    private static func snapshot() -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 12_000,
            dailyWalk: Self.walk,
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
            dailyWalk: nil,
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
            dailyWalk: nil,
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
            dailyWalk: nil,
            creaturesRaised: 0,
            daysActive: 0,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(snapshot.dayNumber == 1)
    }

    // MARK: - Today's walk

    /// The walk the phone last read, projected onto the snapshot's day. `now` is its own day, so
    /// the walk rides through exactly as read.
    @Test("a running tank carries today's walk on its own day, as read")
    func walkCarriedOnItsDay() {
        #expect(Self.snapshot().dailyWalk == Self.walk)
    }

    /// Past midnight nothing has read the new day's steps - the widget and the watch cannot read
    /// Health - so the new day starts from none, against the goal last read, rather than
    /// yesterday's steps passing for today's.
    @Test("on the next day the walk has no steps yet, against the same goal")
    func walkEmptiedOnTheNextDay() {
        let snapshot = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 12_000,
            dailyWalk: Self.walk,
            creaturesRaised: 2,
            daysActive: 5,
            now: Self.now.addingTimeInterval(86_400),
            calendar: Self.utc
        )
        #expect(snapshot.dailyWalk == DailyWalk(day: Self.tomorrow, steps: 0, goal: 4_800))
        // The day counter rolls with it: the same boundary moves both.
        #expect(snapshot.dayNumber == 5)
    }

    /// A walk belongs to a running tank. With no tank, or a finished one, the surfaces draw what
    /// they drew before there was a walk, so the snapshot carries none - whatever the slice holds,
    /// since a finished tank leaves it there for the next tank's first read to replace.
    @Test("no tank, or a completed one, carries no walk")
    func walkDroppedWithoutARunningTank() {
        for tank in [nil, Self.tank(startDay: 0, completedAt: Self.now)] {
            let snapshot = WatchTankSnapshot.make(
                tank: tank,
                currentLifetimeSteps: 12_000,
                dailyWalk: Self.walk,
                creaturesRaised: 2,
                daysActive: 5,
                now: Self.now,
                calendar: Self.utc
            )
            #expect(snapshot.dailyWalk == nil)
        }
    }

    /// A clock set back lands before the day the walk was read: there is no walk to say anything
    /// about there.
    @Test("a clock set back before the walk's day carries no walk")
    func walkDroppedOnAnEarlierDay() {
        let snapshot = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 12_000,
            dailyWalk: Self.walk,
            creaturesRaised: 2,
            daysActive: 5,
            now: Self.now.addingTimeInterval(-86_400),
            calendar: Self.utc
        )
        #expect(snapshot.dailyWalk == nil)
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

    // MARK: - Today's walk on the wire

    /// Written only when there is a walk, so a snapshot without one looks exactly like one from
    /// before the walk existed, and an older watch build decoding a new snapshot meets a key it
    /// simply ignores.
    @Test("the walk's key is written only when there is a walk")
    func walkKeyOnlyWhenThereIsAWalk() throws {
        var withoutWalk = Self.snapshot()
        withoutWalk.dailyWalk = nil

        let withWalkJSON = try Self.jsonObject(Self.snapshot())
        let withoutWalkJSON = try Self.jsonObject(withoutWalk)
        let emptyJSON = try Self.jsonObject(WatchTankSnapshot.empty)

        #expect(withWalkJSON["dailyWalk"] != nil)
        #expect(withoutWalkJSON["dailyWalk"] == nil)
        #expect(emptyJSON["dailyWalk"] == nil)
    }

    /// A snapshot an older build cached - the widget's file, the watch's, or a WatchConnectivity
    /// context from a phone not yet updated - has no walk in it, and reads here with none.
    @Test("a snapshot written without the walk's key decodes with no walk")
    func snapshotWithoutWalkKeyDecodes() throws {
        // One snapshot throughout: each fixture call starts a tank with an id of its own.
        let original = Self.snapshot()
        var json = try Self.jsonObject(original)
        json.removeValue(forKey: "dailyWalk")

        let decoded = try JSONDecoder().decode(
            WatchTankSnapshot.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        var expected = original
        expected.dailyWalk = nil
        #expect(decoded.dailyWalk == nil)
        #expect(decoded == expected)
    }

    @Test("a snapshot carrying a walk survives being encoded and decoded")
    func walkRoundTrips() throws {
        let original = Self.snapshot()
        let decoded = try JSONDecoder().decode(
            WatchTankSnapshot.self,
            from: JSONEncoder().encode(original)
        )
        #expect(decoded == original)
        #expect(decoded.dailyWalk == Self.walk)
    }

    // MARK: - A completed tank's steps

    private static func completedSnapshot(completedTankSteps: Int?, lifetimeSteps: Int) -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0, completedAt: Self.now),
            currentLifetimeSteps: lifetimeSteps,
            dailyWalk: nil,
            completedTankSteps: completedTankSteps,
            creaturesRaised: 1,
            daysActive: 3,
            now: Self.now,
            calendar: Self.utc
        )
    }

    @Test("a completed tank's steps stop at its archived total, however far the lifetime count runs on")
    func completedTankStepsStopAtTheArchive() {
        let snapshot = Self.completedSnapshot(completedTankSteps: 200_000, lifetimeSteps: 215_000)
        #expect(snapshot.tankStepsWalked == 200_000)
        // The live delta keeps counting; the label reads the archive.
        #expect(snapshot.tankStepDelta == 215_000)
    }

    @Test("a completed tank with no archived total, and a running tank, read the live delta")
    func stepsWalkedFallsBackToTheDelta() {
        #expect(Self.completedSnapshot(completedTankSteps: nil, lifetimeSteps: 41_000).tankStepsWalked == 41_000)
        // A running tank never carries an archived total, whatever is handed in.
        let running = WatchTankSnapshot.make(
            tank: Self.tank(startDay: 0),
            currentLifetimeSteps: 52_000,
            dailyWalk: nil,
            completedTankSteps: 40_000,
            creaturesRaised: 0,
            daysActive: 3,
            now: Self.now,
            calendar: Self.utc
        )
        #expect(running.completedTankSteps == nil)
        #expect(running.tankStepsWalked == 52_000)
    }

    @Test("the archived total survives the wire, and a snapshot without its key decodes with none")
    func completedTankStepsOnTheWire() throws {
        let original = Self.completedSnapshot(completedTankSteps: 200_000, lifetimeSteps: 215_000)
        let decoded = try JSONDecoder().decode(WatchTankSnapshot.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)

        var json = try Self.jsonObject(original)
        json.removeValue(forKey: "completedTankSteps")
        let older = try JSONDecoder().decode(
            WatchTankSnapshot.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        #expect(older.completedTankSteps == nil)
        // A running tank writes no key at all.
        #expect(try Self.jsonObject(Self.snapshot())["completedTankSteps"] == nil)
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
