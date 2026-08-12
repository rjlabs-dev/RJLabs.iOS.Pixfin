#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import Testing

@testable import CreatureSimulation

/// Pure-function coverage for the creature's swim pose and the clock/residual
/// arithmetic that keeps it continuous when an `SKAction` hands control back.
///
/// Writing the pose onto the SKSpriteNode, and holding the clock across a live
/// stage transition, are render-side SpriteKit with no reducer or snapshot
/// surface — verified manually on device by growing a creature and watching the
/// handoff (the giant squid has the largest sway in the roster, so it shows the
/// artifact most clearly).
@MainActor
struct TankSceneSwimTests {

    private let squid = SwimParams.interpolated(
        fraction: 0,
        archetype: .squid,
        reduceMotion: false
    )

    // MARK: - The pose itself

    @Test("the pose is a pure function of its clock — same time, same pose")
    func poseIsDeterministic() {
        let a = TankScene.swimPose(params: squid, time: 4.2, verticalOffset: 30)
        let b = TankScene.swimPose(params: squid, time: 4.2, verticalOffset: 30)
        #expect(a == b)
    }

    @Test("at time zero the creature rests at baseX, offset by the water-band shift")
    func poseAtOrigin() {
        // phase 0: sin drives x and tilt to zero, cos puts y at full amplitude.
        let pose = TankScene.swimPose(params: squid, time: 0, verticalOffset: 30)
        #expect(pose.position.x == squid.baseX)
        #expect(abs(pose.position.y - (30 + squid.amplitudeY)) < 0.0001)
        #expect(pose.rotation == 0)
        #expect(pose.scale == 1.0)
    }

    @Test("the vertical offset shifts the whole swim centre and nothing else")
    func verticalOffsetOnlyTranslates() {
        let low = TankScene.swimPose(params: squid, time: 1.1, verticalOffset: 0)
        let high = TankScene.swimPose(params: squid, time: 1.1, verticalOffset: 40)
        #expect(abs((high.position.y - low.position.y) - 40) < 0.0001)
        #expect(high.position.x == low.position.x)
        #expect(high.rotation == low.rotation)
        #expect(high.scale == low.scale)
    }

    @Test("a non-pulsing archetype holds resting scale; a pulsing one oscillates around it")
    func scalePulseAppliesOnlyToPulsingArchetypes() {
        // Squid does not pulse — scale is pinned at rest for the whole cycle.
        for step in 0...20 {
            let pose = TankScene.swimPose(
                params: squid,
                time: Double(step) * 0.25,
                verticalOffset: 0
            )
            #expect(pose.scale == 1.0)
        }
        // Jellyfish carries the bell-pulse, so its scale must actually move.
        let jelly = SwimParams.interpolated(fraction: 0, archetype: .jellyfish, reduceMotion: false)
        let scales = (0...20).map {
            TankScene.swimPose(params: jelly, time: Double($0) * 0.1, verticalOffset: 0).scale
        }
        #expect(scales.contains { $0 != 1.0 })
        // ...but only within its declared amplitude, never as stage growth.
        #expect(scales.allSatisfy { abs($0 - 1.0) <= jelly.scalePulseAmplitude + 0.0001 })
    }

    // MARK: - Why the clock is held

    @Test("letting the clock run through a whole freeze would move the pose a long way")
    func freeDurationWouldDisplaceThePose() {
        // The regression this guards. A stage transition holds the creature
        // still for StageTransition.duration; if the swim clock kept advancing
        // underneath it, the first unfrozen frame would jump by whatever the
        // pose moved in the meantime. Sweep the start phase and take the worst
        // case, since the size of the jump depends on where in the cycle the
        // creature happened to be when it froze.
        // Derived, not typed in: the freeze window is sized from the flourish,
        // so a retuned beat must move this test with it.
        let freeze = StageTransition.Beat.total + StageTransition.settleMargin
        var worst: CGFloat = 0
        for step in 0...200 {
            let start = Double(step) * (squid.period / 200)
            let before = TankScene.swimPose(params: squid, time: start, verticalOffset: 0)
            let after = TankScene.swimPose(params: squid, time: start + freeze, verticalOffset: 0)
            worst = max(worst, hypot(
                after.position.x - before.position.x,
                after.position.y - before.position.y
            ))
        }
        // Around 15 scene points for a squid — many times its per-frame drift,
        // and the artifact reported as a glitchy jump after the creature grows.
        #expect(worst > 12)
    }

