#if os(iOS)
import CoreGraphics
import Foundation
import SharedUI
import Testing

@testable import WidgetGuideUI

/// The widget how-to's steps on each device: the pictures they draw, their words in every
/// language Pixfin ships, and where each picture's finger lands.
///
/// **The finger is what a step's picture is for**, so the checks here are the ones a reader would
/// see first: a hand running off the screen, a finger fading out where a picture is cut, or the
/// row a step taps missing from the picture of the step after it.
@MainActor
struct WidgetGuideStepsTests {

    private typealias Place = WidgetGuide.Place
    typealias Picture = WidgetGuide.Place.Picture

    // MARK: The device

    /// An iPad adds a widget its own way, so on an iPad the Home Screen's and the Lock Screen's
    /// steps draw an iPad; on an iPhone, an iPhone; on a Duo, the Duo in its posture.
    @Test("each device's Home Screen and Lock Screen steps draw that device")
    func stepsDrawTheReadersDevice() {
        for device in MockupDevice.allCases {
            for place in [Place.homeScreen, .lockScreen] {
                let devices = place.steps(on: device).map(\.picture.device)
                #expect(!devices.isEmpty, "\(place) on \(device)")
                #expect(devices.allSatisfy { $0 == device }, "\(place) on \(device)")
            }
        }
    }

    /// The Watch app is on the iPhone, so the watch's steps are the same pictures of an iPhone,
    /// with the same words, whichever device the sheet is read on.
    @Test("the watch's steps are an iPhone's on either device")
    func watchStepsAreAnIPhones() {
        let onPhone = Place.watch.steps(on: .iPhone)
        let onPad = Place.watch.steps(on: .iPad)
        #expect(onPad.map(\.picture) == onPhone.map(\.picture))
        #expect(onPad.map(\.key) == onPhone.map(\.key))
        #expect(onPad.allSatisfy { $0.picture.device == .iPhone })
    }

    /// A Duo's watch steps are an iPhone's, pictures and words, folded or open.
    @Test("a Duo's watch steps are an iPhone's")
    func duoWatchStepsAreAnIPhones() {
        for duo in [MockupDevice.iPhoneDuoFolded, .iPhoneDuoOpen] {
            #expect(Place.watch.steps(on: duo).map(\.picture) == Place.watch.steps(on: .iPhone).map(\.picture), "\(duo)")
            #expect(Place.watch.steps(on: duo).map(\.key) == Place.watch.steps(on: .iPhone).map(\.key), "\(duo)")
        }
    }

    /// A Duo's steps say the iPhone's words but in one step each, the iPhone's key with `.Duo` on
    /// the end: on the Home Screen step 2, since the paintbrush is under the checkmark in the
    /// top-right corner there, and on the Lock Screen step 6, since the editor ends on a checkmark
    /// there rather than Done.
    @Test("a Duo's steps say the iPhone's words but where its buttons differ")
    func duoWordsDifferOnlyWhereItsButtonsDo() {
        let duoSteps: [Place: Int] = [.homeScreen: 2, .lockScreen: 6]
        for (place, changed) in duoSteps {
            let phone = place.steps(on: .iPhone).map(\.key)
            for duo in [MockupDevice.iPhoneDuoFolded, .iPhoneDuoOpen] {
                let keys = place.steps(on: duo).map(\.key)
                #expect(keys.count == phone.count, "\(place) on \(duo)")
                for (index, (phoneKey, duoKey)) in zip(phone, keys).enumerated() {
                    let number = index + 1
                    #expect(duoKey == (number == changed ? phoneKey + ".Duo" : phoneKey), "\(place) on \(duo), step \(number)")
                }
            }
        }
    }

    /// Every picture is some device's step, so none is kept that nothing draws.
    @Test("every picture is a step on some device")
    func everyPictureIsAStep() {
        let drawn = Set(Place.allCases.flatMap { place in
            MockupDevice.allCases.flatMap { place.steps(on: $0).map(\.picture) }
        })
        #expect(drawn == Set(Picture.allCases))
    }

    // MARK: The words

