#if canImport(SpriteKit)
import Models
import SharedUI
import SpriteKit
import SwiftUI
import UIKit

/// A few creatures floating and reacting to touch the way the tank's creature does,
/// for a surface that shows creatures with no tank behind them - onboarding's naming
/// and meet pages, the commit page's tank, and the tank in page one's drawn iPhone.
///
/// **The motion and the reactions are the tank's, not a copy of them.** Each creature
/// idles on `TankScene.swimPose` with its species' `SwimParams`; a tap plays a random
/// `Reaction.tapReactions` entry through the same `CreatureReactionAnimation` the tank
/// runs. A double tap releases the tank's species-specific plume. A reaction freezes
/// that creature's swim for `reaction.duration` and hands control back through
/// `TankScene.decayed`, so it resumes from the pose it paused in. A tap on a creature
/// that is already reacting is dropped, which is the tank reducer's rule too.
///
/// **The eel carries its crackle.** A species the tank wraps in an electric aura is
/// wrapped here in the same one, mounted and sized by the tank's own
/// `TankScene.mountElectricAura` and `electricAuraField(around:)`, and pinned to the
/// creature through its reactions as well as its swim. Under Reduce Motion it is the
/// tank's calm variant: a permanent crackle is a flashing light, so what drops is the
/// flicker, not the field.
///
/// **It grows the way the tank grows.** Hand it the same creatures with a later stage
/// and it plays the tank's stage-up on that creature - the glow ring, the bubble
/// burst and the cross-fade, through the same `CreatureStageTransitionAnimation` the
/// tank runs - instead of rebuilding the scene. `stageTransitionTimeScale` shortens
/// the beats for a surface that cannot wait the tank's second. Anything else changing
/// rebuilds the scene, and a creature built at a stage simply appears at it.
///
/// **Handed an earlier stage, it swaps at once**, with no ring, no bubbles and no fade:
/// growing down is not an event. A caller that moves on to a later stage out of sight - the
/// paywall showcase cutting from one scene to the next - asks for the same with
/// `growsInPlace: false`, so the stages between are not played as stage-ups in sight. Onboarding's meet page is where that happens, as the
/// reader drags its bar back. A stage-up still playing gives way, so its later stage
/// never lands after the earlier one.
///
/// **It can be handed a reaction as well as tapped for one.** A `Cue` plays its reaction
/// once on every creature each time its id changes, through the same
/// `CreatureReactionAnimation` a tap runs, and reports no gesture: nobody touched it. It
/// waits for creatures laid out to play on, so a cue handed in before the scene's first
/// frame plays on it, and one arriving while a creature reacts or grows is dropped for that
/// creature, as a tap would be. The commit page uses a continuous plume for its hold.
///
/// **What the tank has that this does not.** No reducer: the reaction lifecycle is
/// scene-local, because nothing here is state anything else reads - the stage it is
/// handed is the caller's. No far-plane depth layer or creature detail sheet.
/// The caller handles any sound for its cues.
///
/// **It has no pause, deliberately.** It had one, and a scene paused before it had
/// drawn stayed blank: onboarding paused its pages more than one from the screen, and
/// a page that started two from the first showed a grey box where its creatures should
/// have been, even once it was the page on screen. What pausing saved was a few sprites
/// drawn for nobody.
///
/// **Transparent**, like the tank's creature scene: it draws only the creatures, so
/// mount it over something.
///
/// **Motion needs room.** A dart travels 80 pt, a plume rises well above its creature
/// and an eel's sparks reach well past its body, and a `SpriteView` clips to its own
/// bounds. `contentInsets` is that room:
/// the creatures lay out in the area inside the insets, and the scene draws across
/// the whole view.
///
/// **Snapshots draw the resting pose.** A `SpriteView` renders nothing through the
/// offscreen capture, so with `pixfinCreatureScenesEnabled` off this lays the same
/// sprites out at rest in SwiftUI, from `CreatureShowcaseLayout`, which the scene
/// lays them out from too.
///
/// **A clip is handed in, not put round it** (`clip`), for a surface that cuts its
/// creatures off by a path that moves: the tour's commit page, whose rising water
/// hides the companion's top until it is under the surface. SwiftUI does not clip a
/// `SpriteView` by a moving path - the companion kept a cut of its own at a line that
/// never moved, and showed above the surface - so the scene masks its own view to it
/// (`SceneClip`), and the resting pose takes it as a plain SwiftUI clip.
public struct CreatureShowcaseView: View {

    /// One creature and where it floats.
    public struct Creature: Equatable, Sendable {
        public let species: Species
        public let stage: GrowthStage
        /// Where the creature rests, in unit coordinates of the content area (origin
        /// top-left, y down). It is drawn aspect-fit into this rect and swims around
        /// its centre.
        public let frame: CGRect
        public let variantID: String?

        public init(species: Species, stage: GrowthStage, frame: CGRect, variantID: String? = nil) {
            self.species = species
            self.stage = stage
            self.frame = frame
            self.variantID = variantID
        }

        fileprivate var spriteImage: UIImage? {
            CreatureSpriteAtlas.spriteImage(for: species, stage: stage, variantID: variantID)
        }
    }

    /// The touch a creature answered. The raw values are analytics tokens, so keep
    /// them stable.
    public enum Gesture: String, Sendable, CaseIterable {
        case tap
        case doubleTap = "double_tap"
    }

    /// A reaction handed to the creatures rather than tapped for: played once on every
    /// creature each time `id` changes. The caller decides when, and so whether it plays at
    /// all - under Reduce Motion, say, by handing none.
    public struct Cue: Equatable, Sendable {
        /// What makes a cue a new one. The same id handed in again plays nothing.
        public let id: Int
        public let reaction: Reaction

