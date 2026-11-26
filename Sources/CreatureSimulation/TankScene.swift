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
    /// The creature's drawn height last reported to the store, so a size that did not change
    /// sends nothing.
    private var reportedCreatureHeight: CGFloat = 0
    /// The same for its drawn width.
    private var reportedCreatureWidth: CGFloat = 0

    /// Procedural far-plane depth layer (no art): a few faint blobs that
    /// slide as `stepsFraction` grows + drift perpetually, so the journey
    /// reads as "the world is moving past me" while the creature itself
    /// stays a stable, centered tap target.
    private var farPlaneNode: SKNode!

    /// Softens the ambient depth shapes at night without dimming the creature or its reactions.
    var farPlaneOpacity: CGFloat = 1 {
        didSet { farPlaneNode?.alpha = farPlaneOpacity }
    }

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
    /// same as `sceneClock`: it stops advancing whenever an `SKAction` drives any
    /// of the creature's transform (a stage transition or a tap reaction).
    ///
    /// This is what keeps the swim continuous across a freeze. The swim pose is
    /// a pure function of this clock, so if it kept running while the node sat
    /// still, the pose would drift away from the motionless creature and the
    /// first unfrozen frame would teleport it to catch up - a stage transition
    /// advances a squid's phase by more than two radians, which is most of its
    /// full sway amplitude in a single frame. Holding the clock means the
    /// creature resumes from exactly the pose it paused in.
    private var swimClock: TimeInterval = 0

    /// Which `SKAction`, if any, drove part of the creature on the previous tick,
    /// so an action taking or handing back part of the transform can be detected
    /// as an edge.
    private var lastTransformOwner = TransformOwner.swim

    /// Previous frame's swim parameters, or nil before the first pose is
    /// applied. Compared frame to frame so a change is treated as an edge,
    /// exactly like an animation handing control back: both move the pose out
    /// from under a creature that has not moved.
    ///
    /// The vertical offset used to be compared here too, and must not be now.
    /// `restPoint` glides instead of jumping, so the pose it produces is
    /// continuous by construction - and comparing the gliding value would
    /// re-measure the residual on every frame of the glide, folding the pose's
    /// own motion into it and parking the creature.
    private var lastSwimParams: SwimParams?

    /// Difference between where the creature actually *is* and where the swim
    /// pose says it should be, still being absorbed. Non-zero only after
    /// something moved the creature out from under the swim math, and decays to
    /// nothing over `swimResidualTimeConstant`.
    ///
    /// Holding the swim clock (above) makes the common case exact, so this is
    /// the safety net for the discontinuities a held clock cannot cancel: an
    /// action cut short before it returned to rest, the scale-pop landing on
    /// 1.0 while the bell-pulse expects a pulsed scale, and the swim profile
    /// switching from calm to celebration (which changes the sway amplitude
    /// underneath a fixed phase). Measuring the gap against the node rather
    /// than enumerating those causes means a future one is absorbed too. A
    /// moving water band is no longer one of them: `restPoint` glides on its
    /// own spring, so the pose never jumps when the band does.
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

    /// The height the swim is centred on, as drawn: `creatureVerticalOffset`
    /// followed on a spring (`glided`) rather than jumped to. Nil before the
    /// first pose, which starts on the target because there is nothing earlier
    /// to be continuous with.
    ///
    /// The layout moves that target a long way at completion. The active screen
    /// centres the creature in its water band and the completed screen on the
    /// scene, about 80 points lower on a phone, and it moves a little whenever
    /// the chrome around the band changes height (the steps-access notice
    /// appearing under the bar, say).
    /// Both tend to land during a stage transition. This used to be absorbed by
    /// `swimResidual`, which could only act once the transition handed control
    /// back - so the creature sat at the old height for the whole flourish, off
    /// centre in the completion aura already drawn around the new one, and then
    /// dropped into place 1.3 seconds into the celebration.
    ///
    /// Held during a tap reaction, for the same reason the swim clock is: that
    /// action moves the creature relative to where it was, so a still rest
    /// point hands it back exactly where the reaction started.
    private var restPoint: RestPoint?
    /// The target the rest point is gliding to, and the spring response picked for that glide
    /// when the target last moved (`restPointResponse(forDistance:)`): a long move gets a
    /// slower spring, so it reads as a swim rather than a jump.
    private var restPointTarget: CGFloat?
    private var restPointGlideResponse: TimeInterval = TankScene.restPointResponse

    /// The stage transition's glow ring and bubble burst while they play. They
    /// frame the creature, and the creature can glide to a new rest point while
    /// it transforms, so `pinTransitionFlourish` re-pins them to it every tick.
    /// Weak because each removes itself from the scene when it is done.
    private weak var transitionGlowNode: SKNode?
    private weak var transitionBurstNode: SKEmitterNode?

    /// What a long press is releasing: bubbles from the species' vent, or a squid's ink.
    private var bubbleStream: (plume: CreatureReactionAnimation.Plume, emitter: SKEmitterNode)?

    /// Reaction key used to schedule the visual `SKAction` exactly once
    /// per non-nil edge of `state.activeReaction`. Cleared on
    /// `reactionFinished` so the next tap can fire.
    private var lastReactionRunKey: String?

    /// Stage-transition key (`"stage.<id>"`) so the glow + cross-fade
    /// sequence schedules exactly once per non-nil edge of
    /// `state.activeStageTransition`. Cleared when the reducer clears the
    /// flag (after `StageTransition.duration`) so a later advance animates.
    private var lastStageTransitionRunKey: String?

    /// Whether `creatureSettledInPlace` went up for the completion bloom waiting now, so it
    /// is sent once per wait rather than every frame until the reducer answers.
    private var settledInPlaceReported = false

    #if DEBUG
    /// Screenshot capture: when set (via the `screenshotPose` launch flag), `applyCreature`
    /// pins the creature to a centered, upright, resting pose so a captured frame is
    /// deterministic rather than a random swim phase. Cached once in `didMove` — the flag
    /// can't change mid-run.
    private var poseForScreenshot = false
    private var poseOnLayoutHeight = false
    /// How much of the raise for a line 02_Grow's capture keeps (`poseOnLayoutHeight`).
    private static let capturedRaise: CGFloat = 0.45

    /// Where the posed creature is drawn, reported to the wrapper view so it can lay an
    /// accessibility element over it: the App Store capture records the creature's frame,
    /// and the accessibility tree cannot see into a SpriteKit scene. Written only while
    /// posed. The view owns it; weak so the scene does not.
    weak var posedCreatureFrame: PosedCreatureFrame?
    #else
    /// Release builds never pose for a screenshot capture, so the water band always holds.
    private let poseOnLayoutHeight = false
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
        poseOnLayoutHeight = poseForScreenshot && UITestLaunchArgument.screenshotDiverHello.isEnabled
        #endif

        // All three creature gestures are UIKit recognizers on the SKView
        // (SKScene exposes neither double-tap nor long-press natively). A
        // single tap opens the creature's details, a double tap plays a
        // reaction, a long press holds a bubble stream.
        // `singleTap.require(toFail: doubleTap)` makes a double-tap suppress
        // the single tap, so a reaction never also opens the sheet; long-press
        // is independent (a quick double-tap is far too short to trip the
        // 0.4s press).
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
    /// does not scale with the growth bar (no size growth by design).
    private static let creatureSpriteSize = CGSize(width: 200, height: 160)

    /// Render the SF Symbol texture larger than the sprite size so the
    /// minified texture stays crisp under bilinear filtering. The actual
    /// sprite still draws at `creatureSpriteSize`.
    private static let creatureTextureRenderSize: CGFloat = 280

    /// Longest on-screen edge (scene points) for a real sprite. The
    /// sprite's own aspect ratio is preserved within this box so square
    /// (1024²) PNGs aren't squashed into the SF-Symbol-tuned 200×160.
    /// Fixed for every growth stage — the creature does not scale with the
    /// growth bar (no size growth by design).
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

    /// The most of the tank's height the creature's longest edge may take. The
    /// short side alone sized it as on a phone on a screen nearly as wide but far
    /// shorter (a folded iPhone Duo, 466 × 678 pt), where the creature filled the
    /// water between the sky and the steps panel and swam into the diving buddy.
    /// A third leaves an iPhone and an iPad in portrait as they were (about 0.29
    /// and 0.32) and brings the short screens - the folded and the opened-out Duo,
    /// an iPad in landscape - down to the same proportion.
    static let creatureMaxHeightShare: CGFloat = 1.0 / 3.0

    /// The tank-size scale for the creature: 1 on a compact iPhone tank,
    /// rising (sub-linearly, capped at `creatureMaxScale`) as the tank grows
    /// to fill a larger canvas. Depends ONLY on the scene size, never the
    /// growth bar — so the creature's on-screen size is still constant across
    /// every growth stage (the no-size-growth-per-stage rule). Uses the
    /// scene's short side so a wide-but-short tank can't over-scale it, and
    /// holds the longest edge to `creatureMaxHeightShare` of the tank's height
    /// so a short tank (a folded iPhone Duo) can't either. Never below 1.
    static func creatureSceneScale(for sceneSize: CGSize) -> CGFloat {
        let extent = min(sceneSize.width, sceneSize.height)
        guard extent > 0 else { return 1 }
        let raw = extent / creatureScaleReferenceExtent
        let damped = 1 + max(0, raw - 1) * creatureScaleDamping
        let heightCap = sceneSize.height * creatureMaxHeightShare / creatureSpriteMaxDimension
        return max(1, min(creatureMaxScale, damped, heightCap))
    }

    /// The longest edge the tank draws a creature's sprite at in a scene `size` big: the
    /// box every stage is fitted into (`creatureSpriteMaxDimension`), grown by
    /// `creatureSceneScale`.
    static func creatureLongestEdge(inSceneOfSize size: CGSize) -> CGFloat {
        creatureSpriteMaxDimension * creatureSceneScale(for: size)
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
        let height = creatureNode.size.height
        if abs(height - reportedCreatureHeight) > 0.5 {
            reportedCreatureHeight = height
            store?.send(.creatureDisplayHeightChanged(height))
        }
        let width = creatureNode.size.width
        if abs(width - reportedCreatureWidth) > 0.5 {
            reportedCreatureWidth = width
            store?.send(.creatureDisplayWidthChanged(width))
        }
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
        container.alpha = farPlaneOpacity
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

        // A keyed `SKAction` drives some of the creature's transform for the
        // length of a stage transition or a tap reaction. The swim clock holds
        // still for exactly that window so the pose the creature resumes into is
        // the one it paused in.
        let owner = Self.transformOwner(
            reactionPlaying: state.activeReaction != nil,
            stageTransitionPlaying: state.activeStageTransition != nil
        )
        swimClock = Self.advanced(swimClock, by: delta, frozen: !owner.swimClockRuns)

        applyFarPlane(
            stepsFraction: state.stepsFraction,
            time: sceneClock,
            reduceMotion: state.reduceMotion
        )
        applyCreature(state, owner: owner, delta: delta)
        // Not for 02_Grow's capture, whose pose sets the creature lower than the band a line leaves.
        if let band = state.waterBand, !poseOnLayoutHeight {
            let halfHeight = creatureNode.frame.height / 2
            // The band moves with the rest point's glide rather than at once, so a band that
            // changes (the diving buddy arriving and leaving) never snaps the creature into it.
            let lag = (restPoint?.offset ?? state.creatureVerticalOffset) - state.creatureVerticalOffset
            let lower = state.sceneMidY - band.upperBound + halfHeight + lag
            let upper = state.sceneMidY - band.lowerBound - halfHeight + lag
            creatureNode.position.y = lower <= upper
                ? min(upper, max(lower, creatureNode.position.y))
                : state.sceneMidY - (band.lowerBound + band.upperBound) / 2
        }
        #if DEBUG
        // 02_Grow's capture waits on this marker, so report it once both layout measurements exist.
        if !poseOnLayoutHeight || (state.sceneMidY > 0 && state.bandCenterY != nil) {
            reportPosedCreatureFrame()
        }
        #endif
        // After `applyCreature`, so the glow ring and the bubble burst frame this
        // frame's creature rather than last frame's.
        pinTransitionFlourish()
        // After `applyCreature`, so the aura pins to this frame's creature
        // position rather than last frame's - and outside it, so it keeps
        // tracking through a tap reaction, where the creature is being moved by
        // an `SKAction` and the swim math writes nothing.
        applyElectricAura(
            species: state.currentTank?.companionSpecies,
            reduceMotion: state.reduceMotion
        )
        let vent = currentFartVent(state)
        applyReaction(state.activeReaction, vent: vent, speciesID: state.currentTank?.companionSpecies.id)
        updateBubbleStream(
            isHolding: state.isHoldingForBubbles && !state.reduceMotion,
            plume: Self.holdPlume(speciesID: state.currentTank?.companionSpecies.id, vent: vent)
        )
        lastTransformOwner = owner

        // The gradient backdrop and the journey's ambient particle field are
        // rendered by `TankBackgroundView`, composited behind this creature scene
        // by the Tank feature. This scene renders only the far-plane depth layer,
        // the central creature and its effects.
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
    /// `owner` says which `SKAction`, if any, drives part of the transform this
    /// tick, so the swim math writes only the channels left to it; `delta` is
    /// this frame's elapsed time, used to glide the rest point and to decay any
    /// residual left over from the last handoff.
    private func applyCreature(
        _ state: CreatureSimulationFeature.State,
        owner: TransformOwner,
        delta: TimeInterval
    ) {
        guard let species = state.currentTank?.companionSpecies else {
            creatureNode.isHidden = true
            return
        }
        creatureNode.isHidden = false
        let variantID = state.currentTank?.variantID

        // Texture is keyed by species AND growth stage - a steps-segment
        // crossing advances the stage and swaps to the new sprite. When the
        // reducer has a matching active stage transition the swap is animated
        // (3-beat glow + cross-fade); otherwise it is instant.
        let stage = species.growthStage(at: state.stageIndex)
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
            // stage change with no matching transition (state restored
            // mid-tank, or an advance that landed while one was animating).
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

        // A tap reaction's keyed `SKAction` moves, turns and scales the node
        // itself for its short duration. Without this guard the per-frame writes
        // below would reassert the absolute swim transform every frame and
        // fight it - a `moveBy` leap (etc.) would only ever show a single
        // frame's fragment of its motion, so larger amplitudes would look like
        // they have no effect. The reducer clears the flag when the timer fires
        // and the swim takes the transform back.
        //
        // A stage transition deliberately gets past this guard. Its action
        // animates only alpha and scale, so position and rotation stay with the
        // swim. The caller holds `swimClock` for it all the same, so the
        // creature holds its pose through the flourish - but not its place: it
        // keeps following its rest point, which is what lets the completion's
        // move to the centre of the screen happen during the celebration rather
        // than after it.
        guard owner.swimWritesPosition else { return }

        #if DEBUG
        // Screenshot capture: pin the (already-mature, per the seed) creature to a resting hero
        // pose — centered, upright, resting scale — so a grabbed frame is deterministic instead
        // of a random point in the perpetual swim. Render-side only; no reducer surface.
        if poseForScreenshot {
            // 02_Grow's capture holds it part way up from the centre toward where the layout raises
            // it for a line: the line is the studio's bubble there, set lower in the water.
            creatureNode.position = CGPoint(x: 0, y: poseOnLayoutHeight ? state.creatureVerticalOffset * Self.capturedRaise : 0)
            creatureNode.zRotation = 0
            // A stage transition's action owns scale while it plays.
            if owner.swimWritesScale {
                creatureNode.setScale(1.0)
            }
            return
        }
        #endif

        // The height the swim is centred on, gliding toward the one the layout
        // asks for rather than jumping to it. The first pose starts on it.
        // Picked once per move, from the whole distance: a layout pass nudging the target by a
        // point mid-glide must not swap a slow spring for a fast one near the end.
        if let current = self.restPoint, let target = restPointTarget,
           abs(state.creatureVerticalOffset - target) > 1 {
            restPointGlideResponse = Self.restPointResponse(
                forDistance: abs(state.creatureVerticalOffset - current.offset)
            )
        }
        restPointTarget = state.creatureVerticalOffset
        let restPoint = self.restPoint.map {
            Self.glided($0, toward: state.creatureVerticalOffset, over: delta, response: restPointGlideResponse)
        } ?? RestPoint(offset: state.creatureVerticalOffset, velocity: 0)
        self.restPoint = restPoint
        reportSettledInPlaceIfAwaited(state: state, restPoint: restPoint)

        // Creatures render at a constant size for the whole tank — they do
        // NOT grow with the growth bar. Stage progression is conveyed only by
        // the per-stage sprite swap above (biological detail), never by a
        // size change. The pose's `scale` is per-frame motion oscillation
        // (jellyfish bell-pulse, etc.), not stage growth, so it still applies.
        let pose = Self.swimPose(
            params: state.swimParams,
            time: swimClock,
            verticalOffset: restPoint.offset,
            horizontalOffset: state.creatureHorizontalOffset
        )

        // Measure how far the creature actually is from the swim pose and carry
        // that gap forward, so the handoff starts from where the creature is
        // rather than teleporting onto the pose. Held-clock cases measure
        // ~zero; the rest glide in over the following few frames.
        //
        // Strictly edge-triggered. Re-measuring every frame would fold the
        // pose's own motion into the residual and cancel it out, leaving the
        // creature parked. There are two edges: an `SKAction` taking or handing
        // back part of the transform, and the swim parameters changing
        // underneath a fixed phase - the calm → celebration profile swap at
        // completion, which widens the sway.
        //
        // Skipped on the very first pose, where there is no previous position to
        // be continuous with - the creature simply starts on its path.
        let isFirstPose = lastSwimParams == nil
        let paramsChanged = !isFirstPose && lastSwimParams != state.swimParams
        lastSwimParams = state.swimParams

        if !isFirstPose && (owner != lastTransformOwner || paramsChanged) {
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
                // Measured even while a transition's action owns scale, and
                // simply not applied until the swim takes scale back - at which
                // point the owner changes again and this is re-measured.
                scale: creatureNode.xScale - pose.scale
            )
        }
        swimResidual = Self.decayed(swimResidual, over: delta)

        // `restPoint` (inside `pose`) shifts the resting/swim centre up so the
        // creature sits centred in the visible water band between the top chrome
        // and the progress bars, not at the full-bleed scene's centre.
        creatureNode.position = CGPoint(
            x: pose.position.x + swimResidual.position.x,
            y: pose.position.y + swimResidual.position.y
        )
        creatureNode.zRotation = pose.rotation + swimResidual.rotation
        // The transition's scale-pop settles the new sprite, so its action keeps
        // scale for the whole window.
        if owner.swimWritesScale {
            creatureNode.setScale(pose.scale + swimResidual.scale)
        }
    }

    /// Tells the reducer the creature has arrived where the completed screen rests it, once,
    /// while a completion bloom waits for that, so the bloom plays in place rather than up
    /// where the active screen had the creature.
    ///
    /// Only once the band is gone (`bandCenterY == nil`, the completed screen's centre):
    /// the bloom is raised at the archive, a layout pass before the completed screen clears
    /// the band, and the rest point is still settled on the old target in between.
    private func reportSettledInPlaceIfAwaited(
        state: CreatureSimulationFeature.State,
        restPoint: RestPoint
    ) {
        guard state.isCompletionBloomAwaitingPlace else {
            settledInPlaceReported = false
            return
        }
        guard !settledInPlaceReported,
              state.bandCenterY == nil,
              Self.isSettled(restPoint, on: state.creatureVerticalOffset)
        else { return }
        settledInPlaceReported = true
        store?.send(.creatureSettledInPlace)
    }

    /// Whether a rest point has, to the eye, arrived on `target`: within a couple of points
    /// and barely moving. Looser than the glide's own snap, whose last fraction of a point
    /// takes a while on a critically damped spring and is invisible.
    static func isSettled(_ point: RestPoint, on target: CGFloat) -> Bool {
        abs(point.offset - target) < settledDistance && abs(point.velocity) < settledSpeed
    }

    /// Scene points from its target within which a rest point counts as settled.
    static let settledDistance: CGFloat = 2

    /// Scene points a second under which a rest point counts as settled.
    static let settledSpeed: CGFloat = 20

    /// Keeps the stage transition's glow ring and bubble burst on the creature.
    ///
    /// They frame it, and it no longer holds its place while it transforms: a
    /// stage transition leaves position to the swim, so the creature follows
    /// its rest point through the flourish (the completion's move to the centre
    /// of the screen being the long one). Left where the transition started,
    /// the ring would stay drawn around empty water as the creature glides away.
    /// Both references go nil once their nodes remove themselves.
    private func pinTransitionFlourish() {
        transitionGlowNode?.position = creatureNode.position
        transitionBurstNode?.position = creatureNode.position
    }

    #if DEBUG
    /// Hands the posed creature's frame, in the view's own points, to the wrapper view.
    ///
    /// The sprite's own frame - its size, scale and rotation, which the pose holds at rest -
    /// rather than the accumulated frame of everything under it, which would take in an
    /// emitter's reach. Converted corner by corner, since the scene counts up from the
    /// bottom and the view down from the top. Only a move of more than half a point is
    /// reported, so the view is not invalidated on every frame of a still pose.
    private func reportPosedCreatureFrame() {
        guard poseForScreenshot, let probe = posedCreatureFrame, view != nil, !creatureNode.isHidden else {
            return
        }
        let sprite = creatureNode.frame
        let topLeft = convertPoint(toView: CGPoint(x: sprite.minX, y: sprite.maxY))
        let bottomRight = convertPoint(toView: CGPoint(x: sprite.maxX, y: sprite.minY))
        let onScreen = CGRect(
            x: topLeft.x,
            y: topLeft.y,
            width: bottomRight.x - topLeft.x,
            height: bottomRight.y - topLeft.y
        )
        let moved = probe.frame.map {
            abs($0.minX - onScreen.minX) > 0.5 || abs($0.minY - onScreen.minY) > 0.5
                || abs($0.width - onScreen.width) > 0.5 || abs($0.height - onScreen.height) > 0.5
        } ?? true
        if moved { probe.frame = onScreen }
    }
    #endif

    // MARK: - Electric aura

    /// Whether this creature is wrapped in a permanent electric crackle - see
    /// `ElectricAura.emits(species:)`. The rule lives in `SharedUI` because the
    /// paywall's opening carousel draws the eel too, and that leaf cannot link this
    /// target.
    static func emitsElectricAura(species: Species) -> Bool {
        ElectricAura.emits(species: species)
    }

    /// The spark field around a creature drawn at `creatureSize`: the sprite, grown by
    /// the same reach on every side. The value for the aura's
    /// `particlePositionRange`, and `ElectricAura.field(around:)` for
    /// `emitsElectricAura`'s reason - the reach, and why it is keyed to the width,
    /// are documented there.
    ///
    /// Shared with `CreatureShowcaseView`, so an eel it draws is framed by the same
    /// field as the eel in a tank.
    static func electricAuraField(around creatureSize: CGSize) -> CGVector {
        ElectricAura.field(around: creatureSize)
    }

    /// A new electric crackle for `creature`, already in `scene`. The caller still
    /// pins it: its `position` to the creature's each frame, and its
    /// `particlePositionRange` to `electricAuraField(around:)`.
    ///
    /// Shared with `CreatureShowcaseView` for `electricAuraField`'s reason.
    static func mountElectricAura(
        reduceMotion: Bool,
        in scene: SKScene,
        inFrontOf creature: SKNode
    ) -> SKEmitterNode {
        let aura = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
        // The mechanism: `targetNode` hands each spark to scene space at the
        // moment of birth, so it stays where it was shed while the emitter
        // travels on with the creature. Without it the whole live field is
        // dragged along and the crackle looks painted onto the sprite.
        aura.targetNode = scene
        // In front of the creature, and additive, so a spark brightens the
        // body it crosses rather than occluding it - an arc runs over the
        // animal, not behind it. (The stage-transition glow and the bubble
        // bursts sit behind for the opposite reason: they frame the
        // creature, and the creature is the subject of that moment.)
        aura.zPosition = creature.zPosition + 1
        scene.addChild(aura)
        return aura
    }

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
            let aura = Self.mountElectricAura(
                reduceMotion: reduceMotion,
                in: self,
                inFrontOf: creatureNode
            )
            electricAuraNode = aura
            electricAuraKey = key
        }

        guard let aura = electricAuraNode else { return }
        aura.position = creatureNode.position
        aura.particlePositionRange = Self.electricAuraField(around: creatureNode.size)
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
        verticalOffset: CGFloat,
        horizontalOffset: CGFloat = 0
    ) -> SwimPose {
        let phase = t * (2.0 * .pi / max(0.1, p.period))
        let dx = sin(phase) * p.amplitudeX
        let dy = cos(phase * 0.7) * p.amplitudeY
        let tilt = sin(phase) * p.rotationDeg
        let pulse = p.scalePulseAmplitude > 0
            ? CGFloat(sin(t * (2.0 * .pi / max(0.1, p.scalePulsePeriod))) * Double(p.scalePulseAmplitude))
            : 0
        return SwimPose(
            position: CGPoint(x: horizontalOffset + p.baseX + dx, y: verticalOffset + dy),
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

    // MARK: - Transform ownership

    /// Who drives the creature's transform this tick, and so which parts of it
    /// the swim math may write.
    ///
    /// Three cases rather than a frozen flag, because the two actions that run
    /// on the creature take different channels. A tap reaction moves, turns and
    /// scales it. A stage transition animates only its alpha and scale, which
    /// leaves position and rotation free. Treating the transition like a
    /// reaction is what this replaced: it froze the creature in place for the
    /// whole flourish, so any change to its rest point - the completion's move
    /// to the centre of the screen above all - waited until the flourish was
    /// over and then played as a slide.
    enum TransformOwner: Equatable {

        /// No action is running: the swim writes the whole transform.
        case swim

        /// The per-stage transformation. Its action owns alpha (the cross-fade)
        /// and scale (the pop that settles the new sprite); the swim keeps
        /// position and rotation.
        case stageTransition

        /// A tap reaction or a celebration beat. Its action moves, turns and
        /// scales the creature itself, so the swim writes nothing.
        case reaction

        /// Whether the swim writes the creature's position and rotation.
        var swimWritesPosition: Bool { self != .reaction }

        /// Whether the swim writes the creature's scale.
        var swimWritesScale: Bool { self == .swim }

        /// Whether the swim clock advances. Held under either action, so the
        /// creature resumes the pose it paused in. Under a transition that means
        /// it stops swimming for the flourish but can still glide to a new rest
        /// point.
        var swimClockRuns: Bool { self == .swim }
    }

    /// The owner for this tick. A reaction outranks a transition: the reducer
    /// drops taps while a transition plays, but a stage advance can still land
    /// in the middle of a reaction, and that reaction's action is then moving
    /// the node.
    static func transformOwner(
        reactionPlaying: Bool,
        stageTransitionPlaying: Bool
    ) -> TransformOwner {
        if reactionPlaying { return .reaction }
        if stageTransitionPlaying { return .stageTransition }
        return .swim
    }

    // MARK: - Rest point

    /// The height the swim is centred on as drawn, and how fast it is moving.
    struct RestPoint: Equatable {

        /// Scene points, up-positive - the same axis as
        /// `CreatureSimulationFeature.State.creatureVerticalOffset`.
        var offset: CGFloat

        /// Scene points per second.
        var velocity: CGFloat
    }

    /// How long the rest point takes to reach a new target: the response of the
    /// critically damped spring it glides on, the same curve SwiftUI draws for
    /// `.smooth(duration:)`. From rest that is within 5% of the target after
    /// about 0.68s and within 2% after 0.84s, and it never overshoots.
    ///
    /// 0.9s so the completion move lands with the celebration rather than
    /// behind it: `TankAuraView`'s arrival burst is centred where the creature
    /// is going and expands over the same 0.9s. A spring rather than the
    /// residual's exponential decay because a spring starts from rest, where
    /// the decay moves fastest on its very first frame - which for an 80 point
    /// move is a lurch.
    ///
    /// Not `private` so it can be a default argument of `glided` and so tests
    /// assert against the tuned constant rather than a copy of it.
    static let restPointResponse: TimeInterval = 0.9

    /// The spring response for a glide of `distance` scene points: `restPointResponse` for
    /// anything up to about 130 pt (the completion move among them, which has to land with the
    /// aura), then slower in proportion, so the rest point never swims faster than about
    /// `restPointGlideSpeed` on average, up to `longestRestPointResponse`. The diving buddy's
    /// visit moves the creature from the middle of the water to its top, ~300 pt on a phone,
    /// which at 0.9 s read as a jump.
    static func restPointResponse(forDistance distance: CGFloat) -> TimeInterval {
        min(longestRestPointResponse, max(restPointResponse, Double(distance) / restPointGlideSpeed))
    }

    /// Scene points a second, on average over a long glide's response.
    static let restPointGlideSpeed: Double = 140

    /// The slowest glide: about two and a half seconds, however far.
    static let longestRestPointResponse: TimeInterval = 2.6

    /// The rest point after one frame of gliding toward `target`.
    ///
    /// The exact solution of a critically damped spring rather than a numerical
    /// step, so it is stable at any frame delta and framerate independent: ten
    /// short frames land exactly where one long one does. Carrying the velocity
    /// is what keeps a target that moves again mid-glide from putting a kink in
    /// the path.
    ///
    /// Snapped onto the target once it is too close to see and too slow to get
    /// visibly further away, for the same reason the residual is: an
    /// exponential never quite arrives on its own.
    static func glided(
        _ point: RestPoint,
        toward target: CGFloat,
        over delta: TimeInterval,
        response: TimeInterval = restPointResponse
    ) -> RestPoint {
        guard delta > 0, response > 0 else { return point }
        let omega = 2 * Double.pi / response
        let w = CGFloat(omega)
        let t = CGFloat(delta)
        let decay = CGFloat(exp(-omega * delta))
        // x(t) = (x0 + (v0 + w x0) t) e^(-w t), with x the distance from the
        // target, and v(t) its derivative.
        let displacement = point.offset - target
        let slope = point.velocity + w * displacement
        let nextDisplacement = (displacement + slope * t) * decay
        let nextVelocity = (point.velocity - w * slope * t) * decay
        let spent = abs(nextDisplacement) < swimResidualEpsilon
            // Slow enough that it would cover less than the same distance over
            // the spring's own time scale.
            && abs(nextVelocity) < swimResidualEpsilon * w
        return spent
            ? RestPoint(offset: target, velocity: 0)
            : RestPoint(offset: target + nextDisplacement, velocity: nextVelocity)
    }

    /// The vent for whatever the tank is currently rendering, resolved from the
    /// same species and growth stage `applyCreature` draws its sprite from, so
    /// the plume can never disagree with the drawing it comes out of. `.rear`
    /// when there is no tank — nothing is on screen to vent from anyway.
    private func currentFartVent(_ state: CreatureSimulationFeature.State) -> FartVent {
        guard let species = state.currentTank?.companionSpecies else { return .rear }
        return Self.fartVent(
            species: species,
            stage: species.growthStage(at: state.stageIndex)
        )
    }

    /// Schedules the matching `SKAction` once per non-nil edge of
    /// `state.activeReaction`. Keyed so the action doesn't restart per
    /// frame; cleared once the reducer dispatches `.reactionFinished`.
    ///
    /// The double-tap reaction uses `vent` for recoil and `speciesID` for plume selection.
    private func applyReaction(_ reaction: Reaction?, vent: FartVent, speciesID: String?) {
        guard let reaction else {
            // Reducer cleared the flag — drop the run key so the next tap
            // can schedule a fresh action, and remove any leftover keyed
            // action so a pathologically-late finish can't keep fighting
            // the swim that resumes this frame (clean handoff back to
            // per-frame motion). Normally the net-zero action has already
            // completed during the duration margin, making this a no-op.
            creatureNode.removeAction(forKey: CreatureReactionAnimation.actionKey)
            lastReactionRunKey = nil
            return
        }
        let key = "reaction.\(reaction.rawValue)"
        // Only schedule when the key changes — prevents per-tick restarts
        // while the reaction is still in flight.
        if lastReactionRunKey == key { return }
        lastReactionRunKey = key

        creatureNode.removeAction(forKey: CreatureReactionAnimation.actionKey)
        // The plume is a scene child released before the recoil starts, so it
        // stays where it left the creature. The animations themselves live in
        // `CreatureReactionAnimation`, shared with `CreatureShowcaseScene`.
        CreatureReactionAnimation.releasePlume(
            for: reaction, from: creatureNode, vent: vent, speciesID: speciesID, in: self
        )
        creatureNode.run(
            CreatureReactionAnimation.action(for: reaction, vent: vent),
            withKey: CreatureReactionAnimation.actionKey
        )
    }

    /// The per-stage transformation: a theme-tinted glow ring + one-shot
    /// bubble burst around the creature, the old sprite fading behind the
    /// glow, then the next stage's sprite cross-fading in at the **same
    /// resting size** (a ~1.1x scale-pop is a pure flourish that returns to
    /// scale 1.0 - never a per-stage size change). Scheduled once per
    /// advance (gated by `lastStageTransitionRunKey` per non-nil edge); the
    /// whole sequence fits inside `StageTransition.duration`, after which the
    /// reducer clears the flag and per-frame swim resumes.
    ///
    /// The flourish itself is `CreatureStageTransitionAnimation`, shared with
    /// onboarding's showcase so the first stage-up anybody sees is this one.
    /// It animates alpha and scale only, never position, so the creature can
    /// glide to a new rest point while it transforms - which is why the glow
    /// ring and the bubble burst are kept on it every tick by
    /// `pinTransitionFlourish` rather than left where they start.
    private func runStageTransition(texture: SKTexture, baseSize: CGSize, theme: SpeciesTheme) {
        // Scale the incoming stage sprite to the current tank size (the same
        // factor the resting creature uses) so the glow ring frames it at its
        // true on-screen size on a larger iPad tank.
        let scale = Self.creatureSceneScale(for: size)
        let displaySize = CGSize(width: baseSize.width * scale, height: baseSize.height * scale)
        let swap = SKAction.run { [weak self] in
            guard let self else { return }
            self.creatureNode.texture = texture
            self.creatureIntrinsicSize = baseSize
            self.applyCreatureDisplaySize()
        }
        let flourish = CreatureStageTransitionAnimation.play(
            on: creatureNode,
            in: self,
            ringRadius: CreatureStageTransitionAnimation.ringRadius(for: displaySize),
            tint: CreatureStageTransitionAnimation.tint(for: theme),
            swap: swap
        )
        transitionGlowNode = flourish.glow
        transitionBurstNode = flourish.burst
    }

    // MARK: - Bubble hold

    /// What a long press on the creature releases while it holds: a squid's ink, as on a
    /// showcase's hold, and bubbles from its vent for every other creature.
    static func holdPlume(speciesID: String?, vent: FartVent) -> CreatureReactionAnimation.Plume {
        CreatureReactionAnimation.Plume(speciesID: speciesID, vent: vent)
    }

    private func updateBubbleStream(isHolding: Bool, plume: CreatureReactionAnimation.Plume) {
        if let stream = bubbleStream, !isHolding || stream.plume != plume {
            stream.emitter.particleBirthRate = 0
            CreatureReactionAnimation.retireEmitter(stream.emitter)
            bubbleStream = nil
        }
        guard isHolding else { return }

        if bubbleStream == nil {
            let emitter = CreatureReactionAnimation.makePlumeStream(for: plume)
            emitter.targetNode = self
            addChild(emitter)
            bubbleStream = (plume, emitter)
        }
        if let stream = bubbleStream {
            CreatureReactionAnimation.positionEmitter(stream.emitter, beside: creatureNode, in: self, plume: stream.plume)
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
        guard gr.state == .ended else { return }
        #if DEBUG
        // Let UI tests open the details without having to catch the moving creature.
        if UITestLaunchArgument.creatureTouchAnywhere.isEnabled {
            store?.send(.creatureTapped)
            return
        }
        #endif
        guard touchHitsCreature(gr) else { return }
        store?.send(.creatureTapped)
    }

    @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
        guard gr.state == .ended, touchHitsCreature(gr) else { return }
        store?.send(.creatureDoubleTapped)
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        switch gr.state {
        case .began:
            #if DEBUG
            // Let UI tests press the scene without having to catch the moving creature.
            if UITestLaunchArgument.creatureTouchAnywhere.isEnabled {
                store?.send(.creatureLongPressed)
                return
            }
            #endif
            guard touchHitsCreature(gr) else { return }
            store?.send(.creatureLongPressed)
        case .ended, .cancelled:
            guard store?.state.isHoldingForBubbles == true else { return }
            store?.send(.creatureLongPressEnded)
        default:
            break
        }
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
