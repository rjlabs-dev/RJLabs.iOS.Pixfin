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
/// **What's intentionally not rendered yet (gated as no-op TODOs):**
/// - `Keyframe.parallaxLayerIDs` — v1 catalog populates none.
/// - `Keyframe.sceneryAssetIDs` — v1 catalog populates none.
/// - `Keyframe.lightingHint` — v1 ignores; future SKLightNode pass.
/// - `Tank.decorPlacements` — DecorStore work; not in scope.
/// - Real per-species sprite atlases — placeholder uses SF Symbol textures.
final class TankScene: SKScene {

    /// Weak so the scene doesn't keep the store alive past the SwiftUI
    /// view's lifetime. The wrapper view sets this on `onAppear`.
    weak var store: StoreOf<CreatureSimulationFeature>?

    // MARK: - Node graph

    private var creatureNode: SKSpriteNode!
    private var particleEmitter: SKEmitterNode?
    private var lastParticleKind: ParticleKind?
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

        setupCreature()

        // Long-press is a UIKit gesture rather than a SpriteKit touch
        // sequence because SKScene doesn't expose long-press detection
        // directly. minimumPressDuration matches the SwiftUI default
        // (~0.5s); the recognizer's `cancelsTouchesInView = false` lets
        // tap touches still reach `touchesEnded(_:with:)`.
        let longPress = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.4
        longPress.cancelsTouchesInView = false
        view.addGestureRecognizer(longPress)
    }

    /// Explicit sprite size in scene points (the "mature" / terminal-stage
    /// rendering size). Decoupled from the texture's intrinsic dimensions
    /// because SF Symbol images report bounding-box sizes much larger than
    /// their nominal `pointSize` (a 200pt "fish.fill" produces a
    /// multi-hundred-point image whose intrinsic size the sprite would
    /// otherwise adopt — the creature rendered as a half-screen blob).
    /// Combined with the per-stage scale (0.4 → 1.0) this lands at 80×64pt
    /// (stage 0) → 200×160pt (mature) — each growth-stage advance is a
    /// clearly visible size jump.
    private static let creatureSpriteSize = CGSize(width: 200, height: 160)

    /// Render the SF Symbol texture larger than the sprite size so the
    /// minified texture stays crisp under bilinear filtering. The actual
    /// sprite still draws at `creatureSpriteSize`.
    private static let creatureTextureRenderSize: CGFloat = 280

    /// Longest on-screen edge (scene points) for a real sprite at terminal
    /// scale, before the per-stage `setScale` (0.4 → 1.0) is applied. The
    /// sprite's own aspect ratio is preserved within this box so square
    /// (1024²) PNGs aren't squashed into the SF-Symbol-tuned 200×160.
    private static let creatureSpriteMaxDimension: CGFloat = 220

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
        creatureNode.size = Self.creatureSpriteSize
        creatureNode.zPosition = 10
        creatureNode.position = .zero
        addChild(creatureNode)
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
        }

        guard let state = store?.state else { return }

        applyParticles(state.activeKeyframe?.particleConfig)
        applyCreature(state, time: elapsed)
        applyReaction(state.activeReaction)

        // TODO: v1.1+ render parallax layers from
        //   `state.activeKeyframe?.parallaxLayerIDs` once journey content
        //   populates them (Titanic descent, kelp forest, etc.).
        // TODO: v1.1+ render scenery sprites from
        //   `state.activeKeyframe?.sceneryAssetIDs` for the same reason.
        // TODO: v1.1+ apply `state.activeKeyframe?.lightingHint` via an
        //   SKLightNode and per-node lit textures.
        // TODO: render `state.currentTank?.decorPlacements` once the
        //   DecorStore feature ships.
        // The gradient backdrop is rendered by the SwiftUI wrapper view
        // in a ZStack underneath this SpriteView — see CreatureSimulationView.
    }

    // MARK: - Apply helpers

    /// Swaps the emitter when `kind` changes (one alloc per kind, not per
    /// tick) and updates birth rate + speed from the per-tick intensity.
    private func applyParticles(_ config: ParticleConfig?) {
        guard let config else {
            particleEmitter?.removeFromParent()
            particleEmitter = nil
            lastParticleKind = nil
            return
        }
        if particleEmitter == nil || lastParticleKind != config.kind {
            particleEmitter?.removeFromParent()
            let emitter = ParticleEmitters.make(kind: config.kind)
            addChild(emitter)
            particleEmitter = emitter
            lastParticleKind = config.kind
        }
        // Birth rate ramps from 0 to ~120/sec across the 0...1 intensity
        // range — visible enough to read "more bubbles at later segments"
        // without flooding the scene.
        let intensity = max(0, min(1, config.intensity))
        particleEmitter?.particleBirthRate = CGFloat(intensity * 120)
        // Speed multiplier scales the configured per-kind base speed.
        particleEmitter?.particleSpeed = (particleEmitter?.particleSpeed ?? 30) * CGFloat(max(0.1, config.speed))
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
        // crossing advances the stage and must swap to the new sprite.
        let stage = species.growthStage(forWaterSegment: state.waterSegment)
        if lastSpeciesId != species.id || lastStageId != stage.id {
            let (texture, baseSize) = creatureTextureAndSize(species: species, stage: stage)
            creatureNode.texture = texture
            // Re-pin the sprite size — assigning `.texture` makes the
            // sprite re-adopt the new texture's intrinsic dimensions
            // (several hundred points for SF Symbols, 1024² for real
            // sprite PNGs). Without this re-pin the creature renders at
            // full texture size regardless of `setScale`.
            creatureNode.size = baseSize
            lastSpeciesId = species.id
            lastStageId = stage.id
        }

        // Discrete scale per water-bar segment. Drives size from
        // `waterSegment / waterSegmentsPerBar` directly (6 distinct sizes
        // for the 6 bar states 0/5…5/5) rather than from the named
        // `stageIndex / (stageCount - 1)` — the latter clamps at the
        // final named stage so 4/5 and 5/5 bars both render at full
        // mature size. Driving size from the raw segment instead means
        // each segment crossing produces a visible size jump and the
        // creature only reaches its terminal size when the bar fully
        // fills. With the 200×160pt sprite at scale 0.4 → 1.0 this
        // lands at 80×64pt (0/5) → 200×160pt (5/5).
        let segmentsPerBar = max(1, state.currentTank?.waterSegmentsPerBar ?? 1)
        let segmentNormalized = Double(state.waterSegment) / Double(segmentsPerBar)
        let clamped = max(0, min(1, segmentNormalized))
        let stageScale: CGFloat = 0.4 + 0.6 * CGFloat(clamped)

        // Per-frame swim math from the reducer's targets.
        let p = state.swimParams
        let phase = t * (2.0 * .pi / max(0.1, p.period))
        let dx = sin(phase) * p.amplitudeX
        let dy = cos(phase * 0.7) * p.amplitudeY
        let tilt = sin(phase) * p.rotationDeg
        let pulse = p.scalePulseAmplitude > 0
            ? CGFloat(sin(t * (2.0 * .pi / max(0.1, p.scalePulsePeriod))) * Double(p.scalePulseAmplitude))
            : 0

        creatureNode.position = CGPoint(x: p.baseX + dx, y: dy)
        creatureNode.zRotation = CGFloat(tilt * .pi / 180)
        creatureNode.setScale(stageScale + pulse)
    }

    /// Schedules the matching `SKAction` once per non-nil edge of
    /// `state.activeReaction`. Keyed so the action doesn't restart per
    /// frame; cleared once the reducer dispatches `.reactionFinished`.
    private func applyReaction(_ reaction: Reaction?) {
        guard let reaction else {
            // Reducer cleared the flag — drop the run key so the next tap
            // can schedule a fresh action.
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
            action = .sequence([
                .moveBy(x: 0, y: 40, duration: 0.18),
                .moveBy(x: 0, y: -40, duration: 0.42),
            ])
        case .dart:
            action = .sequence([
                .moveBy(x: 80, y: 0, duration: 0.12),
                .moveBy(x: -80, y: 0, duration: 0.28),
            ])
        case .bubbleBlow:
            // Visual proxy: a small scale pop. A short burst of extra
            // bubbles lands when the particle layer can spawn one-shot
            // emitter children (TODO).
            action = .sequence([
                .scale(by: 1.2, duration: 0.2),
                .scale(by: 1.0 / 1.2, duration: 0.6),
            ])
        }
        creatureNode.run(action, withKey: "reaction")
    }

    // MARK: - Touch dispatch

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let location = touches.first?.location(in: self) else { return }
        // Generous hit area — the placeholder sprite is small and the
        // user's finger is large; expand the creature's bounding box by
        // 1.5x for tap detection so taps near the creature still register.
        let frame = creatureNode.frame.insetBy(
            dx: -creatureNode.frame.width * 0.25,
            dy: -creatureNode.frame.height * 0.25
        )
        guard frame.contains(location) else { return }
        store?.send(.creatureTapped)
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        guard gr.state == .began, let view else { return }
        let viewLocation = gr.location(in: view)
        let sceneLocation = convertPoint(fromView: viewLocation)
        let frame = creatureNode.frame.insetBy(
            dx: -creatureNode.frame.width * 0.25,
            dy: -creatureNode.frame.height * 0.25
        )
        guard frame.contains(sceneLocation) else { return }
        store?.send(.creatureLongPressed)
    }

    // MARK: - Helpers

    /// Renders a tinted SF Symbol into an SKTexture for the creature node.
    /// Real per-species sprite atlases swap into this same code path
    /// without changing the surrounding logic — `species.imageAssetName`
    /// would resolve through `SKTexture(imageNamed:)` instead, with the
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
