#if canImport(SpriteKit)
import Models
import SpriteKit
import UIKit

/// Factory for the reusable water-background's `SKEmitterNode` configurations,
/// one per `ParticleKind`.
///
/// This is a **faithful, verbatim copy** of the creature-scene's emitter
/// factory, lifted into `TankBackground` so the reusable background renders
/// bubbles (and every other kind) with pixel-for-pixel the same tuning as the
/// live tank. The duplication is deliberate and temporary: `TankBackground`
/// ships as a purely additive component first, so it carries its own copy of
/// the emitter tuning + driver math rather than repointing the existing scene.
/// Folding the two into a single source is a later, dedicated step; until then
/// any change to the bubble look must be mirrored in both copies.
///
/// All six v1 particle kinds get full configurations against a small
/// white-circle placeholder texture (~6pt diameter). The scene calls
/// `make(kind:)` once when the active particle kind changes (cached against
/// the driver's `lastParticleKind` so successive same-kind segments don't
/// recreate the emitter), then drives `particleBirthRate` and `particleSpeed`
/// per render tick from the keyframe's `intensity` and `speed` fields.
///
/// `@MainActor` because `SKEmitterNode.init()` and every property setter is
/// main-actor-isolated under Swift 6 strict concurrency. The only call site is
/// the particle scene's `update(_:)` which already runs on main, so the
/// isolation matches reality without changing behavior.
@MainActor
enum AmbientEmitterConfig {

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
        case .moonlight:
            configureMoonlight(emitter)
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

    /// Marine snow — falling organic detritus, the signature of the marine-snow
    /// journey. A cool-white, wide-size-range snowfall over the cold slate
    /// palette: bigger, denser, and a touch faster than a suspended drift so it
    /// reads as real snow rather than a few pale specks.
    private static func configureMarineSnow(_ e: SKEmitterNode) {
        e.particleColor = UIColor(red: 0.88, green: 0.92, blue: 1.0, alpha: 1.0)  // cool white, matches the slate palette.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.55
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.04
        e.particleScale = 0.3         // Bigger flakes...
        e.particleScaleRange = 0.22   // ...with a wide size spread so it reads as real snowfall.
        e.particleSpeed = 11
        e.particleSpeedRange = 6
        e.emissionAngle = -.pi / 2    // Strictly downward.
        e.emissionAngleRange = .pi / 8   // A little lateral variance so flakes aren't a rigid column.
        e.particleLifetime = 11.0
        e.particleLifetimeRange = 4.0
        e.yAcceleration = -5          // A touch heavier sink than a suspended drift.
    }

    /// Glowing motes — bioluminescent plankton. Cyan tint, additive blend
    /// over the soft `glowTexture` so each particle reads as a halo with
    /// falloff rather than a discrete bright dot. Used by the
    /// `bioluminescent-drift` journey.
    private static func configureBioluminescence(_ e: SKEmitterNode) {
        // Override the default `sharedDotTexture` with the radial-gradient
        // glow sprite. Under `.add` blend mode the falloff is what produces
        // the actual bloom.
        e.particleTexture = Self.glowTexture
        e.particleColor = UIColor(red: 0.3, green: 0.85, blue: 1.0, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add    // Additive — reads as glow against dark backgrounds.
        e.particleAlpha = 0.8
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.2
        // Scale chosen so the bright core stays comparable to the prior
        // hard-dot particle (~4 pt across) while the halo extends a couple
        // of points beyond. The glow texture is 32 pt vs the dot's 12 pt,
        // so a smaller scale here keeps the visible centre tight.
        e.particleScale = 0.30
        e.particleScaleRange = 0.2
        e.particleScaleSpeed = 0.05   // Slight grow over lifetime.
        e.particleSpeed = 12
        e.particleSpeedRange = 6
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // All directions.
        e.particleLifetime = 5.0
        e.particleLifetimeRange = 2.0
    }

    /// Cool moonlight glints — pale silver-white motes catching the light on
    /// a reef after dark. Shares the soft `glowTexture` + additive blend of
    /// `.bioluminescence` so it reads as a gentle glow, but a silver-white
    /// (near-white with a faint blue cast) tint instead of cyan, dimmer,
    /// smaller, and slower — so the moonlit reef is clearly not the abyssal
    /// bioluminescent drift. Used by the `moonlit-reef` journey.
    private static func configureMoonlight(_ e: SKEmitterNode) {
        e.particleTexture = Self.glowTexture
        e.particleColor = UIColor(red: 0.82, green: 0.88, blue: 1.0, alpha: 1.0)  // silver-white, faint blue cast.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add       // Additive glow, like moonlight catching motes.
        e.particleAlpha = 0.55           // Softer than biolum's 0.8 — glints, not bright plankton.
        e.particleAlphaRange = 0.25
        e.particleAlphaSpeed = -0.15
        e.particleScale = 0.22           // Smaller, tighter glints than the biolum halo.
        e.particleScaleRange = 0.15
        e.particleScaleSpeed = 0.02      // Barely grow over lifetime.
        e.particleSpeed = 7              // Slow, suspended shimmer.
        e.particleSpeedRange = 4
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // Drift in all directions.
        e.particleLifetime = 7.0         // Linger longer than biolum for a calm feel.
        e.particleLifetimeRange = 2.5
        e.yAcceleration = -1             // The faintest settling drift.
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

    /// A small white-circle texture that the non-additive kinds use as
    /// their base sprite. Cached as a static so we don't re-render the
    /// texture per emitter. Access is `@MainActor`-isolated via the
    /// enclosing enum. Future per-kind atlas art (bubble specular,
    /// snowflake mask, …) lands here; `.bioluminescence` already moved to
    /// `glowTexture` below.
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

    /// Soft radial-gradient texture used by additive glow particles
    /// (currently `.bioluminescence`). Bright opaque centre fading to a
    /// fully transparent edge — under `.add` blend mode the falloff lets
    /// overlapping halos stack into real bloom instead of a flat field of
    /// bright dots. Rendered larger than the shared dot so the gradient
    /// has room to fade smoothly; per-kind `particleScale` keeps the
    /// visible bright core close to the dot's footprint with halo extending
    /// outward.
    private static let glowTexture: SKTexture = {
        let size = CGSize(width: 32, height: 32)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2
            let colors = [
                UIColor.white.withAlphaComponent(1.0).cgColor,
                UIColor.white.withAlphaComponent(0.35).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor,
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.45, 1.0]
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: locations
            ) else { return }
            cg.drawRadialGradient(
                gradient,
                startCenter: mid, startRadius: 0,
                endCenter: mid, endRadius: radius,
                options: []
            )
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()
}
#endif
