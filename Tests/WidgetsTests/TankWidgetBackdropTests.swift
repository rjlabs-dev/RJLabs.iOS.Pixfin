#if canImport(UIKit)
import AppDependencies
import Foundation
import Models
import SharedUI
import SpriteKit
import TankBackground
import Testing
import UIKit
import WidgetKit

@testable import Widgets

/// The widget's water: which scene a snapshot draws, and the contrast the
/// widget's white type keeps over it.
///
/// The water is pinned to each journey's **dark** palette because every label
/// on the widget is white. This suite holds the two floors that choice rests
/// on: white on the water itself, and white where a particle, thinned over the
/// type, crosses a glyph on the palest stop the water can draw.
///
/// A stop is a gradient *endpoint*, so no pixel between two of them is more
/// extreme than the worse one: checking the endpoints bounds the gradient. The
/// keyframe's hue shift is not modelled, as the other contrast suites do not
/// model it either: SwiftUI performs it in a space this test does not
/// reproduce, and on the palest palette it moves the figure by hundredths.
@MainActor
struct TankWidgetBackdropTests {

    /// WCAG 2.1 SC 1.4.3 for text below the large-text threshold. The widget's
    /// smallest labels are `.caption2`, so the large-text allowance is not taken.
    private static let minimumRatio = 4.5

    private static let catalog = BundledJourneyRepository()

    // MARK: - Which water

    @Test("a running tank draws its journey at the scenery segment its bar has crossed")
    func runningTankDrawsTheTanksKeyframe() {
        // A first tank's 40,000 steps over five scenery segments: 20,000 has
        // crossed two of them, so the tank draws 2/5 of its journey, not the
        // bar's 1/2. The widget draws what the tank draws.
        let water = TankWidgetBackdrop.Water(snapshot: Self.snapshot(journeyID: "quiet-pond", steps: 20_000))
        let quietPond = Self.catalog.journey(id: "quiet-pond")!

        #expect(water == .journey(JourneyScene(journey: quietPond, progress: 0.4), theme: .freshwater))
    }

    @Test("a finished tank draws its journey's last keyframe, whatever its bar reads")
    func finishedTankDrawsTheLastKeyframe() {
        let water = TankWidgetBackdrop.Water(
            snapshot: Self.snapshot(speciesID: "koi", journeyID: "petal-raft", steps: 12_000, completed: true)
        )
        let petalRaft = Self.catalog.journey(id: "petal-raft")!

        #expect(water == .journey(JourneyScene(journey: petalRaft, progress: 1), theme: .satoyama))
    }

    @Test("a journey the catalog does not have falls back to the theme's default")
    func unknownJourneyFallsBackToTheThemesDefault() {
        let water = TankWidgetBackdrop.Water(snapshot: Self.snapshot(journeyID: "retired-journey", steps: 0))
        let fallback = Self.catalog.defaultJourney(for: .freshwater)

        #expect(water == .journey(JourneyScene(journey: fallback, progress: 0), theme: .freshwater))
    }

    @Test("with no tank the widget draws Still Water")
    func noTankDrawsStillWater() {
        #expect(TankWidgetBackdrop.Water(snapshot: .empty) == .stillWater)
    }

    /// The widget restates this number because the target holding the app's own
    /// is one it does not link, and a restated number is free to drift.
    @Test("the widget's Still Water sits on the density ramp where the app's does")
    func stillWaterMatchesTheApp() {
        #expect(TankWidgetBackdrop.stillWaterProgress == StillWaterScene.progress)
    }

    @Test("each family's text zone is where its layout puts the words")
    func textZonesFollowTheLayouts() {
        let running = TankWidgetView(
            entry: TankWidgetEntry(date: Self.date, snapshot: Self.snapshot(journeyID: "freshwater-drift", steps: 0))
        )
        #expect(running.textZone(for: .systemSmall) == .bands)
        #expect(running.textZone(for: .systemLarge) == .bands)
        #expect(running.textZone(for: .systemMedium) == .trailingColumn)
        #expect(running.textZone(for: .systemExtraLarge) == .trailingColumn)

        // The empty state centres its line on every tile.
        let empty = TankWidgetView(entry: TankWidgetEntry(date: Self.date, snapshot: .empty))
        for family in [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge] {
            #expect(empty.textZone(for: family) == .center)
        }
    }

