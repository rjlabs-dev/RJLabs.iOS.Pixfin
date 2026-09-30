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

    /// Both drawings centre the screen in the body and the buttons' depth round it, so a point on
    /// the screen is that far into the drawing: 18.5 by 16 pt on the phone, whose buttons stand
    /// out of its sides only, and 48 pt each way on the iPad, 44 pt of bezel and band and 4 pt of
    /// buttons.
    @Test("each device's screen sits in the middle of its drawing")
    func screenSitsInTheMiddle() {
        for device in MockupDevice.allCases {
            let origin = device.screenOrigin
            #expect(2 * origin.x + device.screen.width == device.size.width, "\(device)")
            #expect(2 * origin.y + device.screen.height == device.size.height, "\(device)")
        }
        #expect(MockupDevice.iPhone.screenOrigin == CGPoint(x: 18.5, y: 16))
        #expect(MockupDevice.iPad.screenOrigin == CGPoint(x: 48, y: 48))
    }

    /// The iPad's pictures fade where they are cut as the phone's do, so the two read as one set
    /// of pictures.
    @Test("an iPad's picture fades where it is cut as a phone's does")
    func fadesMatch() {
        #expect(MockupDevice.iPad.topFadeFraction == MockupDevice.iPhone.topFadeFraction)
        #expect(MockupDevice.iPad.bottomFadeFraction == MockupDevice.iPhone.bottomFadeFraction)
    }
}
#endif
