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

    private var lastSpeciesId: String?
    private var lastStageId: String?
    /// Tracked alongside the species and stage because a colour morph is part
    /// of the creature's identity for texture purposes. Without it, starting a
    /// morph tank right after a canonical one of the same species leaves
    /// `spriteChanged` false at the shared opening stage and the scene keeps
    /// the previous texture - the same dedupe hazard `CreatureSpriteKey` has on
    /// the widget and watch side.
    private var lastVariantId: String?

    /// The permanent electric crackle around the species that carries one, or
    /// nil for every other creature. A scene child rather than a child of the
    /// creature, so it never inherits the swim's rotation or scale-pulse;
    /// `applyElectricAura` re-pins it to the creature's position each frame.
    private var electricAuraNode: SKEmitterNode?

    /// What the live aura was built for. Rebuilt on a change to either half —
    /// a different species (usually to nothing at all) or a Reduce Motion
    /// toggle, which swaps the whole emitter for its calm variant.
    private struct ElectricAuraKey: Equatable {
        var speciesID: String
        var reduceMotion: Bool
    }

    /// Key of the live aura, or nil when there is none.
    private var electricAuraKey: ElectricAuraKey?

    /// Previous frame's timestamp, so each tick advances the motion clocks by a
    /// measured delta instead of reading an absolute time. Nil until the first
    /// tick (which therefore advances nothing).
    private var lastUpdateTime: TimeInterval?

    /// Free-running scene time, used by ambient motion that is never suspended
    /// (the far-plane drift). Accumulated from clamped frame deltas rather than
    /// measured against the first tick's timestamp, so a long stall or a
    /// background → foreground gap cannot jump it.
    private var sceneClock: TimeInterval = 0

    /// Time the creature has actually spent *swimming*. Deliberately NOT the
    /// same as `sceneClock`: it stops advancing whenever an `SKAction` owns the
    /// creature's transform (a stage transition or a tap reaction).
    ///
    /// This is what keeps the swim continuous across a freeze. The swim pose is
    /// a pure function of this clock, so if it kept running while the node sat
    /// still, the pose would drift away from the motionless creature and the
    /// first unfrozen frame would teleport it to catch up - a stage transition
    /// advances a squid's phase by more than two radians, which is most of its
    /// full sway amplitude in a single frame. Holding the clock means the
    /// creature resumes from exactly the pose it paused in.
    private var swimClock: TimeInterval = 0

    /// Whether an `SKAction` owned the creature on the previous tick, so the
    /// freeze → swim handoff can be detected on its trailing edge.
    private var wasSwimFrozen = false

    /// The inputs the swim pose is derived from, besides the clock. Compared
    /// frame to frame so a change in them is treated as an edge, exactly like
    /// an animation handing control back: both move the pose out from under a
    /// creature that has not moved.
    private struct SwimInputs: Equatable {
        var params: SwimParams
        var verticalOffset: CGFloat
    }

    /// Previous frame's swim inputs, or nil before the first pose is applied.
    private var lastSwimInputs: SwimInputs?

    /// Difference between where the creature actually *is* and where the swim
    /// pose says it should be, still being absorbed. Non-zero only after
    /// something moved the creature out from under the swim math, and decays to
    /// nothing over `swimResidualTimeConstant`.
    ///
    /// Holding the swim clock (above) makes the common case exact, so this is
    /// the safety net for the discontinuities a held clock cannot cancel: an
    /// action cut short before it returned to rest, the scale-pop landing on
    /// 1.0 while the bell-pulse expects a pulsed scale, the swim profile
    /// switching from calm to celebration (which changes the sway amplitude
    /// underneath a fixed phase), and the water-band offset settling as the
    /// active screen's geometry resolves. Measuring the gap against the node
    /// rather than enumerating those causes means a future one is absorbed too.
    ///
    /// It covers three channels only - position, rotation and node scale. It is
    /// blind to `creatureNode.size`, which `applyCreatureDisplaySize` writes
    /// directly on a scene resize and on every sprite swap, and rendered extent
    /// is size times scale. A stage whose sprite has a different aspect ratio
    /// therefore changes apparent proportions in one frame no matter what this
    /// absorbs. That is deliberate rather than overlooked: the swap is hidden
    /// under the transition's alpha trough, and smoothing it would mean
    /// interpolating between two sprites' natural proportions, which is a
    /// different problem from keeping motion continuous.
    private var swimResidual = SwimPose(position: .zero, rotation: 0, scale: 0)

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
        let delta = Self.frameDelta(from: lastUpdateTime, to: currentTime)
        lastUpdateTime = currentTime
        sceneClock += delta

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

        // A keyed `SKAction` owns the creature's transform for the length of a
        // stage transition or a tap reaction. The swim clock holds still for
        // exactly that window so the pose the creature resumes into is the one
        // it paused in.
        let swimFrozen = state.activeStageTransition != nil || state.activeReaction != nil
        swimClock = Self.advanced(swimClock, by: delta, frozen: swimFrozen)

        applyFarPlane(
            stepsFraction: state.stepsFraction,
            time: sceneClock,
            reduceMotion: state.reduceMotion
        )
        applyCreature(state, frozen: swimFrozen, delta: delta)
        // After `applyCreature`, so the aura pins to this frame's creature
        // position rather than last frame's — and outside it, so it keeps
        // tracking through a stage transition or a tap reaction, where the
        // creature is being moved by an `SKAction` and the swim math is frozen.
        applyElectricAura(
            species: state.currentTank?.companionSpecies,
            reduceMotion: state.reduceMotion
        )
        applyReaction(state.activeReaction, vent: currentFartVent(state))
        wasSwimFrozen = swimFrozen

        // The gradient backdrop and the journey's ambient particle field are
        // rendered by `TankBackgroundView`, composited behind this creature scene
        // by the Tank feature. This scene renders only the far-plane depth layer,
        // the central creature, the one-shot stage-transition / fart bursts, and
        // the electric aura of the one species that carries one.
    }

    // MARK: - Apply helpers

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
    ///
    /// `frozen` says an `SKAction` currently owns the transform, so the swim
    /// math must not write it; `delta` is this frame's elapsed time, used to
    /// decay any residual left over from the last handoff.
    private func applyCreature(
        _ state: CreatureSimulationFeature.State,
        frozen: Bool,
        delta: TimeInterval
    ) {
        guard let species = state.currentTank?.companionSpecies else {
            creatureNode.isHidden = true
            return
        }
        creatureNode.isHidden = false
        let variantID = state.currentTank?.variantID

        // Texture is keyed by species AND growth stage - a water-segment
        // crossing advances the stage and swaps to the new sprite. When the
        // reducer has a matching active stage transition the swap is animated
        // (3-beat glow + cross-fade); otherwise it is instant.
        let stage = species.growthStage(forWaterSegment: state.stageIndex)
        // Guarded on `lastStageId` rather than compared against a double
        // optional: before the first render both `lastSpeciesId` and
        // `lastStageId` are nil, so the initial appearance is already covered
        // by the two checks below and this only has to answer for later frames.
        let variantChanged = (lastStageId != nil && lastVariantId != variantID)
        let spriteChanged = (lastSpeciesId != species.id || lastStageId != stage.id || variantChanged)
        let isInitialOrSpeciesChange = (lastStageId == nil || lastSpeciesId != species.id || variantChanged)
        let key = Self.stageTransitionRunKey(for: stage.id)

        // The animated branch is deliberately NOT nested under `spriteChanged`.
        // A completion bloom sets a transition for the stage the creature is
        // ALREADY at - that is its whole purpose, covering the completion where
        // the steps bar lands second (no fresh stage advance fires), the launch
        // reconcile onto a finished tank, and every re-appearance of the
        // completed screen. Gating the dispatch on a sprite change made the
        // flourish unreachable on all three: the reducer set the flag, held it
        // for its full duration and cleared it again, with nothing on screen.
        // The run key is what keeps this to once per advance, so it is safe to
        // evaluate every frame.
        if Self.shouldRunStageTransition(
            isInitialOrSpeciesChange: isInitialOrSpeciesChange,
            transitionStageID: state.activeStageTransition?.stage.id,
            currentStageID: stage.id,
            lastRunKey: lastStageTransitionRunKey
        ) {
            lastStageTransitionRunKey = key
            let (texture, baseSize) = creatureTextureAndSize(
                species: species,
                stage: stage,
                variantID: variantID
            )
            runStageTransition(texture: texture, baseSize: baseSize, theme: species.theme)
        } else if spriteChanged {
            // Instant swap - the initial appearance, a species change, or a
            // stage change with no matching transition (a removed water log
            // re-deriving the bar downward, or state restored mid-tank).
            //
            // Re-pin the sprite size: assigning `.texture` makes the sprite
            // re-adopt the new texture's intrinsic dimensions (several hundred
            // points for SF Symbols, 1024² for real sprite PNGs); without the
            // re-pin the creature renders at full texture size regardless of
            // `setScale`. Reset alpha in case a prior transition was interrupted
            // mid-fade.
            let (texture, baseSize) = creatureTextureAndSize(
                species: species,
                stage: stage,
                variantID: variantID
            )
            creatureNode.texture = texture
            creatureIntrinsicSize = baseSize
            applyCreatureDisplaySize()
            creatureNode.alpha = 1
        }
        lastSpeciesId = species.id
        lastStageId = stage.id
        lastVariantId = variantID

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
        //
        // The caller holds `swimClock` still for the same window, so the pose
        // below is the one the creature paused in rather than one that kept
        // advancing without it.
        guard !frozen else { return }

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
        // size change. The pose's `scale` is per-frame motion oscillation
        // (jellyfish bell-pulse, etc.), not stage growth, so it still applies.
        let pose = Self.swimPose(
            params: state.swimParams,
            time: swimClock,
            verticalOffset: state.creatureVerticalOffset
        )

        // Measure how far the creature actually is from the swim pose and carry
        // that gap forward, so the handoff starts from where the creature is
        // rather than teleporting onto the pose. Held-clock cases measure
        // ~zero; the rest glide in over the following few frames.
        //
        // Strictly edge-triggered. Re-measuring every frame would fold the
        // pose's own motion into the residual and cancel it out, leaving the
        // creature parked. There are two edges: an `SKAction` handing control
        // back, and the pose's own inputs changing underneath a fixed phase  - 
        // the calm → celebration profile swap at completion (which widens the
        // sway) and the water-band offset being re-centered.
        let inputs = SwimInputs(
            params: state.swimParams,
            verticalOffset: state.creatureVerticalOffset
        )
        // Nil on the very first pose, where there is no previous position to be
        // continuous with - the creature simply starts on its path.
        let inputsChanged = lastSwimInputs.map { $0 != inputs } ?? false
        lastSwimInputs = inputs

        if wasSwimFrozen || inputsChanged {
            swimResidual = SwimPose(
                position: CGPoint(
                    x: creatureNode.position.x - pose.position.x,
                    y: creatureNode.position.y - pose.position.y
                ),
                // Normalized, and that is load-bearing: `flip` rotates by a
                // full turn and SpriteKit leaves `zRotation` at start + 2pi
                // rather than wrapping it. Taken raw, the residual would be a
                // full rotation and the creature would unwind a slow backward
                // spin - a worse artifact than the snap this replaces.
                rotation: Self.shortestAngle(creatureNode.zRotation - pose.rotation),
                scale: creatureNode.xScale - pose.scale
            )
        }
        swimResidual = Self.decayed(swimResidual, over: delta)

        // `creatureVerticalOffset` (inside `pose`) shifts the resting/swim
        // center up so the creature sits centered in the visible water band
        // between the pills and the progress bars, not at the full-bleed
        // scene's center.
        creatureNode.position = CGPoint(
            x: pose.position.x + swimResidual.position.x,
            y: pose.position.y + swimResidual.position.y
        )
        creatureNode.zRotation = pose.rotation + swimResidual.rotation
        creatureNode.setScale(pose.scale + swimResidual.scale)
    }

    // MARK: - Electric aura

    /// Species id of the electric eel, matched against the bundled catalog.
    /// Frozen once a species ships — it is the sprite-asset prefix and an
    /// analytics value as well — so matching on it here is safe.
    private static let electricEelSpeciesID = "electric-eel"

    /// Whether this creature is wrapped in a permanent electric crackle.
    ///
    /// Keyed off the species and nothing else, which is the whole point: the
    /// eel discharges wherever it is raised, so the aura is deliberately blind
    /// to the journey, the growth stage and the progress bars. Nothing about a
    /// tank turns it on or off.
    ///
    /// It is a species *trait* rendered here rather than a field on `Species`
    /// for the same reason `MotionArchetype` is derived rather than stored — an
    /// emitter is rendering, and `Models` sits at the bottom of the DAG holding
    /// domain data.
    static func emitsElectricAura(species: Species) -> Bool {
        species.id == electricEelSpeciesID
    }

    /// How far past the creature's rendered sprite the spark field reaches, as a
    /// fraction of the sprite's **width** — added to all four sides, so the
    /// discharge surrounds the animal by the same distance whichever way you
    /// look from it. That is what a field around a body is; the box it produces
    /// comes out wider than tall only because the animal is.
    ///
    /// **One reach, keyed to one axis, is the whole point.** This was a pair of
    /// per-axis multipliers first, and a fraction of each axis necessarily buys
    /// less room on the shorter one — so the same factor that cleared the eel's
    /// flanks generously left the field clipped close above and below it. Keying
    /// both to the width removes that asymmetry by construction rather than by
    /// keeping two numbers in agreement by hand, and it still scales with the
    /// tank, since the sprite does.
    ///
    /// It began under the sprite's own size, which put the entire field *inside*
    /// the silhouette and read as sparks stuck to the artwork rather than as a
    /// charge in the water around it.
    ///
    /// **This moves with `makeElectricSpark`'s birth rate and neither should be
    /// changed alone.** The rate is particles per second, so what is read on
    /// screen is that rate over the area this defines; reaching further without
    /// raising the rate spreads the same sparks thinner and looks like the
    /// effect weakening rather than growing.
    private static let electricAuraReach: CGFloat = 0.4

    /// Mounts, re-pins, or tears down the creature's electric crackle.
    ///
    /// Runs every frame and does almost nothing on most of them: the emitter is
    /// rebuilt only when the species or the Reduce Motion setting actually
    /// changes, and the rest of the call re-pins it to the creature.
    ///
    /// The field is sized from `creatureNode.size` rather than from its rendered
    /// extent, i.e. deliberately ignoring `setScale` — that carries the swim's
    /// per-frame scale oscillation, and a field that breathed with it would read
    /// as the charge pulsing rather than as a creature moving. `size` still
    /// tracks the tank-size scale, so the aura grows with the creature on an
    /// iPad the same way the transition's glow ring does.
    private func applyElectricAura(species: Species?, reduceMotion: Bool) {
        #if DEBUG
        // Screenshot capture pins the creature to a deterministic resting pose;
        // a field of randomly placed sparks is exactly what that flag exists to
        // keep out of a captured frame.
        if poseForScreenshot {
            removeElectricAura()
            return
        }
        #endif

        guard let species, Self.emitsElectricAura(species: species) else {
            removeElectricAura()
            return
        }

        let key = ElectricAuraKey(speciesID: species.id, reduceMotion: reduceMotion)
        if electricAuraKey != key {
            removeElectricAura()
            let aura = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
            // The mechanism: `targetNode` hands each spark to scene space at the
            // moment of birth, so it stays where it was shed while the emitter
            // travels on with the creature. Without it the whole live field is
            // dragged along and the crackle looks painted onto the sprite.
            aura.targetNode = self
            // In front of the creature, and additive, so a spark brightens the
            // body it crosses rather than occluding it — an arc runs over the
            // animal, not behind it. (The stage-transition glow and the bubble
            // bursts sit behind for the opposite reason: they frame the
            // creature, and the creature is the subject of that moment.)
            aura.zPosition = creatureNode.zPosition + 1
            addChild(aura)
            electricAuraNode = aura
            electricAuraKey = key
        }

        guard let aura = electricAuraNode else { return }
        aura.position = creatureNode.position
        // The sprite, grown by the same reach on every side.
        let reach = creatureNode.size.width * Self.electricAuraReach
        aura.particlePositionRange = CGVector(
            dx: creatureNode.size.width + reach * 2,
            dy: creatureNode.size.height + reach * 2
        )
    }

    /// Detaches the aura, if there is one. Sparks already shed live in the scene
    /// rather than on the emitter (that is what `targetNode` bought), so they
    /// finish their own short lives instead of vanishing mid-arc.
    private func removeElectricAura() {
        electricAuraNode?.removeFromParent()
        electricAuraNode = nil
        electricAuraKey = nil
    }

    // MARK: - Fart vent

    /// Which way the double-tap plume leaves the creature.
    ///
    /// Gas comes out of the back end, so the plume's direction is a fact about
    /// **how the sprite is drawn** rather than about the animal. A fish drawn
    /// side-on has its rear at one flank; a crab drawn from above has it at the
    /// top or the bottom edge of the frame depending on which way it faces, and
    /// a paralarva drawn head-on has it straight up. Getting it wrong is
    /// conspicuous — the bubbles come out of the creature's face.
    enum FartVent: Equatable, Sendable {
        /// Behind a side-on creature. Every fish and long-bodied swimmer in the
        /// catalog is drawn facing +x, so the plume leaves to the left and
        /// rises. The default, and what all but a handful of sprites use.
        case rear
        /// Out of the **top** of the frame — a creature drawn facing the viewer
        /// or down-screen, so its back end is the top edge.
        case above
        /// Out of the **bottom** of the frame — a plan view with the animal
        /// facing up-screen instead.
        case below
    }

    /// The sprites whose rear is not where the side-on default assumes.
    ///
    /// Keyed by the **sprite's own asset name** (`<species>-<stage>`, built by
    /// `assetName(.stage(_:))` rather than restated here so the two can't
    /// drift), because that is exactly the granularity the decision has: a vent
    /// is a property of one drawing. A stage sprite is drawn independently and
    /// nothing forces two of them to share a heading — the freshwater crab
    /// faces the viewer once it is grown but its hatchling is a plan view facing
    /// up-screen, and the octopus is head-on as a paralarva and side-on
    /// thereafter. Neither could be expressed by a species-level switch.
    ///
    /// A *stage*-level one would be worse than useless: `hatchling`, `juvenile`
    /// and `adult` are shared vocabulary across the catalog (the medaka and the
    /// pond turtle carry all three), so matching a bare stage id would turn a
    /// dozen side-on fish sideways.
    ///
    /// Everything absent is `.rear`, which is the right default for a table of
    /// exceptions: a new sprite gets the catalog's side-on reading and an
    /// obvious thing to fix if it was drawn some other way, never a silent
    /// guess extrapolated from the stages either side of it.
    private static let fartVentOverrides: [String: FartVent] = [
        // Head-on, carapace filling the frame with the eyes and claws along the
        // bottom edge, so the rear is the top of the frame.
        "freshwater-crab-juvenile": .above,
        "freshwater-crab-adult": .above,
        // The one crab sprite drawn the other way round — a plan view facing
        // up-screen, so its rear is the bottom edge.
        "freshwater-crab-hatchling": .below,
        // Head-on with the mantle standing above the eyes, so the plume leaves
        // past the mantle tip. Only this stage: the juvenile and the adult are
        // drawn three-quarter with the mantle up and to the left, which is where
        // the side-on default already points.
        "octopus-paralarva": .above,
    ]

    /// Where this creature's plume vents, for the sprite the tank is currently
    /// drawing.
    ///
    /// Like `emitsElectricAura`, this is a property of the *artwork* and so
    /// lives here rather than on `Species` — `Models` sits at the bottom of the
    /// DAG holding domain data, and which way a PNG faces is rendering.
    static func fartVent(species: Species, stage: GrowthStage) -> FartVent {
        // Canonical asset name on purpose - no variant. This is a dictionary
        // key rather than a render, and vent position is anatomy: a colour
        // morph shares its species' body exactly, so it shares the vent. Passing
        // the variant here would miss every entry in the override table and
        // silently drop the correction for a morph creature.
        fartVentOverrides[species.assetName(.stage(stage))] ?? .rear
    }

    // MARK: - Swim pose

    /// The creature's transform at a point in the swim cycle. Split out of
    /// `applyCreature` as a value so the same pose can be compared against the
    /// node's actual transform when an animation hands control back.
    ///
    /// Also used to carry the component-wise *difference* between two poses
    /// (`swimResidual`). In that role every field is a delta rather than an
    /// absolute, so a zero value means "no difference" rather than "at the
    /// origin, scaled to nothing".
    struct SwimPose: Equatable {
        var position: CGPoint
        /// Radians, matching `SKNode.zRotation`.
        var rotation: CGFloat
        /// Node scale - absolute in a pose (1 is resting size), a delta in a
        /// residual (0 is no difference).
        var scale: CGFloat
    }

    /// The swim pose at `time` for a set of parameters - the whole of the
    /// creature's idle motion, as a pure function.
    ///
    /// Pure and `static` on purpose: it is the one part of the per-frame motion
    /// that can be reasoned about (and unit-tested) without a live SpriteKit
    /// scene, and expressing it as a function of an explicit clock is what lets
    /// the caller hold that clock still through an animation.
    static func swimPose(
        params p: SwimParams,
        time t: TimeInterval,
        verticalOffset: CGFloat
    ) -> SwimPose {
        let phase = t * (2.0 * .pi / max(0.1, p.period))
        let dx = sin(phase) * p.amplitudeX
        let dy = cos(phase * 0.7) * p.amplitudeY
        let tilt = sin(phase) * p.rotationDeg
        let pulse = p.scalePulseAmplitude > 0
            ? CGFloat(sin(t * (2.0 * .pi / max(0.1, p.scalePulsePeriod))) * Double(p.scalePulseAmplitude))
            : 0
        return SwimPose(
            position: CGPoint(x: p.baseX + dx, y: verticalOffset + dy),
            rotation: CGFloat(tilt * .pi / 180),
            scale: 1.0 + pulse
        )
    }

    /// Longest frame delta the motion clocks will accept. A tab switch, a sheet
    /// covering the tank, or the app being backgrounded can leave a gap of
    /// seconds between ticks; advancing the swim phase by all of it would move
    /// the creature a long way in one frame, which is the same artifact the
    /// held clock exists to prevent. Clamping trades a little lost phase during
    /// a stall for motion that is always continuous. 20fps is well below the
    /// scene's 60, so it never clamps a healthy frame.
    static let maxFrameDelta: TimeInterval = 1.0 / 20.0

    /// How quickly a residual is absorbed. An exponential decay has no fixed
    /// end: three time constants leaves 5% of the gap, so about 0.45s to become
    /// imperceptible, with the remaining hair cleaned up by the epsilon below
    /// within roughly three quarters of a second. Slow enough to read as the
    /// creature easing back onto its path, quick enough that it never looks
    /// like it is swimming off somewhere on its own.
    ///
    /// Not `private` so it can be a default argument of `decayed` (Swift will
    /// not let an internal function default to a private value) and so tests
    /// assert against the tuned constant rather than a copy of it.
    static let swimResidualTimeConstant: TimeInterval = 0.15

    /// Below this the residual is treated as spent, so the exponential's tail
    /// does not keep the creature a hair off its pose forever. A quarter of a
    /// scene point is under one device pixel on every supported screen.
    private static let swimResidualEpsilon: CGFloat = 0.25

    /// This frame's elapsed time, clamped to `maxFrameDelta`. Zero on the first
    /// tick, which has no previous timestamp to measure against.
    static func frameDelta(from previous: TimeInterval?, to now: TimeInterval) -> TimeInterval {
        guard let previous else { return 0 }
        return max(0, min(maxFrameDelta, now - previous))
    }

    /// Keys the stage-transition `SKAction` so the flourish is scheduled exactly
    /// once per non-nil edge of the reducer's flag, rather than restarting on
    /// every frame it is observed.
    static func stageTransitionRunKey(for stageID: String) -> String {
        "stage.\(stageID)"
    }

    /// Whether this tick should start the stage-transition flourish.
    ///
    /// Split out because the bug it encodes was one of control flow rather than
    /// of arithmetic. This decision used to sit nested inside a "did the sprite
    /// change" branch, which quietly made the flourish unreachable whenever the
    /// creature was ALREADY at the stage being celebrated - the completion where
    /// the steps bar lands second, the launch reconcile onto a finished tank,
    /// and every re-appearance of the completed screen. In all three the reducer
    /// set the flag, held it for its full duration and cleared it again with
    /// nothing drawn. Naming the rule is what keeps it testable and keeps it
    /// from drifting back under some other condition.
    ///
    /// The initial appearance and a species change are excluded because there is
    /// no previous stage to transition FROM: those take the instant swap.
    static func shouldRunStageTransition(
        isInitialOrSpeciesChange: Bool,
        transitionStageID: String?,
        currentStageID: String,
        lastRunKey: String?
    ) -> Bool {
        guard !isInitialOrSpeciesChange else { return false }
        // A transition for a DIFFERENT stage than the one being rendered means
        // the two have drifted apart (a multi-segment jump), and the sprite the
        // scene is about to show is not the one the flourish was fired for.
        guard let transitionStageID, transitionStageID == currentStageID else { return false }
        return lastRunKey != stageTransitionRunKey(for: currentStageID)
    }

    /// The shortest signed rotation equivalent to `angle`, in (-pi, pi].
    ///
    /// `SKAction.rotate(byAngle:)` accumulates into `zRotation` without
    /// wrapping, so a creature that has done a `flip` sits a full turn away
    /// from an equivalent-looking pose. Comparing the two raw would report a
    /// 2pi gap that does not visually exist; taking the shortest equivalent
    /// reports the zero it actually is.
    static func shortestAngle(_ angle: CGFloat) -> CGFloat {
        let fullTurn = 2 * CGFloat.pi
        let wrapped = angle.truncatingRemainder(dividingBy: fullTurn)
        if wrapped > .pi { return wrapped - fullTurn }
        if wrapped <= -.pi { return wrapped + fullTurn }
        return wrapped
    }

    /// The swim clock after one frame: advanced while the creature swims, held
    /// exactly where it is while an `SKAction` owns the transform.
    ///
    /// Trivial by design - the whole fix is that this one branch exists, so it
    /// is worth naming rather than leaving inline. A clock that kept advancing
    /// through a freeze is what made the creature jump when it resumed.
    static func advanced(
        _ clock: TimeInterval,
        by delta: TimeInterval,
        frozen: Bool
    ) -> TimeInterval {
        frozen ? clock : clock + delta
    }

    /// The residual after `delta` seconds of exponential decay, snapped to zero
    /// once it is too small to see.
    ///
    /// Decaying by `exp(-delta / timeConstant)` rather than a fixed per-frame
    /// fraction makes the glide take the same wall-clock time regardless of
    /// frame rate - two 8ms frames absorb exactly as much as one 16ms frame, so
    /// a device dropping to 30fps does not halve the smoothing.
    static func decayed(
        _ residual: SwimPose,
        over delta: TimeInterval,
        timeConstant: TimeInterval = swimResidualTimeConstant
    ) -> SwimPose {
        guard delta > 0, timeConstant > 0 else { return residual }
        let factor = CGFloat(exp(-delta / timeConstant))
        let decayed = SwimPose(
            position: CGPoint(
                x: residual.position.x * factor,
                y: residual.position.y * factor
            ),
            rotation: residual.rotation * factor,
            scale: residual.scale * factor
        )
        let spent = abs(decayed.position.x) < swimResidualEpsilon
            && abs(decayed.position.y) < swimResidualEpsilon
            // Rotation is radians and scale is a multiplier, so both need a
            // far tighter threshold than the positional one to be invisible.
            && abs(decayed.rotation) < swimResidualEpsilon * 0.01
            && abs(decayed.scale) < swimResidualEpsilon * 0.01
        return spent ? SwimPose(position: .zero, rotation: 0, scale: 0) : decayed
    }

    /// The vent for whatever the tank is currently rendering, resolved from the
    /// same species and water segment `applyCreature` draws its sprite from, so
    /// the plume can never disagree with the drawing it comes out of. `.rear`
    /// when there is no tank — nothing is on screen to vent from anyway.
    private func currentFartVent(_ state: CreatureSimulationFeature.State) -> FartVent {
        guard let species = state.currentTank?.companionSpecies else { return .rear }
        return Self.fartVent(
            species: species,
            stage: species.growthStage(forWaterSegment: state.stageIndex)
        )
    }

    /// Schedules the matching `SKAction` once per non-nil edge of
    /// `state.activeReaction`. Keyed so the action doesn't restart per
    /// frame; cleared once the reducer dispatches `.reactionFinished`.
    ///
    /// `vent` is read only by the `.fart` case — where the plume leaves the
    /// creature, and therefore which way it recoils.
    private func applyReaction(_ reaction: Reaction?, vent: FartVent) {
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
            // One-shot bubble puff from the creature's rear, added
            // imperatively as a scene child (like the stage-transition
            // burst — not a creature action). `applyReaction` is gated once
            // per non-nil edge, so this spawns exactly once per double-tap.
            //
            // Origin is pushed just past the sprite's edge on whichever side
            // the rear is (see `FartVent`) so the puff clears the body and
            // reads as a distinct trail rather than bubbles rising through
            // the artwork; the recoil is the shove the creature takes in the
            // opposite direction as the gas expels.
            let burst = makeFartBurst(vent: vent)
            let extent = creatureNode.size
            let origin: CGPoint
            let recoil: CGVector
            switch vent {
            case .rear:
                origin = CGPoint(x: -extent.width * 0.60, y: -extent.height * 0.15)
                recoil = CGVector(dx: 16, dy: 0)
            case .above:
                origin = CGPoint(x: 0, y: extent.height * 0.60)
                recoil = CGVector(dx: 0, dy: -16)
            case .below:
                origin = CGPoint(x: 0, y: -extent.height * 0.60)
                recoil = CGVector(dx: 0, dy: 16)
            }
            burst.position = CGPoint(
                x: creatureNode.position.x + origin.x,
                y: creatureNode.position.y + origin.y
            )
            burst.zPosition = creatureNode.zPosition - 1
            addChild(burst)
            let life = Double(burst.particleLifetime + burst.particleLifetimeRange) + 0.3
            burst.run(.sequence([.wait(forDuration: life), .removeFromParent()]))
            // No SFX here: the fart cue plays from the Tank reducer's
            // `simulation.activeReaction` onChange hook via SoundEffectService,
            // keeping the scene free of audio / AppDependencies.
            // The recoil is position-only (like leap/dart) so it composes with
            // the per-frame swim reassignment the same proven way.
            action = .sequence([
                .moveBy(x: recoil.dx, y: recoil.dy, duration: 0.10),
                .moveBy(x: -recoil.dx, y: -recoil.dy, duration: 0.60),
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
        // Beat lengths come from `StageTransition.Beat` rather than being
        // written here, because the reducer sizes its freeze window from the
        // same numbers. Held apart, the window was half a second longer than
        // the animation and every morph ended on a frozen creature.
        creatureNode.run(.sequence([
            .fadeAlpha(to: 0.15, duration: StageTransition.Beat.fadeOut),
            swap,
            .group([
                .fadeAlpha(to: 1.0, duration: StageTransition.Beat.fadeIn),
                .sequence([
                    .scale(to: 1.10, duration: StageTransition.Beat.popOut),
                    .scale(to: 1.00, duration: StageTransition.Beat.popBack),
                ]),
            ]),
        ]), withKey: "stageTransition")
    }

    /// One-shot bubble emitter for the stage-transition burst — reuses the
    /// shared `.bubbles` configuration but tightens the spawn area around
    /// the creature and emits a finite count fast (rather than the
    /// continuous ambient stream the journey layer uses).
    private func makeBubbleBurst() -> SKEmitterNode {
        let e = ParticleEmitterFactory.make(kind: .bubbles)
        e.particlePositionRange = CGVector(dx: 70, dy: 70)
        e.numParticlesToEmit = 28
        e.particleBirthRate = 240
        return e
    }

    /// One-shot bubble plume for the double-tap "fart", travelling away from
    /// whichever side of the sprite the creature's rear is on (`vent`). All
    /// overrides are scoped here only — the journey ambient stream and the
    /// stage-transition burst keep the shared `configureBubbles` defaults.
    /// Bubbles are deliberately **big and chunky** with a wide size range for
    /// comedic variety. The 16 particles release over ~0.5s from a wide spawn
    /// box (not an instantaneous pop) and fan out as they travel, so the plume
    /// disperses instead of clumping into one blob.
    private func makeFartBurst(vent: FartVent) -> SKEmitterNode {
        let e = ParticleEmitterFactory.make(kind: .bubbles)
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
        switch vent {
        case .rear:
            // Bias up-and-left: π/2 is straight up, π is straight left;
            // ~2.25 rad (~129°) leans the puff leftward while still rising,
            // and the negative xAcceleration keeps it drifting left over the
            // particle lifetime (yAcceleration from configureBubbles still
            // floats them up).
            e.emissionAngle = 2.25
            e.xAcceleration = -22
        case .above:
            // Straight up, out of the top of the frame. No lateral bias: a
            // creature drawn from above has no near flank for the plume to
            // trail away toward, so a sideways drift would only read as wind.
            e.emissionAngle = .pi / 2
        case .below:
            // Straight down, out of the bottom of the frame. `configureBubbles`'
            // gentle +8 `yAcceleration` is deliberately left in place: the puff
            // sinks clear of the body and then slows as buoyancy catches it,
            // which is what expelled gas actually does. It is far too small to
            // reverse the plume inside a particle's life — the descent is ~120pt
            // over the 4s lifetime — so the puff still plainly goes down.
            e.emissionAngle = -.pi / 2
        }
        return e
    }

    /// Theme-tinted glow color for the transition ring: soft cyan
    /// (Freshwater), warm gold (Tropical Reef), cool indigo (Deep Sea), warm
    /// green-gold (Satoyama). Inline `UIColor` literals match the
    /// scene/particle layer's existing convention (see
    /// `SharedUI.ParticleEmitterFactory`) — the cartoon scene tints are
    /// mode-invariant and live outside the asset-catalog chrome layer.
    ///
    /// Satoyama's tint is a warm green-gold rather than the moss of its
    /// gradient: this ring is drawn *over* the scene, and a moss ring on
    /// moss-to-rose water would read as a smudge on four of its five
    /// journeys. Warm-gold is the one hue that stays legible across all five,
    /// and it doubles as the colour the `dragon-gate` hue ramp lands on at
    /// the crest — so the completion flourish and the myth's payoff agree.
    private static func transitionTint(for theme: SpeciesTheme) -> UIColor {
        switch theme {
        case .freshwater:   return UIColor(red: 0.45, green: 0.85, blue: 0.95, alpha: 1)
        case .tropicalReef: return UIColor(red: 1.00, green: 0.82, blue: 0.35, alpha: 1)
        case .deepSea:      return UIColor(red: 0.58, green: 0.56, blue: 0.96, alpha: 1)
        case .satoyama:     return UIColor(red: 0.85, green: 0.90, blue: 0.45, alpha: 1)
        // Amber, for the same reason Satoyama's ring is gold: the ring is drawn
        // *over* the scene, and Amazon's water runs jungle green on two journeys,
        // indigo on one and violet on the last, so a ring in any of those hues
        // would smudge into at least one of them. Amber sits at least 90° from
        // all three. It is also the exact tint of the `.eyeshine` particle, so
        // the completion flourish and the theme's most distinctive layer agree —
        // Satoyama's ring makes the same bargain with dragon-gate's crest.
        case .amazon:       return UIColor(red: 1.00, green: 0.62, blue: 0.24, alpha: 1)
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
    private func creatureTextureAndSize(
        species: Species,
        stage: GrowthStage,
        variantID: String? = nil
    ) -> (SKTexture, CGSize) {
        if let sprite = CreatureSpriteAtlas.spriteImage(for: species, stage: stage, variantID: variantID) {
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
