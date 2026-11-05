import CoreGraphics
import Models
import SwiftUI

/// The water behind a glance, the home-screen widget's system families and the
/// watch app: the tank's own journey scene, always on the journey's dark palette.
///
/// The widget used to paint `ThemeBackdrop`, the flat biome gradient, and the
/// watch plain black, so neither looked like the tank. This draws the tank's
/// water instead: the keyframe's own stops and hue shift, its light rays, the
/// storm's broken surface, and a still frame of its particle field. One view for
/// both glances, so the wrist and the home screen cannot drift apart.
///
/// **Those are the share cards' pieces, for the same reason.** WidgetKit renders
/// the view once into an archive, the way `ImageRenderer` renders a card, so the
/// live `TankBackgroundView` would arrive as gradient and rays over an empty
/// particle layer: its field is SpriteKit, which draws nothing there. The watch
/// is a glance drawn from the same snapshot, and draws the same still.
/// `StaticParticleField` is the same field, read back off the same emitters and
/// drawn in a `Canvas`. Home-screen widgets disable this embedded field and
/// draw `VisibleParticleField` behind their measured content instead, so their
/// particles can avoid the fitted creature as well as each row of text.
///
/// **Always the dark palette, whatever the appearance.** Every label on both
/// glances is white. White holds on every journey's dark stops, at 4.89:1 at
/// worst on the Freshwater stops two Freshwater journeys draw, and fails on the
/// Light stops of 14 of the 18 journeys, down to 1.13:1 on `snow-viewing`.
/// `GlanceWaterBackdropTests` holds the dark floor. The cost is that a Light-mode
/// home screen shows the Dark-mode version of the tank's water, as it showed the
/// dark theme gradient before; the watch has no light appearance to lose.
///
/// **On the watch the pin is in the colour sets, not here.** watchOS has no
/// appearances, so the watch build's asset catalog keeps only a colour set's Any
/// variant, and a Dark one never reaches the wrist: the environment below picks
/// nothing there, and the first watch build drew every journey's Light stops,
/// white type on them at 2.4:1. So each stop a glance draws carries a `watch`
/// entry with its Dark values, which watchOS takes over the universal ones and
/// iOS never compiles. `GlanceWaterBackdropTests` holds each one to its Dark
/// variant.
///
/// **The type gets room over the water.** A wash dims all of the water, and
/// where a glance draws its type the storm's surface thins and the particle
/// field stays clear (`washStrength`, `textureInTextZones`). The light rays stay
/// whole: a shaft that fades out partway down reads as a fault, and the rays are
/// faint (the brightest shaft is 0.17) on water that holds white at 10.5:1 or
/// better on every journey that has them.
///
/// **Complete particles stay in the open water, clear of the type.** The canvas
/// carries the particles its whole area would, spread evenly through the open
/// water (`GlanceTextZones.openWater`) and evenly through their lives, aiming
/// for at least `minimumMarks` wherever they fit clear of the text. Scattered
/// over the whole canvas, a small tile's handful could all land under the type, where the thinning leaves them
/// nearly invisible, and the water around the creature stood empty: on a Day 1
/// `quiet-pond` widget, every duckweed did.
public struct GlanceWaterBackdrop: View {

    private let water: GlanceWater
    private let textZones: GlanceTextZones
    private let minimumMarks: Int
    private let drawsParticles: Bool

    /// - Parameters:
    ///   - water: What to draw: a tank's journey, or Still Water with no tank.
    ///   - textZones: Where the glance draws its type. The surface texture thins
    ///     over it, and whole particles stay clear of it with a six-point gap.
    ///   - minimumMarks: The fewest particles the water shows lit, however sparse
    ///     the tank. The widget's four by default; a glance whose canvas or layout
    ///     needs more says so.
    ///   - drawsParticles: Disable when the caller draws a separate particle
    ///     layer around measured content, as the home-screen widgets do.
    public init(
        water: GlanceWater,
        textZones: GlanceTextZones,
        minimumMarks: Int = GlanceWaterBackdrop.defaultMinimumMarks,
        drawsParticles: Bool = true
    ) {
        self.water = water
        self.textZones = textZones
        self.minimumMarks = minimumMarks
        self.drawsParticles = drawsParticles
    }

