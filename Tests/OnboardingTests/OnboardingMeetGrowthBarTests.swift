import AppDependencies
import CoreGraphics
import Models
import Progression
import SharedUI
import Testing

@testable import CreatureSimulation
@testable import Onboarding

/// The meet page's bar as numbers (`OnboardingMeetGrowthBar.Ladder`): the tank's own bar for a
/// first tank of the reader's companion, where each line is a stage, and the thumb that rides
/// its fill.
///
/// Dragging it is a gesture with no unit-test surface: the reducer tests cover what the bar
/// reports, and the UI test drags it.
struct OnboardingMeetGrowthBarTests {

    typealias Ladder = OnboardingMeetGrowthBar.Ladder

    private static let catalog = BundledSpeciesRepository()

    private static func ladder(_ speciesID: String) throws -> Ladder {
        Ladder(species: try #require(catalog.species(id: speciesID)))
    }

    /// The tank the reader starts after the tour is their first, and its bar has a segment per
    /// stage transition: the bar the page draws is that one.
    @Test("the bar is a first tank's budget, with one segment per stage transition")
    func barIsAFirstTanksBar() throws {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        #expect(try Self.ladder("jellyfish").budget == budget)
        #expect(try Self.ladder("jellyfish").segments == 5)
        #expect(try Self.ladder("octopus").segments == 2)
        #expect(try Self.ladder("snowflake-moray").segments == 6)
    }

    /// The steps at a line are the fewest that reach it, and the line's stage is the tank's for
    /// them: rounded up, since a third of 40,000 is not a whole number of steps, and a fill a step
    /// short of its line would draw the stage before it.
    @Test("each line's steps reach that line and no fewer do, on every creature's bar")
    func linesReachTheirStage() {
        for species in Self.catalog.allSpecies() {
            let ladder = Ladder(species: species)
            #expect(ladder.steps(atLine: 0) == .zero, "\(species.id)")
            #expect(ladder.steps(atLine: ladder.segments) == Double(ladder.budget), "\(species.id)")
            for line in 0...ladder.segments {
                let steps = ladder.steps(atLine: line)
                #expect(ladder.segment(atSteps: steps) == line, "\(species.id) line \(line)")
                if line > 0 {
                    #expect(ladder.segment(atSteps: steps - 1) == line - 1, "\(species.id) line \(line)")
                }
            }
            // Past the ends, the ends.
            #expect(ladder.steps(atLine: -1) == .zero, "\(species.id)")
            #expect(ladder.steps(atLine: ladder.segments + 1) == Double(ladder.budget), "\(species.id)")
        }
    }

    /// The thumb's centre travels between points half its width in from each end of the track, so
    /// it never hangs past the track; a finger past either end holds the fill there.
    @Test("the thumb's place and the steps under it are one mapping, kept on the track")
    func thumbRidesTheTrack() throws {
        let ladder = try Self.ladder("jellyfish")
        let track = CGRect(x: 40, y: 20, width: 251, height: 14)
        let radius = OnboardingMeetGrowthBar.Metrics.thumbDiameter / 2
        let empty = track.minX + radius
        let full = track.maxX - radius

        #expect(abs(ladder.thumbCentre(atSteps: 0, on: track) - empty) < 0.001)
        #expect(abs(ladder.thumbCentre(atSteps: Double(ladder.budget), on: track) - full) < 0.001)
        #expect(ladder.steps(atThumbCentre: empty, on: track) == .zero)
        #expect(ladder.steps(atThumbCentre: full, on: track) == Double(ladder.budget))

        for steps in [0.0, 8_000, 20_000, 31_999, 40_000] {
            let centre = ladder.thumbCentre(atSteps: steps, on: track)
            #expect(abs(ladder.steps(atThumbCentre: centre, on: track) - steps) < 0.001, "\(steps)")
        }

        // A finger on the bar's icon, or past its count, holds the fill at its end.
        #expect(ladder.steps(atThumbCentre: track.minX - 30, on: track) == .zero)
        #expect(ladder.steps(atThumbCentre: track.maxX + 30, on: track) == Double(ladder.budget))
    }

    /// The stage-up and its haptic land as the creature on the thumb passes a line: at each
    /// line's steps the thumb's centre is over the gap the bar draws there, on every creature's
    /// bar. It used to travel one even stretch between its two ends, which put it a few points
    /// past the first lines and short of the last ones when they were crossed.
    @Test("at each line the thumb's centre is over the gap the bar draws there, on every creature's bar")
    func thumbIsOverEachLineAsItIsCrossed() {
        let track = CGRect(x: 40, y: 20, width: 251, height: 14)
        for species in Self.catalog.allSpecies() {
            let ladder = Ladder(species: species)
            let lines = SegmentedBarGeometry.lineOffsets(segments: ladder.segments, width: track.width)
            #expect(lines.count == ladder.segments - 1, "\(species.id)")
            for (index, offset) in lines.enumerated() {
                let centre = ladder.thumbCentre(atSteps: ladder.steps(atLine: index + 1), on: track)
                #expect(abs(centre - (track.minX + offset)) < 0.01, "\(species.id) line \(index + 1)")
            }
        }
    }

    /// A track too short for the lines to sit clear of the thumb's ends still moves the thumb
    /// forward all the way, evenly, rather than backwards past a line.
    @Test("on a track too short for its lines, the thumb still only moves forward")
    func shortTrackKeepsTheThumbMovingForward() throws {
        let ladder = try Self.ladder("snowflake-moray")
        let track = CGRect(x: 0, y: 0, width: 100, height: 14)
        let knots = ladder.thumbKnots(on: track)
        #expect(knots.count == ladder.segments + 1)
        #expect(zip(knots, knots.dropFirst()).allSatisfy { $0 < $1 })
    }

    /// The companion holds each stage it reaches for as long as the tank's bar stops at a line,
    /// so the stage-up the reader watches here is the one their own tank will play, at its pace,
    /// and the next stage never starts under it.
    @Test("the meet page holds each stage-up as long as the tank's bar stops at a line, and no shorter than the flourish")
    @MainActor
    func meetStageUpHoldIsTheTanksStop() {
        let hold = OnboardingFeature.MeetGrowth.stageUpHold
        #expect(hold == StageTransition.duration)
        #expect(
            hold >= .seconds(CreatureStageTransitionAnimation.duration(timeScale: 1)),
            "the next stage starts before the stage-up has played"
        )
    }
}
