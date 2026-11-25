import CoreGraphics
import CreatureCarousel
import Diver
import SwiftUI
import Testing

@testable import Onboarding

/// How big Pixfin is drawn on the commit page (`OnboardingCommitScreen.diverWidth`): its phone
/// size on a phone, grown on a wide page by the diver's wide-page rule, but never taller than the
/// room the companion leaves at its full size, so the companion keeps its size.
@MainActor
struct OnboardingCommitDiverSizeTests {

    typealias Screen = OnboardingCommitScreen

    private static let heightPerWidth = DiverPeek.canvasHeight(canvasWidth: 1)

    @Test("A phone keeps the phone size")
    func phone() {
        #expect(Screen.diverWidth(forContentWidth: 345, pageWidth: 393) == 345 * 0.34)
    }

    @Test("A tall iPad page grows Pixfin by the wide-page rule")
    func tallIPad() {
        let room = Screen.roomUnderCompanion(pageHeight: 1200, maxTankSide: 400)
        let width = Screen.diverWidth(forContentWidth: 984, pageWidth: 1032, roomUnderCompanion: room)
        #expect(width == DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: 1032))
    }

    @Test("A wide, short page holds Pixfin to the room the companion leaves")
    func wideShortPage() {
        // An iPhone Duo opened out in landscape: 951 pt wide, about 540 pt of page.
        let room = Screen.roomUnderCompanion(pageHeight: 540, maxTankSide: 250)
        let width = Screen.diverWidth(forContentWidth: 903, pageWidth: 951, roomUnderCompanion: room)
        #expect(width < DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: 951))
        #expect(width * Self.heightPerWidth <= room + 0.001 || width == 150)
    }

    @Test("Pixfin never goes below its phone size, however little room is left")
    func neverBelowPhone() {
        #expect(Screen.diverWidth(forContentWidth: 903, pageWidth: 951, roomUnderCompanion: 0) == 150)
    }

    @Test("The room under the companion is the page less its square and the layout's spacing")
    func roomUnderCompanion() {
        let spacing = CreatureCarouselTankLayout.Metrics.spacing
        #expect(Screen.roomUnderCompanion(pageHeight: 800, maxTankSide: 300) == 800 - 300 - 3 * spacing)
        #expect(Screen.roomUnderCompanion(pageHeight: 800, maxTankSide: 0) == .infinity)
    }

    // MARK: The companion

    @Test("A portrait page meets the companion at the carousel's size")
    func portraitCompanion() {
        #expect(Screen.maxCompanionSide(carouselSide: 284, page: CGSize(width: 393, height: 640)) == 284)
    }

    @Test("A landscape page grows the companion to its share of the page's height")
    func landscapeCompanion() {
        // An iPhone Duo opened out in landscape: a third of 669 pt was a 223 pt square.
        let side = Screen.maxCompanionSide(carouselSide: 223, page: CGSize(width: 951, height: 500))
        #expect(side == (500 * Screen.landscapeHeightShare).rounded(.down))
        #expect(side > 223)
    }

    @Test("The plume's room reaches the page's edges across, never less than the canvas's own")
    func plumeRoom() {
        let square = CGSize(width: 300, height: 300)
        let room = Screen.plumeRoom(square: square, pageWidth: 951)
        let own = OnboardingMeetLayout.motionRoom(forCreature: square)
        #expect(room.leading == CGFloat(951 - 300) / 2)
        #expect(room.trailing == CGFloat(951 - 300) / 2)
        #expect(room.top == own.top)
        #expect(room.bottom == own.bottom)
        // A narrow page keeps the canvas's own room where it is the larger.
        let narrow = Screen.plumeRoom(square: square, pageWidth: 320)
        #expect(narrow.leading == max(own.leading, 10))
    }
}
