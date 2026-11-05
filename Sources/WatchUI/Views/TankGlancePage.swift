import AppDependencies
import ComposableArchitecture
import Models
import Progression
import SharedUI
import SwiftUI

/// Read-only glance at the active tank: the creature at its current stage, its
/// name, today's walk as a ring with the tank's steps as a thin bar under it, and a
/// "Day N · stage" caption. The steps are read through the same
/// `ProgressionBudgets` rules the phone uses, so the two surfaces can't drift.
///
/// **A ring for today and a bar for the tank**, the tank screen's own grammar and
/// the Lock Screen's. The ring is SharedUI's `TankAccessory.Ring`, the one the
/// circular complication and the Lock Screen's circular widget draw: today's walk,
/// filling toward the day's goal, with a check once it is met. It used to be the
/// tank's steps, which take a week or more to fill, so the only ring on the wrist
/// was one nobody could close in a day.
///
/// **With no walk to draw, what it drew before there was one.** Today's walk exists
/// only for a running tank whose phone has read one, so a finished tank, no step
/// access and a fresh install before its first read keep the tank's ring, and no
/// bar: the ring already is the tank.
///
/// Drawn from `glance`, the phone's snapshot carried onto the wrist's own clock, so
/// the day and today's ring turn over at midnight here too, rather than whenever
/// the phone next pushes.
///
/// **Over the tank's own water**, as the home-screen widget draws it
/// (`GlanceWaterBackdrop`): the journey's keyframe, its rays and a still frame of
/// its particles, full-bleed under the time, and Still Water with no tank. It was
/// plain black, which looked like no tank at all.
///
/// - **The type gets room.** The page measures where it drew its words
///   (`GlanceLayoutFrames`) and the water thins its particles over them, as the
///   widget's families do over theirs. Measured rather than written out, because
///   the page has no fixed canvas: seven display sizes, the wearer's text size and
///   nine languages all move its rows. The time the watch draws across the top is
///   type too, so the top of the display counts as a row.
/// - **All of it white, on a dark page.** The water is always its journey's dark
///   palette, which holds white at 4.89:1 at worst and a secondary grey nowhere
///   near 4.5:1, so the caption is de-emphasised by size alone, as the widget's
///   are. The page pins its appearance dark: the wrist has no other, and a host
///   that does (the iOS snapshot suite) would otherwise draw black type over the
///   water.
/// - **No water while the wrist is lowered.** The always-on display dims to save
///   power, and a lit display full of colour is what it exists to avoid, so the
///   water goes and the creature, the ring and the words stay on black, as they
///   always drew there.
///
/// The whole watch app, now that the log-water page beside it has gone.
struct TankGlancePage: View {

