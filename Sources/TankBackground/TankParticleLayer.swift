#if canImport(SpriteKit)
import Models
import SharedUI
import SpriteKit
import SwiftUI

/// The ambient particle layer of the reusable water background: a `SpriteView`
/// over a minimal, **creature-less** `SKScene` that renders the journey's
/// particle field (bubbles / marine snow / bioluminescence / …) and,
/// optionally, the procedural far-plane depth layer (the large soft "bubble"
/// blobs that read behind the creature on the live tank).
///
/// One-way data flow mirrors the creature scene: the SwiftUI props
/// (`config` / `progress` / `reduceMotion` / `showsDepthLayer`) are pushed into
/// the scene on appear and whenever they change; the scene reads them each
/// `update(_:)` tick and drives the emitter through `TankParticleDriver` (the
/// particle standard, which reads no progress) plus the far-plane slide, which
/// is the one thing `progress` still moves. The one prop that does not wait for a
/// tick is `clip`, which goes onto the view's layer as it changes.
///
/// Metal doesn't render through the offscreen snapshot path, so this layer is
/// intentionally absent from snapshot baselines — the gradient (`TankWaterGradient`)
/// and aura (`TankAuraView`) are the snapshot-verified pieces; the particle look
/// (and the far-plane blobs) is verified in previews / on device. Decorative and
/// never interactive.
struct TankParticleLayer: View {

    /// The ambient particle field. `nil` renders no emitter — used when the
    /// caller wants *only* the far-plane depth layer (`showsDepthLayer`).
    let config: ParticleConfig?
    let progress: Double
    let reduceMotion: Bool
    /// When `true`, the scene also renders the procedural far-plane — a few
    /// large, very-low-alpha additive blobs behind the particles that give the
    /// water depth (the same "huge bubble" the live tank's creature scene
    /// draws). Off by default so only screens that opt in (onboarding) get it.
    let showsDepthLayer: Bool
    /// Where the layer is cut off, as a mask on its own view (`SceneClip`), or `nil` for all
    /// of it. Never a `clipShape` round the layer: SwiftUI does not clip a `SpriteView` by a
    /// path that moves, and a part-full tank's water moves every frame.
    let clip: SceneClip?
    /// How large the field is drawn against the view: 1 draws it at the view's size, less
    /// draws a field `1 / particleScale` times the view's size seen at the view's
    /// (`TankBackgroundView`'s `particleScale`).
    var particleScale: CGFloat = 1
    /// The fewest particles the ambient field keeps lit (`TankParticleDriver.onScreenCount`).
    var minimumMarks: Int = 0

    /// `@State` holds the scene across redraws so we don't recreate the
    /// SpriteKit world on every SwiftUI update — `SpriteView(scene:)` receives
    /// the same instance each render and the scene's render loop stays
    /// continuous.
    @State private var scene = TankParticleScene()

    var body: some View {
        SpriteView(
            scene: scene,
            preferredFramesPerSecond: 60,
            options: [.shouldCullNonVisibleNodes, .allowsTransparency]
        )
        // `.allowsTransparency` MUST be in the options at init time so the
        // SpriteView renders transparent and the SwiftUI gradient behind it
        // (in `TankBackgroundView`'s ZStack) shows through; the scene's
        // `backgroundColor = .clear` then lets it pass.
        .onAppear { push() }
        .onChange(of: config) { _, _ in push() }
        .onChange(of: progress) { _, _ in push() }
        .onChange(of: reduceMotion) { _, _ in push() }
        .onChange(of: showsDepthLayer) { _, _ in push() }
        .onChange(of: particleScale) { _, _ in push() }
        .onChange(of: minimumMarks) { _, _ in push() }
        // Straight onto the scene's view, in the pass that moved it, so the particles are cut
        // off where the SwiftUI water beside them is on the same frame.
        .onChange(of: clip) { _, clip in scene.clip = clip }
        .allowsHitTesting(false)
    }

    // `@MainActor` because it mutates the (main-actor-isolated) `SKScene`
    // subclass's stored properties. Called from the `.onAppear` / `.onChange`
    // closures, which are already main-actor-isolated (formed in the View's
    // `@MainActor` body).
    @MainActor
    private func push() {
        scene.config = config
        scene.stepsFraction = progress
        scene.reduceMotion = reduceMotion
        scene.showsDepthLayer = showsDepthLayer
        scene.particleScale = particleScale
        scene.minimumMarks = minimumMarks
        scene.clip = clip
    }
}

