#if os(iOS)
import CoreGraphics
import Testing

@testable import SharedUI

/// The window a picture of a device is cut to, which the phone's and the iPad's drawings share
/// (`MockupWindow`), and where each device's screen sits inside its drawing, which is what a
/// picture's finger is placed by.
struct MockupWindowTests {

    /// A window is kept inside the drawing and at least a tenth of it, so a picture can never be
    /// cut past the device's edge or down to nothing; one that already is stays as asked.
    @Test(
        "a window is kept inside the drawing and at least a tenth of it",
        arguments: [
            (0.0...1.0, 0.0...1.0),
            (0.0...0.7, 0.0...0.7),
            (0.3...1.0, 0.3...1.0),
            (-0.2...1.4, 0.0...1.0),
            (0.95...1.0, 0.9...1.0),
            (0.5...0.52, 0.5...0.6),
        ] as [(ClosedRange<CGFloat>, ClosedRange<CGFloat>)]
    )
    func windowIsKeptInsideTheDrawing(asked: ClosedRange<CGFloat>, kept: ClosedRange<CGFloat>) {
        let window = MockupWindowRange.clamped(asked)
        #expect(abs(window.lowerBound - kept.lowerBound) < 1e-9)
        #expect(abs(window.upperBound - kept.upperBound) < 1e-9)
    }

    /// Every drawing centres the screen in the body and the buttons' depth round it, so a point on
    /// the screen is that far into the drawing: 18.5 by 16 pt on the phone, whose buttons stand
    /// out of its sides only, 48 pt each way on the iPad, 44 pt of bezel and band and 4 pt of
    /// buttons, 24 pt each way on the open Duo, 20.5 pt of body and 3.5 pt of buttons, and on the
    /// folded Duo 27 by 18.5 pt, its 15 pt of body and the spine's 12 pt kept on both sides.
    @Test("each device's screen sits in the middle of its drawing")
    func screenSitsInTheMiddle() {
        for device in MockupDevice.allCases {
            let origin = device.screenOrigin
            #expect(2 * origin.x + device.screen.width == device.size.width, "\(device)")
            #expect(2 * origin.y + device.screen.height == device.size.height, "\(device)")
        }
        #expect(MockupDevice.iPhone.screenOrigin == CGPoint(x: 18.5, y: 16))
        #expect(MockupDevice.iPad.screenOrigin == CGPoint(x: 48, y: 48))
        #expect(MockupDevice.iPhoneDuoOpen.screenOrigin == CGPoint(x: 24, y: 24))
        #expect(MockupDevice.iPhoneDuoFolded.screenOrigin == CGPoint(x: 27, y: 18.5))
    }

    /// The Duo's screens are the Simulator's: 1398 x 2034 px folded and 2007 x 2853 px open, at 3x.
    @Test("the Duo's screens are the Simulator's")
    func duoScreens() {
        #expect(MockupDevice.iPhoneDuoFolded.screen == CGSize(width: 466, height: 678))
        #expect(MockupDevice.iPhoneDuoOpen.screen == CGSize(width: 669, height: 951))
    }

    /// The iPad's pictures fade where they are cut as the phone's do, so the two read as one set
    /// of pictures.
    @Test("an iPad's picture fades where it is cut as a phone's does")
    func fadesMatch() {
        #expect(MockupDevice.iPad.topFadeFraction == MockupDevice.iPhone.topFadeFraction)
        #expect(MockupDevice.iPad.bottomFadeFraction == MockupDevice.iPhone.bottomFadeFraction)
    }

    /// An iPad's screen is 2.4 times a phone's width with icons and rows the same size, so a
    /// how-to step's picture of it is wider than a phone's in any sheet, never wider than the
    /// device it shrinks, and in the narrowest window an iPad gives an app it still leaves the
    /// sheet's and the card's 20 pt either side. Both guides size their pictures by it.
    @Test("an iPad's picture is wider than a phone's and still fits the narrowest sheet")
    func pictureWidths() {
        for length in stride(from: CGFloat(320), through: 1_400, by: 40) {
            let phone = MockupDevice.iPhone.guidePictureWidth(in: length)
            let pad = MockupDevice.iPad.guidePictureWidth(in: length)
            #expect(pad > phone, "\(length) pt")
        }
        for device in MockupDevice.allCases {
            #expect(device.guidePictureWidth(in: 4_000) <= device.size.width, "\(device)")
        }
        let narrowest: CGFloat = 320
        let padding: CGFloat = 4 * 20
        #expect(MockupDevice.iPad.guidePictureWidth(in: narrowest) <= narrowest - padding)
    }
}
#endif
