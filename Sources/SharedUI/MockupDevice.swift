#if os(iOS)
import SwiftUI
import UIKit

/// A device a picture draws its screen in: the iPhone every picture of a phone has drawn, and the
/// iPad onboarding's first page and the widget how-to draw on an iPad.
///
/// **One switch for everything that differs by device.** Each case knows its drawing and the
/// screen inside it, and every place a picture changes with the device switches over this enum,
/// never an `if` on one case - so a device added here (the iPhone Duo is next) is a list of
/// compiler errors naming each place that has to decide, rather than a place somebody forgot.
public enum MockupDevice: String, CaseIterable, Hashable, Sendable {
    case iPhone
    case iPad

    /// The device the app runs on: an iPad on an iPad, and an iPhone everywhere else.
    @MainActor
    public static var current: MockupDevice {
        switch UIDevice.current.userInterfaceIdiom {
        case .pad: .iPad
        default:   .iPhone
        }
    }

    /// The display a screen is laid out on inside the drawing.
    public var screen: CGSize {
        switch self {
        case .iPhone: PhoneMockupGeometry.screen
        case .iPad:   PadMockupGeometry.screen
        }
    }

    /// Everything the drawing covers at full size: the body and its buttons.
    public var size: CGSize {
        switch self {
        case .iPhone: PhoneMockupGeometry.size
        case .iPad:   PadMockupGeometry.size
        }
    }

    /// Where the screen's top-left corner is in the drawing: both drawings centre it.
    public var screenOrigin: CGPoint {
        CGPoint(x: (size.width - screen.width) / 2, y: (size.height - screen.height) / 2)
    }

    /// The shares of a cropped picture's height that fade out where its window cuts through the
    /// drawing, at the top and at the foot.
    public var topFadeFraction: CGFloat {
        switch self {
        case .iPhone: PhoneMockupGeometry.topFadeFraction
        case .iPad:   PadMockupGeometry.topFadeFraction
        }
    }

    public var bottomFadeFraction: CGFloat {
        switch self {
        case .iPhone: PhoneMockupGeometry.bottomFadeFraction
        case .iPad:   PadMockupGeometry.bottomFadeFraction
        }
    }
}

/// `device` drawn in code around `screen`, laid out at `device.screen`: the phone's drawing
/// (`PhoneMockup`) or the iPad's (`PadMockup`), cut to `visibleRange` of its height, whole by
/// default. Like both, it takes the width it is offered and the height that width implies.
public struct DeviceMockup<Screen: View>: View {

    private let device: MockupDevice
    private let visibleRange: ClosedRange<CGFloat>
    private let screen: Screen

    public init(
        _ device: MockupDevice,
        visibleRange: ClosedRange<CGFloat> = 0...1,
        @ViewBuilder screen: () -> Screen
    ) {
        self.device = device
        self.visibleRange = visibleRange
        self.screen = screen()
    }

    public var body: some View {
        switch device {
        case .iPhone:
            PhoneMockup(visibleRange: visibleRange) { screen }
        case .iPad:
            PadMockup(visibleRange: visibleRange) { screen }
        }
    }
}
#endif
