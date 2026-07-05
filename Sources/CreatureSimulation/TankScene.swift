#if canImport(SpriteKit)
import ComposableArchitecture
import Models
import SharedUI
import SpriteKit
import UIKit

/// SpriteKit scene that renders the central creature, the journey-driven
/// backdrop, and the active particle layer.
///
/// Reads `CreatureSimulationFeature.State` via a weak `Store` reference
/// each `update(_:)` tick. Per-frame motion math (sine/cos position,
/// rotation, scale-pulse) runs here against the swim-parameter targets
/// the reducer computed; touch events flow back up through `store?.send(...)`.
///
/// State changes flow one-way: TCA → SpriteKit. Touches flow up:
/// SpriteKit → store action.
///
/// The journey `Keyframe`'s `parallaxLayerIDs`, `sceneryAssetIDs`, and
/// `lightingHint`, plus `Tank.decorPlacements`, are read into scene state but
/// produce no nodes in v1 — carried-but-unrendered until later releases ship
/// the content that uses them.
final class TankScene: SKScene {

    /// Weak so the scene doesn't keep the store alive past the SwiftUI
    /// view's lifetime. The wrapper view sets this on `onAppear`.
    weak var store: StoreOf<CreatureSimulationFeature>?

    // MARK: - Node graph

    private var creatureNode: SKSpriteNode!

    /// Intrinsic (unscaled) sprite size of the current creature texture,
    /// before the tank-size scale is applied. Stored so the displayed size can
    /// be recomputed when the scene resizes without re-resolving the texture.
    private var creatureIntrinsicSize: CGSize = .zero

    /// Procedural far-plane depth layer (no art): a few faint blobs that
    /// slide as `stepsFraction` grows + drift perpetually, so the journey
    /// reads as "the world is moving past me" while the creature itself
    /// stays a stable, centered tap target.
    private var farPlaneNode: SKNode!

    private var particleEmitter: SKEmitterNode?
    private var lastParticleKind: ParticleKind?

    /// Per-kind base `particleSpeed` captured from `ParticleEmitters.make`
    /// when the emitter is (re)created. The per-tick speed is computed as
    /// `base * config.speed` from this — NOT by reading back the emitter's
    /// current `particleSpeed`, which would re-apply the multiplier every
    /// frame and compound toward 0 (speed < 1) or blow up (speed > 1) for any
    /// journey whose `speed != 1.0` (e.g. quiet-pond 0.6, moonlit-reef 0.4).
    private var particleBaseSpeed: CGFloat = 30
    private var lastSpeciesId: String?
    private var lastStageId: String?

    /// Captured on the first `update(_:)` so per-frame motion math can use
    /// elapsed-since-start rather than absolute timestamps (the latter
    /// produce unstable phase across SpriteKit pause/resume).
    private var startTime: TimeInterval?

    /// Reaction key used to schedule the visual `SKAction` exactly once
    /// per non-nil edge of `state.activeReaction`. Cleared on
    /// `reactionFinished` so the next tap can fire.
    private var lastReactionRunKey: String?

    /// Stage-transition key (`"stage.<id>"`) so the glow + cross-fade
    /// sequence schedules exactly once per non-nil edge of
    /// `state.activeStageTransition`. Cleared when the reducer clears the
    /// flag (after `StageTransition.duration`) so a later advance animates.
    private var lastStageTransitionRunKey: String?

    #if DEBUG
    /// Screenshot capture: when set (via the `screenshotPose` launch flag), `applyCreature`
    /// pins the creature to a centered, upright, resting pose so a captured frame is
    /// deterministic rather than a random swim phase. Cached once in `didMove` — the flag
    /// can't change mid-run.
    private var poseForScreenshot = false
    #endif

    // MARK: - Lifecycle

