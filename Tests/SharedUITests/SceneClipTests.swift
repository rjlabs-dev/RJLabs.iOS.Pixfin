import CoreGraphics
import SwiftUI
import Testing

@testable import SharedUI

#if os(iOS)
import UIKit
#endif

/// A clip in unit coordinates (`SceneClip`), for a view whose clip moves every frame over
/// SpriteKit: stretched over whatever it clips, and drawn by SwiftUI as a shape for SwiftUI's own
/// drawing.
///
/// Every expected rect is a `CGRect` built from its parts: `#expect` type-checks its two sides
/// apart, so a bare integer literal beside a `CGFloat` compares false however equal the two are.
struct SceneClipTests {

    /// The bottom half of whatever it clips.
    private static let bottomHalf = SceneClip(unitPath: Path(CGRect(x: 0, y: 0.5, width: 1, height: 0.5)))

    @Test("a clip is stretched over the rect it clips, wherever that rect is")
    func stretchesOverTheRect() {
        let rect = CGRect(x: 10, y: 20, width: 200, height: 100)
        let path = Self.bottomHalf.path(in: rect)
        #expect(path.boundingRect == CGRect(x: 10, y: 70, width: 200, height: 50))
        #expect(path.contains(CGPoint(x: 110, y: 100)))
        #expect(!path.contains(CGPoint(x: 110, y: 40)))
    }

    @Test("the unit square stretched over a rect is the whole rect")
    func unitSquareIsTheRect() {
        let rect = CGRect(x: 0, y: 0, width: 320, height: 240)
        let whole = SceneClip(unitPath: Path(SceneClip.unitSquare))
        #expect(whole.path(in: rect).boundingRect == rect)
    }

    @Test("SwiftUI's shape for a clip draws the clip")
    func shapeDrawsTheClip() {
        let rect = CGRect(x: 0, y: 0, width: 80, height: 40)
        #expect(SceneClipShape(clip: Self.bottomHalf).path(in: rect) == Self.bottomHalf.path(in: rect))
    }
}

#if os(iOS)
/// The mask a clip puts on a scene's view (`SceneClip.apply(_:to:)`): the region at the view's
/// size, reshaped rather than rebuilt as the clip moves, and taken off by no clip - but only a
/// mask it put on itself.
@MainActor
struct SceneClipMaskTests {

    private static let bottomHalf = SceneClip(unitPath: Path(CGRect(x: 0, y: 0.5, width: 1, height: 0.5)))

    @Test("a clip masks the view's layer to the region, at the view's size")
    func masksTheLayer() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        SceneClip.apply(Self.bottomHalf, to: view)
        let mask = try #require(view.layer.mask as? CAShapeLayer)
        #expect(mask.frame == view.layer.bounds)
        let path = try #require(mask.path)
        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 50, width: 200, height: 50))
    }

    @Test("a new clip reshapes the mask already on, at the view's size now")
    func reshapesTheSameMask() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        SceneClip.apply(Self.bottomHalf, to: view)
        let first = try #require(view.layer.mask)

        view.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        let topQuarter = SceneClip(unitPath: Path(CGRect(x: 0, y: 0, width: 1, height: 0.25)))
        SceneClip.apply(topQuarter, to: view)

        let mask = try #require(view.layer.mask as? CAShapeLayer)
        #expect(mask === first)
        #expect(mask.frame == view.layer.bounds)
        let path = try #require(mask.path)
        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 300, height: 75))
    }

    @Test("no clip takes the mask off")
    func noClipTakesTheMaskOff() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        SceneClip.apply(Self.bottomHalf, to: view)
        SceneClip.apply(nil, to: view)
        #expect(view.layer.mask == nil)
    }

    @Test("a mask something else put on is left alone by no clip, and replaced by a clip")
    func leavesOtherMasksToThemselves() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let other = CAShapeLayer()
        view.layer.mask = other

        SceneClip.apply(nil, to: view)
        #expect(view.layer.mask === other)

        SceneClip.apply(Self.bottomHalf, to: view)
        let mask = try #require(view.layer.mask as? CAShapeLayer)
        #expect(mask !== other)
        let path = try #require(mask.path)
        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 50, width: 200, height: 50))
    }
}
#endif
