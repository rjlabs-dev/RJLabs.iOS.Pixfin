import Models
import SwiftUI

/// Soft crepuscular light shafts (a `Canvas` overlay) that give a scene the
/// sense of light filtering down through the water. Three styles:
///   - `.moonlight` — silver light slanting in from the upper-left (moonlit reef).
///   - `.twilight` — cool blue light welling straight down from the surface
///     (deep-sea descent's twilight zone), broader and more symmetric.
///   - `.canopy` — warm gold broken by leaf shadow (the flooded forest). The one
///     style whose shafts are cut into segments rather than drawn as clean
///     wedges; see `Params.breaks`.
///
/// Pure SwiftUI, so it renders both on device and through the offscreen snapshot
/// path (unlike the SpriteKit particle layer). Static — the shafts don't move —
/// so there's no vection to suppress under Reduce Motion (ambient motion is
/// carried by the particle field, which already honors it via `TankParticleDriver`).
///
/// Lives in `SharedUI` rather than beside `TankBackgroundView` because a second
/// surface draws it: the share cards' water backdrop. `TankBackground` depends
/// on `SharedUI`, so a view both need has to sit at the lower level — the same
/// move `ParticleEmitterFactory` made when the creature scene and the backdrop
/// both needed it. Being pure `Canvas` is what lets it cross into a card at all;
/// the particle layer beside it is Metal and cannot (see `StaticParticleField`).
///
/// **Deliberately not `#if os(iOS)`-guarded**, unlike most of what moved into
/// this target. There is no iOS-only API here, and `SharedUI` is linked by the
/// watch — a guard would break the watch build the moment an unguarded view
/// referenced this, which is exactly what `ShareWaterBackdrop` does.
public struct LightRaysView: View {

    let style: LightRays

    public init(style: LightRays) {
        self.style = style
    }

