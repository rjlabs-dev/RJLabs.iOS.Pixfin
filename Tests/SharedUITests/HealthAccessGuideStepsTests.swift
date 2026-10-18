#if os(iOS)
import CoreGraphics
import Foundation
import Testing

@testable import SharedUI

/// The Health access guide's steps on each device: the pictures they draw, their words in every
/// language Pixfin ships, and where each picture's finger lands.
///
/// **The finger is what a step's picture is for**, as in the widget how-to's
/// (`WidgetGuideStepsTests`), so the checks here are the ones a reader would see first: a hand
/// running off the screen, a finger fading out where a picture is cut, or the row a step taps
/// half gone.
@MainActor
struct HealthAccessGuideStepsTests {

    typealias Picture = HealthAccessGuideSheet.Picture

    // MARK: The device

    /// Settings keeps its sections in a sidebar on an iPad and an open Duo, and its back button in a
    /// column down the right on a folded Duo, so each device's steps draw that device, six of each.
    @Test("each device's steps draw that device")
    func stepsDrawTheReadersDevice() {
        for device in MockupDevice.allCases {
            let steps = HealthAccessGuideSheet.steps(on: device)
            #expect(steps.count == 6, "\(device)")
            #expect(steps.allSatisfy { $0.picture.device == device }, "\(device)")
        }
    }

    /// A Duo's steps are the phone's moments and the phone's words, drawn on the Duo: Settings opens
    /// on Pixfin's own page there, folded or open, and its back button leads to Apps.
    @Test("a Duo's steps say a phone's words over the phone's moments")
    func duoStepsFollowAPhones() {
        let phone = HealthAccessGuideSheet.steps(on: .iPhone)
        for (duo, posture) in [(MockupDevice.iPhoneDuoFolded, DuoPosture.folded), (.iPhoneDuoOpen, .open)] {
            let steps = HealthAccessGuideSheet.steps(on: duo)
            #expect(steps.map(\.key) == phone.map(\.key), "\(duo)")
            let moments = phone.compactMap { step -> HealthSettingsMockup.Moment? in
                guard case .phone(let moment) = step.picture else { return nil }
                return moment
            }
            #expect(steps.map(\.picture) == moments.map { Picture.duo(posture, $0) }, "\(duo)")
        }
    }

    /// Every picture is some device's step, once, so none is kept that nothing draws.
    @Test("every picture is a step on some device, once")
    func everyPictureIsAStep() {
        let drawn = MockupDevice.allCases.flatMap { HealthAccessGuideSheet.steps(on: $0).map(\.picture) }
        #expect(drawn.count == Set(drawn).count)
        #expect(Set(drawn) == Set(Picture.allCases))
    }

    // MARK: The words

    /// An iPad's steps say the iPhone's words but for the first, which taps Apps in the list on the
    /// left where a phone goes back to it from Pixfin's page: the iPhone's key with `.Pad` on the
    /// end.
    @Test("an iPad's steps say the iPhone's words but for the first")
    func padWordsDifferOnlyInTheFirstStep() {
        let phone = HealthAccessGuideSheet.steps(on: .iPhone).map(\.key)
        let pad = HealthAccessGuideSheet.steps(on: .iPad).map(\.key)
        #expect(pad.count == phone.count)
        for (index, (phoneKey, padKey)) in zip(phone, pad).enumerated() {
            let expected = index == 0 ? phoneKey + ".Pad" : phoneKey
            #expect(padKey == expected, "step \(index + 1)")
        }
    }

    /// The nine languages Pixfin ships. Held here rather than read off the bundle, so that a
    /// dropped language fails too.
    private static let shippedLocalizations = [
        "en", "de", "es", "fr", "it", "pt", "ja", "zh-Hans", "zh-Hant",
    ]

    /// Every word the guide keeps in the catalog, read off the compiled English table: its title,
    /// its button, its steps on either device, its last step, and every word its pictures show, so
    /// a word a picture gains is checked the moment it is in the catalog.
    private static func guideKeys() throws -> [String] {
        let english = try #require(bundle(forLocalization: "en"))
        let table = try #require(english.url(forResource: "Localizable", withExtension: "strings"))
        let strings = try #require(NSDictionary(contentsOf: table))
        return strings.allKeys
            .compactMap { $0 as? String }
            .filter { $0.hasPrefix("HealthAccessGuide.") }
            .sorted()
    }