    override func didMove(to view: SKView) {
        // SwiftUI's `SpriteView` does NOT auto-resize the scene to match
        // its view bounds on initial presentation, even with
        // `.resizeFill` — the scene's `size` stays at its default
        // (1×1) unless we set it explicitly here. Without this, the
        // scene's coordinate system spans -0.5...0.5 instead of the
        // view's hundreds of points, and any node positioned more than
        // a fraction of a point from origin renders off-screen.
        size = view.bounds.size
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        // Clear background — the SwiftUI wrapper renders the gradient
        // backdrop underneath this SpriteView via a ZStack. Transparency
        // is gated by `.allowsTransparency` in the SpriteView's options
        // (set in CreatureSimulationView), not here — setting
        // `view.allowsTransparency` post-init has no effect.
        backgroundColor = .clear
        physicsWorld.gravity = .zero

        setupFarPlane()
        setupCreature()

        #if DEBUG
        // Cache the screenshot-pose flag once — a captured hero frame pins the creature to a
        // resting centered pose (see `applyCreature`) instead of a random swim phase.
        poseForScreenshot = UITestLaunchArgument.screenshotPose.isEnabled
        #endif

        // All three creature gestures are UIKit recognizers on the SKView
        // (SKScene exposes neither double-tap nor long-press natively).
        // `singleTap.require(toFail: doubleTap)` makes a double-tap suppress
        // the single-tap archetype reaction so it only farts; long-press is
        // independent (a quick double-tap is far too short to trip the 0.4s
        // press).
        let singleTap = UITapGestureRecognizer(
            target: self,
            action: #selector(handleSingleTap(_:))
        )
        singleTap.numberOfTapsRequired = 1

        let doubleTap = UITapGestureRecognizer(
            target: self,
            action: #selector(handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        singleTap.require(toFail: doubleTap)

        let longPress = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.4
        longPress.cancelsTouchesInView = false

        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        view.addGestureRecognizer(longPress)
    }

    /// Explicit sprite size in scene points. Decoupled from the texture's
    /// intrinsic dimensions because SF Symbol images report bounding-box
    /// sizes much larger than their nominal `pointSize` (a 200pt "fish.fill"
    /// produces a multi-hundred-point image whose intrinsic size the sprite
    /// would otherwise adopt — the creature rendered as a half-screen blob).
    /// The creature renders at this fixed size for every growth stage; it
    /// does not scale with the water bar (no size growth by design).
    private static let creatureSpriteSize = CGSize(width: 200, height: 160)

    /// Render the SF Symbol texture larger than the sprite size so the
    /// minified texture stays crisp under bilinear filtering. The actual
    /// sprite still draws at `creatureSpriteSize`.
    private static let creatureTextureRenderSize: CGFloat = 280

    /// Longest on-screen edge (scene points) for a real sprite. The
    /// sprite's own aspect ratio is preserved within this box so square
    /// (1024²) PNGs aren't squashed into the SF-Symbol-tuned 200×160.
    /// Fixed for every growth stage — the creature does not scale with the
    /// water bar (no size growth by design).
    private static let creatureSpriteMaxDimension: CGFloat = 220

    /// Scene short-side (points) the base sprite dimension is tuned against —
    /// the compact iPhone tank. At or below this the creature stays at its
    /// base size; a larger tank scales it up so it reads at a comparable
    /// proportion instead of looking lost in the roomy iPad canvas.
    private static let creatureScaleReferenceExtent: CGFloat = 320

    /// Fraction of the tank's growth-past-reference applied to the creature.
    /// Sub-linear (< 1) so the creature grows noticeably but the tank still
    /// reads as "more water around a bigger fish", not "fish fills the tank".
    private static let creatureScaleDamping: CGFloat = 0.5

    /// Upper bound on the tank-size scale, so a very large iPad tank can't
    /// blow the creature up past 2× its compact-tank size.
    private static let creatureMaxScale: CGFloat = 2.0

    /// The tank-size scale for the creature: 1 on a compact iPhone tank,
    /// rising (sub-linearly, capped at `creatureMaxScale`) as the tank grows
    /// to fill a larger canvas. Depends ONLY on the scene size, never the
    /// water bar — so the creature's on-screen size is still constant across
    /// every growth stage (the no-size-growth-per-stage rule). Uses the
    /// scene's short side so a wide-but-short tank can't over-scale it.
    static func creatureSceneScale(for sceneSize: CGSize) -> CGFloat {
        let extent = min(sceneSize.width, sceneSize.height)
        guard extent > 0 else { return 1 }
        let raw = extent / creatureScaleReferenceExtent
        let damped = 1 + max(0, raw - 1) * creatureScaleDamping
        return min(creatureMaxScale, max(1, damped))
    }

    /// Peak horizontal particle "current" (scene-points/sec², applied as
    /// `xAcceleration`) at full steps progress. Negative = leftward flow =
    /// creature reads as moving rightward. Tuned subtle on purpose.
    private static let maxParallaxCurrent: CGFloat = -90

    /// How far (scene points) the far-plane slides between 0 and full steps
    /// progress. Deliberately small — it's a secondary depth cue under the
    /// particle flow, not the headline motion.
    private static let farPlaneTravel: CGFloat = 160

    private func setupCreature() {
        // Initial texture is a generic fish symbol; the real per-species
        // texture gets swapped in `applyCreature(_:time:)` once `state`
        // is available.
        creatureNode = SKSpriteNode(
            texture: makeSymbolTexture(
                name: "fish.fill",
                size: Self.creatureTextureRenderSize
            )
        )
        creatureNode.zPosition = 10
        creatureNode.position = .zero
        creatureIntrinsicSize = Self.creatureSpriteSize
        applyCreatureDisplaySize()
        addChild(creatureNode)
    }

    /// Sets the creature node's on-screen size to its intrinsic sprite size
    /// scaled by the tank-size factor (`creatureSceneScale`). Applied through
    /// `size` — not `setScale`, which the per-frame pulse owns — and re-run on
    /// every scene resize so the creature tracks the tank growing to fill the
    /// canvas (a fixed-point creature looks lost in the larger iPad tank).
    private func applyCreatureDisplaySize() {
        guard creatureIntrinsicSize != .zero else { return }
        let scale = Self.creatureSceneScale(for: size)
        creatureNode.size = CGSize(
            width: creatureIntrinsicSize.width * scale,
            height: creatureIntrinsicSize.height * scale
        )
    }

    /// Builds the procedural far-plane: a handful of large, very-low-alpha
    /// soft blobs (shape nodes — no texture/asset, so none of the SpriteKit
    /// gradient-texture artifacts the backdrop comment warns about). Sits
    /// behind the particle layer (`zPosition` -5 < emitter's -1 < creature
    /// 10) and above the SwiftUI gradient (which is outside the scene).
    /// `applyFarPlane` slides the whole container per frame.
    private func setupFarPlane() {
        let container = SKNode()
        container.zPosition = -5
        // Spread blobs wider than any phone/iPad width so the small
        // per-frame shift never slides an edge into view.
        let layout: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
            (-360, 120, 200),
            (40, -140, 240),
            (380, 60, 180),
        ]
        for spec in layout {
            let blob = SKShapeNode(ellipseOf: CGSize(width: spec.r * 2, height: spec.r * 2))
            blob.fillColor = .white
            blob.strokeColor = .clear
            blob.alpha = 0.06          // Depth hint, not visible "shapes".
            blob.blendMode = .add      // Reads as faint light on darker themes.
            blob.position = CGPoint(x: spec.x, y: spec.y)
            container.addChild(blob)
        }
        farPlaneNode = container
        addChild(container)
    }