    /// The particles are born where the words are not, so a fresh tank's handful
    /// cannot all land under them: beside the column on the medium and
    /// extra-large tiles, between the bands on the small and large, and above
    /// and below the empty state's line. Each region is where its zone's weight
    /// is under a half, which is its ramp's midpoint.
    @Test("the particles' open water is wherever the text zone is under half")
    func openWaterIsWhereTheWordsAreNot() {
        #expect(Self.matches(
            TankWidgetBackdrop.TextZone.trailingColumn.openWater,
            [CGRect(x: 0, y: 0, width: 0.46, height: 1)]
        ))
        #expect(Self.matches(
            TankWidgetBackdrop.TextZone.bands.openWater,
            [CGRect(x: 0, y: 0.28, width: 1, height: 0.46)]
        ))
        #expect(Self.matches(
            TankWidgetBackdrop.TextZone.center.openWater,
            [CGRect(x: 0, y: 0, width: 1, height: 0.19), CGRect(x: 0, y: 0.81, width: 1, height: 0.19)]
        ))
    }

    // MARK: - Contrast

    @Test("white type clears 4.5:1 on every palette the widget can draw, dark")
    func darkPalettesClearTheFloor() {
        let palettes = Self.palettes
        #expect(palettes.count == 18, "expected every shipped journey and Still Water, got \(palettes.count)")

        for (name, stopIDs) in palettes {
            for id in stopIDs {
                guard let stop = Self.resolved(id, .dark) else {
                    Issue.record("\(id) is named by \(name) but is not in SharedUI's catalog")
                    continue
                }
                let ratio = Self.contrast(.white, stop)
                #expect(
                    ratio >= Self.minimumRatio,
                    """
                    \(name) draws the widget's white type at \(String(format: "%.2f", ratio)):1 \
                    on \(id)'s dark variant, under the \(Self.minimumRatio):1 floor. Darken the \
                    stop rather than the type: every label on the widget is white.
                    """
                )
            }
        }
    }

    /// The water alone clears the floor, but the particles are drawn over it and
    /// the brightest of them take a glyph they cross well under it. What keeps
    /// the type readable is the wash over the water and the texture thinned over
    /// the text zones, so this measures the brightest mark each layer can make,
    /// thinned, over the palest stop of its own palette with the wash over it.
    ///
    /// The palest stop rather than the ones each zone actually spans, which
    /// bounds every family at once; and the worst case this finds is
    /// `freshwater-drift`'s bubbles, at 4.87:1.
    @Test("a particle thinned over the type leaves white at 4.5:1 on the palest stop")
    func thinnedParticlesKeepTheFloor() {
        var layers: [(name: String, stopIDs: [String], particles: [ParticleConfig])] =
            Self.catalog.allJourneys().map { journey in
                (
                    name: journey.id,
                    stopIDs: Self.stopIDs(of: journey),
                    particles: Array(Set(journey.keyframes.compactMap(\.particleConfig)))
                )
            }
        layers.append((
            name: "still-water",
            stopIDs: SceneGradients.stillWaterColorIDs,
            particles: [ParticleConfig(kind: .driftingCreatures)]
        ))

        for (name, stopIDs, particles) in layers {
            let stops = stopIDs.compactMap { Self.resolved($0, .dark) }
            guard let palest = stops.max(by: { Self.luminance($0) < Self.luminance($1) }) else {
                Issue.record("\(name) has no stops that resolve")
                continue
            }
            let washed = Self.composite(
                UIColor.black.withAlphaComponent(CGFloat(TankWidgetBackdrop.washStrength)),
                over: palest
            )
            for particle in particles {
                for mark in Self.brightestMarks(of: particle) {
                    let alpha = mark.alpha * CGFloat(TankWidgetBackdrop.textureInTextZones)
                    let under = mark.additive
                        ? Self.add(mark.tint, alpha: alpha, onto: washed)
                        : Self.composite(mark.tint.withAlphaComponent(alpha), over: washed)
                    let ratio = Self.contrast(.white, under)
                    #expect(
                        ratio >= Self.minimumRatio,
                        """
                        A \(particle.kind.rawValue) particle on \(name) leaves the widget's type at \
                        \(String(format: "%.2f", ratio)):1 where it crosses a glyph. Thin the texture \
                        further over the text zones, or deepen the wash over the water.
                        """
                    )
                }
            }
        }
    }

    /// Records why the pin exists rather than asserting a floor. It fails only if
    /// every palette ever gets dark enough in Light to hold white, at which point
    /// the pin, this test and the backdrop's comment should all go.
    @Test("the light palettes still need the pin")
    func lightPalettesStillNeedThePin() {
        let failing = Self.palettes.filter { _, stopIDs in
            stopIDs
                .compactMap { Self.resolved($0, .light) }
                .contains { Self.contrast(.white, $0) < Self.minimumRatio }
        }
        #expect(
            !failing.isEmpty,
            "Every palette the widget draws now holds white in Light, so the dark pin is no longer needed."
        )
    }

    // MARK: - Fixtures

    private static let date = Date(timeIntervalSince1970: 1_000)

    /// A first tank at a given step total. Five scenery segments, as every
    /// shipped journey has.
    private static func snapshot(
        speciesID: String = "goldfish",
        journeyID: String,
        steps: Int,
        completed: Bool = false
    ) -> WatchTankSnapshot {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journeyID,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: date
        )
    }

    /// Every palette the widget can draw: each shipped journey's, and Still
    /// Water's for the tile with no tank.
    private static var palettes: [(name: String, stopIDs: [String])] {
        let journeys: [(name: String, stopIDs: [String])] = catalog.allJourneys().map {
            (name: $0.id, stopIDs: stopIDs(of: $0))
        }
        return journeys + [(name: "still-water", stopIDs: SceneGradients.stillWaterColorIDs)]
    }

    /// Every keyframe of a shipped journey names the same stops; taking the
    /// union rather than the first keyframe's keeps that from being an assumption.
    private static func stopIDs(of journey: Journey) -> [String] {
        Array(Set(journey.keyframes.flatMap(\.gradientColorIDs))).sorted()
    }

    /// The brightest mark a particle layer can make: each tint it is drawn in, at
    /// the highest alpha a particle of it is born or peaks at, and whether it
    /// adds light.
    ///
    /// An additive kind is modelled as truly additive, which is brighter than
    /// what the still field actually composites (its `Canvas` blends against its
    /// own transparent backing and then lays the layer over the water), so the
    /// figure errs on the safe side. The same goes for taking each texture's
    /// fullest pixel rather than its average.
    private static func brightestMarks(
        of config: ParticleConfig
    ) -> [(tint: UIColor, alpha: CGFloat, additive: Bool)] {
        let emitter = ParticleEmitterFactory.make(kind: config.kind)
        var alpha = emitter.particleAlpha + emitter.particleAlphaRange / 2
        if let sequence = emitter.particleAlphaSequence {
            // A sequence replaces the birth alpha outright, so its peak is in
            // the keyframe values.
            let peak = (0..<sequence.count())
                .compactMap { (sequence.getKeyframeValue(for: $0) as? NSNumber).map { CGFloat($0.doubleValue) } }
                .max()
            alpha = peak ?? alpha
        }
        if case .fallingBand = config.motion {
            // The drop the wake trails is drawn at its own alpha, not the wake's.
            alpha = max(alpha, CGFloat(StaticParticleMetrics.rainDropAlpha))
        }
        let tints = ParticleEmitterFactory.tintVariants(for: config.kind)
        return (tints.isEmpty ? [emitter.particleColor] : tints).map {
            (tint: $0, alpha: min(1, alpha), additive: emitter.particleBlendMode == .add)
        }
    }

    /// Two lists of unit rects agree to within floating-point noise: the regions
    /// are computed from the zone's stops, so they land a hair off the literals.
    private static func matches(_ actual: [CGRect], _ expected: [CGRect]) -> Bool {
        guard actual.count == expected.count else { return false }
        return zip(actual, expected).allSatisfy { a, e in
            abs(a.minX - e.minX) < 0.0001 && abs(a.minY - e.minY) < 0.0001
                && abs(a.width - e.width) < 0.0001 && abs(a.height - e.height) < 0.0001
        }
    }

    // MARK: - Colour

    private static func resolved(_ id: String, _ style: UIUserInterfaceStyle) -> UIColor? {
        UIColor(named: id, in: .sharedUI, compatibleWith: nil)?
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    private static func components(_ color: UIColor) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
    }

    /// Source-over, which is what a translucent layer resolves to against an
    /// opaque one.
    private static func composite(_ top: UIColor, over bottom: UIColor) -> UIColor {
        let t = components(top)
        let b = components(bottom)
        return UIColor(
            red: t.r * t.a + b.r * (1 - t.a),
            green: t.g * t.a + b.g * (1 - t.a),
            blue: t.b * t.a + b.b * (1 - t.a),
            alpha: 1
        )
    }

    /// Additive light: the tint at `alpha` added to what is under it, clipped at
    /// white.
    private static func add(_ tint: UIColor, alpha: CGFloat, onto bottom: UIColor) -> UIColor {
        let t = components(tint)
        let b = components(bottom)
        return UIColor(
            red: min(1, b.r + t.r * alpha),
            green: min(1, b.g + t.g * alpha),
            blue: min(1, b.b + t.b * alpha),
            alpha: 1
        )
    }

    /// WCAG 2.1 relative luminance on the sRGB components the catalog stores.
    private static func luminance(_ color: UIColor) -> Double {
        let c = components(color)
        func channel(_ value: CGFloat) -> Double {
            let v = Double(value)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    private static func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
#endif
