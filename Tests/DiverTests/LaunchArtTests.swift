import CoreGraphics
import Testing

@testable import Diver

/// The launch screen's layout: the still picture the storyboard draws and the live diver the app
/// cross-fades into must land on the same pixels, or the hand-over jumps.
struct LaunchArtTests {

    @Test("the picture is 0.62 of the screen's width, at most 300 pt, centred", arguments: [
        CGSize(width: 393, height: 852),
        CGSize(width: 440, height: 956),
        CGSize(width: 1032, height: 1376),
    ])
    func pictureIsCentred(screen: CGSize) {
        let art = LaunchArt(screen: screen)
        let width = min(screen.width * 0.62, 300)
        #expect(abs(art.picture.width - width) < 0.001)
        #expect(abs(art.picture.midX - screen.width / 2) < 0.001)
        #expect(abs(art.picture.midY - screen.height / 2) < 0.001)
    }

    @Test("the picture's shape is the one the storyboard's aspect constraint and the PNGs hold")
    func pictureShapeMatchesTheStoryboard() {
        let art = LaunchArt(screen: CGSize(width: 393, height: 852))
        // The storyboard's height-to-width multiplier, and the 300 x 238 artwork.
        #expect(abs(art.picture.height / art.picture.width - 0.79338) < 0.0005)
        #expect(abs(art.picture.height / art.picture.width - 238.0 / 300.0) < 0.002)
    }

    @Test("the live diver's body lands exactly on the picture", arguments: [393.0, 1032.0])
    func bodyLandsOnThePicture(width: Double) {
        let art = LaunchArt(screen: CGSize(width: width, height: 900))
        let body = DiverLayout(canvasWidth: art.canvas.width).body
        #expect(abs(art.canvas.minX + body.minX - art.picture.minX) < 0.001)
        #expect(abs(art.canvas.minY + body.minY - art.picture.minY) < 0.001)
        #expect(abs(body.width - art.picture.width) < 0.001)
    }

    @Test("the live diver fades where the picture does: under the helmet, over the shoulder sockets")
    func fadeHidesTheWaist() {
        let art = LaunchArt(screen: CGSize(width: 393, height: 852))
        #expect(art.fadeStartShare > 0.0)
        #expect(art.fadeStartShare < art.fadeEndShare)
        #expect(art.fadeEndShare < 1.0)
        // Clear before the body's flat bottom, and starting below the viewport.
        #expect(LaunchArt.shownShare < 1.0)
        #expect(LaunchArt.fadeStart > DiverGeometry.viewport.y + DiverGeometry.viewport.radius / DiverGeometry.bodyAspect)
    }
}

/// The launch screen's bubbles: a fixed set, spread across the screen, small enough to stay
/// behind the diver rather than compete with it.
@MainActor
struct LaunchBubblesTests {

    @Test("the set is the same on every launch, and spread across the width without leaving it")
    func setIsFixedAndSpread() {
        let bubbles = LaunchBubbles.bubbles
        #expect(bubbles == LaunchBubbles.bubbles)
        #expect(bubbles.count == 16)
        for bubble in bubbles {
            #expect(bubble.xShare >= 0.06)
            #expect(bubble.xShare <= 0.94)
            #expect(bubble.phase >= 0.0)
            #expect(bubble.phase < 1.0)
        }
        // No two rise in one column.
        let columns = Set(bubbles.map { Int($0.xShare * 40) })
        #expect(columns.count == bubbles.count)
    }

    @Test("every bubble is a few points across and takes several seconds to rise")
    func sizesAndPaces() {
        for bubble in LaunchBubbles.bubbles {
            #expect(bubble.radius >= 3.0)
            #expect(bubble.radius <= 12.0)
            #expect(bubble.rise >= 7.0)
            #expect(bubble.rise <= 12.0)
        }
    }
}

/// The hello: a beat after the cross-fade starts, so it reads as its own moment, and before a
/// quick launch would usually be over.
@MainActor
struct LaunchHelloTests {

    @Test("Pixfin raises its hand after the cross-fade has begun and within the first second")
    func helloLandsInTheFirstSecond() {
        #expect(PixfinLaunchView.helloDelay > .milliseconds(400))
        #expect(PixfinLaunchView.helloDelay < .seconds(1))
    }
}
