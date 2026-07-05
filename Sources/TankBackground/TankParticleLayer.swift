#if canImport(SpriteKit)
import Models
import SpriteKit
import SwiftUI

/// The ambient particle layer of the reusable water background: a `SpriteView`
/// over a minimal, **creature-less** `SKScene` that renders only the journey's
/// particle field (bubbles / pollen / marine snow / bioluminescence / …).
///
/// One-way data flow mirrors the creature scene: the SwiftUI props
/// (`config` / `progress` / `reduceMotion`) are pushed into the scene on appear
/// and whenever they change; the scene reads them each `update(_:)` tick and
/// drives the emitter through `TankParticleDriver` (density ramp + parallax).
///
/// Metal doesn't render through the offscreen snapshot path, so this layer is
/// intentionally absent from snapshot baselines — the gradient (`TankWaterGradient`)
/// and aura (`TankAuraView`) are the snapshot-verified pieces; the particle look
/// is verified in previews / on device. Decorative and never interactive.
struct TankParticleLayer: View {

    let config: ParticleConfig
    let progress: Double
    let reduceMotion: Bool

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
    }
}

/// Minimal `SKScene` that renders the ambient particle field only — no
/// creature, no far-plane, no touch handling. Reads its inputs from plain
/// stored properties the SwiftUI wrapper pushes into it, and re-derives the
/// emitter each tick through `TankParticleDriver`.
final class TankParticleScene: SKScene {

    var config: ParticleConfig?
    var stepsFraction: Double = 0
    var reduceMotion: Bool = false

    private let driver = TankParticleDriver()

    override func didMove(to view: SKView) {
        // SwiftUI's `SpriteView` does NOT auto-resize the scene to match its
        // view bounds on initial presentation, even with `.resizeFill` — the
        // scene's `size` stays at its default (1×1) unless set explicitly here.
        size = view.bounds.size
        scaleMode = .resizeFill
        // Centered anchor so the driver's `particlePositionRange == size`
        // covers [-size/2, +size/2] on both axes (edge-to-edge fill).
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        // Clear background — the SwiftUI gradient renders underneath this
        // SpriteView; transparency is gated by `.allowsTransparency` in the
        // SpriteView options (set above), not here.
        backgroundColor = .clear
        physicsWorld.gravity = .zero
    }

    override func update(_ currentTime: TimeInterval) {
        // Defensive resize: keep the scene's coordinate space synced to the
        // view's bounds. SwiftUI's `SpriteView` doesn't reliably propagate
        // bounds changes into the scene's `size` even with `.resizeFill`, so
        // we re-check each tick and reassign if the sizes have drifted. No-op
        // when they already match.
        if let view, size != view.bounds.size {
            size = view.bounds.size
        }
        driver.apply(
            config,
            stepsFraction: stepsFraction,
            reduceMotion: reduceMotion,
            in: self
        )
    }
}
#endif
