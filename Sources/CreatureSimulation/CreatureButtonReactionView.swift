#if canImport(SpriteKit)
import Models
import SharedUI
import SpriteKit
import SwiftUI
import UIKit

/// A decorative button creature playing the tank's reactions automatically, with a pause
/// between each. There is no idle swim and no gesture recognizer: the surrounding button
/// owns every tap. Reduce Motion, disabled controls and an inactive scene hold the creature at
/// rest in the same scene; snapshots draw the resting sprite as an image.
/// Its render surface extends beyond the creature's layout slot so the plume can fade naturally.
public struct CreatureButtonReactionView: View {

    let species: Species
    let reduceMotion: Bool

    @State private var scene = CreatureButtonReactionScene()
    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.scenePhase) private var scenePhase

    public init(species: Species, reduceMotion: Bool) {
        self.species = species
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        Group {
            if let stage = species.growthStages.last,
               let image = CreatureSpriteAtlas.spriteImage(for: species, stage: stage) {
                GeometryReader { proxy in
                    if scenesEnabled {
                        let inset = CreatureButtonReactionLayout.drawingInset(for: proxy.size)
                        // Kept mounted whatever `shouldAnimate` says. A new SKView draws one
                        // opaque grey frame before its scene renders, so tearing the view down
                        // on every trip to the background (or Reduce Motion, or a disabled
                        // button) flashed a grey box over the button's end on the way back.
                        SpriteView(
                            scene: scene,
                            preferredFramesPerSecond: 30,
                            options: [.shouldCullNonVisibleNodes, .allowsTransparency]
                        )
                        // A SpriteView clips its own drawing. Expand the actual render surface
                        // while keeping this view's layout at the original creature-slot size.
                        .frame(
                            width: proxy.size.width + 2 * inset,
                            height: proxy.size.height + 2 * inset
                        )
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        .onAppear {
                            scene.configure(
                                image: image,
                                species: species,
                                stage: stage,
                                contentInset: inset
                            )
                            scene.isAnimating = shouldAnimate
                        }
                        .onChange(of: species) { _, _ in
                            scene.configure(
                                image: image,
                                species: species,
                                stage: stage,
                                contentInset: inset
                            )
                        }
                        .onChange(of: inset) { _, newInset in
                            scene.configure(
                                image: image,
                                species: species,
                                stage: stage,
                                contentInset: newInset
                            )
                        }
                        .onChange(of: shouldAnimate) { _, animate in
                            scene.isAnimating = animate
                        }
                        .onDisappear { scene.stop() }
                    } else {
                        let size = CreatureButtonReactionLayout.spriteSize(image: image.size, canvas: proxy.size)
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: size.width, height: size.height)
                            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    }
                }
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .resizable()
                    .scaledToFit()
                    .padding(5)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var shouldAnimate: Bool {
        scenesEnabled && !reduceMotion && !systemReduceMotion && isEnabled && scenePhase == .active
    }
}

private enum CreatureButtonReactionLayout {

    /// Leave enough transparent drawing space for the scaled plume to fade out
    /// naturally, including species whose bubbles vent above or below their sprite.
    static func drawingInset(for slot: CGSize) -> CGFloat {
        max(0, min(slot.width, slot.height)) * 1.2
    }

    static func contentSize(in canvas: CGSize, inset: CGFloat) -> CGSize {
        CGSize(width: max(0, canvas.width - 2 * inset), height: max(0, canvas.height - 2 * inset))
    }

    /// Roughly 40 pt inside a 50 pt slot. Leave room for travel and fit the sprite's
    /// diagonal too, so a square creature's full flip stays inside the button.
    static func spriteSize(image: CGSize, canvas: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return .zero }
        let side = max(0, min(canvas.width, canvas.height))
        let scale = min(
            side * 0.8 / image.width,
            side * 0.8 / image.height,
            side * 0.96 / hypot(image.width, image.height)
        )
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}

/// A small transparent scene with one creature and no touch handling, water or idle motion.
/// The actions and the plume come from the tank's shared animation definitions.
private final class CreatureButtonReactionScene: SKScene {

    private let creature = SKSpriteNode()
    private let effects = SKNode()
    private var imageSize: CGSize = .zero
    private var speciesID: String?
    private var vent: TankScene.FartVent = .rear
    private var contentInset: CGFloat = 0
    private var laidOutSize: CGSize = .zero
    private var needsLayout = true
    private var reactions: [Reaction] = []
    private var lastReaction: Reaction?
    private var lastUpdateTime: TimeInterval?
    private var clock: TimeInterval = 0
    private var nextReactionAt: TimeInterval = 0.8
    private var reactionEndsAt: TimeInterval?

    /// False draws the resting creature and plays nothing: Reduce Motion, a disabled
    /// button, or an inactive scene. Turning it off stops a reaction mid-way.
    var isAnimating = true {
        didSet {
            guard isAnimating != oldValue else { return }
            stop()
            needsLayout = true
        }
    }

    func configure(image: UIImage, species: Species, stage: GrowthStage, contentInset: CGFloat) {
        stop()
        imageSize = image.size
        speciesID = species.id
        vent = TankScene.fartVent(species: species, stage: stage)
        self.contentInset = contentInset
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        creature.texture = texture
        creature.zPosition = 1
        if effects.parent == nil { addChild(effects) }
        if creature.parent == nil { addChild(creature) }
        needsLayout = true
    }

    override func didMove(to view: SKView) {
        size = view.bounds.size
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = .clear
        lastUpdateTime = nil
    }

    override func willMove(from view: SKView) {
        stop()
    }

    override func update(_ currentTime: TimeInterval) {
        clock += TankScene.frameDelta(from: lastUpdateTime, to: currentTime)
        lastUpdateTime = currentTime
        if let view, size != view.bounds.size { size = view.bounds.size }
        guard size.width > 0, size.height > 0, imageSize.width > 0, imageSize.height > 0 else { return }

        if needsLayout || laidOutSize != size {
            creature.removeAllActions()
            effects.removeAllChildren()
            restorePose()
            // Size the creature from its original slot, not the expanded effects surface.
            creature.size = CreatureButtonReactionLayout.spriteSize(image: imageSize, canvas: contentSize)
            laidOutSize = size
            needsLayout = false
            reactionEndsAt = nil
            nextReactionAt = clock + 0.8
        }

        guard isAnimating else { return }

        if let end = reactionEndsAt, clock >= end {
            creature.removeAction(forKey: CreatureReactionAnimation.actionKey)
            restorePose()
            reactionEndsAt = nil
        }
        if reactionEndsAt == nil, clock >= nextReactionAt { playNextReaction() }
    }

    /// Stop immediately on backgrounding, disappearance or a change to Reduce Motion.
    /// Reappearance starts with a resting creature, without catching up missed animations.
    func stop() {
        creature.removeAllActions()
        effects.removeAllChildren()
        restorePose()
        reactionEndsAt = nil
        lastUpdateTime = nil
        clock = 0
        nextReactionAt = 0.8
        reactions = []
        lastReaction = nil
    }

    private func restorePose() {
        creature.position = .zero
        creature.zRotation = 0
        creature.xScale = 1
        creature.yScale = 1
    }

    private var contentSize: CGSize {
        CreatureButtonReactionLayout.contentSize(in: size, inset: contentInset)
    }

    private func playNextReaction() {
        // Shuffle a complete deck, so all nine single-tap reactions and the double-tap
        // plume appear over time. Avoid repeating a reaction across deck boundaries.
        if reactions.isEmpty {
            reactions = (Reaction.tapReactions + [.fart]).shuffled()
            if reactions.last == lastReaction, reactions.count > 1 {
                reactions.swapAt(0, reactions.count - 1)
            }
        }
        guard let reaction = reactions.popLast() else { return }
        lastReaction = reaction
        let side = min(contentSize.width, contentSize.height)
        CreatureReactionAnimation.releasePlume(
            for: reaction, from: creature, vent: vent, speciesID: speciesID, in: effects, scale: side / 250
        )
        creature.run(
            // An 80 pt tank dart becomes 3.2 pt inside a 50 pt button slot.
            CreatureReactionAnimation.action(for: reaction, vent: vent, movementScale: side / 1_250),
            withKey: CreatureReactionAnimation.actionKey
        )
        let duration = reaction.duration.components
        let seconds = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
        reactionEndsAt = clock + seconds
        nextReactionAt = clock + seconds + Double.random(in: 2.5...4)
    }
}
#endif