        public init(id: Int, reaction: Reaction) {
            self.id = id
            self.reaction = reaction
        }
    }

    private let creatures: [Creature]
    private let contentInsets: EdgeInsets
    private let reduceMotion: Bool
    private let stageTransitionTimeScale: Double
    private let growsInPlace: Bool
    private let cue: Cue?
    private let emitsPlume: Bool
    private let celebratesCompletion: Bool
    private let swimsOffscreen: Bool
    private let clip: SceneClip?
    private let onReady: @MainActor () -> Void
    private let onSwamOffscreen: @MainActor () -> Void
    private let onGesture: @MainActor (Creature, Gesture) -> Void

    /// Held across redraws so the SpriteKit world is not rebuilt on every SwiftUI
    /// update, the same reason `CreatureSimulationView` holds its `TankScene`.
    @State private var scene = CreatureShowcaseScene()

    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled

    /// - Parameters:
    ///   - creatures: What floats, and where.
    ///   - contentInsets: Room left clear around the layout for the creatures to move
    ///     into. The view's own frame includes it.
    ///   - reduceMotion: The Reduce Motion setting, observed by the caller and passed
    ///     as a value, the way the tank's scene is handed it. It calms the electric
    ///     crackle of a creature that carries one.
    ///   - stageTransitionTimeScale: How long a stage-up takes, as a share of the
    ///     tank's. 1 plays it at the tank's pace.
    ///   - growsInPlace: Whether a later stage plays the tank's stage-up, as it does by
    ///     default, or swaps in at once like an earlier one. Read when the stages change.
    ///   - cue: A reaction to play once on every creature, again whenever its id
    ///     changes. `nil` plays nothing. Ignored on the snapshot path, which draws the
    ///     creatures at rest.
    ///   - emitsPlume: Whether each creature is releasing its continuous plume.
    ///   - celebratesCompletion: Plays the stage-up halo and bubble burst once.
    ///     Reduce Motion shows the halo still.
    ///   - swimsOffscreen: Sends the creatures to the right with bubbles drifting behind them.
    ///   - clip: Where the view is cut off (`SceneClip`), in unit coordinates of the
    ///     whole view, insets included. `nil` cuts nothing off. For a clip that moves,
    ///     hand it here rather than putting a `clipShape` round this view.
    ///   - onReady: Called once, on the scene's first frame with its creatures laid
    ///     out, so a caller timing something against them starts when they are on
    ///     screen rather than when the view was built. A cold launch can put a few
    ///     hundred milliseconds between the two. Never called on the snapshot path,
    ///     which has no scene.
    ///   - onSwamOffscreen: Called when the creatures and their bubbles have cleared the scene.
    ///   - onGesture: Told about every tap and double tap that lands on a creature,
    ///     including one dropped because that creature was already reacting or
    ///     growing.
    public init(
        creatures: [Creature],
        contentInsets: EdgeInsets = EdgeInsets(),
        reduceMotion: Bool,
        stageTransitionTimeScale: Double = 1,
        growsInPlace: Bool = true,
        cue: Cue? = nil,
        emitsPlume: Bool = false,
        celebratesCompletion: Bool = false,
        swimsOffscreen: Bool = false,
        clip: SceneClip? = nil,
        onReady: @escaping @MainActor () -> Void = {},
        onSwamOffscreen: @escaping @MainActor () -> Void = {},
        onGesture: @escaping @MainActor (Creature, Gesture) -> Void = { _, _ in }
    ) {
        self.creatures = creatures
        self.contentInsets = contentInsets
        self.reduceMotion = reduceMotion
        self.stageTransitionTimeScale = stageTransitionTimeScale
        self.growsInPlace = growsInPlace
        self.cue = cue
        self.emitsPlume = emitsPlume
        self.celebratesCompletion = celebratesCompletion
        self.swimsOffscreen = swimsOffscreen
        self.clip = clip
        self.onReady = onReady
        self.onSwamOffscreen = onSwamOffscreen
        self.onGesture = onGesture
    }

    public var body: some View {
        if scenesEnabled {
            SpriteView(
                scene: scene,
                preferredFramesPerSecond: 60,
                // `.allowsTransparency` has to be here at init, for the reason
                // `CreatureSimulationView` records: set later, the view renders opaque.
                options: [.shouldCullNonVisibleNodes, .allowsTransparency]
            )
            .onAppear {
                configureScene()
                scene.clip = clip
                scene.emitsPlume = emitsPlume
                scene.celebratesCompletion = celebratesCompletion
                scene.onSwamOffscreen = onSwamOffscreen
                scene.swimsOffscreen = swimsOffscreen
            }
            .onChange(of: creatures) { configureScene() }
            // A caller can size the room from its own layout, as onboarding's growth
            // page does, so the insets can settle after the scene first appears.
            .onChange(of: contentInsets) { configureScene() }
            .onChange(of: reduceMotion) { configureScene() }
            .onChange(of: cue) { configureScene() }
            .onChange(of: emitsPlume) { scene.emitsPlume = emitsPlume }
            .onChange(of: celebratesCompletion) { scene.celebratesCompletion = celebratesCompletion }
            .onChange(of: swimsOffscreen) { scene.swimsOffscreen = swimsOffscreen }
            // Straight onto the scene's view, in the pass that moved it, so the creature
            // is cut off where the SwiftUI drawing beside it is on the same frame.
            .onChange(of: clip) { scene.clip = clip }
        } else {
            restingPose
                .clipped(to: clip)
                .opacity(swimsOffscreen ? 0 : 1)
                .onChange(of: swimsOffscreen, initial: true) {
                    if swimsOffscreen { onSwamOffscreen() }
                }
        }
    }

