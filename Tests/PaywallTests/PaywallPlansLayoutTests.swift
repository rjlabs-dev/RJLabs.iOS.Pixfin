import CoreGraphics
import Foundation
import Testing

@testable import Paywall

/// The prices page's arrangement: the park photograph from the screen's top edge, the headline
/// and the plans hanging under it, and "Cancel anytime" and the button on the page's floor. The
/// photograph takes the room the words leave, up to its tallest shape, and past that the gap above
/// "Cancel anytime" widens; where too little of it would show under the status bar the page
/// draws none.
///
/// The parts are given round heights rather than measured ones - 248 pt for the headline and the
/// plans, 123 for the rest - since the arrangement is arithmetic on whatever they measure.
///
/// And the page drawn larger on an iPad (`PaywallPlansPage.pageScale`), never on a phone, at about
/// the walk page's scale.
///
/// Every expected value is a typed `CGFloat` local, compared to within a thousandth of a point:
/// `#expect` type-checks its two sides apart, so a bare integer literal beside a `CGFloat`
/// compares false however equal the two are.
///
/// On the main actor, as the page's own sizes are: they are members of views.
@MainActor
struct PaywallPlansLayoutTests {

    private static let upperHeight: CGFloat = 248
    private static let lowerHeight: CGFloat = 123

    /// The page's own layout, drawn `pageScale` times its phone size, from a screen top `photoTop`
    /// down it and a status bar ending `statusBarBottom` down it.
    private static func layout(photoTop: CGFloat = 0, statusBarBottom: CGFloat, pageScale: CGFloat = 1) -> PaywallPlansLayout {
        PaywallPlansLayout(
            photoTop: photoTop,
            statusBarBottom: statusBarBottom,
            plansGap: PaywallPlansPage.Metrics.plansGap * pageScale,
            minTopGap: PaywallPlansPage.Metrics.minTopGap * pageScale,
            minPhotoHeight: PaywallPlansPage.Metrics.minPhotoHeight * pageScale
        )
    }

    private static func arrangement(
        photoTop: CGFloat = 0,
        statusBarBottom: CGFloat,
        height: CGFloat,
        width: CGFloat
    ) -> PaywallPlansLayout.Arrangement {
        layout(photoTop: photoTop, statusBarBottom: statusBarBottom).arrangement(
            height: height,
            width: width,
            upperHeight: upperHeight,
            lowerHeight: lowerHeight
        )
    }

    /// From the plans' bottom edge down to the top of "Cancel anytime".
    private static func gapAboveLower(
        _ parts: PaywallPlansLayout.Arrangement,
        upperHeight: CGFloat = PaywallPlansLayoutTests.upperHeight
    ) -> CGFloat {
        parts.lowerTop - (parts.upperTop + upperHeight)
    }

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    @Test("on a 12 mini the photograph takes every point the words leave, and the headline hangs under it")
    func photographTakesTheRoomOnASmallPhone() {
        // "Cancel anytime" on the floor at 812 - 123, the headline at its lowest 24 + 248 above.
        let parts = Self.arrangement(statusBarBottom: 50, height: 812, width: 375)
        let lowerTop: CGFloat = 689
        #expect(Self.isClose(parts.lowerTop, lowerTop))
        let photo: CGFloat = 417
        #expect(Self.isClose(parts.photoHeight, photo))
        #expect(Self.isClose(parts.upperTop, photo))
        let leastGap: CGFloat = PaywallPlansPage.Metrics.plansGap
        #expect(Self.isClose(Self.gapAboveLower(parts), leastGap))
    }

    @Test("on a Pro Max the photograph stops at its tallest shape, and the rest opens above Cancel anytime")
    func photographStopsAtItsTallestShape() {
        // The words leave 561 pt, more than the tallest photograph's shape at 440 pt across.
        let parts = Self.arrangement(statusBarBottom: 62, height: 956, width: 440)
        let tallest: CGFloat = 440 * 1402 / 1122
        #expect(Self.isClose(parts.photoHeight, tallest))
        #expect(Self.isClose(parts.upperTop, tallest))
        let wider: CGFloat = 833 - tallest - 248
        #expect(Self.isClose(Self.gapAboveLower(parts), wider))
    }