    let store: StoreOf<WatchAppFeature>

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let snapshot = store.glance
        Group {
            if let tank = snapshot.tank {
                glance(tank: tank, snapshot: snapshot)
            } else {
                emptyState
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .backgroundPreferenceValue(GlanceLayoutFrames.self) { frames in
            if !isLuminanceReduced {
                water(snapshot.glanceWater, frames: frames)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    /// The water, full-bleed: under the time as well as the glance, which is where
    /// a watch draws an app's background.
    ///
    /// The zones are the page's own rows, resolved in this reader's space, plus the
    /// strip above the page's safe area, where watchOS draws the time. A reader
    /// that ignores the safe area still reports it, and it is that strip.
    ///
    /// **Every particle is drawn whole**, as on the widget and the share cards
    /// (`VisibleParticleField`): none crosses the display's edge or its rounded
    /// corners, and none sits over or beside the words, the creature or the ring.
    /// The backdrop's own field let particles spawn past the edges, so a snowflake
    /// in a corner came out cut in half by the display. The creature keeps its
    /// silhouette (`ImageSilhouette`) rather than its box, so the water between
    /// fins and around a tail stays.
    private func water(_ water: GlanceWater, frames: GlanceLayoutFrames.Value) -> some View {
        GeometryReader { proxy in
            let time = CGRect(x: 0, y: 0, width: proxy.size.width, height: proxy.safeAreaInsets.top)
            let rows = frames.type.map { proxy[$0] }
            ZStack {
                GlanceWaterBackdrop(
                    water: water,
                    textZones: .rows(rows + [time], in: proxy.size),
                    drawsParticles: false
                )
                if let layer = GlanceWaterBackdrop.particleLayer(for: water) {
                    VisibleParticleField(
                        config: layer.config,
                        seed: layer.seed,
                        exclusionRects: [time]
                            + rows.map { $0.insetBy(dx: -Layout.typeClearance, dy: -Layout.typeClearance) }
                            + frames.drawn.flatMap { $0.rects(in: proxy) }
                            + Self.displayCorners(in: proxy.size),
                        minimumCount: Layout.minimumWaterMarks
                    )
                    .equatable()
                }
            }
        }
        .ignoresSafeArea()
    }

    /// The water outside the display's rounded corners, as steps under each
    /// corner's arc, for whole particles to keep out of. The radius is taken
    /// generously: a watch's corners are a squircle, which starts curving sooner
    /// than a circular arc of the same radius.
    static func displayCorners(in size: CGSize) -> [CGRect] {
        guard size.width > 0, size.height > 0 else { return [] }
        let radius = min(size.width, size.height) * Layout.displayCornerFraction
        let steps = 8
        let band = radius / CGFloat(steps)
        var rects: [CGRect] = []
        for step in 0..<steps {
            // The arc reaches furthest into the water at a band's outer edge.
            let fromEdge = CGFloat(step) * band
            let reach = radius - (radius * radius - (radius - fromEdge) * (radius - fromEdge)).squareRoot()
            guard reach > 0 else { continue }
            rects += [
                CGRect(x: 0, y: fromEdge, width: reach, height: band),
                CGRect(x: size.width - reach, y: fromEdge, width: reach, height: band),
                CGRect(x: 0, y: size.height - fromEdge - band, width: reach, height: band),
                CGRect(x: size.width - reach, y: size.height - fromEdge - band, width: reach, height: band),
            ]
        }
        return rects
    }

    private func glance(tank: Tank, snapshot: WatchTankSnapshot) -> some View {
        let species = tank.companionSpecies
        // The stage the phone draws: the growth segment the tank's steps have
        // reached.
        let stage = species.growthStage(at: snapshot.stageIndex)
        // Continuous rather than in whole-segment jumps, so a short walk still
        // moves the tank's ring or bar. The segment crossings remain the
        // milestones (they pick the growth stage).
        let stepsFraction = ProgressionBudgets.stepsFraction(
            stepDelta: snapshot.tankStepDelta,
            tankOrdinal: tank.tankOrdinal
        )

        return VStack(spacing: 6) {
            sprite(species: species, stage: stage, variantID: tank.variantID)
                .frame(height: 54)

            Group {
                if tank.companionName.isEmpty {
                    species.displayNameText
                } else {
                    Text(verbatim: tank.companionName)
                }
            }
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .glanceType()

            // Not a row of type, so the water's surface does not thin behind it,
            // but whole particles still keep clear of it.
            TankAccessory.Ring(walk: snapshot.dailyWalk, tankFraction: stepsFraction)
                .glanceDrawn(clearance: Layout.typeClearance)

            // The tank's bar sits on its own caption, closer to it than to the
            // ring, so the bar, the day and the stage read as one thing: the tank.
            VStack(spacing: Layout.barCaptionSpacing) {
                if snapshot.dailyWalk != nil {
                    tankBar(stepsFraction)
                }
                caption(stage: stage, dayNumber: snapshot.dayNumber)
            }
            .glanceType()
        }
        .padding(.horizontal, 8)
    }

    /// The tank's steps as a thin green bar, while the ring above is today's walk:
    /// the system's linear progress bar, as the rectangular complication draws the
    /// tank's, with no glyph, since the walking figure is the ring's.
    ///
    /// **It fits the smallest watch.** The bar and its gap add 8 pt, which brings the
    /// glance to about 156 pt on the 40 mm watch - a 54 pt creature, the 42 pt ring
    /// the circular family has there, and a line each of the watch's headline and
    /// caption type - on a display 197 pt tall with the time across its top.
    ///
    /// A set width rather than the page's: a bar across the whole watch outweighs
    /// the ring it sits under, and one as wide as the caption would change length
    /// with the language.
    private func tankBar(_ fraction: Double) -> some View {
        ProgressView(value: fraction)
            .tint(.green)
            .frame(width: Layout.barWidth)
            .tankProgressAccessibility(fraction)
    }

    /// The creature, from the phone rather than from a bundled catalog.
    ///
    /// `species.image(.stage(_:))` - what every iOS surface calls - is always
    /// `nil` on watchOS: the art catalog is 93 MB compiled and a watchOS
    /// variant may not exceed 75 MB after thinning, so `CreatureArt` is
    /// excluded from the watch build entirely. The phone transfers the single
    /// sprite for the current species and stage over WatchConnectivity and it
    /// is read back from `CreatureSpriteCache` here.
    ///
    /// The key is compared against `store.cachedSpriteKey` rather than trusting
    /// the cache on its own for two reasons: the cached file is invisible to
    /// SwiftUI, so the state read is what re-renders the glance the moment a
    /// transfer lands; and immediately after a stage advance the cache still
    /// holds the *previous* stage, where drawing it would quietly show the
    /// wrong creature. The placeholder covers that gap, which lasts as long as
    /// one file transfer.
    ///
    /// The catalog branch in the middle is never taken on a watch and is not
    /// dead code: this page is also mounted on the iOS host, by
    /// `TankGlanceShowcase` for the App Store deck's watch frames and onboarding's
    /// home-screen page, and by the watch-page snapshot tests. None of them seeds a
    /// cached sprite key, so the first branch never matches, but all of them run in
    /// a process that links `CreatureArt`, so without this one the marketing
    /// frames, onboarding and the baselines would render an SF Symbol where the
    /// creature belongs.
    @ViewBuilder
    private func sprite(species: Species, stage: GrowthStage, variantID: String?) -> some View {
        if store.cachedSpriteKey == CreatureSpriteKey.make(species: species, stage: stage, variantID: variantID),
           let art = CreatureSpriteCache.image(species: species, stage: stage, variantID: variantID) {
            fittedSprite(art)
        } else if let art = species.uiImage(.stage(stage), variant: variantID) {
            fittedSprite(art)
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
                .glanceDrawn(clearance: Layout.creatureClearance)
        }
    }

    /// The art fitted to its slot, measured after the fit so the water keeps
    /// clear of what was drawn rather than of the slot around it.
    private func fittedSprite(_ image: UIImage) -> some View {
        let silhouette = image.cgImage.map { ImageSilhouette.unitRects(in: $0) }
            ?? [CGRect(x: 0, y: 0, width: 1, height: 1)]
        return Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .glanceDrawn(clearance: Layout.creatureClearance, unitRects: silhouette)
    }

    private func caption(stage: GrowthStage, dayNumber: Int) -> some View {
        // Stage display names live in SharedUI's catalog (the same source the
        // Encyclopedia + iOS mood label use), so resolve against `.sharedUI`.
        // Interpolated as a `Text` rather than a resolved `String`:
        // `String(localized:)` reads the process language, not the environment
        // locale, so the name would stay English inside a Japanese render.
        // White, the page's own ink, rather than the secondary grey it was drawn
        // in on black: over the water that grey falls under 4.5:1. The small size
        // is what de-emphasises it now.
        Text(
            "WatchApp.Glance.DayStage \(dayNumber) \(Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI))",
            bundle: .module
        )
            .font(.caption2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// White, as the widget's empty tile is, now that it sits on Still Water.
    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "fish")
                .font(.system(size: 30))
                .symbolRenderingMode(.hierarchical)
            Text("WatchApp.Glance.Empty", bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.center)
        }
        .glanceType()
        .padding()
    }

    private enum Layout {
        /// The tank's bar: about twice the ring above it, and well inside the 40 mm
        /// watch's 146 pt between its margins.
        static let barWidth: CGFloat = 96
        /// Between the tank's bar and its caption: less than the page's 6 pt, so
        /// the two sit together.
        static let barCaptionSpacing: CGFloat = 4
        /// The fewest particles the water shows lit, where the widget asks for
        /// four. The creature and the ring sit in the water the particles are
        /// born in and hide some of them, and the watch's display is bigger than
        /// the small tile the widget's four were chosen for. Measured on a fresh
        /// Freshwater tank, the free tier's first water: four showed about five
        /// bubbles across the watch and read as a few specks, six showed about
        /// eight and read as water, still short of the dozen a full tank draws.
        static let minimumWaterMarks = 6
        /// The gap whole particles keep from the creature's art, the widget's.
        static let creatureClearance: CGFloat = 12
        /// The gap whole particles keep from the words and the ring, the widget's.
        static let typeClearance: CGFloat = 6
        /// The display's corner radius as a share of its shorter side, taken
        /// generously (the mock in `WatchBezel` draws 0.30 of the width as a
        /// squircle, which curves in sooner than a circle of that radius).
        static let displayCornerFraction: CGFloat = 0.38
    }
}

// MARK: - Type frames

/// Where the glance drew its words and its creature, for the water behind it
/// to keep clear of (`GlanceTextZones.rows`, and the creature's silhouette).
/// Read in the background with `backgroundPreferenceValue` and resolved in a
/// `GeometryReader`, in the same layout pass that placed them, so the water
/// never trails the page by a frame. One key for both, because a background can
/// read only one.
struct GlanceLayoutFrames: PreferenceKey {

    struct Value {
        var type: [Anchor<CGRect>] = []
        var drawn: [GlanceDrawnFrame] = []
    }

    /// Computed rather than stored, so the key needs no `Sendable` storage.
    static var defaultValue: Value { Value() }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.type.append(contentsOf: next.type)
        value.drawn.append(contentsOf: next.drawn)
    }
}

/// Something the glance drew that is not a row of type - the creature, the
/// ring - and which parts of its frame are drawn, for whole particles to keep
/// a gap from.
struct GlanceDrawnFrame {
    let bounds: Anchor<CGRect>
    let clearance: CGFloat
    let unitRects: [CGRect]

    func rects(in proxy: GeometryProxy) -> [CGRect] {
        let frame = proxy[bounds]
        return unitRects.map { unit in
            CGRect(
                x: frame.minX + unit.minX * frame.width,
                y: frame.minY + unit.minY * frame.height,
                width: unit.width * frame.width, height: unit.height * frame.height
            ).insetBy(dx: -clearance, dy: -clearance)
        }
    }
}

private extension View {

    /// Marks this as a row of type the water keeps its particles clear of.
    func glanceType() -> some View {
        anchorPreference(key: GlanceLayoutFrames.self, value: .bounds) {
            GlanceLayoutFrames.Value(type: [$0])
        }
    }

    /// Marks this as drawn content whole particles keep a gap from. `unitRects`
    /// narrows it to the visible parts of an image, in unit space.
    func glanceDrawn(
        clearance: CGFloat,
        unitRects: [CGRect] = [CGRect(x: 0, y: 0, width: 1, height: 1)]
    ) -> some View {
        anchorPreference(key: GlanceLayoutFrames.self, value: .bounds) {
            GlanceLayoutFrames.Value(drawn: [GlanceDrawnFrame(bounds: $0, clearance: clearance, unitRects: unitRects)])
        }
    }
}