    // MARK: - Per-frame update

    override func update(_ currentTime: TimeInterval) {
        if startTime == nil { startTime = currentTime }
        let elapsed = currentTime - (startTime ?? currentTime)

        // Defensive resize: keep the scene's coordinate space synced to
        // the view's bounds. SwiftUI's `SpriteView` doesn't reliably
        // propagate bounds changes into the scene's `size` even with
        // `.resizeFill`, so we re-check each tick and reassign if the
        // sizes have drifted. No-op when they already match.
        if let view, size != view.bounds.size {
            size = view.bounds.size
            // Rescale the creature to the new tank size — it grows with the
            // tank as it fills the iPad canvas (a fixed-point creature would
            // look lost in it). Stage-invariant, so it never changes size
            // between growth stages.
            applyCreatureDisplaySize()
        }

        guard let state = store?.state else { return }

        applyFarPlane(
            stepsFraction: state.stepsFraction,
            time: elapsed,
            reduceMotion: state.reduceMotion
        )
        applyParticles(
            state.activeKeyframe?.particleConfig,
            stepsFraction: state.stepsFraction,
            reduceMotion: state.reduceMotion
        )
        applyCreature(state, time: elapsed)
        applyReaction(state.activeReaction)

        // The gradient backdrop is rendered by the SwiftUI wrapper view
        // in a ZStack underneath this SpriteView — see CreatureSimulationView.
    }

    // MARK: - Apply helpers

    /// Swaps the emitter when `kind` changes (one alloc per kind, not per
    /// tick), updates birth rate + speed from the per-tick intensity, and
    /// biases a horizontal "current" by `stepsFraction` so the medium
    /// streams *past* the centered creature — the primary parallax cue that
    /// reads as "moving forward as you walk."
    ///
    /// Reduce Motion suppresses two layers here: (1) the step-driven
    /// horizontal current goes to zero (no translation cue), and (2) the
    /// per-tick intensity is clamped to a low ceiling so a dense full-field
    /// shimmer can never read as optical flow — only sparse ambient drift
    /// remains. Per the project's Reduce Motion contract, the gradient/hue
    /// progress cue is what carries progression for RM users; the particle
    /// layer is decoration, not signal.
    ///
    /// `reduceMotionIntensityCeiling` (= 0.15) is high enough that the
    /// scene doesn't read as broken (a couple of particles drifting) and
    /// low enough that it can never approach the prior 0.85–0.90 ceilings
    /// that prompted the accessibility tuning.
    private static let reduceMotionIntensityCeiling: Double = 0.15

    /// Edge of the original fixed spawn box (`ParticleEmitters.make` ships
    /// 320×320). Kept as the density anchor: the 120/sec max birth rate was
    /// tuned against this area, so birth rate scales by the live box area
    /// relative to it to hold density constant as the box grows with the
    /// scene (wider tanks on iPad).
    private static let particleSpawnReferenceExtent: CGFloat = 320

    /// Ceiling on the spawn-area multiplier so a large landscape iPad can't
    /// drive an unbounded particle count — past this the density is allowed
    /// to thin rather than the count to explode.
    private static let particleMaxAreaFactor: CGFloat = 4