    @Test("a frozen clock does not advance, so the creature resumes the pose it paused in")
    func heldClockResumesIdentically() {
        // The fix's guarantee, driven through the same rule the scene uses.
        // Run a full stage transition's worth of frames with the clock frozen
        // and the pose must come back bit-for-bit unchanged.
        var clock: TimeInterval = 7.25
        let paused = TankScene.swimPose(params: squid, time: clock, verticalOffset: 18)

        let frame = 1.0 / 60.0
        for _ in 0..<Int(1.5 / frame) {
            clock = TankScene.advanced(clock, by: frame, frozen: true)
        }

        #expect(clock == 7.25)
        #expect(TankScene.swimPose(params: squid, time: clock, verticalOffset: 18) == paused)
    }

    @Test("an unfrozen clock advances by exactly the frame delta")
    func unfrozenClockAdvances() {
        var clock: TimeInterval = 0
        for _ in 0..<60 {
            clock = TankScene.advanced(clock, by: 1.0 / 60.0, frozen: false)
        }
        #expect(abs(clock - 1.0) < 0.000_001)
    }

    // MARK: - Frame delta

    @Test("the first tick has no previous timestamp, so it advances nothing")
    func firstTickAdvancesNothing() {
        #expect(TankScene.frameDelta(from: nil, to: 12_345.0) == 0)
    }

    @Test("a healthy 60fps frame passes through unclamped")
    func healthyFrameIsUnclamped() {
        let delta = TankScene.frameDelta(from: 100.0, to: 100.0 + 1.0 / 60.0)
        #expect(abs(delta - 1.0 / 60.0) < 0.000_001)
    }

    @Test("a long gap is clamped, so backgrounding cannot jump the swim")
    func longGapIsClamped() {
        // Anything past the floor clamps to it: a tab switch or a background →
        // foreground return must not advance the phase by seconds.
        #expect(TankScene.frameDelta(from: 100.0, to: 130.0) == TankScene.maxFrameDelta)
        #expect(TankScene.frameDelta(from: 100.0, to: 100.5) == TankScene.maxFrameDelta)
    }

    @Test("a non-monotonic timestamp cannot rewind the clock")
    func negativeDeltaIsFloored() {
        #expect(TankScene.frameDelta(from: 100.0, to: 99.0) == 0)
    }

    // MARK: - Angle normalization

    @Test("a full turn is no rotation at all, so a flip leaves nothing to absorb")
    func fullTurnNormalizesToZero() {
        // The `flip` reaction rotates by 2pi and SpriteKit leaves zRotation a
        // full turn past where it started. Measured raw, that would look like a
        // 2pi gap and the creature would unwind a whole backward spin.
        #expect(abs(TankScene.shortestAngle(2 * .pi)) < 0.000_001)
        #expect(abs(TankScene.shortestAngle(-2 * .pi)) < 0.000_001)
        #expect(abs(TankScene.shortestAngle(4 * .pi)) < 0.000_001)
    }

    @Test("a small angle is returned unchanged")
    func smallAngleIsUnchanged() {
        #expect(abs(TankScene.shortestAngle(0.3) - 0.3) < 0.000_001)
        #expect(abs(TankScene.shortestAngle(-0.3) + 0.3) < 0.000_001)
        #expect(TankScene.shortestAngle(0) == 0)
    }

    @Test("the long way round is reported as the short way back")
    func reflexAngleTakesTheShortWay() {
        // Three quarters of a turn forward is a quarter turn back.
        #expect(abs(TankScene.shortestAngle(1.5 * .pi) - (-0.5 * .pi)) < 0.000_001)
        #expect(abs(TankScene.shortestAngle(2 * .pi + 0.2) - 0.2) < 0.000_001)
    }

