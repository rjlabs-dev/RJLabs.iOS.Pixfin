import CoreGraphics
import Diver
import Testing

@testable import Tank

/// How big the diver stands on the tank (`TankDiverVisitView.diverWidth`): its phone size on a
/// phone, grown on a wide screen by the tank's share of the width, but with the part showing over
/// the panel held to a quarter of the water above it, and never below the phone size.
@MainActor
struct TankDiverSizeTests {

    typealias Buddy = TankDiverVisitView

    @Test("A phone keeps the phone size")
    func phone() {
        #expect(Buddy.diverWidth(forAvailableWidth: 353, waterHeight: 700) == Buddy.phoneDiverWidth(forAvailableWidth: 353))
    }

    @Test("A tall iPad grows the diver by the width alone")
    func tallIPad() {
        let grown = DiverSizing.canvasWidth(
            phoneWidth: Buddy.phoneDiverWidth(forAvailableWidth: 990),
            pageWidth: 990,
            share: DiverSizing.tankPageShare,
            maxWidth: DiverSizing.tankMaxWidth
        )
        #expect(Buddy.diverWidth(forAvailableWidth: 990, waterHeight: 1250) == grown)
    }

    @Test("A wide, short screen holds the shown part to a quarter of the water")
    func wideShortScreen() {
        // About 910 pt of panel under 700 pt of water: the width alone would grow it to 500 pt.
        let width = Buddy.diverWidth(forAvailableWidth: 910, waterHeight: 700)
        #expect(width < 500)
        #expect(abs(DiverPeek.shownHeight(canvasWidth: width) - 700 * Buddy.maxWaterShare) < 0.001)
    }

    @Test("Never below the phone size, however little water")
    func neverBelowPhone() {
        #expect(Buddy.diverWidth(forAvailableWidth: 910, waterHeight: 100) == Buddy.phoneDiverWidth(forAvailableWidth: 910))
    }

    @Test("The line keeps its width: the block grows by just what the diver grows")
    func blockGrowsWithTheDiver() {
        let growth = Buddy.diverWidth(forAvailableWidth: 910, waterHeight: 700) - Buddy.phoneDiverWidth(forAvailableWidth: 910)
        #expect(abs(Buddy.blockWidth(forAvailableWidth: 910, waterHeight: 700) - (Buddy.maximumWidth + growth)) < 0.001)
    }
}