    @Test("on an iPhone SE the photograph is shorter, and still drawn")
    func photographOnAnSE() {
        let parts = Self.arrangement(statusBarBottom: 20, height: 667, width: 375)
        let photo: CGFloat = 667 - 123 - 24 - 248
        #expect(Self.isClose(parts.photoHeight, photo))
        #expect(Self.isClose(parts.upperTop, photo))
    }

    @Test("too little photograph under the status bar draws none, and the words close up on the floor")
    func noRoomDrawsNoPhotograph() {
        // The headline at its lowest at 125: 63 pt under the status bar, short of the 140 needed.
        let parts = Self.arrangement(statusBarBottom: 62, height: 520, width: 440)
        let none: CGFloat = 0
        #expect(Self.isClose(parts.photoHeight, none))
        let lowest: CGFloat = 125
        #expect(Self.isClose(parts.upperTop, lowest))
    }

    @Test("a page that starts under the navigation bar still runs its photograph from the screen's top edge")
    func photographStartsAtTheScreensTop() {
        // The page starts 106 pt down and ends 34 above the bottom; the screen's top is 106 above it.
        let inset: CGFloat = 106
        let parts = Self.arrangement(photoTop: -inset, statusBarBottom: 62 - inset, height: 956 - inset - 34, width: 440)
        // The headline at its lowest is 816 - 123 - 24 - 248 = 421 down the page, and the
        // photograph runs from the screen's top to there.
        let upperTop: CGFloat = 421
        #expect(Self.isClose(parts.upperTop, upperTop))
        #expect(Self.isClose(parts.photoHeight, upperTop + inset))
    }

    @Test("on a 13-inch iPad the words are half as large again and the photograph takes the rest")
    func iPadPhotograph() {
        let scale: CGFloat = 1.5
        let upper = Self.upperHeight * scale
        let lower = Self.lowerHeight * scale
        let parts = Self.layout(statusBarBottom: 32, pageScale: scale).arrangement(
            height: 1376,
            width: 1032,
            upperHeight: upper,
            lowerHeight: lower
        )
        // 1376 - 184.5 - 36 - 372.
        let photo: CGFloat = 783.5
        #expect(Self.isClose(parts.photoHeight, photo))
        #expect(Self.isClose(parts.upperTop, photo))
    }

    // MARK: The photograph

    @Test("each space draws its season's photograph whose shape is nearest it")
    func nearestPhotograph() {
        for season in PaywallParkSeason.allCases {
            #expect(PaywallParkPhoto.nearest(toAspect: 440 / 550, in: season).shape == .tall)
            #expect(PaywallParkPhoto.nearest(toAspect: 375 / 417, in: season).shape == .square)
            #expect(PaywallParkPhoto.nearest(toAspect: 1032 / 600, in: season).shape == .wide)
            #expect(PaywallParkPhoto.nearest(toAspect: 1376 / 450, in: season).shape == .ultrawide)
            #expect(PaywallParkPhoto.nearest(toAspect: 1, in: season).season == season)
        }
    }

    @Test("the photograph fills its space, centred on the phone's screen as far as filling allows")
    func placementFillsAndCentres() {
        let size = CGSize(width: 375, height: 417)
        for season in PaywallParkSeason.allCases {
            let placement = PaywallParkPhoto(season: season, shape: .square).placement(in: size)
            // It covers the whole space.
            #expect(placement.photo.minX <= 0 && placement.photo.minY <= 0)
            #expect(placement.photo.maxX >= size.width - 0.001 && placement.photo.maxY >= size.height - 0.001)
            // Wider than tall here, so it crops across: the screen sits in the middle.
            let centre: CGFloat = 375 / 2
            #expect(abs(placement.screen.midX - centre) < 1)
            // And the screen is inside the space.
            #expect(placement.screen.minY >= 0 && placement.screen.maxY <= size.height)
        }
    }

    @Test("every photograph's screen lies inside it, and is a phone screen's shape")
    func screensLieInsideThePhotographs() {
        for season in PaywallParkSeason.allCases {
            for shape in PaywallParkShape.allCases {
                let photo = PaywallParkPhoto(season: season, shape: shape)
                let bounds = CGRect(origin: .zero, size: photo.pixelSize)
                #expect(bounds.contains(photo.screenPixels))
                let tallness = photo.screenPixels.height / photo.screenPixels.width
                #expect(tallness > 2 && tallness < 2.3, "\(photo.imageName)'s screen is \(tallness) tall")
            }
        }
    }

