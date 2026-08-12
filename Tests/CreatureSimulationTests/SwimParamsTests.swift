import CoreGraphics
import Foundation
import Testing

@testable import CreatureSimulation

/// The floor under every creature's idle motion.
///
/// These profiles are hand-tuned for character - a squid strokes, a jellyfish
/// pulses, a seahorse hovers - and the tuning is a judgement call that will keep
/// moving. What must not move is the guarantee underneath it: whatever the
/// character, the creature has to be visibly alive. The seahorse is why this
/// suite exists. It drifted 2 points sideways over a four second cycle, which is
/// 6 device pixels on a 3x screen, and read as a sprite stuck to the glass.
///
/// The tests iterate `MotionArchetype.allCases`, so a future archetype inherits
/// the floor rather than having to be remembered.
@MainActor
struct SwimParamsTests {

    private func idle(_ archetype: MotionArchetype) -> SwimParams {
        SwimParams.interpolated(fraction: 0, archetype: archetype, reduceMotion: false)
    }

    // MARK: - The floor

    @Test("every creature drifts far enough to be seen")
    func everyIdleClearsTheVisibleFloor() {
        // The message has to be one interpolated literal, not two joined with
        // `+`: the parameter is a `Comment`, which a literal becomes directly
        // but a concatenated `String` expression does not.
        for archetype in MotionArchetype.allCases {
            let excursion = idle(archetype).dominantExcursion
            let floor = SwimParams.minimumVisibleExcursion
            #expect(
                excursion >= floor,
                "\(archetype) idles at \(excursion)pt, under the \(floor)pt floor - reads as frozen"
            )
        }
    }

    @Test("every creature completes a cycle soon enough to be seen moving")
    func everyIdleCyclesQuicklyEnough() {
        // Amplitude alone does not make motion visible. A generous excursion
        // spread over a long enough period moves imperceptibly between glances.
        for archetype in MotionArchetype.allCases {
            let params = idle(archetype)
            #expect(params.period <= SwimParams.maximumIdlePeriod)
            #expect(params.period > 0)
        }
    }

    @Test("every creature stays centered - the idle never translates across the tank")
    func everyIdleStaysCentered() {
        // Journey progress is carried by scene parallax, not by moving the
        // creature, which is what keeps it a stable tap target.
        for archetype in MotionArchetype.allCases {
            #expect(idle(archetype).baseX == 0)
            #expect(SwimParams.celebration(for: archetype).baseX == 0)
        }
    }

    // MARK: - Celebration

    @Test("a thriving creature always moves more than a resting one")
    func celebrationOutmovesIdle() {
        // A completed tank swapping to a profile that moves LESS would read as
        // the tank going quiet exactly when it should feel best.
        for archetype in MotionArchetype.allCases {
            let calm = idle(archetype)
            let thriving = SwimParams.celebration(for: archetype)
            #expect(
                thriving.dominantExcursion > calm.dominantExcursion,
                "\(archetype) celebrates with less travel than it rests with"
            )
            #expect(thriving.period < calm.period, "\(archetype) celebrates slower than it rests")
        }
    }

    // MARK: - Character preserved

    @Test("the seahorse reads as slow and upright rather than as barely moving")
    func seahorseIsDistinctBySpeedNotByAmplitude() {
        // The biology is deliberate: a seahorse anchors with its tail and holds
        // position, so it must never dart about like the fish. It expresses that
        // through SPEED and POSTURE, not through moving less - saying "calm"
        // with amplitude is exactly what made it read as frozen.
        let seahorse = idle(.seahorse)
        let others = MotionArchetype.allCases.filter { $0 != .seahorse }.map(idle)

        #expect(seahorse.dominantExcursion >= SwimParams.minimumVisibleExcursion)
        // Travels as far as the roster, never further.
        #expect(others.allSatisfy { seahorse.dominantExcursion <= $0.dominantExcursion })
        // Less lateral travel than anything that actively swims - it hovers
        // upright rather than crossing the tank. Compared against the swimmers
        // rather than the whole roster on purpose: the jellyfish drifts with
        // even less lateral motion than this, because it pulses vertically
        // instead of swimming at all.
        let swimmers = [idle(.fish), idle(.octopus), idle(.squid)]
        #expect(swimmers.allSatisfy { seahorse.amplitudeX <= $0.amplitudeX })
        // The hover is vertical, and unhurried next to the fish.
        #expect(seahorse.amplitudeY > seahorse.amplitudeX)
        #expect(seahorse.period > idle(.fish).period)
    }

    @Test("the jellyfish leans vertical and keeps its bell-pulse")
    func jellyfishKeepsItsSignature() {
        let jelly = idle(.jellyfish)
        #expect(jelly.amplitudeY > jelly.amplitudeX)
        #expect(jelly.scalePulseAmplitude > 0)
        #expect(jelly.scalePulsePeriod > 0)
        // Upright bell, no body tilt.
        #expect(jelly.rotationDeg == 0)
    }

    @Test("the squid keeps the boldest lateral stroke")
    func squidLeadsLaterally() {
        let squid = idle(.squid)
        let others = MotionArchetype.allCases.filter { $0 != .squid }.map(idle)
        #expect(others.allSatisfy { squid.amplitudeX >= $0.amplitudeX })
    }

    // MARK: - dominantExcursion

    @Test("dominant excursion follows whichever axis the profile leans on")
    func dominantExcursionPicksTheLargerAxis() {
        // Averaging the axes would call a creature lively when only one moves,
        // and these profiles lean opposite ways on purpose.
        let horizontal = SwimParams(
            baseX: 0, amplitudeX: 9, amplitudeY: 1, period: 2, rotationDeg: 0
        )
        let vertical = SwimParams(
            baseX: 0, amplitudeX: 1, amplitudeY: 9, period: 2, rotationDeg: 0
        )
        #expect(horizontal.dominantExcursion == 18)
        #expect(vertical.dominantExcursion == 18)
    }
}