    /// A word is drawn from its key, which draws itself when the catalog has no words for it
    /// rather than failing, so a missing language would show a key on screen - in a picture of
    /// iOS, where the reader looks for the word they are told to tap.
    @Test("every one of the guide's words is in every language Pixfin ships")
    func everyWordIsTranslated() throws {
        let tableKeys = try Self.guideKeys()
        let stepKeys = MockupDevice.allCases.flatMap { HealthAccessGuideSheet.steps(on: $0).map(\.key) }
        // The table has to have been read, and read whole, or the loop below checks nothing.
        #expect(Set(stepKeys).isSubset(of: Set(tableKeys)), "A step's words are not in the English table.")

        for localization in Self.shippedLocalizations {
            let localized = try #require(
                Self.bundle(forLocalization: localization),
                "No \(localization).lproj in SharedUI's resource bundle."
            )
            for key in Set(tableKeys).union(stepKeys).sorted() {
                #expect(
                    Self.resolves(key, in: localized),
                    "\(localization): no \"\(key)\" in Sources/SharedUI/Resources/Localizable.xcstrings."
                )
            }
        }
    }

    /// The probe has to be able to fail, or the test above passes whatever the catalog holds.
    @Test("the probe reports a key the catalog does not have as missing")
    func probeDetectsAMissingKey() throws {
        let english = try #require(Self.bundle(forLocalization: "en"))
        #expect(!Self.resolves("HealthAccessGuide.Step.Back.Watch", in: english))
        #expect(Self.resolves("HealthAccessGuide.Step.Back.Pad", in: english))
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

    /// Pixfin's row is what step 4 taps, so the whole of it shows clear of the fades, on every
    /// device, not only the finger on it.
    @Test("Pixfin's row in Sources shows whole, clear of the fades, on every device")
    func pixfinRowIsInSight() {
        let rowHeight = HealthSettingsMockup.Metrics.sourceRowHeight
        for picture in [Picture.phone(.sources), .pad(.sources), .duo(.folded, .sources), .duo(.open, .sources)] {
            let centre = picture.device.screenOrigin.y + picture.touchPoint.y
            let clear = Self.clearStretch(of: picture)
            #expect(clear.contains(centre - rowHeight / 2), "\(picture): the top of Pixfin's row is in a fade")
            #expect(clear.contains(centre + rowHeight / 2), "\(picture): the foot of Pixfin's row is in a fade")
        }
    }

    // MARK: The iPad's pictures

    /// An iPad's cards are one height, as the widget how-to's are, so each of its pictures keeps
    /// the same share of it, and asks for a window the drawing keeps as asked. The phone's are cut
    /// to each step instead, as they were drawn.
    @Test("an iPad's pictures each keep the same share of it, so its cards are one height")
    func padPicturesAreOneHeight() throws {
        let pictures = Picture.allCases.filter { $0.device == .iPad }
        #expect(pictures.allSatisfy { MockupWindowRange.clamped($0.visibleRange) == $0.visibleRange })
        let shares = pictures.map { $0.visibleRange.upperBound - $0.visibleRange.lowerBound }
        let first = try #require(shares.first)
        #expect(shares.allSatisfy { abs($0 - first) < 1e-9 })
    }

    /// The first step on an iPad taps Apps in the sidebar: the sidebar has one Apps row, and the
    /// finger is on it, inside the capsule a picked row draws.
    @Test("the first iPad step's finger is on Apps in the sidebar")
    func landingFingerIsOnApps() {
        let metrics = PadHealthSettingsMockup.Metrics.self
        #expect(metrics.sidebarRows.filter { $0.item == .apps }.count == 1)

        let point = PadHealthSettingsMockup.Moment.landing.touchPoint
        let radius = TouchMark.ringDiameter / 2
        #expect(abs(point.y - metrics.sidebarRowCentreY(.apps)) < 0.01)
        #expect(point.x - radius > metrics.selectionLeading)
        #expect(point.x + radius < metrics.selectionLeading + metrics.selectionSize.width)
    }

    /// The lists sit in the column beside the sidebar and inside the screen, on a screen Settings
    /// pushes and on one it shows first.
    @Test("an iPad's lists sit beside its sidebar, inside the screen")
    func padListsSitBesideTheSidebar() {
        let metrics = PadHealthSettingsMockup.Metrics.self
        for width in [metrics.pushedCardWidth, metrics.topLevelCardWidth] {
            #expect(metrics.columnMidX - width / 2 > metrics.sidebarWidth, "\(width) pt")
            #expect(metrics.columnMidX + width / 2 < metrics.screen.width, "\(width) pt")
        }
        #expect(metrics.searchField.minX > metrics.columnMidX)
        #expect(metrics.searchField.maxX < metrics.screen.width)
    }

    // MARK: The Duo's pictures

    /// The lists sit inside the Duo's screen: folded, left of the column down the right where the
    /// back button and the status stand; open, in the column beside the sidebar.
    @Test("a Duo's lists sit clear of its chrome, inside the screen")
    func duoListsSitClearOfTheChrome() {
        let metrics = DuoHealthSettingsMockup.Metrics.self
        let folded = metrics.cardLeading(.folded) + metrics.cardWidth(.folded)
        #expect(metrics.cardLeading(.folded) > 0)
        #expect(folded < metrics.foldedBackButton.x - metrics.backButtonSize / 2)
        #expect(metrics.cardLeading(.open) > metrics.sidebarWidth)
        #expect(metrics.cardLeading(.open) + metrics.cardWidth(.open) < metrics.screen(.open).width)
        #expect(metrics.selection.maxX < metrics.sidebarWidth)
    }

    /// Folded, the finger taps the back button in the column down the right; open, the back button
    /// at the column's top-left. Either way the ring is on the button.
    @Test("the first Duo step's finger is on the back button")
    func duoFirstFingerIsOnTheBackButton() {
        let metrics = DuoHealthSettingsMockup.Metrics.self
        for (posture, button) in [(DuoPosture.folded, metrics.foldedBackButton), (.open, metrics.openBackButton)] {
            let point = metrics.touchPoint(.pixfinSettings, posture)
            #expect(abs(point.x - button.x) < metrics.backButtonSize / 2, "\(posture)")
            #expect(abs(point.y - button.y) < metrics.backButtonSize / 2, "\(posture)")
        }
    }

    /// The open sidebar lists Apps once, and the picked capsule is drawn round it.
    @Test("the open Duo's sidebar has one Apps row")
    func duoSidebarHasOneAppsRow() {
        let rows = DuoHealthSettingsMockup.Metrics.sidebarRows
        #expect(rows.filter { $0.item == .apps }.count == 1)
    }
}
#endif
