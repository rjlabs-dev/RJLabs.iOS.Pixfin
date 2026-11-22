import CoreGraphics
import Testing

@testable import Diver

/// The peek's arithmetic, which the tank lays the diver and its line out by: a crop above the
/// shoulders, with the whole helmet above it.
struct DiverPeekTests {

    @Test("the edge crops the body above the shoulder sockets and below the helmet's viewport")
    func cropSitsBetweenHelmetAndShoulders() {
        let share = DiverPeek.bodyShownShare
        #expect(share < DiverGeometry.leftSocket.y)
        #expect(share < DiverGeometry.rightSocket.y)
        #expect(share > DiverGeometry.viewport.y + DiverGeometry.viewport.radius / DiverGeometry.bodyAspect)
    }

    @Test("what shows is part of the canvas, and the helmet's centre is inside it", arguments: [120.0, 160.0, 200.0])
    func shownPartHoldsTheHelmet(width: Double) {
        let canvasWidth = CGFloat(width)
        let shown = DiverPeek.shownHeight(canvasWidth: canvasWidth)
        let canvas = DiverPeek.canvasHeight(canvasWidth: canvasWidth)
        let helmet = DiverPeek.helmetHeightAboveEdge(canvasWidth: canvasWidth)
        #expect(shown > .zero)
        #expect(shown < canvas)
        #expect(helmet > .zero)
        #expect(helmet < shown)
        // The helmet's centre measured from the canvas's top agrees with the line's alignment.
        let fromTop = shown - helmet
        #expect(abs(fromTop - canvas * DiverGeometry.helmetCentreShare) < 0.001)
    }

    @Test("the viewport the tap tip's finger taps is the helmet's centre the peek lays out by", arguments: [120.0, 200.0])
    func viewportMatchesTheHelmet(width: Double) {
        let canvasWidth = CGFloat(width)
        let viewport = DiverReach.viewport(canvasWidth: canvasWidth)
        let fromTop = DiverPeek.shownHeight(canvasWidth: canvasWidth)
            - DiverPeek.helmetHeightAboveEdge(canvasWidth: canvasWidth)
        #expect(abs(viewport.centre.y - fromTop) < 0.001)
        #expect(abs(viewport.centre.x - canvasWidth / 2) < canvasWidth * 0.01)
        #expect(viewport.radius > .zero)
    }
}
