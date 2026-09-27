import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI

/// The water behind the widget's system families: the tank's own journey scene,
/// always on the journey's dark palette.
///
/// It used to be `ThemeBackdrop`, the flat biome gradient, so a widget over a
/// `petal-raft` tank drew the same colour as one over `snow-viewing`, and
/// neither looked like the tank. This draws the tank's water instead: the
/// keyframe's own stops and hue shift, its light rays, the storm's broken
/// surface, and a still frame of its particle field.
///
/// **Those are the share cards' pieces, for the same reason.** WidgetKit renders
/// the view once into an archive, the way `ImageRenderer` renders a card, so the
/// live `TankBackgroundView` would arrive as gradient and rays over an empty
/// particle layer: its field is SpriteKit, which draws nothing there.
/// `StaticParticleField` is the same field, read back off the same emitters and
/// drawn in a `Canvas`.
///
/// **Always the dark palette, whatever the home screen is in.** Every label on
/// the widget is white. White holds on every journey's dark stops, at 4.89:1 at
/// worst on the Freshwater stops both Freshwater journeys draw, and fails on the
/// Light stops of 14 of the 17 journeys, down to 1.13:1 on `snow-viewing`.
/// `TankWidgetBackdropTests` holds the dark floor. The cost is that a Light-mode
/// home screen shows the Dark-mode version of the tank's water, as it showed the
/// dark theme gradient before. Following the appearance would need an ink that
/// changes with the water, as the share cards' does, on every label, bar and
/// ring the widget draws.
///
/// **The type gets room over the water.** A wash dims the whole tile's water,
/// and where a family draws its labels the particle field and the storm's
/// surface thin over them (`washStrength`, `textureInTextZones`). The light rays
/// are left whole: a shaft that fades out partway down reads as a fault, and the
/// rays are faint (the brightest shaft is 0.17) on water that holds white at
/// 10.5:1 or better on every journey that has them.
///
/// **The particles are born in the open water, not under the type.** The tile
/// carries the particles its whole area would, spread evenly around the
/// creature (`TextZone.openWater`), and never fewer than `minimumParticles`.
/// Scattered over the whole tile, a fresh tank's handful could all land under
/// the type, where the thinning leaves them nearly invisible, and the water
/// around the creature stood empty: on a Day 1 `quiet-pond` tank, every
/// duckweed did.
struct TankWidgetBackdrop: View {

    /// What the backdrop draws.
    enum Water: Equatable {
        /// A tank's journey, at the keyframe the tank is drawing.
        case journey(JourneyScene, theme: SpeciesTheme)
        /// No tank: Still Water, the app's "nothing chosen yet" water, which the
        /// onboarding tour and the new-tank flow draw before a biome is picked.
        case stillWater
    }

    /// Where a family draws its type. The texture thins over it, and new
    /// particles are born clear of it.
    enum TextZone: Equatable {
        /// Across the top and the bottom, with the creature between (small, large).
        case bands
        /// Down the trailing half, beside the creature (medium, extra-large).
        case trailingColumn
        /// Across the middle, where the empty state centres its line.
        case center
    }

    let water: Water
    let textZone: TextZone