    private func configureScene() {
        let creatures = creatures
        let onGesture = onGesture
        scene.configure(
            creatures: creatures,
            contentInsets: contentInsets,
            reduceMotion: reduceMotion,
            stageTransitionTimeScale: stageTransitionTimeScale,
            growsInPlace: growsInPlace,
            cue: cue,
            onReady: onReady
        ) { index, gesture in
            guard creatures.indices.contains(index) else { return }
            onGesture(creatures[index], gesture)
        }
    }

    /// The snapshot path: every creature at rest where the scene would rest it.
    private var restingPose: some View {
        GeometryReader { geometry in
            let content = CreatureShowcaseLayout.contentRect(in: geometry.size, insets: contentInsets)
            ForEach(creatures.indices, id: \.self) { index in
                let creature = creatures[index]
                if let sprite = creature.spriteImage {
                    let rest = CreatureShowcaseLayout.restingRect(for: sprite.size, frame: creature.frame, in: content)
                    Image(uiImage: sprite)
                        .resizable()
                        .frame(width: rest.width, height: rest.height)
                        .position(x: rest.midX, y: rest.midY)
                }
            }
        }
    }

    /// How far from a creature's centre its stage-up ring reaches, glow included, when
    /// it blooms to `bloom` times its starting radius around a creature resting at
    /// `size`. What a caller sizes `contentInsets` against, since the scene clips at its
    /// edges and the ring blooms only as far as they leave room for.
    public static func stageUpReach(forCreatureSize size: CGSize, bloom: CGFloat) -> CGFloat {
        let radius = CreatureStageTransitionAnimation.ringRadius(for: size)
        return (radius + CreatureStageTransitionAnimation.ringOverhang(radius: radius)) * bloom
    }

    /// The longest edge the tank draws its creature at on a screen `size` big, for a surface
    /// that pictures the tank: onboarding's first page, whose drawn iPhone shows the tank's
    /// creature at the tank's own size rather than at a size of its own.
    public static func tankCreatureLongestEdge(onScreenOfSize size: CGSize) -> CGFloat {
        TankScene.creatureLongestEdge(inSceneOfSize: size)
    }

    /// How far the tank's float carries a creature of `species` from where it rests, either
    /// way along each axis: the room a caller leaves it in `contentInsets` where the view is
    /// barely larger than its creature - the paywall's walk page, whose tank is a little over
    /// a hundred points - so it floats in the water rather than against the glass. Read off
    /// the swim the scene gives the creature, so the room cannot drift from the motion.
    ///
    /// **The float is the same number of points whatever the creature's size.** Under about
    /// ten points a drift reads as a sprite stuck to the glass rather than a creature in water
    /// (`SwimParams.minimumVisibleExcursion`), so in a small view the room it takes is a large
    /// share of the view, where on the tank it is nothing.
    ///
    /// The float's travel only: the bell-pulse and the tilt add a point or two at the
    /// creature's edges, which the water a caller rests it in already covers.
    public static func floatReach(of species: Species, reduceMotion: Bool) -> CGSize {
        let swim = CreatureShowcaseScene.swimParams(for: species, reduceMotion: reduceMotion)
        return CGSize(width: abs(swim.baseX) + swim.amplitudeX, height: swim.amplitudeY)
    }

    /// The smallest rect holding every creature at rest in a layout of `size` with no
    /// insets: where the animals actually are, which is rarely the whole of the space
    /// they are laid out in. A creature whose sprite has not shipped draws nothing, so
    /// it takes no room, and with none drawn this is `CGRect.null`.
    public static func restingBounds(of creatures: [Creature], in size: CGSize) -> CGRect {
        let content = CGRect(origin: .zero, size: size)
        return creatures.reduce(CGRect.null) { bounds, creature in
            guard let sprite = creature.spriteImage else {
                return bounds
            }
            return bounds.union(CreatureShowcaseLayout.restingRect(for: sprite.size, frame: creature.frame, in: content))
        }
    }
}

// MARK: - Layout

/// Where each creature rests. Shared by the live scene and the snapshot fallback, so
/// the two cannot put a creature in different places.
enum CreatureShowcaseLayout {

    /// The area the creatures' unit frames lay out in: the view's bounds less the
    /// insets left clear for motion.
    static func contentRect(in bounds: CGSize, insets: EdgeInsets) -> CGRect {
        CGRect(
            x: insets.leading,
            y: insets.top,
            width: max(0, bounds.width - insets.leading - insets.trailing),
            height: max(0, bounds.height - insets.top - insets.bottom)
        )
    }

    /// A creature's unit frame, in the view's coordinates (origin top-left, y down).
    static func slot(for unitFrame: CGRect, in content: CGRect) -> CGRect {
        CGRect(
            x: content.minX + unitFrame.minX * content.width,
            y: content.minY + unitFrame.minY * content.height,
            width: unitFrame.width * content.width,
            height: unitFrame.height * content.height
        )
    }

