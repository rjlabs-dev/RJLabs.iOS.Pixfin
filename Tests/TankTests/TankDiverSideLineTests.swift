import CoreGraphics
import Testing

@testable import Tank

/// Where the diving buddy's line stands on a wide tank (`TankDiverSideLine`): beside the creature,
/// from the steps panel's leading edge to a gap short of the creature, its middle level with the
/// creature's, wherever the tank is wider than the water above its panel is tall and there is
/// room; under the creature, beside the diver, everywhere else.
struct TankDiverSideLineTests {

    typealias SideLine = TankDiverSideLine

    /// An iPhone Duo opened out in landscape: a panel 820 pt wide whose top is 540 pt down, the
    /// creature resting over its middle in the water above.
    private static let duoPanel = CGRect(x: 20, y: 540, width: 820, height: 110)

    @Test("a wide tank stands the line beside the creature, level with it")
    func wideTank() throws {
        let line = try #require(SideLine.make(
            panel: Self.duoPanel,
            creatureCentre: CGPoint(x: 430, y: 380),
            creatureWidth: 120
        ))
        // From the panel's leading edge to a gap short of the creature's leading edge.
        #expect(line.width == 430 - 60 - SideLine.creatureGap - 20)
        #expect(line.centreAbove == CGFloat(540 - 380))
    }

    @Test("the line is held to a line's measure in a lot of room")
    func capped() throws {
        let line = try #require(SideLine.make(
            panel: CGRect(x: 20, y: 900, width: 1336, height: 110),
            creatureCentre: CGPoint(x: 688, y: 560),
            creatureWidth: 200
        ))
        #expect(line.width == SideLine.maxWidth)
    }

    @Test("a tank taller than wide keeps the line under the creature")
    func portraitTank() {
        // An iPad in portrait: the panel's top is further down than the panel is wide.
        #expect(SideLine.make(
            panel: CGRect(x: 20, y: 1250, width: 992, height: 110),
            creatureCentre: CGPoint(x: 516, y: 700),
            creatureWidth: 150
        ) == nil)
    }

    @Test("too little room beside the creature keeps the line under it")
    func tooLittleRoom() {
        #expect(SideLine.make(
            panel: Self.duoPanel,
            creatureCentre: CGPoint(x: 430, y: 380),
            creatureWidth: 300
        ) == nil)
    }

    @Test("an unmeasured creature keeps the line under it")
    func unmeasured() {
        #expect(SideLine.make(panel: Self.duoPanel, creatureCentre: nil, creatureWidth: 120) == nil)
        #expect(SideLine.make(panel: Self.duoPanel, creatureCentre: CGPoint(x: 430, y: 380), creatureWidth: 0) == nil)
        #expect(SideLine.make(panel: .zero, creatureCentre: CGPoint(x: 430, y: 380), creatureWidth: 120) == nil)
    }
}
