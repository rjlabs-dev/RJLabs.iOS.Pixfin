#if canImport(UIKit)
import AppDependencies
import CoreGraphics
import Models
import SharedUI
import Testing
import UIKit

@testable import Encyclopedia

/// The species detail's photograph is drawn full-bleed at a compact width, so
/// there its width is the screen's. The two facts below are what decide that:
/// the photographs are small enough that bleeding a large iPad would enlarge
/// them, which is why a regular width insets instead, and large enough that no
/// phone ever reaches the cap, which is why the bleed survives there untouched.
///
/// These assert facts about the shipped photographs rather than re-deriving the
/// clamp arithmetic, which `CreatureHeroArtTests` already owns. What can change
/// underneath this fix is the *art*: re-export the photographs larger and the
/// cap stops binding, which is worth knowing rather than discovering.
@MainActor
struct SpeciesPhotoSizingTests {

    /// A bleeding photo spans the whole canvas, so unlike the hero cards there
    /// is no column padding or inset to subtract.
    private static let widestCanvas: CGFloat = 1376   // 13-inch iPad, landscape

    /// The widest a phone ever proposes in portrait, and so the widest canvas
    /// the photo is ever asked to bleed across.
    private static let widestPhoneCanvas: CGFloat = 440

    @Test("every species ships a photograph, and every one is single-scale")
    func everySpeciesShipsASingleScalePhoto() {
        var missing: [String] = []
        var multiScale: [String] = []
        var checked = 0

        for species in BundledSpeciesRepository().allSpecies() {
            guard let photo = species.encyclopediaPhotoImage() else {
                missing.append(species.id)
                continue
            }
            checked += 1
            if photo.scale != 1 { multiScale.append(species.id) }
        }

        #expect(checked > 0, "no photograph resolved - the Encyclopedia bundle is not reaching this test")
        #expect(missing.isEmpty, "no photograph for: \(missing.joined(separator: ", "))")
        // Not a rule the cap needs - `naturalWidth` multiplies the scale back
        // out either way. It is a rule the figures quoted around this fix need.
        #expect(multiScale.isEmpty, "no longer single-scale: \(multiScale.joined(separator: ", "))")
    }

    @Test("the photographs are still too small to bleed a large iPad honestly")
    func photosStillNeedTheCap() {
        var stretched: [(String, CGFloat)] = []

        for species in BundledSpeciesRepository().allSpecies() {
            guard let photo = species.encyclopediaPhotoImage() else { continue }
            let pixels = photo.size.width * photo.scale
            // What a full-bleed draw asks for, against what the file has.
            let ratio = Self.widestCanvas * 2 / pixels
            if ratio > 1.001 { stretched.append((species.id, ratio)) }
        }

        // This is the whole reason a regular width insets rather than bleeds.
        // If it ever goes empty the photographs have been re-exported wide
        // enough to bleed a 13-inch iPad without being enlarged, at which point
        // the inset is no longer buying anything and the bleed could return
        // everywhere. Worth knowing rather than discovering.
        #expect(
            !stretched.isEmpty,
            "no photograph would be enlarged any more - the art has outgrown the cap"
        )
    }

    @Test("no phone is wide enough to reach the cap, so the bleed survives there")
    func capDoesNotBindOnAPhone() {
        var capped: [String] = []
        var checked = 0

        for species in BundledSpeciesRepository().allSpecies() {
            guard let photo = species.encyclopediaPhotoImage() else { continue }
            checked += 1
            let cap = CreatureArtSizing.naturalWidth(of: photo, displayScale: 3)
            // The photo bleeds while its cap is at least the canvas width.
            if let cap, cap < Self.widestPhoneCanvas { capped.append(species.id) }
        }

        // Without this the whole assertion passes on an empty loop, which is
        // what a bundle-resolution break would look like.
        #expect(checked > 0, "no photograph resolved - the Encyclopedia bundle is not reaching this test")

        // The whole point of an asset-derived cap rather than a fraction of the
        // canvas: it is inert everywhere the asset was already big enough, so
        // the edge-to-edge photograph the phone layout is built around survives
        // untouched.
        #expect(capped.isEmpty, "the phone bleed would break for: \(capped.joined(separator: ", "))")
    }
}
#endif