    /// An iPad's steps say the iPhone's words but for the four that name what an iPad does its
    /// own way, each the iPhone's key with `.Pad` on the end: on the Home Screen, Pixfin tapped in
    /// the gallery's list; on the Lock Screen, Add Widgets near the foot of the screen, Pixfin in
    /// the same list, and one list to close rather than two.
    @Test("an iPad's steps say the iPhone's words but for the four that change with its screens")
    func padWordsDifferOnlyWhereItsScreensDo() {
        let padSteps: [Place: Set<Int>] = [.homeScreen: [3], .lockScreen: [3, 4, 6]]
        for (place, changed) in padSteps {
            let phone = place.steps(on: .iPhone).map(\.key)
            let pad = place.steps(on: .iPad).map(\.key)
            #expect(pad.count == phone.count, "\(place)")
            for (index, (phoneKey, padKey)) in zip(phone, pad).enumerated() {
                let number = index + 1
                let expected = changed.contains(number) ? phoneKey + ".Pad" : phoneKey
                #expect(padKey == expected, "\(place), step \(number)")
            }
        }
    }

    /// The nine languages Pixfin ships. Held here rather than read off the bundle, so that a
    /// dropped language fails too.
    private static let shippedLocalizations = [
        "en", "de", "es", "fr", "it", "pt", "ja", "zh-Hans", "zh-Hant",
    ]

    /// Every step's words, on every device.
    private static var stepKeys: [String] {
        let keys = Place.allCases.flatMap { place in
            MockupDevice.allCases.flatMap { place.steps(on: $0).map(\.key) }
        }
        return Set(keys).sorted()
    }

