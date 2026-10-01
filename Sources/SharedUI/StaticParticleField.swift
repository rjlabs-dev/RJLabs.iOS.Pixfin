// The phone and the watch both draw this: the share cards and the home-screen
// widget on one, the watch glance on the other. Not `#if canImport(SpriteKit)`,
// the trap `ParticleEmitterFactory` records: this reads that factory, and it
// tints through `ProceduralImage` because `UIGraphicsImageRenderer` does not
// exist on watchOS.
#if os(iOS) || os(watchOS)
import Foundation
import Models
import SpriteKit
import SwiftUI
import UIKit

/// A **still frame** of a journey's ambient particle field, drawn in pure
/// SwiftUI so it survives the offscreen render path.
///
/// The live tank draws its particles through SpriteKit (`TankParticleLayer` →
/// `SKEmitterNode`), and Metal does not render through `ImageRenderer` or
/// `UIHostingController.snapshotView`. So a share card that simply layered the
/// real `TankBackgroundView` behind itself would come out as gradient + light
/// rays with a **blank** particle layer — the water without the thing that makes
/// it read as water. This view is the answer: the same silhouettes, the same
/// tints, the same density, scattered once and drawn as a `Canvas`.
///
/// **It is not a look-alike.** Every input is read back off the real emitter
/// (`ParticleEmitterFactory.make(kind:)`) rather than re-authored here — the
/// texture, the tint, the scale and its range, the alpha ramp or keyframe
/// sequence, the rotation range, the blend mode. The count comes from the same
/// coverage rule `TankParticleDriver` solves for, priced off the same measured
/// ink area (`ParticleEmitterFactory.inkAreaUnitScale(of:)`). Change a kind's
/// authored look and this follows it without being touched, which is the whole
/// reason it reads from the emitter instead of a parallel table.
///
/// What it deliberately does **not** reproduce is motion — there is nothing to
/// animate in a still image. That also means **Reduce Motion has no bearing
/// here**: the setting exists to suppress vection, and a photograph has none,
/// so thinning the field under it would only make the card worse for the people
/// who set it. The live field still honours it; this doesn't take a flag.
///
/// Deterministic: the scatter is seeded, so the same journey renders
/// identically every time. That is what makes a share card reproducible and its
/// snapshot baselines stable.
///
/// It takes no progress, because the live field reads none: every point of a
/// journey draws the same standard density, so a card from a tank's last day
/// carries as many particles as one from its first.
public struct StaticParticleField: View {

    private let config: ParticleConfig
    private let seed: UInt64
    private let densityScale: Double
    private let spawnRegions: [CGRect]?
    private let minimumCount: Int

    /// - Parameters:
    ///   - config: The keyframe's particle layer - kind and motion. An ambient
    ///     layer draws at the standard coverage and a `.fallingBand` at the
    ///     rain's own, exactly as the live field does.
    ///   - seed: Fixes the scatter. Pass `StaticParticleField.seed(for:)` with
    ///     the journey id so different journeys land differently and one journey
    ///     is reproducible.
    ///   - densityScale: Multiplies the coverage the standard sets. `1` is
    ///     parity with the live field and is the default; a still frame
    ///     generally wants more, because it loses the motion that makes the live
    ///     one register (see `StaticParticleMetrics.stillFrameDensityScale`).
    ///   - spawnRegions: Where an ambient layer's particles are born, as rects in
    ///     unit space (0...1 across the canvas). `nil`, the default, scatters them
    ///     over the whole canvas. Given regions, the count is still priced off the
    ///     whole canvas, so the layer carries the budget the canvas would, spent
    ///     where the caller wants it seen; and the particles are spread evenly
    ///     through each region rather than scattered (`Spec.spawnPoints`), and
    ///     evenly through their lives too (`Spec.evenAges`). A falling band keeps
    ///     its own geometry and ignores this.
    ///   - minimumCount: The fewest marks an ambient layer shows, however low its
    ///     coverage prices it: particles lit enough to read over the water, so a
    ///     kind that fades over its life draws enough more that this many are
    ///     still lit (`Spec.visibleShare`). `0`, the default, is the coverage rule
    ///     alone. A layer suspended outright still draws nothing.
    public init(
        config: ParticleConfig,
        seed: UInt64,
        densityScale: Double = 1,
        spawnRegions: [CGRect]? = nil,
        minimumCount: Int = 0
    ) {
        self.config = config
        self.seed = seed
        self.densityScale = densityScale
        self.spawnRegions = spawnRegions
        self.minimumCount = minimumCount
    }

