import SwiftUI
import UIKit

/// The Apple Watch artwork `WatchGlanceMockup` composites the real watch glance
/// into, plus the geometry of its display.
///
/// Every number below is measured off `watch-bezel.png` itself (1018 × 1515),
/// not eyeballed: the display is the connected run of pure black pixels around
/// the image centre, which spans x 62…899 and y 298…1310. They are expressed as
/// fractions so the caller can render the bezel at any size and still land the
/// glance in the right place.
///
/// The display is **not** centred in the image — the crown adds width on the
/// right, so the black rectangle sits ~2.8% left of centre and ~3.1% below it.
/// Centring the *image* is still correct (it centres the case); the offsets
/// below are what move the glance off the image centre and onto the display.
enum WatchBezel {

    /// The bezel artwork, or `nil` if the imageset hasn't shipped.
    ///
    /// The `nil` path mirrors `Species.image(_:)` so a missing asset degrades to
    /// a watch-less frame rather than a crash — but it trips an assertion on the
    /// way, because a marketing capture is the one place a silent fallback is
    /// worse than a failure: without it a `fastlane screenshots` run would
    /// cheerfully write a listing image with no watch in it and go green, and
    /// onboarding's home-screen page would lose its watch just as quietly.
    static var image: Image? {
        guard let art = UIImage(named: "watch-bezel", in: .module, with: nil) else {
            assertionFailure("watch-bezel is missing from GlanceShowcase's asset catalog")
            return nil
        }
        return Image(uiImage: art)
    }

    /// The artwork's pixel dimensions. `nativeWidth` divided by the device scale
    /// gives the widest the bezel can be drawn without upscaling, which is what
    /// bounds the watch on a big canvas.
    ///
    /// The measurements below keep their own literal denominators rather than
    /// referring to these — `838.0 / 1018.0` reads as "838 px of 1018", which is
    /// what it is, and is checkable against the artwork by eye.
    static let nativeWidth: CGFloat = 1018
    static let nativeHeight: CGFloat = 1515

    /// Width ÷ height of the artwork.
    static let aspectRatio: CGFloat = nativeWidth / nativeHeight

    /// Display size as a fraction of the bezel's own width / height.
    static let displayWidthFraction: CGFloat = 838.0 / 1018.0
    static let displayHeightFraction: CGFloat = 1013.0 / 1515.0

    /// Display centre relative to the bezel centre, as a fraction of the
    /// bezel's width / height. Both are non-zero — see the type's note.
    static let displayOffsetXFraction: CGFloat = (480.5 - 509.0) / 1018.0
    static let displayOffsetYFraction: CGFloat = (804.0 - 757.5) / 1515.0

    /// Corner radius of the display, as a fraction of its own width. The mock's
    /// corners are a squircle rather than a circular arc, so this pairs with
    /// `.continuous` and is a fit rather than a measurement — it only has to be
    /// generous enough to clip the glance inside the black.
    static let displayCornerRadiusFraction: CGFloat = 0.30

    /// The strap is cropped flat at both ends of the artwork. Fading those two
    /// edges is what stops the mock reading as a photo pasted onto the water:
    /// the watch surfaces out of it at the top and sinks back at the bottom.
    /// Both bands sit well clear of the case (which spans ~16.5%…89.8% of the
    /// height), so nothing but strap is ever touched.
    static let strapFadeFraction: CGFloat = 0.06
}