    // MARK: The season

    /// A moment at noon UTC on the 15th of `month`, 2026.
    private static func midMonth(_ month: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar.date(from: DateComponents(year: 2026, month: month, day: 15, hour: 12)) ?? .distantPast
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test("the season runs by whole months in the north")
    func northernSeasons() {
        let expected: [PaywallParkSeason] = [
            .winter, .winter, .spring, .spring, .spring, .summer,
            .summer, .summer, .autumn, .autumn, .autumn, .winter,
        ]
        for (index, season) in expected.enumerated() {
            #expect(PaywallParkSeason.ofYear(at: Self.midMonth(index + 1), calendar: Self.utc, region: Locale.Region("LT")) == season)
        }
        // A reader with no region is reckoned northern.
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(1), calendar: Self.utc, region: nil) == .winter)
    }

    @Test("south of the equator the seasons run half a year round")
    func southernSeasons() {
        let australia = Locale.Region("AU")
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(7), calendar: Self.utc, region: australia) == .winter)
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(1), calendar: Self.utc, region: australia) == .summer)
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(4), calendar: Self.utc, region: australia) == .autumn)
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(10), calendar: Self.utc, region: australia) == .spring)
        #expect(PaywallParkSeason.ofYear(at: Self.midMonth(12), calendar: Self.utc, region: Locale.Region("NZ")) == .summer)
    }

    /// A moment at noon UTC on `day` `month`, 2026.
    private static func day(_ day: Int, of month: Int) -> Date {
        Self.utc.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)) ?? .distantPast
    }

    @Test("Christmas runs from 5 December to 15 January, both days included, north and south")
    func christmasWindow() {
        for region in [Locale.Region("LT"), Locale.Region("AU"), nil] {
            #expect(PaywallParkSeason.current(at: Self.day(4, of: 12), calendar: Self.utc, region: region) != .christmas)
            #expect(PaywallParkSeason.current(at: Self.day(5, of: 12), calendar: Self.utc, region: region) == .christmas)
            #expect(PaywallParkSeason.current(at: Self.day(31, of: 12), calendar: Self.utc, region: region) == .christmas)
            #expect(PaywallParkSeason.current(at: Self.day(1, of: 1), calendar: Self.utc, region: region) == .christmas)
            #expect(PaywallParkSeason.current(at: Self.day(15, of: 1), calendar: Self.utc, region: region) == .christmas)
            #expect(PaywallParkSeason.current(at: Self.day(16, of: 1), calendar: Self.utc, region: region) != .christmas)
        }
        // Outside the window the season of the year shows.
        #expect(PaywallParkSeason.current(at: Self.day(16, of: 1), calendar: Self.utc, region: Locale.Region("LT")) == .winter)
        #expect(PaywallParkSeason.current(at: Self.day(4, of: 12), calendar: Self.utc, region: Locale.Region("AU")) == .summer)
    }

    @Test("every season shows its own photographs, Christmas included")
    func everySeasonShowsItsOwn() {
        for season in PaywallParkSeason.allCases {
            #expect(season.photographed == season)
        }
    }

    // MARK: Restore

    @Test("Restore stays in the bar's trailing end but on a Duo, which puts it at the leading end")
    func restoreMovesToTheLeadingEndOnADuo() {
        typealias Content = PaywallGuidedContent
        #expect(Content.restorePlacement(duoPosture: nil) == .trailing)
        #expect(Content.restorePlacement(duoPosture: .folded) == .leading)
        #expect(Content.restorePlacement(duoPosture: .open) == .leading)
    }

    // MARK: The page's scale

    @Test("every phone draws the page at its own size, however tall")
    func phonesDrawThePageAtItsOwnSize() {
        let own: CGFloat = 1
        // A 12 mini, a 17 Pro, a Pro Max and an SE, each with the room under its status bar.
        let phones: [(width: CGFloat, room: CGFloat)] = [(375, 762), (402, 812), (440, 894), (375, 647)]
        for phone in phones {
            #expect(Self.isClose(PaywallPlansPage.pageScale(width: phone.width, room: phone.room, textGrowth: 1), own))
        }
    }

    @Test("a 13-inch iPad draws the page half as large again, and an 11-inch one as large as its width allows")
    func iPadsDrawThePageLarger() {
        // 1032 pt wide with 1344 under its status bar: more than the page grows.
        let thirteen = PaywallPlansPage.pageScale(width: 1032, room: 1344, textGrowth: 1)
        let most: CGFloat = 1.5
        #expect(Self.isClose(thirteen, most))

        // 834 pt wide, 1.39 times the 600 a page grows from; its 1162 pt of room would allow 1.45.
        let eleven = PaywallPlansPage.pageScale(width: 834, room: 1162, textGrowth: 1)
        let byWidth: CGFloat = 834.0 / 600.0
        #expect(Self.isClose(eleven, byWidth))

        // Upright, the width decides both pages' scales, so the prices are drawn exactly as large
        // as the walk page before them, which has 1076 pt above its pinned bar.
        #expect(Self.isClose(eleven, PaywallWalkPage.pageScale(width: 834, room: 1076, textGrowth: 1)))
        #expect(Self.isClose(thirteen, PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 1)))
    }

    @Test("an iPad on its side draws it as large as its height allows, about as large as the walk page before it")
    func iPadOnItsSide() {
        // A 13-inch iPad turned: 1000 pt under the status bar, 1.25 times the 800 the page wants.
        let prices = PaywallPlansPage.pageScale(width: 1376, room: 1000, textGrowth: 1)
        let byHeight: CGFloat = 1.25
        #expect(Self.isClose(prices, byHeight))

        // The walk page before it has about a hundred points less above its pinned bar, and wants
        // less: its scale lands within two hundredths of this one, so the words do not jump.
        let walk = PaywallWalkPage.pageScale(width: 1376, room: 898, textGrowth: 1)
        let near: CGFloat = 0.02
        #expect(abs(prices - walk) < near)

        // An 11-inch one turned has room for a little over the page's own size.
        let elevenOnItsSide = PaywallPlansPage.pageScale(width: 1194, room: 802, textGrowth: 1)
        let barelyLarger: CGFloat = 802.0 / 800.0
        #expect(Self.isClose(elevenOnItsSide, barelyLarger))
    }

    @Test("a reader whose text is larger already gets less of it, and at the larger accessibility sizes none")
    func largerTextGrowsThePageLess() {
        // The largest standard size sets body text at 23 pt where the default is 17.
        let largest = PaywallPlansPage.pageScale(width: 834, room: 1162, textGrowth: 23.0 / 17.0)
        let less: CGFloat = (834.0 / 600.0) / (23.0 / 17.0)
        #expect(Self.isClose(largest, less))

        // The third accessibility size sets it at 40.
        let accessibility = PaywallPlansPage.pageScale(width: 1032, room: 1344, textGrowth: 40.0 / 17.0)
        let own: CGFloat = 1
        #expect(Self.isClose(accessibility, own))
    }

    // MARK: The least height

    @Test("the least the page can be keeps the headline the least gap under the status bar, with no photograph")
    func leastHeightKeepsTheHeadlineUnderTheStatusBar() {
        // 62 + 16 + 248 + 24 + 123.
        let layout = Self.layout(statusBarBottom: 62)
        let least = layout.leastHeight(upperHeight: Self.upperHeight, lowerHeight: Self.lowerHeight)
        let expected: CGFloat = 473
        #expect(Self.isClose(least, expected))

        // Laid out at that height, as a scrolling page is: no photograph, and the headline the
        // least gap under the status bar.
        let parts = Self.arrangement(statusBarBottom: 62, height: least, width: 440)
        let none: CGFloat = 0
        #expect(Self.isClose(parts.photoHeight, none))
        let upperTop: CGFloat = 62 + 16
        #expect(Self.isClose(parts.upperTop, upperTop))
    }

    @Test("under a navigation bar the least the page can be keeps only the least gap at its top")
    func leastHeightUnderANavigationBar() {
        let layout = Self.layout(photoTop: -84, statusBarBottom: -40)
        let least = layout.leastHeight(upperHeight: Self.upperHeight, lowerHeight: Self.lowerHeight)
        let expected: CGFloat = 16 + 248 + 24 + 123
        #expect(Self.isClose(least, expected))
    }
}
