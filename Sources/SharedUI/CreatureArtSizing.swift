import SwiftUI
import UIKit

/// How wide a fixed-resolution image may be drawn before the screen has to
/// invent pixels for it.
///
/// Two surfaces need this rule and they cannot share a view, because they do not
/// share a bundle: the hero cards draw growth-stage sprites out of the creature
/// art catalog, and the Encyclopedia's species detail draws a real-world
/// photograph out of its own. What they do share is the shape of the mistake -
/// a fixed-resolution bitmap dropped into a box that grows with the canvas,
/// which on a 13-inch iPad is wide enough to want two or three times the pixels
/// the asset has.
///
/// Kept as plain arithmetic over plain numbers, outside either view, for a
/// second reason: the thing that can be wrong here is a number, and a number is
/// far cheaper to assert than a rendered layout. That matters more than usual,
/// because the hero cards' baselines all draw sprites that fit their band with
/// room to spare and so bind no cap at all.
public enum CreatureArtSizing {

    /// The widest `image` can be drawn without upscaling: its pixels laid down
    /// one to one on a `displayScale` screen. `nil` where the image carries no
    /// width to measure and so there is no meaningful cap - the caller decides
    /// what an absent cap means to its own layout.
    ///
    /// `UIImage.size` is in points, already divided by the image's own `scale`,
    /// so multiplying it back out is what recovers the source pixel count. Every
    /// creature imageset ships as one universal image with no scale suffix and
    /// so resolves at scale 1 - the same fact `CreatureSpriteTransfer` records
    /// when it treats `size` as pixels - which makes the multiply a no-op today.
    /// Dropping it would look harmless right up until a 2x slot was added, at
    /// which point every asset would cap at half its real width and shrink
    /// rather than be left alone.
    public static func naturalWidth(of image: UIImage, displayScale: CGFloat) -> CGFloat? {
        naturalWidth(
            pixelWidth: image.size.width * image.scale,
            displayScale: displayScale
        )
    }

    /// Point width that `pixelWidth` source pixels cover on a `displayScale`
    /// screen.
    ///
    /// Split out from the `UIImage` form so the arithmetic can be checked
    /// without a decoded image or a live screen.
    public static func naturalWidth(pixelWidth: CGFloat, displayScale: CGFloat) -> CGFloat? {
        // An image with no width to measure gets no cap at all, rather than a
        // zero-width frame that would erase it.
        guard pixelWidth > 0 else { return nil }
        // Every device reports 2 or 3, but an offscreen or previewing context
        // can hand back 0 and dividing by that is not a width. Clamping to 1
        // caps at the raw pixel count, wider than any real screen would reach,
        // and matches how `GlanceShowcaseView` guards the same arithmetic.
        return pixelWidth / max(1, displayScale)
    }
}
