// `os(iOS) || os(watchOS)` rather than `canImport(UIKit)`, to say which two
// platforms this was written for: the branch below is the whole reason the file
// exists, and it is keyed on the platform, not on whether UIKit imports.
#if os(iOS) || os(watchOS)
import CoreGraphics
import UIKit

/// A bitmap drawn in code, on both platforms that draw particles.
///
/// Every particle texture (`ParticleEmitterFactory`) and every tinted silhouette
/// the still field draws (`StaticParticleField`) is drawn this way rather than
/// shipped as art. `UIGraphicsImageRenderer` draws them on iOS. It does not
/// exist on watchOS, where the whole `UIGraphicsRenderer` family is marked
/// unavailable even though UIKit imports, so the watch takes the bitmap context
/// UIKit has always had there. Both make their context the current one while
/// `actions` runs, which is what `UIColor.setFill()` and `UIBezierPath.fill()`
/// draw into, and both run y-down, so a builder written for one draws unchanged
/// on the other.
///
/// **The iOS branch is exactly the call it replaced**, so nothing drawn on the
/// phone changes: `UIGraphicsImageRenderer(size:)` with its preferred format,
/// or the default format at a given scale for a caller that names one.
enum ProceduralImage {

    /// - Parameters:
    ///   - size: The image's size, in points.
    ///   - scale: Pixels per point. `nil` takes the screen's.
    ///   - actions: Draws the image. The context it is handed is also UIKit's
    ///     current one.
    static func draw(size: CGSize, scale: CGFloat? = nil, _ actions: (CGContext) -> Void) -> UIImage {
        #if os(iOS)
        guard let scale else {
            return UIGraphicsImageRenderer(size: size).image { actions($0.cgContext) }
        }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { actions($0.cgContext) }
        #else
        // A scale of 0 is the screen's, as the renderer's preferred format is.
        UIGraphicsBeginImageContextWithOptions(size, false, scale ?? 0)
        defer { UIGraphicsEndImageContext() }
        if let context = UIGraphicsGetCurrentContext() {
            actions(context)
        }
        return UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
        #endif
    }
}
#endif
