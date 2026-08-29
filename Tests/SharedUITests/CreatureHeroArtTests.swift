#if canImport(UIKit)
import AppDependencies
import CoreGraphics
import Models
import Testing
import UIKit

@testable import SharedUI

/// The hero cards' no-upscale rule.
///
/// It is checked here rather than by a rendered baseline because no rendered
/// baseline binds it. All three cards' snapshot suites draw a species' terminal
/// sprite - the gallery entry pins its scrubber to the last index, the roster
/// header only ever shows the last stage, and the creature detail's tank sits at
/// a goldfish juvenile - and those sprites are tall, so they fit the band at
/// roughly a third of its width with the cap nowhere near binding. Every
/// pre-existing baseline is identical with the cap in place, which is the right
/// outcome for a targeted fix and also means none of them would notice if the
/// cap were deleted.
///
/// Two kinds of test below, and the distinction is worth keeping. The first
/// exercise `CreatureArtSizing.naturalWidth` directly, which is where a mistake
/// could actually live. The last two assert facts about the *shipped catalog*
/// that the fix depends on - that its sprites are single-scale, and that they
/// are still small enough for the cap to matter. Deliberately absent is any
/// assertion that the modelled layout does not upscale after clamping: the model
/// clamps by the same number it then divides by, so such a test passes for every
/// conceivable input and would be theatre.
@MainActor
struct CreatureHeroArtTests {

    // MARK: - The arithmetic

    @Test("a source pixel covers half a point at 2x and a third at 3x")
    func naturalWidthDividesPixelsByDisplayScale() throws {
        #expect(CreatureArtSizing.naturalWidth(pixelWidth: 1406, displayScale: 2) == 703)
        let at3x = try #require(CreatureArtSizing.naturalWidth(pixelWidth: 1406, displayScale: 3))
        #expect(abs(at3x - 468.667) < 0.01)
    }

    @Test("the pixel count is size times the image's own scale, not size alone")
    func naturalWidthAccountsForImageScale() {
        // A 1 px image tagged 2x reports a half-point size, and must still cap
        // at 1 point on a 1x screen. Every shipped sprite is single-scale, so
        // the two forms agree today; the multiply is what keeps the cap correct
        // if one ever ships at 2x.
        let at2x = UIImage(cgImage: Self.pixel, scale: 2, orientation: .up)
        #expect(at2x.size.width == 0.5)
        #expect(CreatureArtSizing.naturalWidth(of: at2x, displayScale: 1) == 1)
    }

    @Test("a sprite with no width to measure yields no cap rather than a zero one")
    func zeroWidthYieldsNoCap() {
        #expect(CreatureArtSizing.naturalWidth(pixelWidth: 0, displayScale: 2) == nil)
        #expect(CreatureArtSizing.naturalWidth(pixelWidth: -1, displayScale: 2) == nil)
    }

    @Test("a display scale below one is clamped instead of divided by")
    func lowDisplayScaleFallsBackToPixels() {
        #expect(CreatureArtSizing.naturalWidth(pixelWidth: 1406, displayScale: 0) == 1406)
        #expect(CreatureArtSizing.naturalWidth(pixelWidth: 1406, displayScale: 0.5) == 1406)
    }

    // MARK: - Worked examples

    // Source dimensions below are stated literally: these are examples of the
    // arithmetic, not assertions about the catalog. The catalog's own state is
    // what the last two tests police.