    private func applyParticles(
        _ config: ParticleConfig?,
        stepsFraction: Double,
        reduceMotion: Bool
    ) {
        guard let config else {
            particleEmitter?.removeFromParent()
            particleEmitter = nil
            lastParticleKind = nil
            return
        }
        if particleEmitter == nil || lastParticleKind != config.kind {
            particleEmitter?.removeFromParent()
            let emitter = ParticleEmitters.make(kind: config.kind)
            particleBaseSpeed = emitter.particleSpeed   // capture the per-kind base once.
            addChild(emitter)
            particleEmitter = emitter
            lastParticleKind = config.kind
        }
        // Fill the tank edge-to-edge: spawn the ambient field across the
        // whole scene rather than the fixed 320pt box `ParticleEmitters.make`
        // ships. The emitter sits at the centered origin (anchorPoint
        // 0.5/0.5), so a position range equal to the scene size covers
        // [-size/2, +size/2] on both axes. Recomputed each tick because the
        // scene resizes to its SpriteView bounds — much wider on iPad, where
        // the centred 320pt box only reached the middle third.
        particleEmitter?.particlePositionRange = CGVector(dx: size.width, dy: size.height)
        // Birth rate ramps from 0 to ~120/sec across the 0...1 intensity
        // range — visible enough to read "more bubbles at later segments"
        // without flooding the scene. Under Reduce Motion the intensity is
        // clamped so a dense full-field layer (especially the additive
        // biolum glow) can never read as optical flow.
        let rawIntensity = max(0, min(1, config.intensity))
        let intensity = reduceMotion
            ? min(rawIntensity, Self.reduceMotionIntensityCeiling)
            : rawIntensity
        // Scale birth rate by spawn-box area so particle DENSITY stays
        // constant as the box grows with the scene. Without this, widening
        // the box to the full (wide) iPad tank would spread the same 120/sec
        // thin and read as sparse. Anchored to the 320×320 box the 120/sec
        // was tuned against; capped so a large landscape iPad can't drive an
        // unbounded count.
        let referenceArea = Self.particleSpawnReferenceExtent * Self.particleSpawnReferenceExtent
        let areaFactor = min(
            Self.particleMaxAreaFactor,
            (size.width * size.height) / referenceArea
        )
        particleEmitter?.particleBirthRate = CGFloat(intensity * 120) * areaFactor
        // Speed multiplier scales the configured per-kind base speed. Always
        // computed from the captured `particleBaseSpeed`, never by reading
        // back the live value — reassigning `base * speed` each tick is
        // idempotent, whereas `current * speed` would compound every frame.
        particleEmitter?.particleSpeed = particleBaseSpeed * CGFloat(max(0.1, config.speed))
        // Parallax: a leftward current that strengthens with steps, so the
        // particle field flows past a stationary creature → reads as the
        // creature travelling rightward. v1 kinds (bubbles / pollen /
        // bioluminescence) carry no intrinsic xAcceleration, so driving it
        // directly is correct; a future kind with its own horizontal drift
        // would need this composed onto that base instead.
        // Reduce Motion suppresses the step-driven travel current entirely.
        let f = reduceMotion ? 0 : max(0, min(1, stepsFraction))
        particleEmitter?.xAcceleration = CGFloat(f) * Self.maxParallaxCurrent
    }

    /// Slides the far-plane container leftward as `stepsFraction` grows
    /// (journey displacement) plus a slow perpetual sine drift so the depth
    /// layer still breathes at a constant step count. Position is set
    /// absolutely each frame (no accumulation), so changing steps can never
    /// produce a speed spike. Under Reduce Motion the layer is parked fully
    /// static (no slide, no perpetual drift) — the journey-progress motion
    /// cue is suppressed, mirroring the pre-parallax accessibility behaviour.
    private func applyFarPlane(
        stepsFraction: Double,
        time: TimeInterval,
        reduceMotion: Bool
    ) {
        guard let farPlaneNode else { return }
        if reduceMotion {
            farPlaneNode.position = .zero
            return
        }
        let f = CGFloat(max(0, min(1, stepsFraction)))
        farPlaneNode.position = CGPoint(
            x: -f * Self.farPlaneTravel + CGFloat(sin(time * 0.12)) * 14,
            y: CGFloat(sin(time * 0.08)) * 6
        )
    }

