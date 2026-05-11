#if canImport(SpriteKit)
import Models
import SpriteKit
import UIKit

/// Factory for `SKEmitterNode` configurations, one per `ParticleKind`.
///
/// All six v1 particle kinds get full configurations against a small
/// white-circle placeholder texture (~6pt diameter). Real per-kind sprite
/// art lands later; the configurations tune color tint, blend mode, drift,
/// gravity, lifetime, and birth rate so each kind reads distinctly even
/// against the shared placeholder.
///
/// The scene calls `make(kind:)` once when the active particle kind changes
/// (cached against `lastParticleKind` so successive same-kind segments
/// don't recreate the emitter), then drives `particleBirthRate` and
/// `particleSpeed` per render tick from the keyframe's `intensity` and
/// `speed` fields.
///
/// `@MainActor` because `SKEmitterNode.init()` and every property setter
/// is main-actor-isolated under Swift 6 strict concurrency. The only call
/// site is `TankScene.update(_:)` which already runs on main, so the
/// isolation matches reality without changing behavior.
@MainActor
enum ParticleEmitters {

    /// Returns a configured emitter for the given particle kind. Caller is
    /// responsible for adding it to the scene tree and updating birth rate
    /// + speed each tick from `ParticleConfig`.
    static func make(kind: ParticleKind) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        emitter.particleTexture = sharedDotTexture
        emitter.particlePositionRange = CGVector(dx: 320, dy: 320)
        emitter.zPosition = -1   // Sit behind the creature, in front of backdrop.

        switch kind {
        case .bubbles:
            configureBubbles(emitter)
        case .pollen:
            configurePollen(emitter)
        case .rust:
            configureRust(emitter)
        case .marineSnow:
            configureMarineSnow(emitter)
        case .bioluminescence:
            configureBioluminescence(emitter)
        case .dust:
            configureDust(emitter)
        }

        return emitter
    }

    // MARK: - Per-kind configurations

    /// Rising spherical bubbles. The v1 default for the three "default"
    /// journeys — small, fast-rising, additive blend so they read crisp
    /// against any backdrop color.
    private static func configureBubbles(_ e: SKEmitterNode) {
        e.particleColor = .white
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.particleAlpha = 0.6
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.4
        e.particleScale = 0.5
        e.particleScaleRange = 0.3
        e.particleSpeed = 30
        e.particleSpeedRange = 15
        e.emissionAngle = .pi / 2     // Straight up.
        e.emissionAngleRange = .pi / 6
        e.particleLifetime = 4.0
        e.particleLifetimeRange = 1.5
        e.yAcceleration = 8           // Gentle rise above natural buoyancy.
    }

    /// Pollen dots drifting on surface currents. Slow horizontal drift,
    /// slight vertical sway, no blend (subtle, not glowy).
    private static func configurePollen(_ e: SKEmitterNode) {
        e.particleColor = UIColor(red: 0.95, green: 0.85, blue: 0.4, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.5
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.15
        e.particleScale = 0.3
        e.particleScaleRange = 0.15
        e.particleSpeed = 10
        e.particleSpeedRange = 5
        e.emissionAngle = 0           // Horizontal drift.
        e.emissionAngleRange = .pi    // Allow any horizontal direction.
        e.particleLifetime = 8.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -2          // Very slow sink — pollen drifts down.
    }

    /// Rust flakes drifting through midwater currents. Reserved for a
    /// future Titanic-style wreck journey. Orange-brown tint, slow
    /// downward drift with horizontal sway.
    private static func configureRust(_ e: SKEmitterNode) {
        e.particleColor = UIColor(red: 0.7, green: 0.35, blue: 0.15, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.7
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.1
        e.particleScale = 0.4
        e.particleScaleRange = 0.2
        e.particleScaleSpeed = -0.02  // Flakes shrink as they drift away.
        e.particleSpeed = 15
        e.particleSpeedRange = 8
        e.emissionAngle = -.pi / 2    // Downward drift.
        e.emissionAngleRange = .pi / 4
        e.particleLifetime = 6.0
        e.particleLifetimeRange = 2.0
        e.yAcceleration = -8          // Sink steadily.
        e.xAcceleration = 3           // Gentle current pushes them sideways.
    }

    /// Marine snow — slow-falling organic detritus. Pale, slow, steady
    /// downward drift. Reserved for deep-sea journeys.
    private static func configureMarineSnow(_ e: SKEmitterNode) {
        e.particleColor = UIColor(white: 0.9, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.4
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.05
        e.particleScale = 0.25
        e.particleScaleRange = 0.1
        e.particleSpeed = 8
        e.particleSpeedRange = 3
        e.emissionAngle = -.pi / 2    // Strictly downward.
        e.emissionAngleRange = .pi / 12
        e.particleLifetime = 12.0
        e.particleLifetimeRange = 4.0
        e.yAcceleration = -3          // Very slow sink — feels suspended.
    }

    /// Glowing motes — bioluminescent plankton. Cyan tint, additive blend
    /// for the glow effect, slow pulsing alpha. Used by the v1
    /// `bioluminescent_drift` deep-sea journey.
    private static func configureBioluminescence(_ e: SKEmitterNode) {
        e.particleColor = UIColor(red: 0.3, green: 0.85, blue: 1.0, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add    // Additive — reads as glow against dark backgrounds.
        e.particleAlpha = 0.8
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.2
        e.particleScale = 0.35
        e.particleScaleRange = 0.2
        e.particleScaleSpeed = 0.05   // Slight grow over lifetime.
        e.particleSpeed = 12
        e.particleSpeedRange = 6
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // All directions.
        e.particleLifetime = 5.0
        e.particleLifetimeRange = 2.0
    }

    /// Kicked-up silt and debris — fine particulate clouds. Reserved for
    /// ancient-ruins / disturbed-sand journeys. Gray, low alpha, slow
    /// horizontal drift.
    private static func configureDust(_ e: SKEmitterNode) {
        e.particleColor = UIColor(white: 0.55, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.3
        e.particleAlphaRange = 0.1
        e.particleAlphaSpeed = -0.1
        e.particleScale = 0.2
        e.particleScaleRange = 0.1
        e.particleSpeed = 6
        e.particleSpeedRange = 3
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // Drifts in any direction.
        e.particleLifetime = 7.0
        e.particleLifetimeRange = 3.0
    }

    // MARK: - Shared placeholder texture

    /// A small white-circle texture that all kinds use as the base sprite.
    /// Real per-kind textures (bubble specular, snowflake mask, glow halo)
    /// land later as part of the asset atlas work — until then, all kinds
    /// share this single circle and lean on color/blend/scale to differ.
    /// Cached as a static so we don't re-render the texture per emitter.
    /// Access is `@MainActor`-isolated via the enclosing enum.
    private static let sharedDotTexture: SKTexture = {
        let size = CGSize(width: 12, height: 12)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear   // Smooth circle, not pixelated.
        return texture
    }()
}
#endif