    public var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: hueShiftDegrees)
                // Resolves the named stops against the dark trait. On the
                // gradient alone, as `ThemeBackdrop` does it: nothing else here
                // reads the appearance, and the content beside it keeps its own.
                .environment(\.colorScheme, .dark)
            if let lightRays {
                LightRaysView(style: lightRays)
            }
            Color.black
                .opacity(Self.washStrength)
            texture
                .mask { textureMask }
        }
        .accessibilityHidden(true)
    }

    /// The storm's broken surface thins over the type; the particle field uses
    /// the same zones as protected areas, including clearance for each mark.
    @ViewBuilder
    private var texture: some View {
        ZStack {
            // A still frame of the surface: passing no time is the whole
            // difference between this and the live one.
            if let depth = SurfaceShimmerView.depthFraction(for: particleConfig) {
                SurfaceShimmerView(depthFraction: depth)
            }
            if drawsParticles, let particleConfig {
                GeometryReader { proxy in
                    StaticParticleField(
                        config: particleConfig,
                        seed: particleSeed,
                        densityScale: StaticParticleMetrics.stillFrameDensityScale,
                        spawnRegions: textZones.openWater,
                        minimumCount: minimumMarks,
                        exclusionRects: textZones.particleExclusionRects(in: proxy.size)
                    )
                }
            }
        }
    }

    // MARK: - Tuning

    /// The wash over all of the water, black at this opacity.
    ///
    /// The water alone holds white text at 4.89:1, but only just, and only where
    /// nothing is drawn over it. Particles are, and the brightest of them take a
    /// glyph they cross well under the floor on the palest stop. The wash takes
    /// that stop, Freshwater's Stop4 and the lightest in any dark palette, to
    /// 7.5:1, which is the room the thinned texture over the zones spends.
    ///
    /// **Over all of the water, not only under the words.** Confined to the
    /// widget's words it left the creature's side visibly lighter than the column
    /// beside it, which read as a panel laid over the water rather than as water.
    nonisolated public static let washStrength: Double = 0.25

    /// How much of the texture survives over the text zones.
    ///
    /// With the wash under it, the brightest particle in the catalog, a
    /// `freshwater-drift` bubble at its full alpha, leaves a glyph it crosses at
    /// 4.87:1 on the palest stop; at 0.2 the same bubble takes it to about
    /// 4.25:1. Not zero, because emptying the zones is the quickest way to make
    /// the water look thin, and on the medium and extra-large widgets they are
    /// half the tile.
    nonisolated public static let textureInTextZones: Double = 0.15

    /// The fewest particles the widget's water shows lit, however few the
    /// standard prices.
    ///
    /// Coverage is the right measure of how busy the water is, but it takes a
    /// handful of marks before there is a field to be busy: the small widget
    /// prices one or two of the larger silhouettes, which reads as a speck rather
    /// than as water. Four lifts only those small cases.
    ///
    /// **Marks, not particles.** It counted particles at first, and a kind that
    /// fades over its life is mostly faded in a still: Freshwater's bubbles, the
    /// free tier's water, are lit a quarter of their lives, so a floor of four
    /// drew four bubbles and about one could be seen. It now draws enough that
    /// four are lit (`StaticParticleField`'s `minimumCount`).
    nonisolated public static let defaultMinimumMarks = 4

    /// Seeds Still Water's scatter, as a journey's id seeds its own. Any stable
    /// string would do; this one names the scene, as `AmbientScene` names it.
    nonisolated public static let stillWaterSeedKey = AmbientScene.stillWater.rawValue

    // MARK: - Scene

    private var palette: [Color] {
        switch water {
        case let .journey(scene, theme):
            // The theme's stops only for a keyframe that names none, which no
            // shipped journey does: the fallback the share cards take too.
            let ids = scene.keyframe.gradientColorIDs
            return ids.isEmpty
                ? theme.galleryGradientColors
                : ids.map { Color($0, bundle: .module) }
        case .stillWater:
            return AmbientScene.stillWater.palette
        }
    }

    private var hueShiftDegrees: Double {
        guard case let .journey(scene, _) = water else { return 0 }
        return scene.keyframe.hueShiftDegrees
    }

    private var lightRays: LightRays? {
        guard case let .journey(scene, _) = water else { return nil }
        return scene.keyframe.lightRays
    }

    /// The particle layer this water draws, for a glance that draws it itself
    /// around measured content (`drawsParticles: false`): the watch glance.
    public static func particleLayer(for water: GlanceWater) -> (config: ParticleConfig, seed: UInt64)? {
        let backdrop = GlanceWaterBackdrop(water: water, textZones: .noType)
        guard let config = backdrop.particleConfig else { return nil }
        return (config, backdrop.particleSeed)
    }

    private var particleConfig: ParticleConfig? {
        switch water {
        case let .journey(scene, _):
            return scene.keyframe.particleConfig
        case .stillWater:
            // Marine life in silhouette, as Still Water draws it in the app.
            return AmbientScene.stillWater.particle
        }
    }

    private var particleSeed: UInt64 {
        switch water {
        case let .journey(scene, _): return StaticParticleField.seed(for: scene.journeyID)
        case .stillWater: return StaticParticleField.seed(for: Self.stillWaterSeedKey)
        }
    }

    // MARK: - Text zones

    /// All of the texture on open water, `textureInTextZones` of it on the type:
    /// each point's zone weight (1 on type, 0 on open water) mapped to how much of
    /// the texture shows there.
    private var textureMask: LinearGradient {
        LinearGradient(
            stops: textZones.stops.map {
                let opacity = 1 - $0.weight * (1 - Self.textureInTextZones)
                return Gradient.Stop(color: .white.opacity(opacity), location: $0.location)
            },
            startPoint: textZones.startPoint,
            endPoint: textZones.endPoint
        )
    }
}

