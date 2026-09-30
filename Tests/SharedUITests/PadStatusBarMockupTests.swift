#if os(iOS)
import Foundation
import SwiftUI
import Testing

@testable import SharedUI

/// The drawn iPad: its status bar's time and date, written the way an iPad's own are, and its
/// measurements.
///
/// **The forms are the Simulator's own.** Screenshots of the Simulator's iPad Pro 13-inch (M5),
/// taken in each of the app's languages in September 2026, showed "4:18 AM Wed Sep 30",
/// "04:19 Mittwoch 30. Sept.", "4:24 Miércoles 30 de septiembre", "04:23 Mercredi 30 septembre",
/// "04:25 Mer 30 set", "04:27 Quarta-feira 30 de setembro", "4:20 9月30日(水)",
/// "04:22 9月30日周三" and "凌晨 4:28 9月30日週三": the same forms these write for 9:41 and that day.
struct PadStatusBarMockupTests {

    /// Wednesday 30 September 2026, at noon UTC.
    private static let day = Date(timeIntervalSince1970: 1_790_769_600)

    private static var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// An iPad's status bar keeps the day period a phone's drops, so a 12-hour clock reads
    /// "9:41 AM" - with the narrow no-break space the locale's own format puts before it - and a
    /// 24-hour one pads its hour where the locale does.
    @Test(
        "the time is 9:41 in the locale's own clock, its AM or PM kept",
        arguments: [
            ("en_US", "9:41\u{202F}AM"),
            ("en_GB", "09:41"),
            ("de", "09:41"),
            ("es", "9:41"),
            ("fr", "09:41"),
            ("it", "09:41"),
            ("pt", "09:41"),
            ("ja", "9:41"),
            ("zh-Hans", "09:41"),
            ("zh-Hant", "上午9:41"),
        ]
    )
    func timeIsTheLocalesClock(locale: String, expected: String) {
        #expect(PadMockupClock.time(in: Locale(identifier: locale)) == expected)
    }

    /// SpringBoard's template for each language, less its separator, with a capital to start:
    /// English abbreviates the weekday and drops its comma, German, Spanish, French and Portuguese
    /// spell the weekday out, Spanish, French and Portuguese the month too, Japanese keeps its
    /// brackets, and Simplified Chinese drops the space before the weekday.
    @Test(
        "the day is written in SpringBoard's own form for each language",
        arguments: [
            ("en_US", "Wed Sep 30"),
            ("en_GB", "Wed 30 Sep"),
            ("de", "Mittwoch 30. Sept."),
            ("es", "Miércoles 30 de septiembre"),
            ("fr", "Mercredi 30 septembre"),
            ("it", "Mer 30 set"),
            ("pt", "Quarta-feira 30 de setembro"),
            ("ja", "9月30日(水)"),
            ("zh-Hans", "9月30日周三"),
            ("zh-Hant", "9月30日週三"),
            ("zh_TW", "9月30日週三"),
        ]
    )
    func dayIsSpringBoards(locale: String, expected: String) {
        let written = PadMockupClock.day(
            Self.day,
            locale: Locale(identifier: locale),
            calendar: Self.gregorian,
            timeZone: .gmt
        )
        #expect(written == expected)
    }

    /// A language SpringBoard has no row of its own for takes English's.
    @Test("a language with no row of its own writes the day English's way")
    func otherLanguagesTakeEnglishs() {
        let style = PadMockupClock.DayStyle(locale: Locale(identifier: "nl_NL"))
        #expect(style == PadMockupClock.DayStyle(locale: Locale(identifier: "en_US")))
    }

    // MARK: The drawing

    /// The Simulator's iPad Pro 13-inch (M5): a 1032 x 1376 pt screen with 30 pt corners inside
    /// 44 pt of bezel and band on every side, the band's corners concentric with the screen's, and
    /// the body centred in the drawing, the buttons' depth on every side of it.
    @Test("the iPad is the Simulator's iPad Pro 13-inch, its body centred in the drawing")
    func padGeometryIsTheSimulators() {
        let geometry = PadMockupGeometry.self
        let border: CGFloat = 44
        #expect(geometry.screen == CGSize(width: 1032, height: 1376))
        #expect(geometry.bezel + geometry.band == border)
        #expect(geometry.body == CGSize(width: 1032 + 88, height: 1376 + 88))
        #expect(geometry.bodyCornerRadius == geometry.screenCornerRadius + border)
        #expect(geometry.size.width - geometry.body.width == 2 * geometry.buttonDepth)
        #expect(geometry.size.height - geometry.body.height == 2 * geometry.buttonDepth)
        // Every button lies along its edge, clear of the corners' curve.
        for button in geometry.topButtons {
            #expect(button.centre - button.length / 2 > geometry.bodyCornerRadius)
            #expect(button.centre + button.length / 2 < geometry.body.width - geometry.bodyCornerRadius)
        }
        for button in geometry.rightButtons {
            #expect(button.centre - button.length / 2 > geometry.bodyCornerRadius)
            #expect(button.centre + button.length / 2 < geometry.body.height - geometry.bodyCornerRadius)
        }
    }

    /// Each device answers with its own drawing's numbers, which is what a page sizing a picture
    /// of it reads.
    @Test("each device is its own drawing's screen and size")
    func devicesAreTheirDrawings() {
        #expect(MockupDevice.iPhone.screen == PhoneMockupGeometry.screen)
        #expect(MockupDevice.iPhone.size == PhoneMockupGeometry.size)
        #expect(MockupDevice.iPad.screen == PadMockupGeometry.screen)
        #expect(MockupDevice.iPad.size == PadMockupGeometry.size)
        // An iPad's drawing is squarer than a phone's.
        let phone = MockupDevice.iPhone.size
        let pad = MockupDevice.iPad.size
        #expect(pad.width / pad.height > phone.width / phone.height)
    }
}
#endif