    /// A step's words are drawn from their key, which draws itself when the catalog has no
    /// words for it rather than failing, so a missing language would show a key on screen.
    @Test("every step's words are in every language Pixfin ships")
    func everyStepIsTranslated() throws {
        for localization in Self.shippedLocalizations {
            let localized = try #require(
                Self.bundle(forLocalization: localization),
                "No \(localization).lproj in WidgetGuideUI's resource bundle."
            )
            for key in Self.stepKeys {
                #expect(
                    Self.resolves(key, in: localized),
                    "\(localization): no \"\(key)\" in Sources/WidgetGuideUI/Resources/Localizable.xcstrings."
                )
            }
        }
    }

    /// The probe has to be able to fail, or the test above passes whatever the catalog holds.
    @Test("the probe reports a key the catalog does not have as missing")
    func probeDetectsAMissingKey() throws {
        let english = try #require(Self.bundle(forLocalization: "en"))
        #expect(!Self.resolves("WidgetGuide.HomeScreen.Step9", in: english))
    }

    /// Whether the catalog has words for `key`: a lookup hands back its stand-in for a key it
    /// lacks, so two lookups with different stand-ins agree only when real words answered both.
    private static func resolves(_ key: String, in bundle: Bundle) -> Bool {
        let first = bundle.localizedString(forKey: key, value: "\u{1}stand-in-a", table: nil)
        let second = bundle.localizedString(forKey: key, value: "\u{1}stand-in-b", table: nil)
        return first == second
    }

    private static func bundle(forLocalization localization: String) -> Bundle? {
        Bundle.module
            .path(forResource: localization, ofType: "lproj")
            .flatMap(Bundle.init(path:))
    }

    // MARK: The finger

    /// The finger as drawn, around the point it touches: the ring centred on the point, and the
    /// hand hanging below and to the right of it with its fingertip on the point.
    private static var fingerExtent: CGRect {
        let radius = TouchMark.ringDiameter / 2
        let ring = CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)
        let hand = CGRect(
            x: -PointingHand.size.width * PointingHand.fingertip.x,
            y: -PointingHand.size.height * PointingHand.fingertip.y,
            width: PointingHand.size.width,
            height: PointingHand.size.height
        )
        return ring.union(hand)
    }

    /// The stretch of `picture`'s drawing, from the top of the device, that its window keeps and
    /// neither fade reaches.
    private static func clearStretch(of picture: Picture) -> ClosedRange<CGFloat> {
        let device = picture.device
        let window = MockupWindowRange.clamped(picture.visibleRange)
        let top = window.lowerBound * device.size.height
        let bottom = window.upperBound * device.size.height
        let height = bottom - top
        let clearTop = window.lowerBound > 0 ? top + device.topFadeFraction * height : top
        let clearBottom = window.upperBound < 1 ? bottom - device.bottomFadeFraction * height : bottom
        return clearTop...clearBottom
    }

    /// The whole finger, ring and hand, is on its picture's screen and inside the part of the
    /// picture no fade reaches, so a reader sees all of it and what it is on.
    @Test("every picture's finger is on its screen and clear of the picture's fades", arguments: Picture.allCases)
    func fingerIsInSight(picture: Picture) {
        let device = picture.device
        let finger = Self.fingerExtent.offsetBy(dx: picture.touchPoint.x, dy: picture.touchPoint.y)
        let screen = CGRect(origin: .zero, size: device.screen)
        #expect(screen.contains(finger), "\(picture): the finger reaches past the screen")

        let clear = Self.clearStretch(of: picture)
        let top = device.screenOrigin.y + finger.minY
        let bottom = device.screenOrigin.y + finger.maxY
        #expect(clear.contains(top), "\(picture): the top of the finger is in a fade")
        #expect(clear.contains(bottom), "\(picture): the foot of the finger is in a fade")
    }

    /// A device's cards are one height, so each of its pictures keeps the same share of it, and
    /// asks for a window the drawing keeps as asked.
    @Test("a device's pictures each keep the same share of it, so its cards are one height")
    func picturesAreOneHeight() throws {
        for device in MockupDevice.allCases {
            let pictures = Picture.allCases.filter { $0.device == device }
            #expect(pictures.allSatisfy { MockupWindowRange.clamped($0.visibleRange) == $0.visibleRange })
            let shares = pictures.map { $0.visibleRange.upperBound - $0.visibleRange.lowerBound }
            let first = try #require(shares.first)
            #expect(shares.allSatisfy { abs($0 - first) < 1e-9 }, "\(device)")
        }
    }

    // MARK: The Duo's Home Screen

    /// The paintbrush's menu hangs from its trailing edge, which stays on the screen, and the
    /// menu's narrowest width leaves its leading edge on the screen too.
    @Test("a Duo's paintbrush menu fits its screen", arguments: DuoPosture.allCases)
    func duoMenuFitsTheScreen(posture: DuoPosture) {
        let layout = DuoHomeScreenMockup.Metrics.layout(posture)
        #expect(layout.menuTrailing <= layout.screen.width)
        #expect(layout.menuTrailing - DuoHomeScreenMockup.Metrics.menuMinWidth >= 0.0)
    }

    /// The sheets run inside the screen's sides, and the added widget, at the medium widget's
    /// proportions, does too.
    @Test("a Duo's sheets and added widget fit its screen", arguments: DuoPosture.allCases)
    func duoSheetsFitTheScreen(posture: DuoPosture) {
        let layout = DuoHomeScreenMockup.Metrics.layout(posture)
        let screen = CGRect(origin: .zero, size: layout.screen)
        #expect(layout.sheetX >= 0.0 && layout.sheetX + layout.sheetWidth <= layout.screen.width)
        #expect(screen.contains(layout.placedWidgetFrame))
        #expect(screen.contains(layout.addWidgetButton))
        #expect(layout.searchField.maxX < layout.searchCloseCentreX - layout.searchField.height / 2)
    }

    // MARK: The Duo's Lock Screen

    /// The editor's boxes, the ✕ and the checkmark, the gallery's buttons and the sheets all stand
    /// inside the screen, and the boxes clear of the buttons beside them.
    @Test("a Duo's Lock Screen fits its screen", arguments: DuoPosture.allCases)
    func duoLockScreenFitsTheScreen(posture: DuoPosture) {
        let layout = DuoLockScreenMockup.Metrics.layout(posture)
        let screen = CGRect(origin: .zero, size: layout.screen)
        let radius = DuoLockScreenMockup.Metrics.editorButtonDiameter / 2
        for frame in [layout.dateBox, layout.clockBox, layout.widgetBox, layout.listWidgetBox, layout.card,
                      layout.customizeButton, layout.sheet] {
            #expect(screen.contains(frame), "\(posture): \(frame)")
        }
        for centre in [layout.cancelCentre, layout.doneCentre] {
            let button = CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)
            #expect(screen.contains(button), "\(posture)")
            for box in [layout.dateBox, layout.clockBox, layout.widgetBox] {
                #expect(!box.intersects(button), "\(posture): a box runs under the editor's buttons")
            }
        }
        #expect(layout.listWidgetBox.maxY < layout.sheet.minY, "\(posture): the list covers the widgets' box")
    }

    /// Pixfin's row ties the list's step to the sheet's: the finger taps it in one, and the sheet
    /// opens from it in the next. So the whole row shows, clear of the fades, in the list's picture.
    @Test("Pixfin's row in a Duo's list of apps shows clear of the fades", arguments: DuoPosture.allCases)
    func duoPixfinRowIsInSight(posture: DuoPosture) {
        let metrics = DuoLockScreenMockup.Metrics.self
        let layout = metrics.layout(posture)
        let picture = Picture.duoLockScreen(posture, .widgetList)
        let index = CGFloat(metrics.listRows.firstIndex(where: \.isPixfin) ?? 0)
        let centre = layout.firstRowCentreY + index * layout.rowPitch
        let screenTop = picture.device.screenOrigin.y
        let clear = Self.clearStretch(of: picture)
        #expect(clear.contains(screenTop + centre - layout.rowPitch / 2))
        #expect(clear.contains(screenTop + centre + layout.rowPitch / 2))
    }

    // MARK: The iPad's gallery

    /// Pixfin's row ties the gallery's two steps together: the finger taps it in one, and it is
    /// blue beside Pixfin's page in the next. So it shows, clear of the fades, in both.
    @Test("Pixfin's row in an iPad's widget gallery shows in both steps that draw the gallery")
    func pixfinRowShowsInBothGallerySteps() {
        let galleries: [(layout: PadWidgetGalleryLayout, pictures: [Picture])] = [
            (.homeScreen, [.padHomeScreenWidgetList, .padHomeScreenWidgetSizes]),
            (.lockScreen, [.padLockScreenWidgetList, .padLockScreenWidgetSheet]),
        ]
        let screenTop = MockupDevice.iPad.screenOrigin.y
        for (layout, pictures) in galleries {
            let rowTop = screenTop + layout.pixfinRowCentreY - layout.rowPitch / 2
            let rowBottom = screenTop + layout.pixfinRowCentreY + layout.rowPitch / 2
            for picture in pictures {
                let clear = Self.clearStretch(of: picture)
                #expect(clear.contains(rowTop) && clear.contains(rowBottom), "\(picture)")
            }
        }
    }

    /// Each gallery holds Pixfin once, its rows start under the search field and end inside the
    /// sheet, with Other under them where the gallery has it, and the sheet keeps 8 pt clear of
    /// the screen's sides and foot.
    @Test("each of an iPad's widget galleries fits its rows inside its sheet")
    func galleryRowsFitTheSheet() {
        let screen = PadMockupGeometry.screen
        for layout in [PadWidgetGalleryLayout.homeScreen, .lockScreen] {
            #expect(layout.rows.filter(\.isPixfin).count == 1)

            let firstRowTop = layout.rowCentreY(0) - layout.rowPitch / 2
            let lastRowBottom = layout.rowCentreY(layout.rows.count - 1) + layout.rowPitch / 2
            #expect(layout.searchField.maxY <= firstRowTop)
            #expect(lastRowBottom <= layout.sheet.maxY)
            if let otherRowCentreY = layout.otherRowCentreY {
                #expect(otherRowCentreY - layout.rowPitch / 2 >= lastRowBottom)
                #expect(otherRowCentreY + layout.rowPitch / 2 <= layout.sheet.maxY)
            }

            let gap: CGFloat = 8
            #expect(abs(layout.sheet.minX - gap) < 0.01)
            #expect(abs(screen.width - layout.sheet.maxX - gap) < 0.01)
            #expect(abs(screen.height - layout.sheet.maxY - gap) < 0.01)
        }
    }
}
#endif