    @Test("a width-bound sliver stops spanning the band it was stretched across")
    func widthBoundSpriteIsCappedAtItsOwnResolution() throws {
        // The viperfish hatchling, 1406 x 136 px: 10.3:1 against a 7.2:1 box, so
        // the box's width is what binds it and it takes the lot.
        let box = HeroCard.galleryEntry.box(canvasWidth: HeroCard.widestCanvas)
        let source = CGSize(width: 1406, height: 136)

        #expect(box.width == 1272)
        let uncapped = aspectFitWidth(source, in: box)
        #expect(uncapped == box.width)
        // 1272 pt of a 1406 px source on a 2x screen is 2544 device pixels.
        #expect(abs(uncapped * 2 / source.width - 1.81) < 0.01)

        let cap = try #require(
            CreatureArtSizing.naturalWidth(pixelWidth: source.width, displayScale: 2)
        )
        #expect(cap == 703)
        #expect(drawnWidth(source: source, in: box, cap: cap) == cap)
    }

    @Test("a height-bound sprite is fixed by the same width cap")
    func heightBoundSpriteIsAlsoCapped() throws {
        // Most of the stretched sprites are not width-bound at all. The blue
        // tang hatchling, 1030 x 255 px, is 4:1 against a 7.2:1 box, so it fits
        // on height - and is still enlarged, because 255 px of source has to
        // cover a 176 pt band that wants 352. Capping the width settles it
        // because `scaledToFit` takes the height down in proportion.
        let box = HeroCard.galleryEntry.box(canvasWidth: HeroCard.widestCanvas)
        let source = CGSize(width: 1030, height: 255)

        let uncapped = aspectFitWidth(source, in: box)
        #expect(uncapped < box.width)
        #expect(uncapped * 2 / source.width > 1.3)

        let cap = try #require(
            CreatureArtSizing.naturalWidth(pixelWidth: source.width, displayScale: 2)
        )
        #expect(drawnWidth(source: source, in: box, cap: cap) == 515)
    }

    // MARK: - What the shipped catalog has to be for this to work

    @Test("every shipped sprite is single-scale, so its point size is its pixel count")
    func shippedSpritesAreSingleScale() {
        var checked = 0
        var multiScale: [String] = []
        for species in BundledSpeciesRepository().allSpecies() {
            for stage in species.growthStages {
                guard let art = species.uiImage(.stage(stage)) else { continue }
                checked += 1
                if art.scale != 1 { multiScale.append(species.assetName(.stage(stage))) }
            }
        }
        // Guards against the loop passing because it resolved nothing.
        #expect(checked > 100, "only \(checked) sprites resolved - the art catalog is not reaching this bundle")
        // Not a rule the fix needs - `naturalWidth` multiplies the scale back
        // out precisely so a 2x slot would still cap correctly. It is a rule the
        // *numbers quoted around this fix* need, so if it ever changes, the
        // upscale figures in the doc comments want re-reading.
        #expect(multiScale.isEmpty, "no longer single-scale: \(multiScale.joined(separator: ", "))")
    }

    @Test("the catalog is still small enough for the cap to be doing something")
    func catalogStillNeedsTheCap() {
        var stretched: [(String, CGFloat)] = []
        for species in BundledSpeciesRepository().allSpecies() {
            for stage in species.growthStages {
                guard let art = species.uiImage(.stage(stage)) else { continue }
                let source = CGSize(
                    width: art.size.width * art.scale,
                    height: art.size.height * art.scale
                )
                for card in HeroCard.all {
                    let box = card.box(canvasWidth: HeroCard.widestCanvas)
                    // What the card would draw with no cap: the defect itself.
                    let ratio = aspectFitWidth(source, in: box) * 2 / source.width
                    if ratio > 1.001 {
                        stretched.append(("\(species.assetName(.stage(stage))) on the \(card.name)", ratio))
                    }
                }
            }
        }
        // If this ever goes empty the fix has become dead weight, which would
        // mean the art was re-exported large enough to fill a 13-inch iPad on
        // its own. Worth knowing either way, and worth deleting the cap over.
        #expect(
            !stretched.isEmpty,
            "no shipped sprite would be stretched any more - the catalog has outgrown the cap"
        )
    }

    @Test("the cap moves nothing at the width the snapshot matrix renders phones at")
    func capIsInertAtThePhoneSnapshotWidth() {
        var changed: [String] = []
        for species in BundledSpeciesRepository().allSpecies() {
            for stage in species.growthStages {
                guard let art = species.uiImage(.stage(stage)) else { continue }
                let source = CGSize(
                    width: art.size.width * art.scale,
                    height: art.size.height * art.scale
                )
                for card in HeroCard.all {
                    let box = card.box(canvasWidth: HeroCard.phoneSnapshotCanvas)
                    let cap = CreatureArtSizing.naturalWidth(of: art, displayScale: 3)
                    if abs(drawnWidth(source: source, in: box, cap: cap) - aspectFitWidth(source, in: box)) > 0.01 {
                        changed.append("\(species.assetName(.stage(stage))) on the \(card.name)")
                    }
                }
            }
        }
        // Which is why every phone baseline is untouched. The cap is a ceiling,
        // and a 375 pt band is too narrow to reach it: even the 10.3:1 viperfish
        // hatchling is drawn at 271 pt against a 469 pt cap.
        //
        // It is not inert on *every* phone. On the widest ones the roster
        // header's band grows enough that three sprites - the blue tang
        // hatchling and both mantis shrimp adults, the latter a terminal stage
        // the header draws by default - come down by one to three points. That
        // is the fix working on a marginal case rather than a regression, and it
        // is why the claim under test is the narrower one: the snapshot matrix
        // does not move.
        #expect(changed.isEmpty, "phone rendering moved for: \(changed.joined(separator: ", "))")
    }

    // MARK: - Card geometry

    /// The two hero-card shapes, taking their numbers from the metrics the views
    /// actually draw with so this model cannot drift from them.
    private struct HeroCard {
        let name: String
        let metrics: CreatureHeroArt.Metrics

        /// Widest canvas the app runs on: a 13-inch iPad in landscape.
        static let widestCanvas: CGFloat = 1376

        /// The phone width the snapshot suites render at, an iPhone 12 mini.
        static let phoneSnapshotCanvas: CGFloat = 375

        /// The scrolling column's horizontal padding, either side. Stated here
        /// rather than read from the metrics because it belongs to the column,
        /// not to the card.
        static let columnPadding: CGFloat = 20

        static let galleryEntry = HeroCard(name: "gallery entry", metrics: .heroCard)
        static let speciesRoster = HeroCard(name: "species roster header", metrics: .rosterHeader)

        /// The creature detail's hero is the gallery entry's shape, so two rows
        /// cover all three cards. Its own iPad width is narrower in practice,
        /// since it is presented as a sheet - modelling it at the full canvas is
        /// the stricter case.
        static let all = [galleryEntry, speciesRoster]

        /// The box the sprite is offered.
        func box(canvasWidth: CGFloat) -> CGSize {
            CGSize(
                width: canvasWidth - Self.columnPadding * 2 - metrics.inset * 2,
                height: metrics.bandHeight - metrics.inset * 2
            )
        }
    }

    /// `scaledToFit`: the widest the source can be drawn inside `box` with its
    /// aspect kept.
    private func aspectFitWidth(_ source: CGSize, in box: CGSize) -> CGFloat {
        source.width * min(box.width / source.width, box.height / source.height)
    }

    /// What the card draws: `frame(maxWidth:)` narrows the proposal - or leaves
    /// it alone when there is no cap - and `scaledToFit` fits the source into
    /// what is left.
    private func drawnWidth(source: CGSize, in box: CGSize, cap: CGFloat?) -> CGFloat {
        let offered = cap.map { min(box.width, $0) } ?? box.width
        return aspectFitWidth(source, in: CGSize(width: offered, height: box.height))
    }

    /// A 1 x 1 opaque pixel, for the image-scale arithmetic above.
    private static let pixel: CGImage = {
        let context = CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        return context.makeImage()!
    }()
}
#endif
