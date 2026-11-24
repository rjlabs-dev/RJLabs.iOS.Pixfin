#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import Testing

@testable import CreatureSimulation

/// Pure-function coverage for the creature's swim pose and the clock/residual
/// arithmetic that keeps it continuous when an `SKAction` hands control back,
/// plus which channels each action takes from the swim and the spring the rest
/// point glides on.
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

    // MARK: - Transform ownership

    @Test("a stage transition keeps position with the swim; only a reaction takes it")
    func stageTransitionLeavesPositionToTheSwim() {
        let transition = TankScene.transformOwner(reactionPlaying: false, stageTransitionPlaying: true)
        #expect(transition == .stageTransition)
        // Its action animates alpha and scale only, so the creature keeps
        // following its rest point while it transforms...
        #expect(transition.swimWritesPosition)
        #expect(!transition.swimWritesScale)
        // ...but it stops swimming, which keeps the flourish a still moment.
        #expect(!transition.swimClockRuns)

        let reaction = TankScene.transformOwner(reactionPlaying: true, stageTransitionPlaying: false)
        #expect(reaction == .reaction)
        #expect(!reaction.swimWritesPosition)
        #expect(!reaction.swimWritesScale)
        #expect(!reaction.swimClockRuns)

        let swim = TankScene.transformOwner(reactionPlaying: false, stageTransitionPlaying: false)
        #expect(swim == .swim)
        #expect(swim.swimWritesPosition)
        #expect(swim.swimWritesScale)
        #expect(swim.swimClockRuns)
    }

    @Test("a stage advance landing mid-reaction leaves the reaction in charge")
    func reactionOutranksAStageTransition() {
        // The reducer drops taps during a transition but not the other way
        // round, so both can be up at once - and the reaction's action is the
        // one moving the node.
        #expect(
            TankScene.transformOwner(reactionPlaying: true, stageTransitionPlaying: true) == .reaction
        )
    }

    // MARK: - Rest point

    /// The completion move on a phone, near enough: from the active screen's
    /// water band down to the centre of the scene.
    private let completionMove: CGFloat = 80

    private func restPoint(_ offset: CGFloat, velocity: CGFloat = 0) -> TankScene.RestPoint {
        TankScene.RestPoint(offset: offset, velocity: velocity)
    }

    @Test("a new rest point is reached without overshooting it")
    func restPointNeverOvershoots() {
        var current = restPoint(completionMove)
        var previous = current.offset
        for _ in 0..<90 {
            current = TankScene.glided(current, toward: 0, over: 1.0 / 60.0)
            #expect(current.offset <= previous)
            // Critically damped: it never crosses the target and swings back.
            #expect(current.offset >= 0)
            previous = current.offset
        }
        #expect(current == restPoint(0))
    }

    @Test("the glide starts from rest instead of lurching")
    func restPointEasesIn() {
        let frame = 1.0 / 60.0
        let glided = completionMove
            - TankScene.glided(restPoint(completionMove), toward: 0, over: frame).offset
        let decayed = completionMove
            - TankScene.decayed(residual(x: completionMove), over: frame).position.x
        // The residual's decay covers a tenth of the move on its first frame,
        // which is what made the old drop into the aura read as a lurch. The
        // spring has barely started.
        #expect(glided < completionMove * 0.01)
        #expect(glided < decayed / 10)
    }

    @Test("the completion move lands with the aura's 0.9s arrival burst")
    func restPointSettlesWithTheAura() {
        let frame = 1.0 / 60.0
        var current = restPoint(completionMove)
        for _ in 0..<Int((TankScene.restPointResponse / frame).rounded()) {
            current = TankScene.glided(current, toward: 0, over: frame)
        }
        // Under 2% of the move left as the burst finishes expanding...
        #expect(abs(current.offset) < completionMove * 0.02)

        // ...and exactly on the target within another half second.
        for _ in 0..<Int((0.5 / frame).rounded()) {
            current = TankScene.glided(current, toward: 0, over: frame)
        }
        #expect(current == restPoint(0))
    }

    /// The completion bloom waits for the creature to arrive in its place on the completed
    /// screen: not while it is still on its way down, nor while it rests on the old height,
    /// and as soon as it has arrived to the eye rather than at the glide's last sub-point snap.
    @Test("the completion move counts as settled once it has arrived, not before")
    func completionMoveSettles() {
        let frame = 1.0 / 60.0
        let response = TankScene.restPointResponse(forDistance: completionMove)
        var current = restPoint(completionMove)
        // Resting on the active screen's height is not being in place on the completed one.
        #expect(!TankScene.isSettled(current, on: 0))
        #expect(TankScene.isSettled(current, on: completionMove))

        var frames = 0
        while !TankScene.isSettled(current, on: 0), frames < 600 {
            current = TankScene.glided(current, toward: 0, over: frame, response: response)
            frames += 1
        }
        let seconds = Double(frames) * frame
        // Settled a little before the spring's response, and not yet snapped onto the target.
        #expect(seconds > 0.5)
        #expect(seconds < response)
        #expect(current != restPoint(0))

        // Still moving fast mid-glide, however close: not settled.
        #expect(!TankScene.isSettled(restPoint(1, velocity: -60), on: 0))
    }

    /// Short moves keep the 0.9s spring the completion move needs; a long one - the creature
    /// rising to the top of the water for the diving buddy - takes longer in proportion, so it
    /// swims there rather than jumping, up to a ceiling.
    @Test("a long glide gets a slower spring, a short one keeps the aura's 0.9s")
    func restPointResponseScalesWithDistance() {
        #expect(TankScene.restPointResponse(forDistance: completionMove) == TankScene.restPointResponse)
        #expect(TankScene.restPointResponse(forDistance: 0) == TankScene.restPointResponse)
        let buddyMove = TankScene.restPointResponse(forDistance: 300)
        #expect(buddyMove > 2.0)
        #expect(buddyMove <= TankScene.longestRestPointResponse)
        #expect(TankScene.restPointResponse(forDistance: 2_000) == TankScene.longestRestPointResponse)
    }

    @Test("the glide is framerate independent - ten short frames land where one long one does")
    func restPointIsFramerateIndependent() {
        let once = TankScene.glided(restPoint(completionMove), toward: 0, over: 0.1)
        var stepwise = restPoint(completionMove)
        for _ in 0..<10 {
            stepwise = TankScene.glided(stepwise, toward: 0, over: 0.01)
        }
        // A device dropping to 30fps must not glide at a different pace.
        #expect(abs(once.offset - stepwise.offset) < 0.0001)
        #expect(abs(once.velocity - stepwise.velocity) < 0.0001)
    }

    @Test("a target that moves again mid-glide is followed on from the current velocity")
    func restPointCarriesItsVelocity() {
        let frame = 1.0 / 60.0
        var current = restPoint(completionMove)
        for _ in 0..<12 {
            current = TankScene.glided(current, toward: 0, over: frame)
        }
        #expect(current.velocity < 0)

        // The target moves back up a fifth of a second in - the connect-Health
        // prompt appearing under the steps bar and lifting the band again, say.
        // The creature is still heading down, so it carries on for a moment and
        // turns smoothly rather than reversing on the spot, which is what
        // dropping the velocity would do.
        let next = TankScene.glided(current, toward: completionMove, over: frame)
        #expect(next.offset < current.offset)
        #expect(abs(next.velocity) < abs(current.velocity))

        var settling = next
        for _ in 0..<120 {
            settling = TankScene.glided(settling, toward: completionMove, over: frame)
            #expect(settling.offset <= completionMove)
        }
        #expect(settling == restPoint(completionMove))
    }

    @Test("a zero-length frame leaves the rest point untouched")
    func restPointZeroDeltaIsANoOp() {
        let start = restPoint(40, velocity: -12)
        #expect(TankScene.glided(start, toward: 0, over: 0) == start)
    }

    @Test("a rest point already on its target stays exactly there")
    func restPointOnTargetStays() {
        #expect(TankScene.glided(restPoint(30), toward: 30, over: 1.0 / 60.0) == restPoint(30))
    }
}
#endif
