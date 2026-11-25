import CoreGraphics
import Diver
import Testing

@testable import Onboarding

/// How big the building page's diving buddy is drawn (`OnboardingBuildingBuddy`): on a phone the
/// diver takes its share of a phone-sized block and the line the rest; on a wider page the diver
/// grows by the diver's wide-page rule (`DiverSizing`), while its line keeps its phone width.
@MainActor
struct OnboardingBuildingBuddyMetricsTests {

    typealias Buddy = OnboardingBuildingBuddy

    /// The line's width on any page wide enough for the whole phone-sized block.
    private static let lineWidth = Buddy.maxWidth * (1 - Buddy.diverShare)

    @Test("On a phone the diver keeps its share of the block and the buddy fills the margins")
    func phone() {
        let page: CGFloat = 393
        let room = page - 2 * OnboardingQuestionMetrics.horizontalMargin
        #expect(Buddy.diverWidth(forPageWidth: page) == room * Buddy.diverShare)
        #expect(abs(Buddy.width(forPageWidth: page) - room) < 0.001)
    }

    @Test("The largest phones keep the phone sizing", arguments: [CGFloat(430), 440])
    func largePhone(page: CGFloat) {
        #expect(Buddy.diverWidth(forPageWidth: page) == Buddy.maxWidth * Buddy.diverShare)
    }

    @Test("On an iPad the diver grows with the page and the line keeps its phone width", arguments: [
        CGFloat(744), 820, 1032,
    ])
    func iPad(page: CGFloat) {
        let diver = Buddy.diverWidth(forPageWidth: page)
        #expect(diver == min(page * DiverSizing.widePageShare, DiverSizing.maxWidth))
        #expect(diver > Buddy.maxWidth * Buddy.diverShare)
        #expect(abs(Buddy.width(forPageWidth: page) - (Self.lineWidth + diver)) < 0.001)
    }

    @Test("The diver is never drawn wider than its largest")
    func capped() {
        #expect(Buddy.diverWidth(forPageWidth: 2000) == DiverSizing.maxWidth)
    }

    // MARK: Lined up with the checklist

    @Test("The waving hand's tip lands on the checklist's trailing edge", arguments: [CGFloat(111), 227, 413])
    func handOnChecklistEdge(diverWidth: CGFloat) {
        for scale in [CGFloat(1), 0.6] {
            let padding = Buddy.trailingPadding(diverWidth: diverWidth, scale: scale)
            let hand = DiverReach.rightHand(canvasWidth: diverWidth, pose: .wave).x
            // From the page's trailing edge: the padding, then the canvas past the hand, scaled.
            let handFromPageEdge = padding + (diverWidth - hand) * scale
            #expect(abs(handFromPageEdge - OnboardingQuestionMetrics.horizontalMargin) < 0.001)
        }
    }

    // MARK: Room under the checklist

    typealias Screen = OnboardingBuildingScreen

    /// What the buddy needs under the checklist at its natural size.
    private static func needed(_ buddy: CGFloat) -> CGFloat {
        buddy + 2 * Buddy.gap
    }

    /// The room under the checklist for a lift: the spacing, half the spare left, and the lift.
    private static func roomUnder(page: CGFloat, content: CGFloat, lift: CGFloat) -> CGFloat {
        let spare = page - content - 2 * Screen.blockSpacing
        return Screen.blockSpacing + (spare - lift) / 2 + lift
    }

    @Test("A page with room enough under its centred words stays centred")
    func roomyPageStaysCentred() {
        #expect(Screen.buddyLift(pageHeight: 1300, contentHeight: 500, buddyHeight: 200) == 0)
    }

    @Test("A short page lifts its words just far enough for the buddy at its natural size")
    func shortPageLifts() {
        // A folded iPhone Duo's outer screen: about 640 pt of page, 480 of words.
        let lift = Screen.buddyLift(pageHeight: 640, contentHeight: 480, buddyHeight: 90)
        #expect(lift > 0)
        #expect(abs(Self.roomUnder(page: 640, content: 480, lift: lift) - Self.needed(90)) < 0.001)
    }

    @Test("A page too short for the whole buddy gives it all its spare room, never scrolling for it")
    func liftCappedAtSpareRoom() {
        let spare: CGFloat = 640 - 560 - 2 * Screen.blockSpacing
        #expect(Screen.buddyLift(pageHeight: 640, contentHeight: 560, buddyHeight: 200) == spare)
    }

    @Test("The screen's room under the page counts toward the buddy's, so the words lift less")
    func overhangLiftsLess() {
        let without = Screen.buddyLift(pageHeight: 640, contentHeight: 480, buddyHeight: 90)
        let with = Screen.buddyLift(pageHeight: 640, contentHeight: 480, buddyHeight: 90, bottomOverhang: 30)
        #expect(abs((without - with) - 60) < 0.001)
        #expect(Screen.buddyLift(pageHeight: 640, contentHeight: 480, buddyHeight: 90, bottomOverhang: 200) == 0)
    }

    @Test("A page that scrolls, or a buddy not yet measured, lifts nothing")
    func noLift() {
        #expect(Screen.buddyLift(pageHeight: 640, contentHeight: 700, buddyHeight: 120) == 0)
        #expect(Screen.buddyLift(pageHeight: 640, contentHeight: 480, buddyHeight: 0) == 0)
        #expect(Screen.buddyLift(pageHeight: 640, contentHeight: 0, buddyHeight: 120) == 0)
    }

    // MARK: Fitted to the room

    @Test("A room tall enough keeps the diver at its wanted size")
    func roomyKeepsWanted() {
        #expect(Buddy.fittedDiverWidth(wanted: 120, roomHeight: 400) == 120)
    }

    @Test("A short room shrinks only the diver, to the canvas that fits, gap clear above and below")
    func shortRoomFitsTheDiver() {
        let width = Buddy.fittedDiverWidth(wanted: 380, roomHeight: 200)
        #expect(width < 380)
        let height = DiverPeek.canvasHeight(canvasWidth: width)
        #expect(abs(height - (200 - 2 * Buddy.gap)) < 0.001)
    }

    @Test("The diver never shrinks below its smallest share")
    func fittedFloor() {
        #expect(Buddy.fittedDiverWidth(wanted: 380, roomHeight: 0) == 380 * Buddy.minimumScale)
    }
}