// MARK: - Text zones

/// Where a glance draws its type, as weights along one axis of its canvas: 1 on
/// type, 0 on open water. The water behind it thins its texture over the type
/// and bears its particles clear of it (`GlanceWaterBackdrop`).
///
/// Two ways to get one. The widget writes its families' zones out, read off
/// layouts whose canvases WidgetKit fixes. The watch measures its own rows
/// (`rows(_:in:)`), because its page has no fixed canvas: seven display sizes,
/// the wearer's text size and nine languages all move them.
public struct GlanceTextZones: Equatable, Sendable {

    /// The direction the weights run in.
    public enum Axis: Equatable, Sendable {
        /// Leading to trailing: zones are columns.
        case horizontal
        /// Top to bottom: zones are bands.
        case vertical
    }

    /// One point on the profile.
    public struct Stop: Equatable, Sendable {

        /// Where along the axis, 0...1.
        public let location: CGFloat
        /// 1 on type, 0 on open water.
        public let weight: Double

        public init(_ location: CGFloat, _ weight: Double) {
            self.location = location
            self.weight = weight
        }
    }

    public let axis: Axis
    /// In order along the axis, spanning it: the first at 0 and the last at 1.
    public let stops: [Stop]

    /// - Parameters:
    ///   - axis: The direction `stops` run in.
    ///   - stops: In order along the axis. None at all is read as no type
    ///     anywhere, rather than as a mask that hides the whole texture.
    public init(axis: Axis, stops: [Stop]) {
        self.axis = axis
        self.stops = stops.isEmpty ? [Stop(0, 0), Stop(1, 0)] : stops
    }

    /// No type anywhere: every point is open water.
    public static let noType = GlanceTextZones(axis: .vertical, stops: [])

    var startPoint: UnitPoint { axis == .horizontal ? .leading : .top }
    var endPoint: UnitPoint { axis == .horizontal ? .trailing : .bottom }

    // MARK: Open water

    /// Where the particles are born: the stretches of the canvas where the weight
    /// is under a half, as unit rects running its full width or height.
    ///
    /// Derived from the profile rather than written out beside it, so the two
    /// cannot disagree: retune a zone and the water the particles use follows.
    /// Spawn positions alone do not protect the type from large silhouettes;
    /// `particleExclusionRects` also keeps their complete footprints clear.
    public var openWater: [CGRect] {
        var intervals: [(start: CGFloat, end: CGFloat)] = []
        // Before the first stop the weight is the first stop's, and after the
        // last it is the last's, as the mask's gradient extends them.
        var start: CGFloat? = (stops.first?.weight ?? 0) < 0.5 ? 0 : nil
        for (from, to) in zip(stops, stops.dropFirst()) {
            let fromOpen = from.weight < 0.5
            guard fromOpen != (to.weight < 0.5) else { continue }
            // Where the weight crosses a half, between the two stops.
            let t = CGFloat((0.5 - from.weight) / (to.weight - from.weight))
            let crossing = from.location + t * (to.location - from.location)
            if fromOpen, let open = start {
                intervals.append((open, crossing))
                start = nil
            } else {
                start = crossing
            }
        }
        if let open = start {
            intervals.append((open, 1))
        }
        return intervals
            .filter { $0.end > $0.start }
            .map { interval in
                switch axis {
                case .horizontal:
                    return CGRect(x: interval.start, y: 0, width: interval.end - interval.start, height: 1)
                case .vertical:
                    return CGRect(x: 0, y: interval.start, width: 1, height: interval.end - interval.start)
                }
            }
    }