    public var body: some View {
        // Resolved in `body`, which is `@MainActor`, because the factory is —
        // the `Canvas` renderer closure is not, so it may only do arithmetic and
        // drawing. That is why `Spec` holds a resolved `Image` rather than a
        // texture, and numbers rather than an emitter.
        let spec = Spec.resolve(config)
        Canvas { context, size in
            spec.draw(
                into: &context,
                size: size,
                config: config,
                seed: seed,
                densityScale: densityScale,
                spawnRegions: spawnRegions,
                minimumCount: minimumCount
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A stable seed for a journey id.
    ///
    /// FNV-1a rather than `hashValue`: Swift seeds `Hashable` per process, so a
    /// hash-derived scatter would differ between the app and a snapshot run -
    /// which is exactly the reproducibility this exists to provide.
    public static func seed(for journeyID: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in journeyID.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}

// MARK: - Density

/// The density and pricing rules the still field shares with the live one.
///
/// The numbers are `TankParticleDriver`'s, restated here because that type lives
/// in `TankBackground`, which depends on `SharedUI` and so cannot be imported
/// from it. `StaticParticleParityTests` (in `TankBackgroundTests`, the one
/// target that sees both) asserts the two sets agree, so a change to the live
/// standard fails rather than silently leaving the card at the old density.
public enum StaticParticleMetrics {

    /// Fraction of the scene every ambient layer inks over, at every point of
    /// every journey: the particle standard, `blackwater-night` as it stood on
    /// its first stage.
    public static let standardCoverage: CGFloat = 0.005184

    /// Fraction of the strip the storm's rain columns ink over - the one layer
    /// off the standard, because at it a third of the screen buys two or three
    /// drops.
    public static let rainCoverage: CGFloat = 0.0276

    /// Edge of the reference spawn box. Only used to bound the scene area, so a
    /// large canvas thins rather than multiplying the count without limit.
    public static let spawnReferenceExtent: CGFloat = 320
    public static let maxAreaFactor: CGFloat = 4

    /// How much more ink a still frame carries than the live field. Every still
    /// draws at it: the share cards, and the water behind both glances, the
    /// home-screen widget and the watch.
    ///
    /// **A still frame needs more particles to read as busy as a moving one.**
    /// Motion is most of what makes the live field register: a drifting petal
    /// draws the eye far more than the same petal parked. Matching the live
    /// coverage exactly, which the card's first cut did, is numerically faithful
    /// and looks sparse, because a still throws away the half of the signal that
    /// was movement.
    ///
    /// It is a **deliberate deviation, not a drift**: the shared standard still
    /// decides the proportions (a big silhouette still earns fewer particles),
    /// and this scales it by one number. `StaticParticleParityTests` still holds
    /// the standard itself equal to the live one, so a retune moves both
    /// together.
    ///
    /// One number for every still because they are the same picture of the same
    /// field at different sizes, and the coverage rule already accounts for the
    /// size.
    public static let stillFrameDensityScale: Double = 2.0

    /// Bubbles one rain column sheds over a fall, and the mean alpha they carry.
    /// `RainCurtain`'s, for the same reason as the coverage pair above.
    public static let rainBubblesPerFall = 34
    public static let rainMeanBubbleAlpha: CGFloat = 0.6
    /// Ink the surface froth gets, as a share of what the columns get.
    public static let rainAerationCoverageShare: CGFloat = 0.5

    /// Ceiling on drawn particles. The live field has no equivalent because an
    /// emitter's particles are nearly free; here every one is a draw call in a
    /// single synchronous render, and a malformed density scale should thin the
    /// water rather than hang the share sheet.
    public static let maxDrawnParticles = 900

    /// The alpha a particle needs before it reads over the water as a mark, which
    /// is what a floor on a layer's particles counts (`Spec.visibleShare`).
    ///
    /// A still frame draws a steady-state field, where a kind that fades over
    /// its life is mostly faded: a bubble loses its last visible trace a third
    /// of the way through its life, so two in three are drawn at nothing. A floor
    /// counting every particle therefore promised four bubbles and showed about
    /// one, and a fresh tank's water on the watch showed none.
    public static let visibleAlpha: CGFloat = 0.2

    /// Ceiling on rain columns, matching `RainCurtain`'s.
    public static let maxRainColumns = 24

    /// How far the wind carries a drop over its fall, as a fraction of the fall.
    /// `TankParticleDriver`'s, for the same reason as the coverage pair above —
    /// a card whose rain hangs vertical over water whose rain slants is a card
    /// that visibly is not the tank it claims to be.
    ///
    /// Reduce Motion has no bearing on it here, as it has none on anything in
    /// this file: a photograph has no vection to suppress, and unsheared rain on
    /// a still card would just be the wrong picture.
    public static let rainShearFraction: CGFloat = -0.3

    /// Opacity the live curtain's drop peaks at. It is drawn as a plain sprite
    /// at scale 1 rather than as a particle, so it takes neither the wake's
    /// scale nor its alpha ramp.
    public static let rainDropAlpha: Double = 0.9

    /// Scene area, bounded — below the ceiling, coverage is resolution-free
    /// because the area cancels against the count it implies.
    public static func boundedArea(of size: CGSize) -> CGFloat {
        let reference = spawnReferenceExtent * spawnReferenceExtent
        return min(size.width * size.height, reference * maxAreaFactor)
    }

    /// The share of a steady-state field lit to `visibleAlpha` or more at any
    /// instant: the particles that read as marks, which is what a floor on a
    /// layer's particles counts. The still field's floor reads it, and so does
    /// the live field's, for a tank too small for the standard to put a handful
    /// in (`TankParticleDriver`), so the two count a mark the same way.
    ///
    /// Taken on the alpha a particle has at each point of its life, without its
    /// jitter, which a floor needs only on average. A bubble is 0.25: it is born
    /// at 0.6 and falls 1.6 over its life, so it drops under 0.2 a quarter of the
    /// way through.
    ///
    /// - Parameters:
    ///   - alphaBase: The alpha a particle is born at.
    ///   - alphaDrift: How far its alpha moves over its whole life.
    ///   - alphaSamples: Its alpha at even steps through its life, for a kind
    ///     driven by a keyframe sequence (`alphaSamples(of:)`); empty for one that
    ///     fades in a straight line.
    public static func litShare(alphaBase: CGFloat, alphaDrift: CGFloat, alphaSamples: [CGFloat]) -> CGFloat {
        let threshold = visibleAlpha
        if !alphaSamples.isEmpty {
            return CGFloat(alphaSamples.filter { $0 >= threshold }.count) / CGFloat(alphaSamples.count)
        }
        if alphaDrift == 0 {
            return alphaBase >= threshold ? 1 : 0
        }
        // Linear through the life, so the lit share is the stretch of it on the
        // bright side of the threshold: the start for a fade out, the end for a
        // fade in.
        let crossing = (threshold - alphaBase) / alphaDrift
        let lit = alphaDrift < 0 ? crossing : 1 - crossing
        return min(1, max(0, lit))
    }

    /// The lit share of `emitter`'s field, read off its alpha ramp or its
    /// keyframe sequence as the still field reads a kind's.
    @MainActor
    public static func litShare(of emitter: SKEmitterNode) -> CGFloat {
        let lifetime = max(0.0001, CGFloat(emitter.particleLifetime))
        return litShare(
            alphaBase: emitter.particleAlpha,
            alphaDrift: CGFloat(emitter.particleAlphaSpeed) * lifetime,
            alphaSamples: alphaSamples(of: emitter)
        )
    }

    /// A kind's alpha at eight even steps through a particle's life, for a kind
    /// driven by an `SKKeyframeSequence` (the firefly's double pulse), or nothing
    /// for one that fades in a straight line. Eight is enough to carry the
    /// firefly's rise-dip-rise without storing a curve; the field is a scatter,
    /// not an animation.
    @MainActor
    static func alphaSamples(of emitter: SKEmitterNode) -> [CGFloat] {
        guard let sequence = emitter.particleAlphaSequence else { return [] }
        return (0..<8).map { step in
            let t = CGFloat(step) / 7
            let sampled = (sequence.sample(atTime: t) as? NSNumber)?.doubleValue
            return max(0, min(1, sampled.map { CGFloat($0) } ?? emitter.particleAlpha))
        }
    }
}

// MARK: - Spec

extension StaticParticleField {

    /// Everything needed to draw one kind, read back off its real emitter.
    ///
    /// Carries only immutable values — a resolved `Image` and numbers — so the
    /// `Canvas` closure can capture it without reaching back into the
    /// `@MainActor` factory at draw time.
    ///
    /// `@unchecked` rather than plain `Sendable` because `Image`'s own
    /// conformance is an SDK detail this file has no reason to depend on. The
    /// audit is trivial: every stored property is a `let`, and an `Image` is an
    /// immutable handle to an immutable bitmap.
    struct Spec: @unchecked Sendable {

        struct Variant: @unchecked Sendable {
            /// Pre-tinted, so drawing is a plain `context.draw` with no filter
            /// or layer per particle. At most three of these exist per kind.
            let image: Image
            /// The texture's own point size; the rendered size is this times the
            /// particle's scale, exactly as SpriteKit sizes it.
            let textureSize: CGSize
        }

        let variants: [Variant]
        /// Ink one particle covers at scale 1, averaged across the variants —
        /// the same averaging the live driver does, and for the same reason:
        /// a kind drawn as three silhouettes must not be priced as whichever
        /// happened to be first.
        let meanInkUnit: CGFloat

        let scale: CGFloat
        let scaleRange: CGFloat

        /// Birth alpha and its spread.
        let alphaBase: CGFloat
        let alphaRange: CGFloat
        /// Total alpha change across a full lifetime (`particleAlphaSpeed` times
        /// the lifetime), so a particle's age can be applied as a fraction.
        let alphaDrift: CGFloat
        /// Non-empty for a kind driven by an `SKKeyframeSequence` (the firefly's
        /// double pulse). Sampled evenly over the lifetime; a particle picks one
        /// uniformly, which is the right distribution because a steady-state
        /// field's ages are uniform.
        let alphaSamples: [CGFloat]

        let baseRotation: CGFloat
        let rotationRange: CGFloat
        let additive: Bool

        /// The rain drop sprite and its wake bubble, for `.fallingBand`. The
        /// drop is not a particle — it is a sprite the wake trails behind — so
        /// it is carried separately rather than as another variant.
        let rainDrop: Variant?
        let rainDropInkUnit: CGFloat

        @MainActor
        static func resolve(_ config: ParticleConfig) -> Spec {
            let kind = config.kind
            let emitter = ParticleEmitterFactory.make(kind: kind)
            let tints = ParticleEmitterFactory.tintVariants(for: kind)
            let shapes = ParticleEmitterFactory.shapeVariants(for: kind)

            // One entry per variant, mirroring how the live renderer builds one
            // emitter per variant and splits the density between them — so a
            // kind drawn in three colours puts the same amount on screen as one
            // drawn in a single colour.
            let variantCount = max(1, max(tints.count, shapes.count))
            let baseTexture = emitter.particleTexture
            var variants: [Variant] = []
            var inkUnits: [CGFloat] = []
            for index in 0..<variantCount {
                let texture: SKTexture? = index < shapes.count ? shapes[index] : baseTexture
                guard let texture else { continue }
                let tint = index < tints.count ? tints[index] : emitter.particleColor
                guard let image = tinted(texture, with: tint, blend: emitter.particleColorBlendFactor)
                else { continue }
                variants.append(Variant(image: Image(uiImage: image), textureSize: texture.size()))
                inkUnits.append(ParticleEmitterFactory.inkAreaUnitScale(of: texture))
            }

            let lifetime = max(0.0001, CGFloat(emitter.particleLifetime))
            let samples = StaticParticleMetrics.alphaSamples(of: emitter)

            let rainDrop: Variant?
            let rainDropInk: CGFloat
            if case .fallingBand = config.motion {
                let dropTexture = ParticleEmitterFactory.raindropBulbTexture
                rainDrop = tinted(dropTexture, with: emitter.particleColor, blend: 1.0)
                    .map { Variant(image: Image(uiImage: $0), textureSize: dropTexture.size()) }
                rainDropInk = ParticleEmitterFactory.inkAreaUnitScale(of: dropTexture)
            } else {
                rainDrop = nil
                rainDropInk = 0
            }

            return Spec(
                variants: variants,
                meanInkUnit: inkUnits.isEmpty ? 1 : inkUnits.reduce(0, +) / CGFloat(inkUnits.count),
                scale: emitter.particleScale,
                scaleRange: emitter.particleScaleRange,
                alphaBase: emitter.particleAlpha,
                alphaRange: emitter.particleAlphaRange,
                alphaDrift: CGFloat(emitter.particleAlphaSpeed) * lifetime,
                alphaSamples: samples,
                baseRotation: emitter.particleRotation,
                rotationRange: emitter.particleRotationRange,
                additive: emitter.particleBlendMode == .add,
                rainDrop: rainDrop,
                rainDropInkUnit: rainDropInk
            )
        }

        /// Paints a white silhouette mask with its runtime tint, once per
        /// variant, so the draw loop is a plain image blit.
        ///
        /// **Reads the texture back through `cgImage()`.** Every silhouette here
        /// was drawn as a `UIImage` and wrapped, so the round trip returns what
        /// was drawn — but it is the one step in this file that trusts SpriteKit
        /// rather than measuring, and four kinds would show a vertical flip if
        /// that trust were misplaced: the baitfish swims the way it faces, the
        /// duckweed's roots hang, the raindrop's tip points up, and the drifting
        /// jellyfish and octopus wear their bodies above their trailing parts.
        /// The rest either tumble freely or are symmetric. **Check those four in
        /// the first recorded baseline**; if they are upside down the fix is one
        /// `.downMirrored` orientation here, not a change anywhere else.
        @MainActor
        private static func tinted(_ texture: SKTexture, with color: UIColor, blend: CGFloat) -> UIImage? {
            let cgImage = texture.cgImage()
            let size = texture.size()
            guard size.width > 0, size.height > 0, cgImage.width > 0 else { return nil }
            let scale = CGFloat(cgImage.width) / size.width
            let source = UIImage(cgImage: cgImage, scale: scale, orientation: .up)
            guard blend > 0 else { return source }

            return ProceduralImage.draw(size: size, scale: scale) { context in
                let rect = CGRect(origin: .zero, size: size)
                source.draw(in: rect)
                // `sourceIn` keeps the mask's alpha and replaces its colour —
                // the raster equivalent of `particleColorBlendFactor = 1`, which
                // is what every kind in the catalog authors.
                context.setBlendMode(.sourceIn)
                color.setFill()
                context.fill(rect)
            }
        }
    }
}

// MARK: - Drawing

extension StaticParticleField.Spec {

    func draw(
        into context: inout GraphicsContext,
        size: CGSize,
        config: ParticleConfig,
        seed: UInt64,
        densityScale: Double,
        spawnRegions: [CGRect]? = nil,
        minimumCount: Int = 0
    ) {
        guard !variants.isEmpty, size.width > 0, size.height > 0 else { return }
        var rng = SplitMix64(seed: seed)
        context.blendMode = additive ? .plusLighter : .normal

        switch config.motion {
        case .ambient:
            drawAmbient(
                into: context,
                size: size,
                densityScale: densityScale,
                spawnRegions: spawnRegions,
                minimumCount: minimumCount,
                rng: &rng
            )
        case let .fallingBand(travelFraction):
            drawFallingBand(
                into: context,
                size: size,
                travelFraction: CGFloat(travelFraction),
                densityScale: densityScale,
                rng: &rng
            )
        }
    }

    /// The edge-to-edge field every journey but `river-storm` draws.
    private func drawAmbient(
        into context: GraphicsContext,
        size: CGSize,
        densityScale: Double,
        spawnRegions: [CGRect]?,
        minimumCount: Int,
        rng: inout SplitMix64
    ) {
        let coverage = StaticParticleMetrics.standardCoverage
            * CGFloat(max(0, densityScale))
        let ink = meanInkUnit * scale * scale
        let priced = Self.count(
            coverage * StaticParticleMetrics.boundedArea(of: size) / max(ink, 0.0001),
            cap: StaticParticleMetrics.maxDrawnParticles
        )
        let count = Self.ambientCount(
            priced: priced,
            coverage: coverage,
            minimumCount: minimumCount,
            visibleShare: visibleShare
        )
        guard count > 0 else { return }

        // Spawn beyond the edges by half the largest particle so silhouettes
        // clip at the border the way a live field's do, instead of every one
        // sitting wholly inside the card and ringing it with empty margin.
        let overscan = largestRenderedExtent / 2

        if let spawnRegions, !spawnRegions.isEmpty {
            let points = Self.spawnPoints(
                count: count,
                regions: spawnRegions,
                size: size,
                overscan: overscan,
                rng: &rng
            )
            let ages = Self.evenAges(count: points.count, rng: &rng)
            for (index, position) in points.enumerated() {
                draw(variants[index % variants.count], at: position, into: context, rng: &rng, age: ages[index])
            }
            return
        }

        for index in 0..<count {
            let variant = variants[index % variants.count]
            let position = CGPoint(
                x: CGFloat.random(in: -overscan...(size.width + overscan), using: &rng),
                y: CGFloat.random(in: -overscan...(size.height + overscan), using: &rng)
            )
            draw(variant, at: position, into: context, rng: &rng)
        }
    }

    /// `river-storm`'s curtain: drops falling through the top `travelFraction`
    /// of the scene, each trailing the wake it has already shed, plus the froth
    /// churning in the band around them.
    ///
    /// A **still** reading of the live curtain rather than a frozen frame of it:
    /// the live version brakes each drop on an exponential and sheds bubbles as
    /// it goes, which is a property of time. What a photograph of it shows is a
    /// column of bubbles thinning upward with a drop at the bottom, and that is
    /// what this draws — bunched near the drop, sparser toward the surface,
    /// because the drop slows as it falls.
    private func drawFallingBand(
        into context: GraphicsContext,
        size: CGSize,
        travelFraction: CGFloat,
        densityScale: Double,
        rng: inout SplitMix64
    ) {
        guard let drop = rainDrop, let wake = variants.first else { return }
        let coverage = StaticParticleMetrics.rainCoverage
            * CGFloat(max(0, densityScale))
        let strip = StaticParticleMetrics.boundedArea(of: size) * travelFraction
        let bubbleInk = meanInkUnit * scale * scale * StaticParticleMetrics.rainMeanBubbleAlpha
        // The drop is priced unscaled because the live curtain draws it as a
        // plain sprite at scale 1 — only the wake rides `particleScale`.
        let columnInk = rainDropInkUnit
            + CGFloat(StaticParticleMetrics.rainBubblesPerFall) * bubbleInk

        let travel = size.height * travelFraction
        // The wind, read off the same fraction the live curtain uses, so the
        // card's slant is the tank's slant. Positive `shear` blows right; the
        // shipped value is negative, matching every coherent flow in the app.
        let shear = travel * StaticParticleMetrics.rainShearFraction
        // Sheared columns start across a band wider than the card — the same
        // widening the live curtain does, and bought back the same way, or the
        // card would render its rain proportionally thinner than the screen it
        // is a photograph of.
        let visibleShare = size.width / max(size.width + abs(shear), 1)
        let columns = Self.count(
            coverage * strip / max(columnInk, 0.0001) / visibleShare,
            cap: StaticParticleMetrics.maxRainColumns
        )
        // The drop leans into its path, exactly as the live one does. Negated
        // against `RainCurtain.slant` because this canvas has y running *down*,
        // so the same on-screen tilt is the opposite sign.
        let slant = -atan2(shear, travel)

        // The froth first, so the tracks read as sitting in the churn rather
        // than behind it.
        let froth = Self.count(
            coverage * StaticParticleMetrics.rainAerationCoverageShare * strip
                / max(bubbleInk, 0.0001),
            cap: StaticParticleMetrics.maxDrawnParticles
        )
        for _ in 0..<froth {
            let position = CGPoint(
                x: CGFloat.random(in: 0...size.width, using: &rng),
                y: CGFloat.random(in: 0...travel, using: &rng)
            )
            draw(wake, at: position, into: context, rng: &rng)
        }

        // Where a column may start, so the wind has somewhere to blow it in from.
        // `RainCurtain.originRange`'s union, in this canvas's 0-based x.
        let originLow = -max(0, shear)
        let originHigh = size.width - min(0, shear)
        for _ in 0..<columns {
            let x = CGFloat.random(in: originLow...originHigh, using: &rng)
            // How far this drop has got. Uniform, because at any instant the
            // pool's drops are spread through their fall.
            let depth = CGFloat.random(in: 0.15...1.0, using: &rng) * travel
            let shed = Int(CGFloat(StaticParticleMetrics.rainBubblesPerFall) * depth / max(travel, 1))
            for step in 0..<max(0, shed) {
                // Squared spacing: the drop decelerates, so the bubbles it left
                // bunch toward it and thin out toward the surface.
                let t = CGFloat(step) / CGFloat(max(1, shed))
                let y = depth * (1 - t * t)
                let jitter = CGFloat.random(in: -2...2, using: &rng)
                // A bubble sits where the drop was when it shed it, so the whole
                // column leans by however far the wind had carried it by that
                // depth. Same proportionality the live curtain applies, which is
                // what keeps the track straight rather than curved.
                let drift = shear * y / max(travel, 1)
                draw(wake, at: CGPoint(x: x + drift + jitter, y: y), into: context, rng: &rng)
            }
            draw(
                drop,
                at: CGPoint(x: x + shear * depth / max(travel, 1), y: depth),
                into: context,
                rng: &rng,
                forcedScale: 1,
                forcedAlpha: StaticParticleMetrics.rainDropAlpha,
                forcedRotation: slant
            )
        }
    }

    // MARK: One particle

    private func draw(
        _ variant: Variant,
        at position: CGPoint,
        into context: GraphicsContext,
        rng: inout SplitMix64,
        forcedScale: CGFloat? = nil,
        forcedAlpha: Double? = nil,
        forcedRotation: CGFloat? = nil,
        age: CGFloat? = nil
    ) {
        let s = forcedScale ?? max(0, scale + scaleRange * CGFloat.random(in: -0.5...0.5, using: &rng))
        guard s > 0 else { return }
        let w = variant.textureSize.width * s
        let h = variant.textureSize.height * s

        // Copying the context rather than `drawLayer` per particle: opacity and
        // transform are per-copy state on a value type, so this costs no
        // offscreen buffer. A layer is only needed to isolate a filter or a
        // blend group, and neither applies to a plain tinted blit.
        var g = context
        g.opacity = forcedAlpha ?? alpha(using: &rng, age: age)
        g.translateBy(x: position.x, y: position.y)
        // The jitter is drawn whether or not it is used, so a forced angle cannot
        // shift the seeded scatter of everything drawn after this particle.
        let jitter = baseRotation + rotationRange * CGFloat.random(in: -0.5...0.5, using: &rng)
        let rotation = forcedRotation ?? jitter
        if rotation != 0 { g.rotate(by: .radians(Double(rotation))) }
        g.draw(variant.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
    }

    /// A particle's alpha at `age` (0...1 through its life), or at a random age
    /// when none is given.
    private func alpha(using rng: inout SplitMix64, age given: CGFloat? = nil) -> Double {
        if !alphaSamples.isEmpty {
            let index = given.map { min(alphaSamples.count - 1, Int($0 * CGFloat(alphaSamples.count))) }
                ?? Int.random(in: 0..<alphaSamples.count, using: &rng)
            return Double(max(0, min(1, alphaSamples[index])))
        }
        // Age is uniform in a steady-state field, so the drift term is sampled
        // uniformly too — which is what puts bubbles at every stage of their
        // fade on screen at once, as the live layer does.
        let age = given ?? CGFloat.random(in: 0...1, using: &rng)
        let jitter = alphaRange * CGFloat.random(in: -0.5...0.5, using: &rng)
        return Double(max(0, min(1, alphaBase + jitter + alphaDrift * age)))
    }

    /// The share of a steady-state field lit to `StaticParticleMetrics.visibleAlpha`
    /// or more at any instant: the particles that read as marks
    /// (`StaticParticleMetrics.litShare`, which the live field's floor reads too).
    var visibleShare: CGFloat {
        StaticParticleMetrics.litShare(alphaBase: alphaBase, alphaDrift: alphaDrift, alphaSamples: alphaSamples)
    }

    /// Rounds a coverage-derived count into a drawable one.
    ///
    /// The `isFinite` guard is not defensive theatre: this runs inside the share
    /// sheet's synchronous render, and `Int(_:)` **traps** on a non-finite
    /// `CGFloat`. A crash there would take the user's share with it, so a
    /// nonsense budget draws nothing instead.
    private static func count(_ raw: CGFloat, cap: Int) -> Int {
        guard raw.isFinite, raw > 0 else { return 0 }
        // Clamped *before* the conversion, not after: `Int(_:)` traps on
        // overflow as well as on NaN, and the cap makes a large value
        // uninteresting anyway.
        return Int(min(raw, CGFloat(cap)).rounded())
    }

    // MARK: Placement

    /// How many particles an ambient layer draws: what its coverage prices,
    /// lifted until `minimumCount` of them are lit, unless the coverage is nothing
    /// at all. A floor lifts a sparse layer; it never brings back one that was
    /// suspended.
    ///
    /// **The floor counts marks, not particles.** `visibleShare` is the share of
    /// the field lit enough to read, so a kind lit a quarter of its life draws
    /// four particles for each mark the floor asks for. Counting particles, a
    /// floor of four drew four bubbles and about one of them could be seen. The
    /// share is floored at a tenth, so a kind that is barely ever lit cannot
    /// ask for a flood.
    static func ambientCount(
        priced: Int,
        coverage: CGFloat,
        minimumCount: Int,
        visibleShare: CGFloat = 1
    ) -> Int {
        guard coverage > 0 else { return 0 }
        let floor = minimumCount > 0
            ? Int((CGFloat(minimumCount) / max(visibleShare, 0.1)).rounded(.up))
            : 0
        return min(max(priced, floor), StaticParticleMetrics.maxDrawnParticles)
    }

    /// Ages through a life (0...1) for `count` particles: one to each equal
    /// slice of it, jittered within the slice, then shuffled so an age says
    /// nothing about where its particle sits.
    ///
    /// Even rather than drawn at random, for the reason the places are
    /// (`spawnPoints`): at the counts the glances draw, a handful of random ages
    /// can all land late in a fading kind's life, where it is drawn at nothing.
    /// Spread one to a slice, the share of the field that is lit is the share of
    /// the life that is, every time. Shuffled because the places come out in
    /// order along each region, and ages handed out in order would fade the
    /// field from one end of it to the other.
    static func evenAges(count: Int, rng: inout SplitMix64) -> [CGFloat] {
        guard count > 0 else { return [] }
        var ages = (0..<count).map { slot in
            (CGFloat(slot) + CGFloat.random(in: 0..<1, using: &rng)) / CGFloat(count)
        }
        ages.shuffle(using: &rng)
        return ages
    }

    /// Where `count` particles are born across `regions` (unit rects of a
    /// canvas of `size`): shared out by area, and spread evenly through each
    /// region, one particle to each equal slice of its longer side, jittered
    /// within the slice and scattered across the shorter side.
    ///
    /// Even rather than scattered because the counts this serves are small, and
    /// a handful of random draws can put every particle in one corner. On the
    /// widget that is exactly what happened: a fresh tank's few particles all
    /// landed under the type, leaving the water around the creature bare.
    ///
    /// A region edge that lies on the canvas edge is pushed out by `overscan`,
    /// so particles still clip at the border as the whole-canvas field's do. An
    /// edge inside the canvas stays where it is: past it is where the caller did
    /// not want particles born.
    static func spawnPoints(
        count: Int,
        regions: [CGRect],
        size: CGSize,
        overscan: CGFloat,
        rng: inout SplitMix64
    ) -> [CGPoint] {
        var points: [CGPoint] = []
        for (region, share) in zip(regions, shares(of: count, across: regions)) where share > 0 {
            let bounds = spawnBounds(of: region, in: size, overscan: overscan)
            let alongWidth = bounds.width >= bounds.height
            for slot in 0..<share {
                let along = (CGFloat(slot) + CGFloat.random(in: 0..<1, using: &rng)) / CGFloat(share)
                let across = CGFloat.random(in: 0...1, using: &rng)
                points.append(
                    alongWidth
                        ? CGPoint(x: bounds.minX + along * bounds.width, y: bounds.minY + across * bounds.height)
                        : CGPoint(x: bounds.minX + across * bounds.width, y: bounds.minY + along * bounds.height)
                )
            }
        }
        return points
    }

    /// `count` shared out across `regions` by area, largest remainder first, so
    /// the shares always add up to `count`.
    static func shares(of count: Int, across regions: [CGRect]) -> [Int] {
        let areas = regions.map { max(0, $0.width) * max(0, $0.height) }
        let total = areas.reduce(0, +)
        guard count > 0, total > 0 else { return regions.map { _ in 0 } }
        let exact = areas.map { CGFloat(count) * $0 / total }
        let floors = exact.map { Int($0.rounded(.down)) }
        let byRemainder = exact.indices.sorted {
            exact[$0] - CGFloat(floors[$0]) > exact[$1] - CGFloat(floors[$1])
        }
        var shares = floors
        for index in byRemainder.prefix(count - floors.reduce(0, +)) {
            shares[index] += 1
        }
        return shares
    }

    /// A unit-space region in points, pushed out by `overscan` on each side
    /// that lies on the canvas edge. Within a thousandth of the edge counts as
    /// on it, so a region computed as `1 - x` wide still reaches the border.
    static func spawnBounds(of region: CGRect, in size: CGSize, overscan: CGFloat) -> CGRect {
        let edge: CGFloat = 0.001
        let minX = region.minX <= edge ? -overscan : region.minX * size.width
        let maxX = region.maxX >= 1 - edge ? size.width + overscan : region.maxX * size.width
        let minY = region.minY <= edge ? -overscan : region.minY * size.height
        let maxY = region.maxY >= 1 - edge ? size.height + overscan : region.maxY * size.height
        return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }

    /// The largest a particle of this kind can render, used only to size the
    /// spawn overscan.
    private var largestRenderedExtent: CGFloat {
        let maxScale = scale + scaleRange / 2
        let longest = variants.map { max($0.textureSize.width, $0.textureSize.height) }.max() ?? 0
        return longest * max(0, maxScale)
    }
}

// MARK: - Deterministic RNG

/// SplitMix64 — small, fast, and *stable across processes*, which is the point.
///
/// Swift's `SystemRandomNumberGenerator` and `Hashable` are both seeded per
/// launch, so either would give the same card a different scatter in the app
/// and in a snapshot run. A card that cannot be re-rendered identically cannot
/// be snapshot-tested, and a share sheet that reshuffles the water on every tap
/// looks broken rather than alive.
struct SplitMix64: RandomNumberGenerator {

    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

#endif