    /// The largest size with `imageSize`'s proportions that fits `slot`: aspect-fit,
    /// which is what the fallback's resizable image is framed to as well.
    static func restingSize(for imageSize: CGSize, in slot: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, slot.width > 0, slot.height > 0 else {
            return .zero
        }
        let scale = min(slot.width / imageSize.width, slot.height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    /// Where a creature rests in `content`: its sprite aspect-fit into its slot and
    /// centred there, which is where the scene rests it too.
    static func restingRect(for imageSize: CGSize, frame unitFrame: CGRect, in content: CGRect) -> CGRect {
        let slot = Self.slot(for: unitFrame, in: content)
        let size = restingSize(for: imageSize, in: slot.size)
        return CGRect(
            x: slot.midX - size.width / 2,
            y: slot.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }
}

// MARK: - Scene

/// The live half of `CreatureShowcaseView`: one sprite node per creature, each on its
/// own swim clock. Main-actor-isolated through `SKScene`, like `TankScene`.
final class CreatureShowcaseScene: SKScene {

    typealias GestureHandler = @MainActor (Int, CreatureShowcaseView.Gesture) -> Void

    private var creatures: [CreatureShowcaseView.Creature] = []
    private var contentInsets = EdgeInsets()
    private var reduceMotion = false
    private var stageTransitionTimeScale: Double = 1
    private var onGesture: GestureHandler?
    private var onReady: (@MainActor () -> Void)?
    /// Set once `onReady` has been called, which is once per scene.
    private var didReportReady = false
    /// A cue handed in and not played yet, waiting for creatures laid out to play on.
    private var pendingCue: CreatureShowcaseView.Cue?
    /// The id of the last cue played or queued, so a cue plays once however often the view
    /// configures the scene with it.
    private var lastCueID: Int?

    /// Where the scene is cut off (`SceneClip`), put on its view's layer as it is set
    /// rather than on the next frame, so it lands on the frame the SwiftUI drawing it
    /// follows does.
    var clip: SceneClip? {
        didSet {
            guard clip != oldValue, let view else { return }
            applyClip(on: view)
        }
    }
    /// The bounds the clip was last put on at, so a view that resizes has it put on
    /// again at its new size.
    private var clipBounds: CGRect?

    private var swimmers: [Swimmer] = []
    private var needsRebuild = false
    var emitsPlume = false
    var celebratesCompletion = false
    private var didCelebrateCompletion = false
    var swimsOffscreen = false {
        didSet {
            guard swimsOffscreen != oldValue else { return }
            departureStartedAt = nil
            didFinishDeparture = false
            for swimmer in swimmers { stopPlumeStream(for: swimmer) }
        }
    }
    var onSwamOffscreen: (@MainActor () -> Void)?
    private var departureStartedAt: TimeInterval?
    private var didFinishDeparture = false
    private static let departureDuration: TimeInterval = 1.15
    private static let bubbleEmissionDuration: TimeInterval = 0.9
    private static let bubbleLifetime: CGFloat = 0.55
    private static let bubbleLifetimeRange: CGFloat = 0.15

    /// The scene size the creatures were last laid out for, so a resize re-lays them
    /// and an ordinary frame does not.
    private var laidOutSize: CGSize = .zero

    /// Measured frame to frame and clamped, exactly as the tank's clocks are, so a
    /// stalled frame, or a scene drawn again after a gap, cannot jump a creature.
    private var lastUpdateTime: TimeInterval?
    private var sceneClock: TimeInterval = 0

    private var recognizers: [UIGestureRecognizer] = []

    /// One creature's node and the state its motion is derived from.
    @MainActor
    private final class Swimmer {
        /// Position in `creatures`, which is how a gesture is reported back.
        let index: Int
        let speciesID: String
        let node: SKSpriteNode
        /// The creature's electric crackle, for the one species that carries one.
        /// A scene child rather than the node's, as in the tank, so it never takes on
        /// the swim's rotation or its scale pulse.
        let aura: SKEmitterNode?
        var plumeStream: SKEmitterNode?
        /// The current stage's sprite size, and where that sprite vents its plume.
        /// Both change when the creature grows.
        var imageSize: CGSize
        let frame: CGRect
        let swim: SwimParams
        var vent: TankScene.FartVent
        var plume: CreatureReactionAnimation.Plume { .init(speciesID: speciesID, vent: vent) }
        /// An offset into the swim cycle, so neighbours do not bob in lockstep.
        let phase: TimeInterval

        var rest: CGPoint = .zero
        /// Held still while a reaction or a stage-up owns the node, the tank's rule.
        var swimClock: TimeInterval = 0
        var reaction: Reaction?
        var reactionEndsAt: TimeInterval = 0
        /// When the stage-up playing on the node ends; in the past when none is.
        var growthEndsAt: TimeInterval = 0
        /// The last stage-up's glow ring, so a swap back to an earlier stage can fade it
        /// rather than leave it blooming around a creature that did not grow.
        var stageUpGlow: SKShapeNode?
        var completionHalo: SKShapeNode?
        var wasFrozen = false
        var residual = TankScene.SwimPose(position: .zero, rotation: 0, scale: 0)

        init(
            index: Int,
            speciesID: String,
            node: SKSpriteNode,
            aura: SKEmitterNode?,
            imageSize: CGSize,
            frame: CGRect,
            swim: SwimParams,
            vent: TankScene.FartVent,
            phase: TimeInterval
        ) {
            self.index = index
            self.speciesID = speciesID
            self.node = node
            self.aura = aura
            self.imageSize = imageSize
            self.frame = frame
            self.swim = swim
            self.vent = vent
            self.phase = phase
        }
    }

    /// How far each creature starts into its swim cycle relative to the one before it.
    private static let phaseStep: TimeInterval = 0.9

    /// How quickly a stage-up's ring fades when a swap back cuts it short: quick, so it
    /// reads as the flourish being called off rather than as a second one.
    private static let cutShortGlowFade: TimeInterval = 0.15

    /// Which way a creature's stage moved from one configuration to the next.
    /// Whether a stage change plays the tank's stage-up, or swaps the new stage in at once: only
    /// a later stage plays it, and only where the caller lets it grow in place - not where it
    /// moved on to that stage out of sight, as the paywall showcase does on a cut.
    static func playsStageUp(_ step: StageStep, growsInPlace: Bool) -> Bool {
        step == .forward && growsInPlace
    }

    enum StageStep: Equatable, Sendable {
        /// On to a later stage, which plays the tank's stage-up.
        case forward
        /// Back to an earlier stage, which swaps at once.
        case back
    }

    func configure(
        creatures: [CreatureShowcaseView.Creature],
        contentInsets: EdgeInsets,
        reduceMotion: Bool,
        stageTransitionTimeScale: Double,
        growsInPlace: Bool = true,
        cue: CreatureShowcaseView.Cue?,
        onReady: @escaping @MainActor () -> Void,
        onGesture: @escaping GestureHandler
    ) {
        self.onGesture = onGesture
        self.onReady = onReady
        self.stageTransitionTimeScale = stageTransitionTimeScale
        // Before the guard below: a cue can change with nothing else changing. It plays on the
        // next frame that has creatures laid out to play on (`update`).
        if let cue = Self.cueToQueue(cue, lastCueID: lastCueID) {
            pendingCue = cue
            lastCueID = cue.id
        }
        guard
            creatures != self.creatures
                || contentInsets != self.contentInsets
                || reduceMotion != self.reduceMotion
        else { return }

        // Only stages changed, on creatures already on screen: grow them in place, as
        // the tank does, or swap one back to an earlier stage at once. A creature that
        // has not been built yet is simply built at its new stage - nobody saw the old
        // one to watch it change.
        if !needsRebuild,
           contentInsets == self.contentInsets,
           reduceMotion == self.reduceMotion,
           let changes = Self.stageChanges(from: self.creatures, to: creatures) {
            self.creatures = creatures
            for change in changes {
                if Self.playsStageUp(change.step, growsInPlace: growsInPlace) {
                    grow(creatureAt: change.index, to: change.stage)
                } else {
                    swapBack(creatureAt: change.index, to: change.stage)
                }
            }
            return
        }

        self.creatures = creatures
        self.contentInsets = contentInsets
        // A Reduce Motion change swaps an aura for its calm variant, which is a
        // different emitter, so it rebuilds like any other change. It is rare enough
        // that restarting the swim clocks with it costs nothing anyone sees.
        self.reduceMotion = reduceMotion
        needsRebuild = true
    }

    /// The cue to queue when the view hands in `cue`: the cue itself when its id is not the
    /// last one queued, and nil when it is - or when there is no cue. So a cue plays once
    /// however often the view configures the scene, and handing the same id again plays
    /// nothing; a new id plays again.
    static func cueToQueue(
        _ cue: CreatureShowcaseView.Cue?,
        lastCueID: Int?
    ) -> CreatureShowcaseView.Cue? {
        guard let cue, cue.id != lastCueID else { return nil }
        return cue
    }

    /// The creatures whose stage moved between `old` and `new`, and which way, or nil
    /// when anything else moved - a creature added, removed, reordered, swapped for
    /// another species, recoloured or given another frame - which the scene answers by rebuilding.
    /// An empty list means nothing changed at all.
    ///
    /// **Back is an earlier place in the species' own ladder.** A stage the ladder does
    /// not hold is read as forward, the one way the scene knew before it could go back.
    static func stageChanges(
        from old: [CreatureShowcaseView.Creature],
        to new: [CreatureShowcaseView.Creature]
    ) -> [(index: Int, stage: GrowthStage, step: StageStep)]? {
        guard old.count == new.count else { return nil }
        var changes: [(index: Int, stage: GrowthStage, step: StageStep)] = []
        for (index, (before, after)) in zip(old, new).enumerated() {
            guard
                before.species.id == after.species.id,
                before.variantID == after.variantID,
                before.frame == after.frame
            else { return nil }
            if before.stage != after.stage {
                let ladder = after.species.growthStages
                let step: StageStep
                if let from = ladder.firstIndex(of: before.stage),
                   let to = ladder.firstIndex(of: after.stage),
                   to < from {
                    step = .back
                } else {
                    step = .forward
                }
                changes.append((index, after.stage, step))
            }
        }
        return changes
    }

    // MARK: Lifecycle

    override func didMove(to view: SKView) {
        // `SpriteView` does not size the scene to its view on its own; see
        // `TankScene.didMove(to:)`.
        size = view.bounds.size
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = .clear
        installRecognizers(on: view)
        applyClip(on: view)
    }

    override func willMove(from view: SKView) {
        for recognizer in recognizers {
            view.removeGestureRecognizer(recognizer)
        }
        recognizers = []
    }

    override func update(_ currentTime: TimeInterval) {
        let delta = TankScene.frameDelta(from: lastUpdateTime, to: currentTime)
        lastUpdateTime = currentTime
        sceneClock += delta

        if let view, size != view.bounds.size {
            size = view.bounds.size
        }
        if clip != nil, let view, view.bounds != clipBounds {
            applyClip(on: view)
        }
        if needsRebuild {
            rebuildSwimmers()
        }
        if laidOutSize != size {
            layoutSwimmers()
        }
        let departureTime = timeSinceDepartureStarted()
        let progress = min(1, (departureTime ?? 0) / Self.departureDuration)
        let departureOffset = size.width * CGFloat(progress * progress)
        for swimmer in swimmers {
            advance(swimmer, by: delta, departureOffset: departureOffset)
            // After `advance` and outside it, the tank's order: the aura pins to this
            // frame's position, and keeps tracking through a reaction, while an
            // `SKAction` moves the creature and the swim math is frozen.
            pinElectricAura(of: swimmer)
            updatePlumeStream(for: swimmer, departureTime: departureTime)
        }
        updateCompletionFlourish()
        // After the layout and the swim, so a cue plays from where each creature is this frame:
        // a creature built this frame has no position until its first swim frame places it, and
        // a reaction freezes the swim, so a cue played before that would loop from the scene's
        // middle.
        if let cue = pendingCue, laidOutSize == size, size.width > 0, size.height > 0 {
            pendingCue = nil
            for swimmer in swimmers {
                play(cue.reaction, on: swimmer)
            }
        }
        // Last, once this frame has laid the creatures out where they will be drawn.
        if !didReportReady, laidOutSize == size, size.width > 0, size.height > 0 {
            didReportReady = true
            onReady?()
        }
        let lastBubble = Self.bubbleEmissionDuration + Double(Self.bubbleLifetime + Self.bubbleLifetimeRange)
        if let departureTime, !didFinishDeparture,
           reduceMotion || departureTime >= max(Self.departureDuration, lastBubble) {
            didFinishDeparture = true
            onSwamOffscreen?()
        }
    }

    private func timeSinceDepartureStarted() -> TimeInterval? {
        guard swimsOffscreen, size.width > 0, size.height > 0 else { return nil }
        let startedAt = departureStartedAt ?? sceneClock
        departureStartedAt = startedAt
        return sceneClock - startedAt
    }

    /// Puts `clip` on the view's layer at its bounds, or takes it off.
    private func applyClip(on view: SKView) {
        SceneClip.apply(clip, to: view)
        clipBounds = view.bounds
    }

    // MARK: Nodes

    private func rebuildSwimmers() {
        needsRebuild = false
        for swimmer in swimmers {
            swimmer.node.removeFromParent()
            swimmer.completionHalo?.removeFromParent()
            // Sparks already shed live in the scene rather than on the emitter, so
            // they finish their short lives instead of vanishing mid-arc.
            swimmer.aura?.removeFromParent()
            stopPlumeStream(for: swimmer)
        }
        swimmers = creatures.enumerated().compactMap { index, creature in
            guard let sprite = creature.spriteImage else {
                return nil
            }
            let texture = SKTexture(image: sprite)
            texture.filteringMode = .linear
            let node = SKSpriteNode(texture: texture)
            node.zPosition = 10
            addChild(node)
            let aura = TankScene.emitsElectricAura(species: creature.species)
                ? TankScene.mountElectricAura(reduceMotion: reduceMotion, in: self, inFrontOf: node)
                : nil
            return Swimmer(
                index: index,
                speciesID: creature.species.id,
                node: node,
                aura: aura,
                imageSize: sprite.size,
                frame: creature.frame,
                swim: Self.swimParams(for: creature.species, reduceMotion: reduceMotion),
                vent: TankScene.fartVent(species: creature.species, stage: creature.stage),
                phase: TimeInterval(index) * Self.phaseStep
            )
        }
        laidOutSize = .zero
    }

    private func updatePlumeStream(for swimmer: Swimmer, departureTime: TimeInterval?) {
        let isEmitting = departureTime.map { $0 < Self.bubbleEmissionDuration } ?? emitsPlume
        guard isEmitting, !reduceMotion else {
            stopPlumeStream(for: swimmer)
            return
        }
        let plume: CreatureReactionAnimation.Plume = departureTime == nil ? swimmer.plume : .bubbles(.rear)
        let stream: SKEmitterNode
        if let existingStream = swimmer.plumeStream {
            stream = existingStream
        } else {
            stream = CreatureReactionAnimation.makePlumeStream(for: plume)
            if departureTime != nil {
                stream.particleBirthRate = 32
                stream.particlePositionRange = CGVector(dx: 10, dy: 22)
                stream.particleLifetime = Self.bubbleLifetime
                stream.particleLifetimeRange = Self.bubbleLifetimeRange
                stream.particleScale = 1.1
                stream.particleScaleRange = 0.55
                stream.particleAlpha = 0.85
                stream.particleAlphaSpeed = -1.2
            }
            swimmer.plumeStream = stream
            stream.targetNode = self
            addChild(stream)
        }
        CreatureReactionAnimation.positionEmitter(stream, beside: swimmer.node, in: self, plume: plume)
    }

    private func stopPlumeStream(for swimmer: Swimmer) {
        guard let stream = swimmer.plumeStream else { return }
        stream.particleBirthRate = 0
        CreatureReactionAnimation.retireEmitter(stream)
        swimmer.plumeStream = nil
    }

    /// A creature's swim: the tank's idle for its species. `CreatureShowcaseView.floatReach`
    /// reads it too, so the room a caller leaves a creature is the room its swim takes.
    static func swimParams(for species: Species, reduceMotion: Bool) -> SwimParams {
        SwimParams.interpolated(
            fraction: 0,
            archetype: MotionArchetype.archetype(for: species),
            reduceMotion: reduceMotion
        )
    }

    private func layoutSwimmers() {
        laidOutSize = size
        guard size.width > 0, size.height > 0 else { return }
        let content = CreatureShowcaseLayout.contentRect(in: size, insets: contentInsets)
        for swimmer in swimmers {
            let slot = CreatureShowcaseLayout.slot(for: swimmer.frame, in: content)
            swimmer.node.size = CreatureShowcaseLayout.restingSize(for: swimmer.imageSize, in: slot.size)
            if reduceMotion {
                swimmer.completionHalo?.removeFromParent()
                swimmer.completionHalo = nil
            }
            // Layout is top-left and y-down; the scene is centre-anchored and y-up.
            swimmer.rest = CGPoint(x: slot.midX - size.width / 2, y: size.height / 2 - slot.midY)
        }
    }

    // MARK: Motion

    /// One creature's frame: the tank's swim, frozen while a reaction or a stage-up
    /// owns the node and eased back onto its path afterwards.
    private func advance(_ swimmer: Swimmer, by delta: TimeInterval, departureOffset: CGFloat) {
        // The tank's reducer clears its reaction after `reaction.duration`; this is that,
        // with the leftover action removed for the same reason the tank removes it.
        if swimmer.reaction != nil, sceneClock >= swimmer.reactionEndsAt {
            swimmer.node.removeAction(forKey: CreatureReactionAnimation.actionKey)
            swimmer.reaction = nil
        }

        // A stage-up holds the creature where it is, as the tank's does: its action
        // owns the scale for the pop, and a swimming creature would carry the old
        // sprite's fade out from under its own glow ring.
        let frozen = swimmer.reaction != nil || sceneClock < swimmer.growthEndsAt
        swimmer.swimClock = TankScene.advanced(swimmer.swimClock, by: delta, frozen: frozen)
        if frozen {
            swimmer.wasFrozen = true
            return
        }

        let pose = TankScene.swimPose(
            params: swimmer.swim,
            time: swimmer.swimClock + swimmer.phase,
            verticalOffset: 0
        )
        let target = CGPoint(x: swimmer.rest.x + pose.position.x + departureOffset, y: swimmer.rest.y + pose.position.y)

        // Edge-triggered, as in the tank: measure the gap between where the reaction
        // left the creature and where its swim says it should be, then glide it out.
        if swimmer.wasFrozen {
            swimmer.wasFrozen = false
            swimmer.residual = TankScene.SwimPose(
                position: CGPoint(x: swimmer.node.position.x - target.x, y: swimmer.node.position.y - target.y),
                rotation: TankScene.shortestAngle(swimmer.node.zRotation - pose.rotation),
                scale: swimmer.node.xScale - pose.scale
            )
        }
        swimmer.residual = TankScene.decayed(swimmer.residual, over: delta)

        swimmer.node.position = CGPoint(
            x: target.x + swimmer.residual.position.x,
            y: target.y + swimmer.residual.position.y
        )
        swimmer.node.zRotation = pose.rotation + swimmer.residual.rotation
        swimmer.node.setScale(pose.scale + swimmer.residual.scale)
    }

    /// Holds a creature's crackle, if it carries one, on the creature.
    ///
    /// Sized from `node.size`, the resting size, and not from the rendered extent, which
    /// `setScale` moves every frame with the swim's pulse: a field that breathed with it
    /// would read as the charge pulsing rather than as the creature moving. The tank
    /// sizes its field the same way, for the same reason.
    private func pinElectricAura(of swimmer: Swimmer) {
        guard let aura = swimmer.aura else { return }
        aura.position = swimmer.node.position
        aura.particlePositionRange = TankScene.electricAuraField(around: swimmer.node.size)
    }

    /// A touch's reaction: reported, then played.
    private func react(_ swimmer: Swimmer, with reaction: Reaction, gesture: CreatureShowcaseView.Gesture) {
        onGesture?(swimmer.index, gesture)
        play(reaction, on: swimmer)
    }

    /// Plays `reaction` on a creature, for a touch or a cue alike.
    private func play(_ reaction: Reaction, on swimmer: Swimmer) {
        // Dropped while it reacts, the tank reducer's rule, and while it grows, which
        // is the one thing on screen worth not interrupting.
        guard swimmer.reaction == nil, sceneClock >= swimmer.growthEndsAt else { return }
        swimmer.reaction = reaction
        swimmer.reactionEndsAt = sceneClock + reaction.duration.timeInterval
        swimmer.node.removeAction(forKey: CreatureReactionAnimation.actionKey)
        CreatureReactionAnimation.releasePlume(
            for: reaction, from: swimmer.node, vent: swimmer.vent, speciesID: swimmer.speciesID, in: self
        )
        swimmer.node.run(
            CreatureReactionAnimation.action(for: reaction, vent: swimmer.vent),
            withKey: CreatureReactionAnimation.actionKey
        )
    }

    /// Plays the tank's stage-up on the creature at `index`, ending on `stage`: the old
    /// sprite fades behind a glow ring and a bubble burst, and the new one fades in at
    /// its own resting size in the same slot, so the creature changes form and not
    /// size.
    ///
    /// A reaction in progress gives way, because the stage-up is what the caller timed
    /// something against. The ring blooms only as far as this scene's edges allow
    /// (`CreatureStageTransitionAnimation.ringEndScale`): the tank's scene is the whole
    /// screen, and this one ends a little past its picture.
    private func grow(creatureAt index: Int, to stage: GrowthStage) {
        guard
            creatures.indices.contains(index),
            let swimmer = swimmers.first(where: { $0.index == index })
        else { return }
        let creature = creatures[index]
        guard let sprite = creature.spriteImage else { return }

        swimmer.node.removeAction(forKey: CreatureReactionAnimation.actionKey)
        swimmer.reaction = nil
        swimmer.imageSize = sprite.size
        swimmer.vent = TankScene.fartVent(species: creature.species, stage: stage)

        let texture = SKTexture(image: sprite)
        texture.filteringMode = .linear
        let content = CreatureShowcaseLayout.contentRect(in: size, insets: contentInsets)
        let slot = CreatureShowcaseLayout.slot(for: swimmer.frame, in: content)
        let restingSize = CreatureShowcaseLayout.restingSize(for: sprite.size, in: slot.size)

        let node = swimmer.node
        let swap = SKAction.run { [weak node] in
            node?.texture = texture
            node?.size = restingSize
        }
        swimmer.stageUpGlow = playStageFlourish(around: swimmer, displaySize: restingSize, swap: swap)
        swimmer.growthEndsAt = sceneClock
            + CreatureStageTransitionAnimation.duration(timeScale: stageTransitionTimeScale)
    }

    private func updateCompletionFlourish() {
        guard celebratesCompletion, size.width > 0, size.height > 0, !swimmers.isEmpty else { return }
        let isNewCompletion = !didCelebrateCompletion
        didCelebrateCompletion = true

        for swimmer in swimmers {
            if reduceMotion {
                if swimmer.completionHalo == nil {
                    let halo = CreatureStageTransitionAnimation.makeHalo(
                        around: swimmer.node,
                        radius: CreatureStageTransitionAnimation.ringRadius(for: swimmer.node.size),
                        tint: CreatureStageTransitionAnimation.tint(for: creatures[swimmer.index].species.theme)
                    )
                    halo.alpha = 0.65
                    addChild(halo)
                    swimmer.completionHalo = halo
                }
            } else if isNewCompletion {
                swimmer.completionHalo = playStageFlourish(around: swimmer, displaySize: swimmer.node.size)
            }
            if let halo = swimmer.completionHalo, halo.parent != nil {
                halo.position = swimmer.node.position
            }
        }
    }

    private func playStageFlourish(
        around swimmer: Swimmer,
        displaySize: CGSize,
        swap: SKAction? = nil
    ) -> SKShapeNode {
        let node = swimmer.node
        let radius = CreatureStageTransitionAnimation.ringRadius(for: displaySize)
        // The scene is centre-anchored.
        let bounds = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        return CreatureStageTransitionAnimation.play(
            on: node,
            in: self,
            ringRadius: radius,
            tint: CreatureStageTransitionAnimation.tint(for: creatures[swimmer.index].species.theme),
            timeScale: stageTransitionTimeScale,
            ringEndScale: CreatureStageTransitionAnimation.ringEndScale(
                radius: radius,
                center: node.position,
                bounds: bounds
            ),
            swap: swap
        ).glow
    }

    /// Draws the creature at `index` at an earlier `stage` straight away: no glow ring,
    /// no bubbles and no fade, because growing down is not an event. It is still the one
    /// creature at a constant size, in its own slot.
    ///
    /// **A stage-up still playing gives way**, its pending swap included, so the later
    /// stage can never land after this one. Its ring fades out quickly rather than
    /// blooming on around a creature that has not grown; its bubbles are water, and
    /// keep rising. The swim takes the creature back, gliding it out of whatever the
    /// cut-short flourish left its scale at.
    private func swapBack(creatureAt index: Int, to stage: GrowthStage) {
        guard
            creatures.indices.contains(index),
            let swimmer = swimmers.first(where: { $0.index == index })
        else { return }
        let creature = creatures[index]
        guard let sprite = creature.spriteImage else { return }

        swimmer.node.removeAction(forKey: CreatureStageTransitionAnimation.actionKey)
        swimmer.node.alpha = 1
        if let glow = swimmer.stageUpGlow, glow.parent != nil {
            glow.removeAllActions()
            glow.run(.sequence([.fadeOut(withDuration: Self.cutShortGlowFade), .removeFromParent()]))
        }
        swimmer.stageUpGlow = nil
        swimmer.growthEndsAt = min(swimmer.growthEndsAt, sceneClock)

        swimmer.imageSize = sprite.size
        swimmer.vent = TankScene.fartVent(species: creature.species, stage: stage)
        let texture = SKTexture(image: sprite)
        texture.filteringMode = .linear
        swimmer.node.texture = texture
        let content = CreatureShowcaseLayout.contentRect(in: size, insets: contentInsets)
        let slot = CreatureShowcaseLayout.slot(for: swimmer.frame, in: content)
        swimmer.node.size = CreatureShowcaseLayout.restingSize(for: sprite.size, in: slot.size)
    }

    // MARK: Touch

    /// The tank's two tap gestures, wired the tank's way: a double tap suppresses the
    /// single tap, so a double tap plays only the plume reaction.
    private func installRecognizers(on view: SKView) {
        for recognizer in recognizers {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        singleTap.require(toFail: doubleTap)
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        recognizers = [singleTap, doubleTap]
    }

    @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let swimmer = swimmer(at: recognizer) else { return }
        react(swimmer, with: Reaction.tapReactions.randomElement() ?? .wiggle, gesture: .tap)
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let swimmer = swimmer(at: recognizer) else { return }
        react(swimmer, with: .fart, gesture: .doubleTap)
    }

    /// The creature under a touch, with the tank's generous hit area (the sprite's box
    /// grown by a quarter on every side). Where two overlap, the nearer centre wins.
    private func swimmer(at recognizer: UIGestureRecognizer) -> Swimmer? {
        guard let view else { return nil }
        let point = convertPoint(fromView: recognizer.location(in: view))
        return swimmers
            .filter { swimmer in
                let frame = swimmer.node.frame
                return frame.insetBy(dx: -frame.width * 0.25, dy: -frame.height * 0.25).contains(point)
            }
            .min { lhs, rhs in
                hypot(lhs.node.position.x - point.x, lhs.node.position.y - point.y)
                    < hypot(rhs.node.position.x - point.x, rhs.node.position.y - point.y)
            }
    }
}

private extension Duration {
    /// The duration in seconds, for comparison against the scene's clock.
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}
#endif