    /// Updates the creature's texture (per species), discrete scale (per
    /// growth stage), and per-frame transform (from swim params).
    private func applyCreature(_ state: CreatureSimulationFeature.State, time t: TimeInterval) {
        guard let species = state.currentTank?.companionSpecies else {
            creatureNode.isHidden = true
            return
        }
        creatureNode.isHidden = false

        // Texture is keyed by species AND growth stage — a water-segment
        // crossing advances the stage and swaps to the new sprite. When the
        // reducer has a matching active stage transition the swap is
        // animated (3-beat glow + cross-fade); otherwise it's instant
        // (initial appearance, species change, or a stage change with no
        // matching transition — e.g. a removed water log re-deriving the
        // bar downward, or state restored mid-tank).
        let stage = species.growthStage(forWaterSegment: state.waterSegment)
        if lastSpeciesId != species.id || lastStageId != stage.id {
            let (texture, baseSize) = creatureTextureAndSize(species: species, stage: stage)
            let isInitialOrSpeciesChange = (lastStageId == nil || lastSpeciesId != species.id)
            let key = "stage.\(stage.id)"
            if !isInitialOrSpeciesChange,
               let transition = state.activeStageTransition,
               transition.stage.id == stage.id,
               lastStageTransitionRunKey != key {
                lastStageTransitionRunKey = key
                runStageTransition(texture: texture, baseSize: baseSize, theme: species.theme)
            } else {
                // Instant swap. Re-pin the sprite size — assigning
                // `.texture` makes the sprite re-adopt the new texture's
                // intrinsic dimensions (several hundred points for SF
                // Symbols, 1024² for real sprite PNGs); without the re-pin
                // the creature renders at full texture size regardless of
                // `setScale`. Reset alpha in case a prior transition was
                // interrupted mid-fade.
                creatureNode.texture = texture
                creatureIntrinsicSize = baseSize
                applyCreatureDisplaySize()
                creatureNode.alpha = 1
            }
            lastSpeciesId = species.id
            lastStageId = stage.id
        }

        // Reducer cleared the flag (after StageTransition.duration) — drop
        // the run key so the next advance to a new stage animates again.
        if state.activeStageTransition == nil {
            lastStageTransitionRunKey = nil
        }

        // Swim freeze while a stage transition OR a tap reaction plays:
        // the keyed `SKAction` fully owns the node's transform for its
        // short duration. Without this, the per-frame writes below
        // reassert the absolute swim position/rotation/scale every frame
        // and fight the action — a `moveBy` leap (etc.) only ever shows a
        // single frame's fragment of its motion, so larger amplitudes look
        // like they have no effect. The reducer clears the flag when the
        // timer fires and per-frame swim resumes.
        guard state.activeStageTransition == nil,
              state.activeReaction == nil
        else { return }

        #if DEBUG
        // Screenshot capture: pin the (already-mature, per the seed) creature to a resting hero
        // pose — centered, upright, resting scale — so a grabbed frame is deterministic instead
        // of a random point in the perpetual swim. Render-side only; no reducer surface.
        if poseForScreenshot {
            creatureNode.position = .zero
            creatureNode.zRotation = 0
            creatureNode.setScale(1.0)
            return
        }
        #endif

        // Creatures render at a constant size for the whole tank — they do
        // NOT grow with the water bar. Stage progression is conveyed only by
        // the per-stage sprite swap above (biological detail), never by a
        // size change. Fixed at terminal scale so the creature reads at full
        // size from day one. `pulse` below is per-frame motion oscillation
        // (jellyfish bell-pulse, etc.), not stage growth, so it still applies.
        let baseScale: CGFloat = 1.0

        // Per-frame swim math from the reducer's targets.
        let p = state.swimParams
        let phase = t * (2.0 * .pi / max(0.1, p.period))
        let dx = sin(phase) * p.amplitudeX
        let dy = cos(phase * 0.7) * p.amplitudeY
        let tilt = sin(phase) * p.rotationDeg
        let pulse = p.scalePulseAmplitude > 0
            ? CGFloat(sin(t * (2.0 * .pi / max(0.1, p.scalePulsePeriod))) * Double(p.scalePulseAmplitude))
            : 0

        // `creatureVerticalOffset` shifts the resting/swim center up so the
        // creature sits centered in the visible water band between the pills
        // and the progress bars, not at the full-bleed scene's center.
        creatureNode.position = CGPoint(x: p.baseX + dx, y: state.creatureVerticalOffset + dy)
        creatureNode.zRotation = CGFloat(tilt * .pi / 180)
        creatureNode.setScale(baseScale + pulse)
    }