/// Minimal `SKScene` that renders the ambient particle field and (optionally)
/// the far-plane depth layer — no creature, no touch handling. Reads its inputs
/// from plain stored properties the SwiftUI wrapper pushes into it, and
/// re-derives the emitter each tick through `TankParticleDriver`.
final class TankParticleScene: SKScene {

    var config: ParticleConfig?
    var stepsFraction: Double = 0
    var reduceMotion: Bool = false
    /// Built lazily on the first tick it's `true`, torn down when it flips
    /// back to `false` (see `updateFarPlane`).
    var showsDepthLayer: Bool = false
    /// How large the field is drawn against the view (`TankParticleLayer.particleScale`).
    /// Read every tick, which is where the scene takes its size from the view.
    var particleScale: CGFloat = 1
    /// The fewest particles the ambient field keeps lit, handed to the driver.
    var minimumMarks: Int = 0
    /// Where the scene is cut off (`SceneClip`), put on its view's layer as it
    /// is set rather than on the next tick, so it lands on the frame the SwiftUI
    /// water it follows does.
    var clip: SceneClip? {
        didSet {
            guard clip != oldValue, let view else { return }
            applyClip(on: view)
        }
    }
    /// The bounds the clip was last put on at, so a view that resizes has it put
    /// on again at its new size.
    private var clipBounds: CGRect?

    private let driver = TankParticleDriver()

    /// The procedural far-plane container (a **faithful copy** of the creature
    /// scene's far-plane — same blob layout, alpha, additive blend, and drift —
    /// so an onboarding scene draws the identical "huge bubble" the live tank
    /// does). Duplicated across the module boundary the same way the emitter
    /// factory / driver are; any change to the tank's far-plane look must be
    /// mirrored here. `nil` until `showsDepthLayer` first turns on.
    private var farPlaneNode: SKNode?

    /// Captured on the first `update(_:)` so the far-plane's drift uses
    /// elapsed-since-start rather than absolute timestamps (which produce
    /// unstable phase across SpriteKit pause/resume).
    private var startTime: TimeInterval?

    /// How far (scene points) the far-plane slides between 0 and full steps
    /// progress — the journey-displacement cue. Matches the creature scene's
    /// value so the depth motion reads the same on both surfaces.
    private static let farPlaneTravel: CGFloat = 160

    override func didMove(to view: SKView) {
        // SwiftUI's `SpriteView` does NOT auto-resize the scene to match its
        // view bounds on initial presentation, even with `.resizeFill` — the
        // scene's `size` stays at its default (1×1) unless set explicitly here.
        fitToView(view)
        // Centered anchor so the driver's `particlePositionRange == size`
        // covers [-size/2, +size/2] on both axes (edge-to-edge fill), and the
        // far-plane's centered blob layout matches the creature scene's.
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        // Clear background — the SwiftUI gradient renders underneath this
        // SpriteView; transparency is gated by `.allowsTransparency` in the
        // SpriteView options (set above), not here.
        backgroundColor = .clear
        physicsWorld.gravity = .zero
        applyClip(on: view)
        #if DEBUG
        // A take recorded in slow motion (`TimeScale`): the storm's falling drops are actions.
        // The far-plane's drift and the emitters slow on their own.
        speed = CGFloat(1 / TimeScale.factor)
        #endif
    }

    override func update(_ currentTime: TimeInterval) {
        if startTime == nil { startTime = currentTime }
        #if DEBUG
        // Slowed time in a slow-motion take (`TimeScale`), so the drift keeps step.
        let elapsed = (currentTime - (startTime ?? currentTime)) / TimeScale.factor
        #else
        let elapsed = currentTime - (startTime ?? currentTime)
        #endif
        // Defensive resize: keep the scene's coordinate space synced to the
        // view's bounds. SwiftUI's `SpriteView` doesn't reliably propagate
        // bounds changes into the scene's `size` even with `.resizeFill`, so
        // we re-check each tick and reassign if the sizes have drifted. No-op
        // when they already match.
        if let view {
            fitToView(view)
        }
        if clip != nil, let view, view.bounds != clipBounds {
            applyClip(on: view)
        }
        updateFarPlane(elapsed: elapsed)
        driver.apply(config, reduceMotion: reduceMotion, minimumMarks: minimumMarks, in: self)
    }

