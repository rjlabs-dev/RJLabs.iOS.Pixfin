import CoreGraphics
import Diver
import Testing

@testable import Onboarding

/// How big the building page's diving buddy is drawn (`OnboardingBuildingBuddy`): on a phone the
/// diver takes its share of a phone-sized block and the line the rest; on a wider page the diver
/// grows by the diver's wide-page rule (`DiverSizing`), while its line keeps its phone width.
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
}