    public var body: some View {
        let p = Params(style: style)
        Canvas { context, size in
            let w = size.width
            let h = size.height
            // The light source sits just above the top edge; every shaft fans
            // out from this single point.
            let source = CGPoint(x: w * p.sourceX, y: h * p.sourceY)

            // Faint glow where the light enters at the top.
            context.fill(
                Path(ellipseIn: CGRect(
                    x: source.x - w * 0.45, y: source.y - h * 0.18,
                    width: w * 0.9, height: h * 0.55
                )),
                with: .radialGradient(
                    Gradient(colors: [p.tint.opacity(p.glow), .clear]),
                    center: source, startRadius: 0, endRadius: h * 0.42
                )
            )

            // Shared vertical fade so all shafts dim with depth.
            let reach = h * 2.4
            let fade = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: p.tint, location: 0.0),
                    .init(color: p.tint.opacity(0.45), location: 0.4),
                    .init(color: .clear, location: 0.9),
                ]),
                startPoint: CGPoint(x: source.x, y: 0),
                endPoint: CGPoint(x: source.x, y: h)
            )
            for (index, shaft) in p.shafts.enumerated() {
                let center = shaft.tilt * .pi / 180
                let half = shaft.half * .pi / 180
                func point(_ angle: Double, _ distance: Double) -> CGPoint {
                    CGPoint(x: source.x + distance * sin(angle),
                            y: source.y + distance * cos(angle))
                }
                context.opacity = shaft.peak

                guard !p.breaks.isEmpty else {
                    // Unbroken: one wedge from the source to the far edge. The
                    // two marine styles take this path and render exactly as
                    // they always have.
                    var path = Path()
                    path.move(to: source)
                    path.addLine(to: point(center - half, reach))
                    path.addLine(to: point(center + half, reach))
                    path.closeSubpath()
                    context.fill(path, with: fade)
                    continue
                }

                // Broken: the shaft becomes a run of trapezoids with leaf
                // shadow in the gaps. Each shaft's pattern is offset so the
                // gaps don't line up across the fan into horizontal bands,
                // which would read as a venetian blind rather than as foliage.
                let offset = Double(index) * p.breakStagger
                for span in p.breaks {
                    let start = (span.start + offset).truncatingRemainder(dividingBy: 1)
                    let end = min(1, start + (span.end - span.start))
                    guard end > start else { continue }
                    var path = Path()
                    path.move(to: point(center - half, reach * start))
                    path.addLine(to: point(center - half, reach * end))
                    path.addLine(to: point(center + half, reach * end))
                    path.addLine(to: point(center + half, reach * start))
                    path.closeSubpath()
                    context.fill(path, with: fade)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Per-style geometry + tint. Colors are mode-invariant (light through
    /// water is the same silver / cool-blue in light and dark), matching the
    /// particle tints they sit beside. Shafts: (tilt from vertical°, angular
    /// half-width°, peak opacity).
    private struct Params {
        let tint: Color
        let sourceX: Double
        let sourceY: Double
        let glow: Double
        let shafts: [(tilt: Double, half: Double, peak: Double)]

        /// Fractions of each shaft's reach where light actually gets through.
        /// **Empty means an unbroken shaft** and takes the original single-wedge
        /// path — the two marine styles rely on that, so their rendering is
        /// untouched. Several spans give canopy dapple.
        let breaks: [(start: Double, end: Double)]

        /// How far each successive shaft's break pattern is slid along its own
        /// length. Without it every shaft's gaps sit at the same depth and the
        /// fan reads as a venetian blind.
        let breakStagger: Double

        init(style: LightRays) {
            breaks = Self.leafBreaks(for: style)
            breakStagger = style == .canopy ? 0.17 : 0
            switch style {
            case .moonlight:
                // Silver moonlight from the upper-left — an asymmetric fan.
                tint = Color(red: 0.82, green: 0.88, blue: 1.0)
                sourceX = 0.32
                sourceY = -0.10
                glow = 0.18
                shafts = [
                    (-19, 2.0, 0.11),
                    (-8,  3.0, 0.17),
                    (3,   2.2, 0.12),
                    (13,  3.4, 0.16),
                    (24,  2.4, 0.10),
                ]
            case .twilight:
                // Cool blue light welling down from a centred surface source —
                // broader and more symmetric than the moonlight fan.
                tint = Color(red: 0.55, green: 0.76, blue: 0.98)
                sourceX = 0.50
                sourceY = -0.14
                glow = 0.16
                shafts = [
                    (-27, 2.8, 0.09),
                    (-15, 3.4, 0.13),
                    (-5,  2.6, 0.11),
                    (5,   2.6, 0.12),
                    (15,  3.4, 0.14),
                    (27,  2.8, 0.10),
                ]
            case .canopy:
                // Warm gold through a gap in the flooded forest's canopy.
                // **Not green**: a green ray over the jungle-green theme stops
                // is invisible, and light that has broken through leaves really
                // is golden. It also agrees with the ochre seedfall drifting
                // through it.
                tint = Color(red: 0.96, green: 0.88, blue: 0.55)
                sourceX = 0.42       // Off-centre; a canopy gap is not centred.
                sourceY = -0.12
                glow = 0.13          // Dimmer than either marine style — a canopy holds light out.
                // More shafts, narrower and unevener than the marine fans:
                // canopy light arrives through many small gaps rather than one
                // clean opening.
                shafts = [
                    (-31, 1.6, 0.10),
                    (-21, 2.6, 0.14),
                    (-11, 1.4, 0.09),
                    (-2,  3.0, 0.15),
                    (9,   1.8, 0.11),
                    (18,  2.4, 0.13),
                    (29,  1.5, 0.08),
                ]
            }
        }

        /// Leaf shadow, as spans of each shaft that survive it. Only `.canopy`
        /// is broken; the marine styles return an empty list and keep the
        /// original unbroken wedge.
        private static func leafBreaks(for style: LightRays) -> [(start: Double, end: Double)] {
            switch style {
            case .moonlight, .twilight:
                return []
            case .canopy:
                return [(0.0, 0.30), (0.40, 0.62), (0.72, 0.95)]
            }
        }
    }
}
