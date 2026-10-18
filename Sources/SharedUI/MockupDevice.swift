#if os(iOS)
import SwiftUI
import UIKit

/// A device a picture draws its screen in: the iPhone every picture of a phone has drawn, the
/// iPad onboarding's first page and the widget how-to draw on an iPad, and the iPhone Duo, folded
/// or open, which onboarding's first page draws on a Duo.
///
/// **One switch for everything that differs by device.** Each case knows its drawing and the
/// screen inside it, and every place a picture changes with the device switches over this enum,
/// never an `if` on one case - so a device added here is a list of compiler errors naming each
/// place that has to decide, rather than a place somebody forgot.
///
/// **The Duo is two cases, one a posture**, since folding it changes the screen, the body and the
/// layout the app takes, everything a case stands for. Onboarding's first page draws them, and the
/// Health access guide's pictures of Settings; the widget how-to's pictures are of iOS's own Home
/// and Lock Screens, measured on a phone and an iPad, so a Duo's reader gets the phone's steps there
/// (`guideDevice`).
public enum MockupDevice: String, CaseIterable, Hashable, Sendable {
    case iPhone
    case iPad
    case iPhoneDuoFolded
    case iPhoneDuoOpen

    /// The device the app runs on, as the widget how-to draws it: an iPad on an iPad, and an iPhone
    /// everywhere else, a Duo included.
    @MainActor
    public static var current: MockupDevice {
        switch UIDevice.current.userInterfaceIdiom {
        case .pad: .iPad
        default:   .iPhone
        }
    }

    /// The device the app runs on, as onboarding's first page and the Health access guide draw it:
    /// the Duo in the posture its hinge reports (`HingeReader`), or `current` on a device with no
    /// hinge.
    @MainActor
    public static func current(duoPosture: DuoPosture?) -> MockupDevice {
        switch duoPosture {
        case .folded: .iPhoneDuoFolded
        case .open:   .iPhoneDuoOpen
        case nil:     current
        }
    }

    /// The device whose pictures the widget how-to shows for this one: the Duo's are the phone's.
    public var guideDevice: MockupDevice {
        switch self {
        case .iPhone, .iPhoneDuoFolded, .iPhoneDuoOpen: .iPhone
        case .iPad: .iPad
        }
    }

    /// The devices the widget how-to draws pictures of.
    public static let guideDevices: [MockupDevice] = [.iPhone, .iPad]

    /// The display a screen is laid out on inside the drawing.
    public var screen: CGSize {
        switch self {
        case .iPhone:          PhoneMockupGeometry.screen
        case .iPad:            PadMockupGeometry.screen
        case .iPhoneDuoFolded: DuoMockupGeometry.screen(.folded)
        case .iPhoneDuoOpen:   DuoMockupGeometry.screen(.open)
        }
    }

    /// Everything the drawing covers at full size: the body and its buttons.
    public var size: CGSize {
        switch self {
        case .iPhone:          PhoneMockupGeometry.size
        case .iPad:            PadMockupGeometry.size
        case .iPhoneDuoFolded: DuoMockupGeometry.size(.folded)
        case .iPhoneDuoOpen:   DuoMockupGeometry.size(.open)
        }
    }

    /// Where the screen's top-left corner is in the drawing: every drawing centres it.
    public var screenOrigin: CGPoint {
        CGPoint(x: (size.width - screen.width) / 2, y: (size.height - screen.height) / 2)
    }

    /// The shares of a cropped picture's height that fade out where its window cuts through the
    /// drawing, at the top and at the foot.
    public var topFadeFraction: CGFloat {
        switch self {
        case .iPhone:                         PhoneMockupGeometry.topFadeFraction
        case .iPad:                           PadMockupGeometry.topFadeFraction
        case .iPhoneDuoFolded, .iPhoneDuoOpen: DuoMockupGeometry.topFadeFraction
        }
    }

    public var bottomFadeFraction: CGFloat {
        switch self {
        case .iPhone:                         PhoneMockupGeometry.bottomFadeFraction
        case .iPad:                           PadMockupGeometry.bottomFadeFraction
        case .iPhoneDuoFolded, .iPhoneDuoOpen: DuoMockupGeometry.bottomFadeFraction
        }
    }

    /// How wide a how-to step's picture of this device is in a sheet `length` wide: the widget
    /// how-to's (`WidgetGuideSheet`) and the Health access guide's (`HealthAccessGuideSheet`).
    ///
    /// **A phone takes 46% of the sheet's width, at most 240 pt**: about the share of the screen
    /// the guides these follow give theirs, which keeps a Home Screen's icons recognisable and a
    /// row of Settings readable, and no wider on an iPad, where a wider phone would only be a
    /// bigger picture of the same thing.
    ///
    /// **An iPad takes 72% of it, at most 520 pt**: an iPad's screen is 2.4 times a phone's width
    /// with icons and rows the same size, so its picture has to be wider for them to be as big, and
    /// for the words its menus, sheets and lists carry to be read. 72% still leaves the sheet's and
    /// the card's padding either side in the narrowest window an iPad gives an app, 320 pt.
    ///
    /// **An open Duo takes an iPad's**: its Settings is an iPad's, a sidebar beside a column of
    /// lists, on a screen whose rows are the same size again.
    ///
    /// **A folded Duo takes 60% of it, at most 300 pt**: its screen is half as wide again as a
    /// phone's against two thirds of its height, so at a phone's share its rows would be drawn
    /// smaller than the phone's; at 60% they are drawn at about a phone's size.
    public func guidePictureWidth(in length: CGFloat) -> CGFloat {
        switch self {
        case .iPhone:                min(length * 0.46, 240)
        case .iPhoneDuoFolded:       min(length * 0.6, 300)
        case .iPad, .iPhoneDuoOpen:  min(length * 0.72, 520)
        }
    }
}

/// `device` drawn in code around `screen`, laid out at `device.screen`: the phone's drawing
/// (`PhoneMockup`), the iPad's (`PadMockup`) or the Duo's (`DuoMockup`), cut to `visibleRange` of its height, whole by
/// default. Like each, it takes the width it is offered and the height that width implies.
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
        case .iPhoneDuoFolded:
            DuoMockup(.folded, visibleRange: visibleRange) { screen }
        case .iPhoneDuoOpen:
            DuoMockup(.open, visibleRange: visibleRange) { screen }
        }
    }
}
#endif
