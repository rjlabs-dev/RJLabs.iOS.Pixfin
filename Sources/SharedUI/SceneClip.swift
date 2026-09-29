import SwiftUI

#if os(iOS)
import UIKit
#endif

/// A region of a view to draw inside of, and nothing outside it: a path in unit coordinates,
/// 0 to 1 across and down the view with the origin top-left, stretched over the view's bounds.
///
/// **For a clip that moves every frame over SpriteKit**, which SwiftUI's own `clipShape` does not
/// keep up with. SwiftUI clips what it draws itself exactly, and a `SpriteView` by a plain
/// rectangle, but a `SpriteView` it clips by a path that changes from frame to frame keeps a cut
/// of its own that neither follows the path nor matches it. On the tour's commit page the rising
/// water drew true while the companion in it showed its tentacles over the empty glass above the
/// surface and lost the bottom of its stalk below a line that stayed put, and a glow particle in
/// the same water was sliced by a line of its own - until the tank was full, when the water's clip
/// became a rectangle and both came right.
///
/// **So nothing SpriteKit goes under a moving `clipShape`.** A view that draws a scene takes the
/// clip as a value and puts it on its scene's view as a Core Animation mask (`apply(_:to:)`), in
/// the same pass as the SwiftUI drawing it is cut off with; what SwiftUI draws beside it takes the
/// same clip through `clipped(to:)`. `TankBackgroundView` and `CreatureShowcaseView` both take one.
public struct SceneClip: Equatable, Sendable {

    /// The region, in unit coordinates.
    public var unitPath: Path

    public init(unitPath: Path) {
        self.unitPath = unitPath
    }

    /// The square a unit path is drawn in.
    public static let unitSquare = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The region stretched over `rect`.
    public func path(in rect: CGRect) -> Path {
        unitPath.applying(
            CGAffineTransform(a: rect.width, b: 0, c: 0, d: rect.height, tx: rect.minX, ty: rect.minY)
        )
    }
}

/// A clip as a shape, for what SwiftUI draws itself.
struct SceneClipShape: Shape {

    let clip: SceneClip

    func path(in rect: CGRect) -> Path {
        clip.path(in: rect)
    }
}

extension View {

    /// Draws this view inside `clip` and nothing outside it, or all of it for `nil`.
    ///
    /// **For what SwiftUI draws, and never round a view that draws SpriteKit**, which takes its
    /// clip as a mask on its own scene's view instead (`SceneClip`).
    @ViewBuilder
    public func clipped(to clip: SceneClip?) -> some View {
        if let clip {
            clipShape(SceneClipShape(clip: clip))
        } else {
            self
        }
    }
}

#if os(iOS)
extension SceneClip {

    /// Masks `view`'s layer to `clip` at the view's bounds, or takes the mask off for `nil`.
    ///
    /// **Never animated.** Each call is one frame of a clip that moves on its own clock, so a
    /// change is drawn as it is made. Core Animation would otherwise ease the mask's path to its
    /// new shape over a quarter of a second, a quarter of a second behind the water it follows.
    ///
    /// **One mask a view**, reshaped from call to call rather than built afresh, and only ever
    /// this function's own: a mask something else put on is replaced rather than reshaped, and
    /// `nil` takes off only a mask this put on.
    @MainActor
    public static func apply(_ clip: SceneClip?, to view: UIView) {
        let layer = view.layer
        guard let clip else {
            if layer.mask is SceneClipMask { layer.mask = nil }
            return
        }
        let mask = (layer.mask as? SceneClipMask) ?? SceneClipMask()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.contentsScale = view.contentScaleFactor
        mask.frame = layer.bounds
        mask.path = clip.path(in: layer.bounds).cgPath
        CATransaction.commit()
        if layer.mask !== mask { layer.mask = mask }
    }
}

/// The mask `SceneClip.apply(_:to:)` puts on a view, told apart from any other so it only ever
/// reshapes and takes off its own.
private final class SceneClipMask: CAShapeLayer {}
#endif