    var body: some View {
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

    /// The layers that thin over the type: the storm's broken surface and the
    /// particle field.
    @ViewBuilder
    private var texture: some View {
        ZStack {
            // A still frame of the surface: passing no time is the whole
            // difference between this and the live one.
            if let depth = SurfaceShimmerView.depthFraction(for: particleConfig) {
                SurfaceShimmerView(depthFraction: depth)
            }
            if let particleConfig {
                StaticParticleField(
                    config: particleConfig,
                    progress: particleProgress,
                    seed: particleSeed,
                    densityScale: StaticParticleMetrics.stillFrameDensityScale,
                    spawnRegions: textZone.openWater,
                    minimumCount: Self.minimumParticles
                )
            }
        }
    }

    // MARK: - Tuning

    /// The wash over the whole tile's water, black at this opacity.
    ///
    /// The water alone holds white text at 4.89:1, but only just, and only where
    /// nothing is drawn over it. Particles are, and the brightest of them take a
    /// glyph they cross well under the floor on the palest stop. The wash takes
    /// that stop, Freshwater's Stop4 and the lightest in any dark palette, to
    /// 7.5:1, which is the room the thinned texture over the zones spends.
    ///
    /// **Over the whole tile, not only under the words.** Confined to the words'
    /// zone it left the creature's side visibly lighter than the column beside
    /// it, which read as a panel laid over the water rather than as water.
    static let washStrength: Double = 0.25

    /// How much of the texture survives over the text zones.
    ///
    /// With the wash under it, the brightest particle in the catalog, a
    /// `freshwater-drift` bubble at its full alpha, leaves a glyph it crosses at
    /// 4.87:1 on the palest stop; at 0.2 the same bubble takes it to about
    /// 4.25:1. Not zero, because emptying the zones is the quickest way to make
    /// the water look thin, and on the medium and extra-large tiles they are
    /// half the widget.
    static let textureInTextZones: Double = 0.15

    /// The fewest particles the water carries, however sparse the tank.
    ///
    /// Coverage is the right measure of how busy the water is, but it takes a
    /// handful of marks before there is a field to be busy: a fresh tank on the
    /// small tile prices one or two of the larger silhouettes, which reads as a
    /// speck rather than as water. Four lifts only those early, small cases; a
    /// tank a few days in already carries more.
    static let minimumParticles = 4

    /// Where on the shared density ramp Still Water sits: the calm mid-fill the
    /// app's own Still Water was composed at (`StillWaterScene.progress`, which
    /// lives in a target this one does not link; the tests hold the two equal).
    static let stillWaterProgress: Double = 0.45

    /// Seeds Still Water's scatter, as a journey's id seeds its own. Any stable
    /// string would do; this one names the scene.
    static let stillWaterSeedKey = "still-water"

    // MARK: - Scene

    private var palette: [Color] {
        switch water {
        case let .journey(scene, theme):
            // The theme's stops only for a keyframe that names none, which no
            // shipped journey does: the fallback the share cards take too.
            let ids = scene.keyframe.gradientColorIDs
            return ids.isEmpty
                ? theme.galleryGradientColors
                : ids.map { Color($0, bundle: .sharedUI) }
        case .stillWater:
            return SceneGradients.stillWater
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

    private var particleConfig: ParticleConfig? {
        switch water {
        case let .journey(scene, _):
            return scene.keyframe.particleConfig
        case .stillWater:
            // Marine life in silhouette, as Still Water draws it in the app.
            return ParticleConfig(kind: .driftingCreatures)
        }
    }

    private var particleProgress: Double {
        switch water {
        case let .journey(scene, _): return scene.progress
        case .stillWater: return Self.stillWaterProgress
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
    /// each point's zone weight (1 on type, 0 on open water) mapped to how much
    /// of the texture shows there.
    private var textureMask: LinearGradient {
        let profile = textZone.profile
        return LinearGradient(
            stops: profile.stops.map {
                let opacity = 1 - $0.weight * (1 - Self.textureInTextZones)
                return Gradient.Stop(color: .white.opacity(opacity), location: $0.location)
            },
            startPoint: profile.start,
            endPoint: profile.end
        )
    }
}

// MARK: - Water

extension TankWidgetBackdrop.Water {

    /// The water a snapshot's widget is drawn on.
    ///
    /// The tank's journey, from the bundled catalog, at the keyframe the tank is
    /// drawing: the whole scenery segments its bar has crossed, over the
    /// journey's segment count (`Tank.stepsSegmentsPerBar`), which is what the
    /// tank's own backdrop reads when its bar is at rest. So the widget and the
    /// tank show the same palette, the same particles and the same density. A
    /// finished tank takes the journey's last keyframe, as its share card does,
    /// and a journey the catalog no longer has falls back to the theme's default,
    /// as every render path does.
    ///
    /// Read from the catalog here rather than carried on the entry, as the
    /// sprite is, because the catalog is compiled data rather than a file in a
    /// shared container: the view stays a pure function of its entry, and every
    /// mount of it (the widget, onboarding's placement page, the App Store frame
    /// and the snapshot suite) draws the same water without having to be handed
    /// it.
    init(snapshot: WatchTankSnapshot) {
        guard let tank = snapshot.tank else {
            self = .stillWater
            return
        }
        let progress: Double
        if tank.isCompleted {
            progress = 1
        } else {
            let segment = ProgressionBudgets.stepsSegment(
                stepDelta: snapshot.tankStepDelta,
                tankOrdinal: tank.tankOrdinal,
                segmentsPerBar: tank.stepsSegmentsPerBar
            )
            progress = Double(segment) / Double(max(1, tank.stepsSegmentsPerBar))
        }
        let theme = tank.companionSpecies.theme
        self = .journey(
            BundledJourneyRepository().scene(journeyID: tank.journeyID, theme: theme, progress: progress),
            theme: theme
        )
    }
}

// MARK: - Text zones

extension TankWidgetBackdrop.TextZone {

    /// A text zone as weights along one axis of the tile: 1 on type, 0 on open
    /// water.
    struct Profile {

        enum Axis {
            case horizontal
            case vertical
        }

        let axis: Axis
        let stops: [(location: CGFloat, weight: Double)]

        var start: UnitPoint { axis == .horizontal ? .leading : .top }
        var end: UnitPoint { axis == .horizontal ? .trailing : .bottom }
    }

    /// Where the particles are born: the stretches of the tile where the zone's
    /// weight is under a half, as unit rects running the tile's full width or
    /// height.
    ///
    /// Derived from the profile rather than written out beside it, so the two
    /// cannot disagree: retune a zone and the water the particles use follows.
    /// Particles near a region's edge still spill a little into the zone, where
    /// the thinning fades them, so the field ends softly rather than on a line.
    var openWater: [CGRect] {
        let profile = self.profile
        var intervals: [(start: CGFloat, end: CGFloat)] = []
        var start: CGFloat? = profile.stops.first.flatMap { $0.weight < 0.5 ? $0.location : nil }
        for (from, to) in zip(profile.stops, profile.stops.dropFirst()) {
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
        if let open = start, let last = profile.stops.last {
            intervals.append((open, last.location))
        }
        return intervals.map { interval in
            switch profile.axis {
            case .horizontal:
                return CGRect(x: interval.start, y: 0, width: interval.end - interval.start, height: 1)
            case .vertical:
                return CGRect(x: 0, y: interval.start, width: 1, height: interval.end - interval.start)
            }
        }
    }

    /// Read off the families' layouts at WidgetKit's 16 pt content margin. The
    /// small tile's name row sits at 10-20% of its height and its bar row at
    /// 81-90%; the large tile's title at 4-16% and its bars at 83-96%; the
    /// medium and extra-large column starts at 52% of the width; and the empty
    /// state's line spans 23-77% of the shorter tiles. Each zone reaches a
    /// little past its type and fades over about a tenth of the tile, so the
    /// edge never reads as a line across the water.
    var profile: Profile {
        switch self {
        case .bands:
            return Profile(
                axis: .vertical,
                stops: [(0, 1), (0.22, 1), (0.34, 0), (0.68, 0), (0.80, 1), (1, 1)]
            )
        case .trailingColumn:
            return Profile(
                axis: .horizontal,
                stops: [(0, 0), (0.40, 0), (0.52, 1), (1, 1)]
            )
        case .center:
            return Profile(
                axis: .vertical,
                stops: [(0, 0), (0.12, 0), (0.26, 1), (0.74, 1), (0.88, 0), (1, 0)]
            )
        }
    }
}