    /// The complement of the spawn regions, padded in canvas points so text
    /// and progress indicators keep the same gap on every widget size. Rain
    /// uses these bounds too, although its columns have their own spawn path.
    func particleExclusionRects(in size: CGSize, clearance: CGFloat = 6) -> [CGRect] {
        var intervals: [(start: CGFloat, end: CGFloat)] = []
        var cursor: CGFloat = 0
        for region in openWater {
            let start = min(1, max(0, axis == .horizontal ? region.minX : region.minY))
            let end = min(1, max(0, axis == .horizontal ? region.maxX : region.maxY))
            if start > cursor { intervals.append((cursor, start)) }
            cursor = max(cursor, end)
        }
        if cursor < 1 { intervals.append((cursor, 1)) }
        return intervals.map { interval in
            let rect: CGRect
            switch axis {
            case .horizontal:
                rect = CGRect(x: interval.start * size.width, y: 0,
                              width: (interval.end - interval.start) * size.width, height: size.height)
            case .vertical:
                rect = CGRect(x: 0, y: interval.start * size.height,
                              width: size.width, height: (interval.end - interval.start) * size.height)
            }
            return rect.insetBy(dx: -clearance, dy: -clearance)
        }
    }

    // MARK: Measured rows

    /// How far a measured row's zone reaches past its type, in points.
    public static let rowReach: CGFloat = 4

    /// How far past that the zone fades out to open water, in points. About the
    /// widget's own fade, a tenth of a small tile, which is a tenth of a watch
    /// display too.
    public static let rowFade: CGFloat = 16

    /// Bands across the whole canvas, one around each of `rows`: the frames a
    /// glance measured its type at, in the points of a canvas `size` big.
    ///
    /// Each band reaches `rowReach` past its type and fades to open water over
    /// `rowFade`, the shape the widget's families are written in, and two bands
    /// whose fades would meet merge into one. Full-width because a row of type
    /// is read as a line: particles either side of a short caption would crowd
    /// it as much as one behind it.
    public static func rows(_ rows: [CGRect], in size: CGSize) -> GlanceTextZones {
        guard size.height > 0 else { return .noType }
        let reach = rowReach / size.height
        let fade = rowFade / size.height

        let spans = rows
            .filter { !$0.isNull && !$0.isInfinite && $0.height > 0 }
            .map { (start: $0.minY / size.height - reach, end: $0.maxY / size.height + reach) }
            .sorted { $0.start < $1.start }
        var bands: [(start: CGFloat, end: CGFloat)] = []
        for span in spans {
            if let last = bands.last, span.start - fade <= last.end + fade {
                bands[bands.count - 1].end = max(last.end, span.end)
            } else {
                bands.append(span)
            }
        }
        guard !bands.isEmpty else { return .noType }

        var stops: [Stop] = []
        for band in bands {
            for location in [band.start - fade, band.start, band.end, band.end + fade] {
                // Clamped to the canvas, with the weight read where it lands, so
                // a band cut off by an edge still meets it at the right strength.
                let clamped = min(1, max(0, location))
                let stop = Stop(clamped, weight(at: clamped, in: band, fade: fade))
                if stops.last != stop {
                    stops.append(stop)
                }
            }
        }
        // The profile spans the whole axis, as a written-out one does.
        if let first = stops.first, first.location > 0 {
            stops.insert(Stop(0, 0), at: 0)
        }
        if let last = stops.last, last.location < 1 {
            stops.append(Stop(1, 0))
        }
        return GlanceTextZones(axis: .vertical, stops: stops)
    }

    /// One band's weight at `location`: 1 across the band, falling to 0 over
    /// `fade` either side of it.
    private static func weight(
        at location: CGFloat,
        in band: (start: CGFloat, end: CGFloat),
        fade: CGFloat
    ) -> Double {
        if location >= band.start, location <= band.end { return 1 }
        let distance = location < band.start ? band.start - location : location - band.end
        return Double(max(0, 1 - distance / max(fade, .leastNonzeroMagnitude)))
    }
}