    /// Schedules the matching `SKAction` once per non-nil edge of
    /// `state.activeReaction`. Keyed so the action doesn't restart per
    /// frame; cleared once the reducer dispatches `.reactionFinished`.
    private func applyReaction(_ reaction: Reaction?) {
        guard let reaction else {
            // Reducer cleared the flag — drop the run key so the next tap
            // can schedule a fresh action, and remove any leftover keyed
            // action so a pathologically-late finish can't keep fighting
            // the swim that resumes this frame (clean handoff back to
            // per-frame motion). Normally the net-zero action has already
            // completed during the duration margin, making this a no-op.
            creatureNode.removeAction(forKey: "reaction")
            lastReactionRunKey = nil
            return
        }
        let key = "reaction.\(reaction.rawValue)"
        // Only schedule when the key changes — prevents per-tick restarts
        // while the reaction is still in flight.
        if lastReactionRunKey == key { return }
        lastReactionRunKey = key

        creatureNode.removeAction(forKey: "reaction")
        let action: SKAction
        switch reaction {
        case .leap:
            // Modest vertical breach in a 0.6s window (up quick, ease
            // back). Renders at full amplitude now that reactions freeze
            // swim, so 40pt reads cleanly without clipping the card.
            action = .sequence([
                .moveBy(x: 0, y: 40, duration: 0.18),
                .moveBy(x: 0, y: -40, duration: 0.42),
            ])
        case .dart:
            action = .sequence([
                .moveBy(x: 80, y: 0, duration: 0.12),
                .moveBy(x: -80, y: 0, duration: 0.28),
            ])
        case .flip:
            // 360° in-place barrel roll + a small hop — a somersault.
            // Universal (every creature). The spin is centered on the node
            // anchor so it doesn't translate; the ±22pt hop is the only
            // displacement. (Corner sweep can clip the card for larger
            // sprites near an edge — accepted tradeoff.)
            action = .group([
                .rotate(byAngle: 2 * .pi, duration: 0.5),
                .sequence([
                    .moveBy(x: 0, y: 22, duration: 0.2),
                    .moveBy(x: 0, y: -22, duration: 0.3),
                ]),
            ])
        case .wiggle:
            // Rapid damped left-right rotation shimmy (net zero).
            action = .sequence([
                .rotate(byAngle: 0.22, duration: 0.07),
                .rotate(byAngle: -0.44, duration: 0.12),
                .rotate(byAngle: 0.44, duration: 0.12),
                .rotate(byAngle: -0.22, duration: 0.07),
            ])
        case .boop:
            // Anisotropic squash then rebound to the resting size.
            action = .sequence([
                .scaleX(by: 1.18, y: 0.84, duration: 0.10),
                .scaleX(by: 1.0 / 1.18, y: 1.0 / 0.84, duration: 0.30),
            ])
        case .startleRecoil:
            // Dash away from the touch, a beat, then drift back.
            action = .sequence([
                .moveBy(x: -70, y: 16, duration: 0.10),
                .wait(forDuration: 0.06),
                .moveBy(x: 70, y: -16, duration: 0.50),
            ])
        case .curiousTilt:
            // Tilt over, hold a curious beat, then right itself.
            action = .sequence([
                .rotate(byAngle: -0.32, duration: 0.18),
                .wait(forDuration: 0.50),
                .rotate(byAngle: 0.32, duration: 0.22),
            ])
        case .bob:
            // Two gentle up-down bobs with a slight tilt (net zero).
            action = .repeat(
                .sequence([
                    .group([
                        .moveBy(x: 0, y: 12, duration: 0.22),
                        .rotate(byAngle: 0.05, duration: 0.22),
                    ]),
                    .group([
                        .moveBy(x: 0, y: -12, duration: 0.22),
                        .rotate(byAngle: -0.05, duration: 0.22),
                    ]),
                ]),
                count: 2
            )
        case .loop:
            // A small circular loop returning to the start. The path is a
            // circle whose start/end point is the node's position (so
            // `asOffset` doesn't jump): centered at (0, r), swept a full
            // 2π from the bottom point.
            let r: CGFloat = 30
            let loopPath = CGMutablePath()
            loopPath.addArc(
                center: CGPoint(x: 0, y: r),
                radius: r,
                startAngle: -.pi / 2,
                endAngle: 1.5 * .pi,
                clockwise: false
            )
            action = .follow(
                loopPath,
                asOffset: true,
                orientToPath: false,
                duration: 0.6
            )
        case .fart:
            // One-shot bubble puff from the creature's rear/underside,
            // added imperatively as a scene child (like the stage-
            // transition burst — not a creature action). `applyReaction`
            // is gated once per non-nil edge, so this spawns exactly once
            // per double-tap.
            let facing: CGFloat = 1   // creature faces +x by convention
            let burst = makeFartBurst()
            // Origin pushed well behind the creature (its left side, since
            // it faces +x) so the puff clears the body and reads as a
            // distinct trail rather than bubbles rising through the sprite.
            burst.position = CGPoint(
                x: creatureNode.position.x - facing * creatureNode.size.width * 0.60,
                y: creatureNode.position.y - creatureNode.size.height * 0.15
            )
            burst.zPosition = creatureNode.zPosition - 1
            addChild(burst)
            let life = Double(burst.particleLifetime + burst.particleLifetimeRange) + 0.3
            burst.run(.sequence([.wait(forDuration: life), .removeFromParent()]))
            // No SFX here: the fart cue plays from the Tank reducer's
            // `simulation.activeReaction` onChange hook via SoundEffectService,
            // keeping the scene free of audio / AppDependencies.
            // Small forward recoil as the gas expels rearward; position-
            // only (like leap/dart) so it composes with the per-frame swim
            // reassignment the same proven way.
            action = .sequence([
                .moveBy(x: facing * 16, y: 0, duration: 0.10),
                .moveBy(x: -facing * 16, y: 0, duration: 0.60),
            ])
        }
        creatureNode.run(action, withKey: "reaction")
    }

