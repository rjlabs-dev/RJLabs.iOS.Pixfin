import AppDependencies
import Foundation
import Models
import Testing

@testable import Progression

/// Covers `WatchTankSnapshot.glanceWater`: the water both glances draw behind a
/// snapshot, the home-screen widget and the watch app. It has to be the keyframe
/// the tank itself is drawing, or the glances show a scene the tank is not.
struct WatchTankSnapshotWaterTests {

    private static let catalog = BundledJourneyRepository()

    @Test("a running tank draws its journey at the scenery segment its bar has crossed")
    func runningTankDrawsTheTanksKeyframe() {
        // A first tank's 40,000 steps over five scenery segments: 20,000 has
        // crossed two of them, so the tank draws 2/5 of its journey, not the
        // bar's 1/2. The glances draw what the tank draws.
        let water = Self.snapshot(journeyID: "quiet-pond", steps: 20_000).glanceWater
        let quietPond = Self.catalog.journey(id: "quiet-pond")!

        #expect(water == .journey(JourneyScene(journey: quietPond, progress: 0.4), theme: .freshwater))
    }

    @Test("a finished tank draws its journey's last keyframe, whatever its bar reads")
    func finishedTankDrawsTheLastKeyframe() {
        let water = Self.snapshot(speciesID: "koi", journeyID: "petal-raft", steps: 12_000, completed: true)
            .glanceWater
        let petalRaft = Self.catalog.journey(id: "petal-raft")!

        #expect(water == .journey(JourneyScene(journey: petalRaft, progress: 1), theme: .satoyama))
    }

    @Test("a journey the catalog does not have falls back to the theme's default")
    func unknownJourneyFallsBackToTheThemesDefault() {
        let water = Self.snapshot(journeyID: "retired-journey", steps: 0).glanceWater
        let fallback = Self.catalog.defaultJourney(for: .freshwater)

        #expect(water == .journey(JourneyScene(journey: fallback, progress: 0), theme: .freshwater))
    }

    @Test("with no tank the glances draw Still Water")
    func noTankDrawsStillWater() {
        #expect(WatchTankSnapshot.empty.glanceWater == .stillWater)
    }

    // MARK: - Fixtures

    /// A first tank at a given step total. Five scenery segments, as every
    /// shipped journey has.
    private static func snapshot(
        speciesID: String = "goldfish",
        journeyID: String,
        steps: Int,
        completed: Bool = false
    ) -> WatchTankSnapshot {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journeyID,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: Date(timeIntervalSince1970: 1_000)
        )
    }
}
