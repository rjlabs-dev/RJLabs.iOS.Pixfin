import Models
import Onboarding
import SharedUI
import SwiftUI
import TankBackground

/// The top of the prices page: a photograph of a hand holding an iPhone on a park path at golden
/// hour, with the reader's own companion swimming on the phone's screen. It replaced the wall of
/// every creature, which sold the catalog; the photograph sells the walk the plan is for, with the
/// reader's creature in it.
///
/// **The screen is the app, the rest is the photograph.** Each photograph was generated with a
/// flat magenta screen, keyed out to a mask (`PaywallParkPhoto.maskName`), and the live screen is
/// drawn under the photograph through that hole: the Tank tab as onboarding page one draws it
/// (`CompanionTankPhoneScreen`), with the companion swimming in the water of the tank the reader
/// chose, at the stage before its last, under its name, and the tank's pills, morph button, steps
/// panel and tab bar, in the reader's appearance. The Dynamic Island and the bezel stay the
/// photograph's.
///
/// **Four photographs, one per shape** (`PaywallParkPhoto`): the space above the headline runs from
/// taller than wide on a Pro Max to three times wider than tall on an iPad on its side, and one
/// photograph cropped to all of them would either lose the phone or show a sliver of park. The
/// shape nearest the space is drawn, filling it and centred on the phone.
///
/// **Its foot fades into the page**, so the photograph ends in the page's own water rather than
/// at a line, in either appearance.
///
/// Decorative to VoiceOver: the headline under it says what the page is.
struct PaywallParkScene: View {

    /// The creature on the phone's screen: the one chosen, or the walk page's stand-in
    /// (`State.drawnCompanion`). `nil` draws the photograph over an empty screen of Still Water.
    let companion: Species?
    /// The water it swims in: its carousel tank's, or `nil` for its theme's default scene.
    let journeyID: Journey.ID?
    /// What its tank calls it, or empty for its species' suggested name.
    let name: String
    let reduceMotion: Bool

    /// When the screen is dated from: its day count and today's walk. Read once, so the screen
    /// does not change under the reader.
    @State private var now = Date()

    init(companion: Species?, journeyID: Journey.ID?, name: String, reduceMotion: Bool) {
        self.companion = companion
        self.journeyID = journeyID
        self.name = name
        self.reduceMotion = reduceMotion
    }

    /// How much of the scene's foot fades into the page.
    static let fadeFraction: CGFloat = 0.16

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width >= 1, size.height >= 1 {
                let photo = PaywallParkPhoto.nearest(toAspect: size.width / size.height)
                let placement = photo.placement(in: size)
                ZStack(alignment: .topLeading) {
                    screen
                        .frame(width: placement.screen.width, height: placement.screen.height)
                        .offset(x: placement.screen.minX, y: placement.screen.minY)

                    Image(photo.imageName, bundle: .module)
                        .resizable()
                        .mask {
                            Image(photo.maskName, bundle: .module)
                                .resizable()
                        }
                        .frame(width: placement.photo.width, height: placement.photo.height)
                        .offset(x: placement.photo.minX, y: placement.photo.minY)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 1 - Self.fadeFraction),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The phone's screen: the Tank tab with the companion in it, or Still Water with nobody.
    @ViewBuilder
    private var screen: some View {
        if let companion {
            CompanionTankPhoneScreen(
                species: companion,
                journeyID: journeyID,
                name: name,
                reduceMotion: reduceMotion,
                now: now
            )
        } else {
            StillWaterBackground(reduceMotion: reduceMotion)
        }
    }
}

/// One of the four photographs, by the shape it was made for.
enum PaywallParkPhoto: CaseIterable {
    /// 1122 x 1402: the Pro Max's space, taller than wide.
    case tall
    /// 1254 x 1254: the smaller iPhones and the iPhone Duo folded.
    case square
    /// 1672 x 941: an upright iPad and the iPhone Duo open upright.
    case wide
    /// 2172 x 724: an iPad on its side and the iPhone Duo open on its side.
    case ultrawide

    var imageName: String { "paywall-park-\(slug)" }
    var maskName: String { "paywall-park-\(slug)-mask" }

    private var slug: String {
        switch self {
        case .tall:      "tall"
        case .square:    "square"
        case .wide:      "wide"
        case .ultrawide: "ultrawide"
        }
    }

    /// The photograph's size in pixels.
    var pixelSize: CGSize {
        switch self {
        case .tall:      CGSize(width: 1122, height: 1402)
        case .square:    CGSize(width: 1254, height: 1254)
        case .wide:      CGSize(width: 1672, height: 941)
        case .ultrawide: CGSize(width: 2172, height: 724)
        }
    }

    /// The magenta screen's bounds in the photograph, in its pixels, measured off the image the
    /// mask was keyed from.
    var screenPixels: CGRect {
        switch self {
        case .tall:      CGRect(x: 376, y: 242, width: 371, height: 804)
        case .square:    CGRect(x: 437, y: 184, width: 377, height: 816)
        case .wide:      CGRect(x: 680, y: 134, width: 312, height: 645)
        case .ultrawide: CGRect(x: 990, y: 148, width: 197, height: 422)
        }
    }

    var aspect: CGFloat { pixelSize.width / pixelSize.height }

    /// How far past the hole the screen is drawn, in the photograph's pixels: under the hole's
    /// soft edge, so no seam shows where the mask turns opaque. Here rather than on the view,
    /// which is main-actor isolated, so the placement can be worked out anywhere.
    static let screenBleed: CGFloat = 3

    /// The photograph whose shape is nearest `aspect`, width over height, measured as a ratio so
    /// a space twice as wide as one photograph and half as wide as the next sits between them.
    static func nearest(toAspect aspect: CGFloat) -> PaywallParkPhoto {
        let target = log(max(aspect, 0.01))
        return allCases.min { abs(log($0.aspect) - target) < abs(log($1.aspect) - target) } ?? .square
    }

    /// Where the photograph and its screen are drawn to fill a space `size`.
    struct Placement: Equatable {
        let photo: CGRect
        let screen: CGRect
    }

    /// The photograph filling `size`, centred on the phone's screen as far as filling allows, and
    /// the screen's rect in the same space, grown by `screenBleed`.
    func placement(in size: CGSize) -> Placement {
        let scale = max(size.width / pixelSize.width, size.height / pixelSize.height)
        let drawn = CGSize(width: pixelSize.width * scale, height: pixelSize.height * scale)
        let screen = screenPixels.insetBy(dx: -Self.screenBleed, dy: -Self.screenBleed)
        func origin(space: CGFloat, drawn: CGFloat, centre: CGFloat) -> CGFloat {
            min(0, max(space - drawn, space / 2 - centre * scale))
        }
        let x = origin(space: size.width, drawn: drawn.width, centre: screenPixels.midX)
        let y = origin(space: size.height, drawn: drawn.height, centre: screenPixels.midY)
        return Placement(
            photo: CGRect(x: x, y: y, width: drawn.width, height: drawn.height),
            screen: CGRect(
                x: x + screen.minX * scale,
                y: y + screen.minY * scale,
                width: screen.width * scale,
                height: screen.height * scale
            )
        )
    }
}