    /// Sizes the scene for `view`: the view's own size, filled as the view resizes, or for a
    /// field drawn smaller than its scene (`particleScale` under 1) a scene that much larger,
    /// drawn scaled into the view. Every particle number the driver lands - the standard's
    /// count, size and pace - is then in the larger scene's points, so on screen each particle
    /// is `particleScale` of its size and pace, and there are as many as the larger scene
    /// carries. A no-op when nothing has changed.
    private func fitToView(_ view: SKView) {
        let target = Self.sceneSize(forView: view.bounds.size, particleScale: particleScale)
        // The mode before the size: a scene still on `.resizeFill` is the view's size by
        // definition, and would not keep a larger one.
        let mode: SKSceneScaleMode = target == view.bounds.size ? .resizeFill : .fill
        if scaleMode != mode {
            scaleMode = mode
        }
        if size != target {
            size = target
        }
    }

    /// The scene a view `viewSize` big lays its field out in: the view's own size at a scale of
    /// 1, and `1 / particleScale` times it below. A scale at or above 1, or one that is not a
    /// number, draws the field at the view's size.
    static func sceneSize(forView viewSize: CGSize, particleScale: CGFloat) -> CGSize {
        guard particleScale.isFinite, particleScale > 0, particleScale < 1 else { return viewSize }
        return CGSize(width: viewSize.width / particleScale, height: viewSize.height / particleScale)
    }

    /// Puts `clip` on the view's layer at its bounds, or takes it off.
    private func applyClip(on view: SKView) {
        SceneClip.apply(clip, to: view)
        clipBounds = view.bounds
    }

    // MARK: - Far-plane depth layer

    /// Builds the far-plane once when it's first requested, tears it down when
    /// the flag turns off, and slides it each frame while it's on. Kept off the
    /// hot path when unused: no node is allocated until `showsDepthLayer` is set.
    private func updateFarPlane(elapsed: TimeInterval) {
        if showsDepthLayer {
            if farPlaneNode == nil { setupFarPlane() }
            applyFarPlane(elapsed: elapsed)
        } else if let node = farPlaneNode {
            node.removeFromParent()
            farPlaneNode = nil
        }
    }

    /// A handful of large, very-low-alpha soft blobs (shape nodes — no
    /// texture/asset) sitting behind the particle emitter (`zPosition` -5 < the
    /// emitter's -1) and above the SwiftUI gradient (outside the scene). Layout
    /// / alpha / blend match the creature scene's far-plane verbatim.
    private func setupFarPlane() {
        let container = SKNode()
        container.zPosition = -5
        // Spread blobs wider than any phone/iPad width so the small per-frame
        // shift never slides an edge into view.
        let layout: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
            (-360, 120, 200),
            (40, -140, 240),
            (380, 60, 180),
        ]
        for spec in layout {
            let blob = SKShapeNode(ellipseOf: CGSize(width: spec.r * 2, height: spec.r * 2))
            blob.fillColor = SKColor.white
            blob.strokeColor = .clear
            blob.alpha = 0.06          // Depth hint, not visible "shapes".
            blob.blendMode = .add      // Reads as faint light on darker themes.
            blob.position = CGPoint(x: spec.x, y: spec.y)
            container.addChild(blob)
        }
        farPlaneNode = container
        addChild(container)
    }

    /// Slides the far-plane leftward as `stepsFraction` grows (journey
    /// displacement) plus a slow perpetual sine drift so the depth layer still
    /// breathes at a constant step count. Position is set absolutely each frame
    /// (no accumulation), so changing steps can never produce a speed spike.
    /// Under Reduce Motion the layer is parked fully static — the
    /// journey-progress motion cue is suppressed. Mirrors the creature scene.
    private func applyFarPlane(elapsed: TimeInterval) {
        guard let farPlaneNode else { return }
        if reduceMotion {
            farPlaneNode.position = .zero
            return
        }
        let f = CGFloat(max(0, min(1, stepsFraction)))
        farPlaneNode.position = CGPoint(
            x: -f * Self.farPlaneTravel + CGFloat(sin(elapsed * 0.12)) * 14,
            y: CGFloat(sin(elapsed * 0.08)) * 6
        )
    }
}
#endif
