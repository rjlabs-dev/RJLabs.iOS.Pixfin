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
/// **Four photographs a season, one per shape** (`PaywallParkPhoto`): the space above the headline
/// runs from taller than wide on a Pro Max to three times wider than tall on an iPad on its side,
/// and one photograph cropped to all of them would either lose the phone or show a sliver of park.
/// The shape nearest the space is drawn, filling it and centred on the phone.
///
/// **The park is in the reader's season** (`PaywallParkSeason`): autumn leaves in the autumn, snow
/// in the winter, by the month and the hemisphere the reader's region is in. A season with no
/// photographs of its own would borrow another's (`PaywallParkSeason.photographed`); every season has
/// its own now, and summer's park is a beach.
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

    /// When the scene is dated from: its season and its screen's day count and today's walk. Read
    /// once, so neither changes under the reader.
    @State private var liveNow = Date()
    /// A fixed moment in place of the clock: the snapshot suites', so their baselines do not change
    /// with the season they are recorded in.
    @Environment(\.paywallParkNow) private var pinnedNow

    private var now: Date { pinnedNow ?? liveNow }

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
                let season = PaywallParkSeason.current(at: now).photographed
                let photo = PaywallParkPhoto.nearest(toAspect: size.width / size.height, in: season)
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

extension EnvironmentValues {
    /// A fixed moment for the prices page's photograph to show, in place of the clock: its season
    /// and its phone's day. `nil`, the clock, everywhere but the snapshot suites.
    @Entry var paywallParkNow: Date? = nil
}

/// The season the prices page's photograph shows.
enum PaywallParkSeason: String, CaseIterable, Sendable {
    case spring
    case summer
    case autumn
    case winter

    /// The season at `date` for a reader in `region`: by the meteorological seasons, whole months
    /// - spring March to May, summer June to August, autumn September to November, winter December
    /// to February - and turned half a year round south of the equator, where July is winter.
    static func current(
        at date: Date,
        calendar: Calendar = .current,
        region: Locale.Region? = Locale.current.region
    ) -> PaywallParkSeason {
        let month = calendar.component(.month, from: date)
        let southern = region.map { southernRegions.contains($0.identifier) } ?? false
        let shifted = southern ? (month + 5) % 12 + 1 : month
        switch shifted {
        case 3...5:  return .spring
        case 6...8:  return .summer
        case 9...11: return .autumn
        default:     return .winter
        }
    }

    /// The countries whose people mostly live south of the equator, where the seasons run half a
    /// year apart from the north's. The tropics barely have these seasons at all; they follow their
    /// hemisphere here, which is right more often than not.
    static let southernRegions: Set<String> = [
        "AR", "AU", "BO", "BR", "BW", "CL", "FJ", "LS", "MG", "MU", "MW", "MZ", "NA", "NC", "NZ",
        "PE", "PF", "PY", "SZ", "UY", "WS", "ZA", "ZM", "ZW",
    ]

    /// The season whose photographs show this one: its own, now that every season has them. Kept
    /// as the one place to point a season at another's, should a season's set ever be pulled.
    var photographed: PaywallParkSeason { self }
}

/// The four shapes each season is photographed in.
enum PaywallParkShape: String, CaseIterable, Sendable {
    /// About 4:5: the Pro Max's space, taller than wide.
    case tall
    /// 1:1: the smaller iPhones and the iPhone Duo folded.
    case square
    /// About 16:9: an upright iPad and the iPhone Duo open upright.
    case wide
    /// About 3:1: an iPad on its side and the iPhone Duo open on its side.
    case ultrawide
}

/// One photograph: a season's, in one shape.
struct PaywallParkPhoto: Equatable, Sendable {
    let season: PaywallParkSeason
    let shape: PaywallParkShape

    var imageName: String { "paywall-park-\(season.rawValue)-\(shape.rawValue)" }
    var maskName: String { "\(imageName)-mask" }

    /// The photograph's size in pixels, and the magenta screen's bounds in it, measured off the
    /// image the mask was keyed from.
    private var measurements: (size: CGSize, screen: CGRect) {
        switch (season, shape) {
        case (.winter, .tall):       (CGSize(width: 1122, height: 1402), CGRect(x: 411, y: 265, width: 303, height: 667))
        case (.winter, .square):     (CGSize(width: 1254, height: 1254), CGRect(x: 469, y: 184, width: 312, height: 678))
        case (.winter, .wide):       (CGSize(width: 1672, height: 941), CGRect(x: 707, y: 154, width: 258, height: 551))
        case (.winter, .ultrawide):  (CGSize(width: 2000, height: 667), CGRect(x: 924, y: 198, width: 145, height: 313))
        case (.spring, .tall):       (CGSize(width: 1122, height: 1402), CGRect(x: 394, y: 253, width: 338, height: 713))
        case (.spring, .square):     (CGSize(width: 1254, height: 1254), CGRect(x: 461, y: 214, width: 332, height: 716))
        case (.spring, .wide):       (CGSize(width: 1672, height: 941), CGRect(x: 696, y: 106, width: 280, height: 596))
        case (.spring, .ultrawide):  (CGSize(width: 2000, height: 667), CGRect(x: 923, y: 200, width: 147, height: 309))
        case (.summer, .tall):       (CGSize(width: 1122, height: 1402), CGRect(x: 400, y: 265, width: 316, height: 670))
        case (.summer, .square):     (CGSize(width: 1254, height: 1254), CGRect(x: 470, y: 217, width: 309, height: 659))
        case (.summer, .wide):       (CGSize(width: 1672, height: 941), CGRect(x: 733, y: 181, width: 207, height: 444))
        case (.summer, .ultrawide):  (CGSize(width: 2000, height: 667), CGRect(x: 936, y: 212, width: 130, height: 280))
        case (.autumn, .tall):             (CGSize(width: 1122, height: 1402), CGRect(x: 376, y: 242, width: 371, height: 804))
        case (.autumn, .square):           (CGSize(width: 1254, height: 1254), CGRect(x: 437, y: 184, width: 377, height: 816))
        case (.autumn, .wide):             (CGSize(width: 1672, height: 941), CGRect(x: 680, y: 134, width: 312, height: 645))
        case (.autumn, .ultrawide):        (CGSize(width: 2172, height: 724), CGRect(x: 990, y: 148, width: 197, height: 422))
        }
    }

    var pixelSize: CGSize { measurements.size }
    var screenPixels: CGRect { measurements.screen }

    var aspect: CGFloat { pixelSize.width / pixelSize.height }

    /// How far past the hole the screen is drawn, in the photograph's pixels: under the hole's
    /// soft edge, so no seam shows where the mask turns opaque. Here rather than on the view,
    /// which is main-actor isolated, so the placement can be worked out anywhere.
    static let screenBleed: CGFloat = 3

    /// `season`'s photograph whose shape is nearest `aspect`, width over height, measured as a
    /// ratio so a space twice as wide as one photograph and half as wide as the next sits between
    /// them.
    static func nearest(toAspect aspect: CGFloat, in season: PaywallParkSeason) -> PaywallParkPhoto {
        let target = log(max(aspect, 0.01))
        let photos = PaywallParkShape.allCases.map { PaywallParkPhoto(season: season, shape: $0) }
        return photos.min { abs(log($0.aspect) - target) < abs(log($1.aspect) - target) }
            ?? PaywallParkPhoto(season: season, shape: .square)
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
