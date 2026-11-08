#if os(iOS)
import AppDependencies
import CoreGraphics
import Foundation
import Models
import SpriteKit
import Testing
import UIKit

@testable import SharedUI

/// The water behind both glances, the home-screen widget and the watch app: the
/// contrast their white type keeps over it, and where its type zones put the
/// particles.
///
/// The water is pinned to each journey's **dark** palette because every label on
/// both glances is white. This suite holds the two floors that choice rests on:
/// white on the water itself, and white where a particle, thinned over the type,
/// crosses a glyph on the palest stop the water can draw.
///
/// A stop is a gradient *endpoint*, so no pixel between two of them is more
/// extreme than the worse one: checking the endpoints bounds the gradient. The
/// keyframe's hue shift is not modelled, as the other contrast suites do not
/// model it either: SwiftUI performs it in a space this test does not
/// reproduce, and on the palest palette it moves the figure by hundredths.
@MainActor
struct GlanceWaterBackdropTests {

    /// WCAG 2.1 SC 1.4.3 for text below the large-text threshold. The glances'
    /// smallest labels are `.caption2`, so the large-text allowance is not taken.
    private static let minimumRatio = 4.5

    private static let catalog = BundledJourneyRepository()

    // MARK: - Contrast

    @Test("white type clears 4.5:1 on every palette a glance can draw, dark")
    func darkPalettesClearTheFloor() {
        let palettes = Self.palettes
        #expect(palettes.count == 20, "expected every shipped journey and the no-tank fallback, got \(palettes.count)")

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
                    \(name) draws the glances' white type at \(String(format: "%.2f", ratio)):1 \
                    on \(id)'s dark variant, under the \(Self.minimumRatio):1 floor. Darken the \
                    stop rather than the type: every label on both glances is white.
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
    /// bounds every widget family and every watch at once; and the worst case
    /// this finds is `freshwater-drift`'s bubbles, at 4.87:1.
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
                UIColor.black.withAlphaComponent(CGFloat(GlanceWaterBackdrop.washStrength)),
                over: palest
            )
            for particle in particles {
                for mark in Self.brightestMarks(of: particle) {
                    let alpha = mark.alpha * CGFloat(GlanceWaterBackdrop.textureInTextZones)
                    let under = mark.additive
                        ? Self.add(mark.tint, alpha: alpha, onto: washed)
                        : Self.composite(mark.tint.withAlphaComponent(alpha), over: washed)
                    let ratio = Self.contrast(.white, under)
                    #expect(
                        ratio >= Self.minimumRatio,
                        """
                        A \(particle.kind.rawValue) particle on \(name) leaves the glances' type at \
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
            "Every palette the glances draw now holds white in Light, so the dark pin is no longer needed."
        )
    }

    /// watchOS has no appearances, so the watch's asset catalog keeps a colour
    /// set's Any variant and drops its Dark one. Without a `watch` entry of its own
    /// a stop reaches the wrist as its Light colour, which is how the first watch
    /// build drew white type on the water at 2.4:1.
    ///
    /// Read from the catalog's source rather than the built bundle, because an iOS
    /// build compiles no watch entries. Every stop is checked: each journey's, each
    /// theme's (what a keyframe with no stops of its own falls back to) and Still
    /// Water's.
    @Test("every stop a glance draws gives the watch its dark colour")
    func watchEntriesCarryTheDarkColour() throws {
        let ids = Set(
            Self.catalog.allJourneys().flatMap { Self.stopIDs(of: $0) }
                + SpeciesTheme.allCases.flatMap(\.galleryGradientColorIDs)
                + SceneGradients.stillWaterColorIDs
        )

        for id in ids.sorted() {
            let entries = try Self.colorSetEntries(id)
            let dark = entries.first { $0["idiom"] as? String == "universal" && Self.isDark($0) }
            let watch = entries.filter { $0["idiom"] as? String == "watch" }
            guard let dark else {
                Issue.record("\(id) has no Dark variant to give the watch")
                continue
            }
            #expect(watch.count == 1, "\(id) has \(watch.count) watch entries; the wrist draws its Light colour without one")
            guard let entry = watch.first else { continue }
            #expect(
                entry["appearances"] == nil,
                "\(id)'s watch entry carries appearances, which watchOS drops along with the entry"
            )
            #expect(
                (entry["color"] as? NSDictionary) == (dark["color"] as? NSDictionary),
                "\(id)'s watch entry is not its Dark colour; change the two together"
            )
        }
    }

    // MARK: - Text zones

    @Test("no type anywhere is all open water, whichever way it was asked for")
    func noTypeIsAllOpenWater() {
        let whole = [CGRect(x: 0, y: 0, width: 1, height: 1)]
        #expect(GlanceTextZones.noType.openWater == whole)
        // Empty stops read as no type, not as a mask that hides the texture.
        #expect(GlanceTextZones(axis: .horizontal, stops: []).openWater == whole)
        #expect(GlanceTextZones.rows([], in: CGSize(width: 200, height: 200)) == .noType)
        // A frame with no height, or none at all, is not a row.
        #expect(GlanceTextZones.rows([.zero, .null], in: CGSize(width: 200, height: 200)) == .noType)
        #expect(GlanceTextZones.rows([CGRect(x: 0, y: 80, width: 200, height: 20)], in: .zero) == .noType)
    }

    /// A row 80-100 pt down a 200 pt canvas: its zone reaches 4 pt past it
    /// (0.38-0.52) and fades out over 16 pt either side, so the particles' water
    /// ends where each fade is halfway, 8 pt further out.
    @Test("a measured row is a band around its type, fading to open water either side")
    func measuredRowIsABand() {
        let zones = GlanceTextZones.rows([CGRect(x: 40, y: 80, width: 120, height: 20)], in: Self.canvas)

        #expect(Self.matches(zones.stops, [(0, 0), (0.30, 0), (0.38, 1), (0.52, 1), (0.60, 0), (1, 0)]))
        #expect(Self.matches(
            zones.openWater,
            [CGRect(x: 0, y: 0, width: 1, height: 0.34), CGRect(x: 0, y: 0.56, width: 1, height: 0.44)]
        ))
    }

    /// The watch's name and caption sit either side of its ring, so they stay two
    /// bands; rows closer than their fades would merge, so no sliver of open
    /// water is left between two lines of type.
    @Test("rows whose fades would meet merge into one band")
    func closeRowsMerge() {
        let apart = GlanceTextZones.rows(
            [CGRect(x: 0, y: 40, width: 200, height: 20), CGRect(x: 0, y: 140, width: 200, height: 20)],
            in: Self.canvas
        )
        #expect(apart.openWater.count == 3)

        let close = GlanceTextZones.rows(
            [CGRect(x: 0, y: 120, width: 200, height: 10), CGRect(x: 0, y: 80, width: 200, height: 20)],
            in: Self.canvas
        )
        #expect(Self.matches(
            close.openWater,
            [CGRect(x: 0, y: 0, width: 1, height: 0.34), CGRect(x: 0, y: 0.71, width: 1, height: 0.29)]
        ))
    }

    /// The strip the watch draws its time in starts at the top edge, so its band
    /// is cut off there and meets the edge at full strength.
    @Test("a row at the edge meets it at full strength")
    func rowAtTheEdge() {
        let zones = GlanceTextZones.rows([CGRect(x: 0, y: 0, width: 200, height: 10)], in: Self.canvas)

        #expect(Self.matches(zones.stops, [(0, 1), (0.07, 1), (0.15, 0), (1, 0)]))
        #expect(Self.matches(zones.openWater, [CGRect(x: 0, y: 0.11, width: 1, height: 0.89)]))
    }

    // MARK: - Fixtures

    private static let canvas = CGSize(width: 200, height: 200)

    /// The repository, three levels above this file, which sits in
    /// `Tests/SharedUITests/`.
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// A colour set's entries, as its `Contents.json` spells them.
    private static func colorSetEntries(_ id: String) throws -> [[String: Any]] {
        let url = repositoryRoot.appending(
            path: "Sources/SharedUI/Resources/Assets.xcassets/\(id).colorset/Contents.json"
        )
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        return (object as? [String: Any])?["colors"] as? [[String: Any]] ?? []
    }

    private static func isDark(_ entry: [String: Any]) -> Bool {
        let appearances = entry["appearances"] as? [[String: Any]] ?? []
        return appearances.contains {
            $0["appearance"] as? String == "luminosity" && $0["value"] as? String == "dark"
        }
    }

    /// Every palette a glance can draw: each shipped journey's, and Still
    /// Water's for a glance with no tank.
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

    /// Two lists agree to within floating-point noise: the zones are computed
    /// from points, so they land a hair off the literals.
    private static func matches(_ actual: [CGRect], _ expected: [CGRect]) -> Bool {
        guard actual.count == expected.count else { return false }
        return zip(actual, expected).allSatisfy { a, e in
            abs(a.minX - e.minX) < 0.0001 && abs(a.minY - e.minY) < 0.0001
                && abs(a.width - e.width) < 0.0001 && abs(a.height - e.height) < 0.0001
        }
    }

    private static func matches(_ actual: [GlanceTextZones.Stop], _ expected: [(CGFloat, Double)]) -> Bool {
        guard actual.count == expected.count else { return false }
        return zip(actual, expected).allSatisfy { a, e in
            abs(a.location - e.0) < 0.0001 && abs(a.weight - e.1) < 0.0001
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