    @Test("the normalized angle always lands within half a turn of zero")
    func normalizedAngleIsBounded() {
        for step in -40...40 {
            let angle = CGFloat(step) * 0.37
            let shortest = TankScene.shortestAngle(angle)
            #expect(shortest > -CGFloat.pi - 0.000_001)
            #expect(shortest <= CGFloat.pi + 0.000_001)
            // Still the same rotation, just expressed the short way.
            let turns = (angle - shortest) / (2 * .pi)
            #expect(abs(turns - turns.rounded()) < 0.000_001)
        }
    }

    // MARK: - Residual decay

    private func residual(x: CGFloat, y: CGFloat = 0, rotation: CGFloat = 0, scale: CGFloat = 0)
        -> TankScene.SwimPose
    {
        TankScene.SwimPose(position: CGPoint(x: x, y: y), rotation: rotation, scale: scale)
    }

    @Test("a residual shrinks toward zero and never overshoots past it")
    func residualDecaysMonotonically() {
        var current = residual(x: 100, y: -60)
        var previous = hypot(current.position.x, current.position.y)
        for _ in 0..<80 {
            current = TankScene.decayed(current, over: 1.0 / 60.0)
            let magnitude = hypot(current.position.x, current.position.y)
            #expect(magnitude <= previous)
            // Same side of zero throughout — an ease-in, not an oscillation.
            #expect(current.position.x >= 0)
            #expect(current.position.y <= 0)
            previous = magnitude
        }
        #expect(previous == 0)
    }

    @Test("decay is framerate independent — ten short frames match one long one")
    func decayIsFramerateIndependent() {
        let once = TankScene.decayed(residual(x: 100), over: 0.1)
        var stepwise = residual(x: 100)
        for _ in 0..<10 {
            stepwise = TankScene.decayed(stepwise, over: 0.01)
        }
        // A device dropping to 30fps must not absorb the gap at half the rate.
        #expect(abs(once.position.x - stepwise.position.x) < 0.0001)
    }

    @Test("a residual too small to see is spent, so the tail cannot linger forever")
    func tinyResidualSnapsToZero() {
        let spent = TankScene.decayed(
            residual(x: 0.05, y: -0.05, rotation: 0.0005, scale: 0.0005),
            over: 1.0 / 60.0
        )
        #expect(spent == TankScene.SwimPose(position: .zero, rotation: 0, scale: 0))
    }

    @Test("rotation and scale decay on the same curve as position")
    func rotationAndScaleDecayToo() {
        // The bell-pulse leaves a scale gap and a cut-short wiggle leaves a
        // rotation gap, so both channels need absorbing, not just position.
        let after = TankScene.decayed(residual(x: 0, rotation: 0.4, scale: 0.2), over: 0.1)
        let expected = CGFloat(exp(-0.1 / TankScene.swimResidualTimeConstant))
        #expect(abs(after.rotation - 0.4 * expected) < 0.0001)
        #expect(abs(after.scale - 0.2 * expected) < 0.0001)
    }

    @Test("a zero-length frame leaves the residual untouched")
    func zeroDeltaIsANoOp() {
        let start = residual(x: 12, y: 3, rotation: 0.2, scale: 0.1)
        #expect(TankScene.decayed(start, over: 0) == start)
    }

    @Test("the glide is imperceptible within half a second and fully spent within one")
    func residualClearsPromptly() {
        // Long enough to read as easing back onto the swim path, short enough
        // that the creature never looks like it is drifting on its own. Sized
        // at the worst case a squid's held clock can leave behind.
        let frame = 1.0 / 60.0
        var current = residual(x: 16)

        for _ in 0..<Int(0.5 / frame) {
            current = TankScene.decayed(current, over: frame)
        }
        // Past three time constants, so under 5% of the gap is left — a little
        // over a scene point of a 16pt correction, which is invisible on a
        // creature that is moving anyway.
        #expect(abs(current.position.x) < 16 * 0.05)

        var frames = 0
        while current != TankScene.SwimPose(position: .zero, rotation: 0, scale: 0), frames < 600 {
            current = TankScene.decayed(current, over: frame)
            frames += 1
        }
        #expect(frames < Int(0.5 / frame))
    }
}
#endif