    /// The per-stage transformation: a theme-tinted glow ring + one-shot
    /// bubble burst around the creature, the old sprite fading behind the
    /// glow, then the next stage's sprite cross-fading in at the **same
    /// resting size** (a ~1.1x scale-pop is a pure flourish that returns to
    /// scale 1.0 — never a per-stage size change). Scheduled once per
    /// advance (keyed `"stageTransition"` on the creature, and gated by
    /// `lastStageTransitionRunKey` per non-nil edge); the whole sequence
    /// fits inside `StageTransition.duration`, after which the reducer
    /// clears the flag and per-frame swim resumes.
    private func runStageTransition(texture: SKTexture, baseSize: CGSize, theme: SpeciesTheme) {
        let center = creatureNode.position
        let tint = Self.transitionTint(for: theme)
        // Scale the incoming stage sprite to the current tank size (the same
        // factor the resting creature uses) so the glow ring frames it at its
        // true on-screen size on a larger iPad tank.
        let scale = Self.creatureSceneScale(for: size)
        let displaySize = CGSize(width: baseSize.width * scale, height: baseSize.height * scale)
        let radius = max(displaySize.width, displaySize.height) * 0.55

        // Beat 1 — soft glow ring (expands + fades) behind the creature.
        let glow = SKShapeNode(circleOfRadius: radius)
        glow.position = center
        glow.zPosition = creatureNode.zPosition - 1
        glow.strokeColor = tint
        glow.lineWidth = 5
        glow.glowWidth = 14
        glow.fillColor = .clear
        glow.blendMode = .add
        glow.alpha = 0
        addChild(glow)
        glow.run(.sequence([
            .group([
                .sequence([
                    .fadeAlpha(to: 0.9, duration: 0.20),
                    .fadeOut(withDuration: 1.05),
                ]),
                .scale(to: 2.4, duration: 1.25),
            ]),
            .removeFromParent(),
        ]))

        // Beat 1 (cont.) — one-shot bubble burst rising past the creature.
        let burst = makeBubbleBurst()
        burst.position = center
        burst.zPosition = creatureNode.zPosition - 1
        addChild(burst)
        let burstLife = Double(burst.particleLifetime + burst.particleLifetimeRange) + 0.3
        burst.run(.sequence([.wait(forDuration: burstLife), .removeFromParent()]))

        // Beats 2→3 — old sprite fades behind the glow; at the trough the
        // texture swaps to the next stage, which then fades back in with a
        // brief scale-pop that settles to the constant resting scale.
        creatureNode.removeAction(forKey: "stageTransition")
        let swap = SKAction.run { [weak self] in
            guard let self else { return }
            self.creatureNode.texture = texture
            self.creatureIntrinsicSize = baseSize
            self.applyCreatureDisplaySize()
        }
        creatureNode.run(.sequence([
            .fadeAlpha(to: 0.15, duration: 0.40),
            swap,
            .group([
                .fadeAlpha(to: 1.0, duration: 0.50),
                .sequence([
                    .scale(to: 1.10, duration: 0.22),
                    .scale(to: 1.00, duration: 0.34),
                ]),
            ]),
        ]), withKey: "stageTransition")
    }

    /// One-shot bubble emitter for the stage-transition burst — reuses the
    /// shared `.bubbles` configuration but tightens the spawn area around
    /// the creature and emits a finite count fast (rather than the
    /// continuous ambient stream the journey layer uses).
    private func makeBubbleBurst() -> SKEmitterNode {
        let e = ParticleEmitters.make(kind: .bubbles)
        e.particlePositionRange = CGVector(dx: 70, dy: 70)
        e.numParticlesToEmit = 28
        e.particleBirthRate = 240
        return e
    }

    /// One-shot bubble plume for the double-tap "fart" from the creature's
    /// rear. All overrides are scoped here only — the journey ambient
    /// stream and the stage-transition burst keep the shared
    /// `configureBubbles` defaults. Bubbles are deliberately **big and
    /// chunky** with a wide size range for comedic variety. The 16
    /// particles release over ~0.5s from a wide spawn box (not an
    /// instantaneous pop) and fan out as they rise, so the plume disperses
    /// instead of clumping into one blob. It's biased up-and-to-the-left
    /// (emission angle past vertical + a leftward drift) so it trails away
    /// from the creature's rear into open water — clearly visible and
    /// expressive.
    private func makeFartBurst() -> SKEmitterNode {
        let e = ParticleEmitters.make(kind: .bubbles)
        // Wide spawn box + low birth rate so the 16 particles emit over
        // ~0.5s and scatter along the rise rather than overlapping into a
        // single clump (numParticlesToEmit / particleBirthRate ≈ 0.5s).
        e.particlePositionRange = CGVector(dx: 56, dy: 46)
        e.numParticlesToEmit = 16
        e.particleBirthRate = 30
        e.particleScale = 2.2        // ~4.4x the default 0.5 bubble.
        e.particleScaleRange = 0.9   // big → very big.
        // Faster + a wider emission cone than the shared bubble defaults
        // so the plume spreads out instead of travelling as one mass.
        e.particleSpeed = 46
        e.particleSpeedRange = 26
        e.emissionAngleRange = .pi / 4
        // Bias up-and-left: π/2 is straight up, π is straight left;
        // ~2.25 rad (~129°) leans the puff leftward while still rising,
        // and the negative xAcceleration keeps it drifting left over the
        // particle lifetime (yAcceleration from configureBubbles still
        // floats them up).
        e.emissionAngle = 2.25
        e.xAcceleration = -22
        return e
    }

