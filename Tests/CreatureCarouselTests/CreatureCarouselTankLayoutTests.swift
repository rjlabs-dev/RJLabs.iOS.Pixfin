import CoreGraphics
import SwiftUI
import Testing

@testable import CreatureCarousel

/// A page's tank - the paywall's trial offer, and the tour's commit page before it - takes the
/// room its copy leaves, up to the carousel's own size, in whole device pixels, and gives its
/// room up rather than shrinking to an icon; the page scrolls only where the copy alone
/// outgrows it.
///
/// Every expected value is a typed `CGFloat` local: `#expect` type-checks its two sides apart,
/// so a bare integer literal beside a `CGFloat` compares false however equal the two are.
struct CreatureCarouselTankLayoutTests {

    /// A 6.1-inch phone's carousel tank: a third of its 852 pt screen.
    private static let phoneCarouselSide: CGFloat = 284

    @Test("with room to spare, the tank is the carousel's, so a tapped tank arrives at its own size")
    func tankIsTheCarouselsWhereThereIsRoom() {
        let side = CreatureCarouselTankLayout.tankSide(
            pageHeight: 600,
            copyHeight: 150,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        #expect(side == Self.phoneCarouselSide)
    }

    @Test("copy that runs longer shrinks the tank to the room it leaves")
    func longerCopyShrinksTheTank() {
        // 500 less the copy and three gaps of 24 leaves 208.
        let side = CreatureCarouselTankLayout.tankSide(
            pageHeight: 500,
            copyHeight: 220,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let expected: CGFloat = 208
        #expect(side == expected)
    }

    @Test("a page narrower than the tank bounds it by the button's margins")
    func narrowPageBoundsTheTank() {
        let side = CreatureCarouselTankLayout.tankSide(
            pageHeight: 900,
            copyHeight: 150,
            width: 200,
            maxSide: Self.phoneCarouselSide,
            displayScale: 2
        )
        let expected: CGFloat = 200 - 2 * CreatureCarouselTankLayout.Metrics.horizontalMargin
        #expect(side == expected)
    }

    @Test("below the smallest tank worth drawing, the tank gives its room up")
    func tooLittleRoomDrawsNoTank() {
        // 400 less the copy and the gaps leaves 108, under the 120 a tank needs.
        let side = CreatureCarouselTankLayout.tankSide(
            pageHeight: 400,
            copyHeight: 220,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let none: CGFloat = 0
        #expect(side == none)
        // And none at all where there is no creature to draw.
        let noCreature = CreatureCarouselTankLayout.tankSide(
            pageHeight: 900,
            copyHeight: 150,
            width: 393,
            maxSide: 0,
            displayScale: 3
        )
        #expect(noCreature == none)
    }

    /// A particle layer that moves - with the paywall's pager, or the tour's push between pages -
    /// has to keep a whole-pixel size, or its edges round differently frame to frame and its field
    /// is re-simulated.
    @Test("the tank's side is a whole number of device pixels", arguments: [2.0, 3.0])
    func tankIsWholePixels(displayScale: Double) {
        let scale = CGFloat(displayScale)
        let side = CreatureCarouselTankLayout.tankSide(
            pageHeight: 523.37,
            copyHeight: 180.11,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: scale
        )
        let pixels = side * scale
        #expect(pixels == pixels.rounded(), "\(side) pt at \(scale)x")
        let room: CGFloat = 523.37 - 180.11 - 3 * CreatureCarouselTankLayout.Metrics.spacing
        #expect(side <= room)
        #expect(room - side < 1 / scale)
    }

    @Test("the tank and the copy sit centred in the page as one block")
    func blockIsCentred() {
        let plan = CreatureCarouselTankLayout.plan(
            pageHeight: 600,
            copyHeight: 150,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let block: CGFloat = Self.phoneCarouselSide + CreatureCarouselTankLayout.Metrics.spacing + 150
        let pageHeight: CGFloat = 600
        #expect(plan.height == pageHeight, "a page that fits reports the page's height, so nothing scrolls")
        #expect(plan.blockTop == (pageHeight - block) / 2)
    }

    @Test("where the copy alone outgrows the page, the tank goes and the page grows to hold the copy")
    func copyThatOutgrowsThePageScrolls() {
        let plan = CreatureCarouselTankLayout.plan(
            pageHeight: 300,
            copyHeight: 400,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let none: CGFloat = 0
        let spacing = CreatureCarouselTankLayout.Metrics.spacing
        let copyHeight: CGFloat = 400
        #expect(plan.tankSide == none)
        #expect(plan.height == copyHeight + 2 * spacing)
        #expect(plan.blockTop == spacing)
    }

    /// The creature rests in the water the carousel leaves around its own, so a page's first
    /// stage is drawn at the size the carousel draws the grown-up animal.
    @Test("a page's creature rests where the carousel rests its own: inset by the carousel's water on every side")
    func creatureRestsWhereTheCarouselsDoes() {
        let inset = CreatureCarouselRoster.creatureInsetFraction
        let frame = CreatureCarouselRoster.creatureFrame
        #expect(frame.minX == inset)
        #expect(frame.minY == inset)
        #expect(abs(frame.maxX - (1 - inset)) < 0.000_001)
        #expect(abs(frame.maxY - (1 - inset)) < 0.000_001)
        #expect(abs(frame.midX - 0.5) < 0.000_001)
        #expect(abs(frame.midY - 0.5) < 0.000_001)
    }
}

/// A tank drawn smaller than the one it pictures - the paywall's walk page carries the trial
/// offer's tank on its card - draws that tank's water seen at its own size, so its particles
/// shrink with it rather than keeping the bigger tank's size and pricing to none.
@MainActor
struct CreatureCarouselTankWaterTests {

    private typealias Tank = CreatureCarouselTank<EmptyView>

    @Test("a tank drawn smaller than the one it pictures sees that tank's water at its own size")
    func smallerTankSeesTheBiggerTanksWater() {
        let expected: CGFloat = 0.4
        #expect(abs(Tank.particleScale(side: 112, waterSide: 280) - expected) < 0.000_1)
    }

    @Test("a tank's own water, or a smaller tank's, is drawn at its own size")
    func ownWaterIsDrawnAtItsOwnSize() {
        let own: CGFloat = 1
        #expect(Tank.particleScale(side: 280, waterSide: nil) == own)
        #expect(Tank.particleScale(side: 280, waterSide: 280) == own)
        #expect(Tank.particleScale(side: 280, waterSide: 112) == own)
        #expect(Tank.particleScale(side: 0, waterSide: 280) == own)
    }
}

/// The tank drawn part-full, for the tour's commit page: its water from the floor to the fill's
/// level under a surface that waves, the wave dying down at the floor and the brim, so a full
/// tank is exactly the one every other page draws and an empty one draws no water at all.
struct CreatureCarouselTankFillTests {

    private static let square = CGRect(x: 0, y: 0, width: 200, height: 200)

    @Test("the wave stands at its full height through the middle of the tank, and dies down to nothing at the floor and the brim")
    func waveDiesDownAtTheEnds() {
        let height = 0.03
        #expect(CreatureCarouselTankFill(level: 0.5, waveHeight: height).waveAmplitude == height)
        #expect(CreatureCarouselTankFill(level: 0.2, waveHeight: height).waveAmplitude == height)
        #expect(CreatureCarouselTankFill(level: 0, waveHeight: height).waveAmplitude == 0.0)
        #expect(CreatureCarouselTankFill(level: 1, waveHeight: height).waveAmplitude == 0.0)
        // Half-way into the taper, half the height.
        let nearTheFloor = CreatureCarouselTankFill(level: CreatureCarouselTankFill.waveTaper / 2, waveHeight: height)
        #expect(abs(nearTheFloor.waveAmplitude - height / 2) < 0.000_001)
        let nearTheBrim = CreatureCarouselTankFill(level: 1 - CreatureCarouselTankFill.waveTaper / 2, waveHeight: height)
        #expect(abs(nearTheBrim.waveAmplitude - height / 2) < 0.000_001)
        // A flat surface stays flat, whatever the level: Reduce Motion's.
        #expect(CreatureCarouselTankFill(level: 0.5).waveAmplitude == 0.0)
        // Past either end the level reads as that end.
        #expect(CreatureCarouselTankFill(level: -0.2, waveHeight: height).waveAmplitude == 0.0)
        #expect(CreatureCarouselTankFill(level: 1.4, waveHeight: height).waveAmplitude == 0.0)
    }

    @Test("a full tank's water is the whole square, and an empty tank's is nothing")
    func fullAndEmptyWater() {
        let full = CreatureCarouselWaterShape(fill: .full).path(in: Self.square)
        #expect(full.boundingRect == Self.square)
        let brimming = CreatureCarouselWaterShape(fill: CreatureCarouselTankFill(level: 1, waveHeight: 0.05)).path(in: Self.square)
        #expect(brimming.boundingRect == Self.square)
        let empty = CreatureCarouselWaterShape(fill: CreatureCarouselTankFill(level: 0, waveHeight: 0.05)).path(in: Self.square)
        #expect(empty.isEmpty)
    }

    /// Flat, as Reduce Motion draws it: the surface is a straight line at the level.
    @Test("a flat surface fills from the floor straight up to the level")
    func flatWaterFillsToTheLevel() {
        let half = CreatureCarouselWaterShape(fill: CreatureCarouselTankFill(level: 0.5)).path(in: Self.square)
        #expect(half.boundingRect == CGRect(x: 0, y: 100, width: 200, height: 100))
        #expect(half.contains(CGPoint(x: 100, y: 150)))
        #expect(!half.contains(CGPoint(x: 100, y: 50)))
    }

    /// With a wave, the surface rises and falls around the level by the wave's height and no more.
    @Test("a wave rises and falls around the level by its amplitude, and the water stays in the tank")
    func waveStaysAroundTheLevel() {
        let fill = CreatureCarouselTankFill(level: 0.5, waveHeight: 0.05, wavePhase: 0.7)
        let water = CreatureCarouselWaterShape(fill: fill).path(in: Self.square).boundingRect
        let amplitude = CGFloat(fill.waveAmplitude) * Self.square.height
        let level: CGFloat = 100
        #expect(water.minY >= level - amplitude - 0.001)
        #expect(water.minY <= level)
        #expect(water.maxY == Self.square.maxY)
        #expect(water.minX == Self.square.minX)
        #expect(water.maxX == Self.square.maxX)
    }

    /// The water as a clip, handed to what is drawn in the tank rather than put round it, because
    /// SwiftUI does not clip SpriteKit by a path that moves: none for a full tank, which cuts
    /// nothing off, and one that hides everything for an empty tank.
    @Test("a full tank's water is no clip at all, and an empty tank's hides everything")
    func fullAndEmptyClips() throws {
        #expect(CreatureCarouselTankFill.full.clip == nil)
        #expect(CreatureCarouselTankFill(level: 1, waveHeight: 0.05).clip == nil)
        #expect(CreatureCarouselTankFill(level: 1.4, waveHeight: 0.05).clip == nil)

        let empty = try #require(CreatureCarouselTankFill(level: 0, waveHeight: 0.05).clip)
        #expect(empty.path(in: Self.square).isEmpty)
        let belowTheFloor = try #require(CreatureCarouselTankFill(level: -0.2).clip)
        #expect(belowTheFloor.path(in: Self.square).isEmpty)
    }

    /// Part-full, the clip is the water itself, at whatever size it is drawn - so a scene masked to
    /// it is cut off exactly where the water SwiftUI draws beside it is.
    @Test("a part-full tank's clip is its water, stretched over whatever it clips")
    func partFullClipIsTheWater() throws {
        let flat = try #require(CreatureCarouselTankFill(level: 0.5).clip)
        let flatWater = flat.path(in: Self.square)
        #expect(flatWater.boundingRect == CGRect(x: 0, y: 100, width: 200, height: 100))
        #expect(flatWater.contains(CGPoint(x: 100, y: 150)))
        #expect(!flatWater.contains(CGPoint(x: 100, y: 50)))

        let fill = CreatureCarouselTankFill(level: 0.5, waveHeight: 0.05, wavePhase: 0.7)
        let clip = try #require(fill.clip)
        let water = CreatureCarouselWaterShape(fill: fill).path(in: Self.square).boundingRect
        let clipped = clip.path(in: Self.square).boundingRect
        #expect(abs(clipped.minY - water.minY) < 0.000_1)
        #expect(abs(clipped.maxY - water.maxY) < 0.000_1)
        #expect(abs(clipped.minX - water.minX) < 0.000_1)
        #expect(abs(clipped.maxX - water.maxX) < 0.000_1)
    }

    /// What the clip lets through rises from the floor with the water, which is how the commit
    /// page's companion comes into view: its lowest part first, and nothing above the surface until
    /// the water gets there.
    @Test("the clip rises from the floor with the water, and lets nothing through above the surface")
    func clipRisesFromTheFloor() throws {
        let nearTheFloor = CGPoint(x: 100, y: 190)
        let middle = CGPoint(x: 100, y: 100)

        let low = try #require(CreatureCarouselTankFill(level: 0.2).clip).path(in: Self.square)
        #expect(low.contains(nearTheFloor))
        #expect(!low.contains(middle))

        let high = try #require(CreatureCarouselTankFill(level: 0.7).clip).path(in: Self.square)
        #expect(high.contains(nearTheFloor))
        #expect(high.contains(middle))
    }
}