    /// Theme-tinted glow color for the transition ring: soft cyan
    /// (Freshwater), warm gold (Tropical Reef), cool indigo (Deep Sea).
    /// Inline `UIColor` literals match the scene/particle layer's existing
    /// convention (see `ParticleEmitters`) — the cartoon scene tints are
    /// mode-invariant and live outside the asset-catalog chrome layer.
    private static func transitionTint(for theme: SpeciesTheme) -> UIColor {
        switch theme {
        case .freshwater:   return UIColor(red: 0.45, green: 0.85, blue: 0.95, alpha: 1)
        case .tropicalReef: return UIColor(red: 1.00, green: 0.82, blue: 0.35, alpha: 1)
        case .deepSea:      return UIColor(red: 0.58, green: 0.56, blue: 0.96, alpha: 1)
        }
    }

    // MARK: - Touch dispatch

    /// True when a recognizer's touch landed on the creature. Generous hit
    /// area — the placeholder sprite is small relative to a fingertip, so
    /// the creature's bounding box is expanded ~1.5x. Shared by the single-
    /// tap / double-tap / long-press handlers (recognizer locations are in
    /// view space; convert to scene space first).
    private func touchHitsCreature(_ gr: UIGestureRecognizer) -> Bool {
        guard let view else { return false }
        let sceneLocation = convertPoint(fromView: gr.location(in: view))
        let frame = creatureNode.frame.insetBy(
            dx: -creatureNode.frame.width * 0.25,
            dy: -creatureNode.frame.height * 0.25
        )
        return frame.contains(sceneLocation)
    }

    @objc private func handleSingleTap(_ gr: UITapGestureRecognizer) {
        guard gr.state == .ended, touchHitsCreature(gr) else { return }
        store?.send(.creatureTapped)
    }

    @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
        guard gr.state == .ended, touchHitsCreature(gr) else { return }
        store?.send(.creatureDoubleTapped)
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        guard gr.state == .began else { return }
        #if DEBUG
        // UI tests can't reliably land a press on the drifting creature node, so this flag lets a
        // long-press anywhere on the scene stand in for hitting the creature.
        if UITestLaunchArgument.creatureLongPressAnywhere.isEnabled {
            store?.send(.creatureLongPressed)
            return
        }
        #endif
        guard touchHitsCreature(gr) else { return }
        store?.send(.creatureLongPressed)
    }

    // MARK: - Helpers

    /// Renders a tinted SF Symbol into an SKTexture for the creature node.
    /// Real per-species sprite atlases swap into this same code path
    /// without changing the surrounding logic — `CreatureSpriteAtlas`
    /// (`species.uiImage(.stage(_:))`) resolves the real sprite, with the
    /// SF-Symbol fallback retained as defensive default.
    ///
    /// Uses `UIColor.label` so the silhouette adapts to light/dark mode
    /// (near-black on light, near-white on dark) — pure white was
    /// invisible against the lighter top half of the gradient backdrop.
    /// The trait collection is captured at texture creation; a runtime
    /// light/dark mode flip won't recolor the texture until the species
    /// changes (recreates the texture). Acceptable for v1 — real per-
    /// species sprite atlases will be mode-invariant pixel art anyway.
    /// Real per-species/stage sprite from `SharedUI`'s asset catalog when
    /// available, else the tinted SF Symbol placeholder. Returns the
    /// texture plus its base sprite size: real sprites preserve their own
    /// aspect ratio within `creatureSpriteMaxDimension`; the SF-Symbol
    /// fallback keeps the legacy fixed `creatureSpriteSize`.
    private func creatureTextureAndSize(species: Species, stage: GrowthStage) -> (SKTexture, CGSize) {
        if let sprite = CreatureSpriteAtlas.spriteImage(for: species, stage: stage) {
            let texture = SKTexture(image: sprite)
            texture.filteringMode = .linear
            let s = sprite.size
            let aspect = s.width / max(1, s.height)
            let maxDim = Self.creatureSpriteMaxDimension
            let size = aspect >= 1
                ? CGSize(width: maxDim, height: maxDim / aspect)
                : CGSize(width: maxDim * aspect, height: maxDim)
            return (texture, size)
        }
        return (
            makeSymbolTexture(name: species.symbolPlaceholder, size: Self.creatureTextureRenderSize),
            Self.creatureSpriteSize
        )
    }

    private func makeSymbolTexture(name: String, size: CGFloat) -> SKTexture {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .regular)
        let image = (UIImage(systemName: name, withConfiguration: config)
            ?? UIImage(systemName: "fish.fill", withConfiguration: config))!
            .withTintColor(.label, renderingMode: .alwaysOriginal)
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }
}

#endif
