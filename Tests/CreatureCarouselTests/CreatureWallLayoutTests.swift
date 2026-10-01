import CoreGraphics
import Testing

@testable import CreatureCarousel

/// The paywall's wall of creatures: three rows of Brainrot-sized tiles from the status bar down,
/// about 2.9 across a row, with any height they leave free under them; smaller where three of
/// that size do not fit, and fewer rows only where three would be too small to read. On an iPad,
/// sized as across the widest phone at the page's scale rather than across the screen, so a wider
/// wall shows more of them. Every tile and every gap in whole device pixels. A chosen creature
/// holds still in the middle row while the rows around it drift apart, laid in a brick pattern
/// around a tile centred in the wall.
///
/// Every expected value is a typed `CGFloat` local: `#expect` type-checks its two sides apart,
/// so a bare integer literal beside a `CGFloat` compares false however equal the two are. A
/// tile's width carries the aspect, which binary floating point holds only nearly, so widths and
/// what is measured off them are compared to within a thousandth of a point.
struct CreatureWallLayoutTests {

    /// What the prices page leaves its wall on an iPhone 12 mini in English: from the status
    /// bar's 50 pt down to 16 above the words.
    private static let miniWall = CreatureWallLayout(height: 286, width: miniWidth, displayScale: 3)
    /// The 12 mini's width, which the wall spans edge to edge.
    private static let miniWidth: CGFloat = 375

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    @Test("three rows of Brainrot-sized tiles on an iPhone 12 mini, with water under them")
    func threeRowsOnASmallPhone() {
        let layout = Self.miniWall
        #expect(layout.rows == 3)
        // 2.9 across 375 pt at 1.65 to 1 is 78.37 pt, 235 pixels at 3x; three rows filling the
        // wall would be 90.
        let tileHeight: CGFloat = 235.0 / 3
        #expect(layout.tileHeight == tileHeight)
        let tileWidth: CGFloat = 129.25
        #expect(Self.isClose(layout.tileWidth, tileWidth))
        // The rows take 251 of the wall's 286; the other 35 are water between them and the words.
        let block: CGFloat = 251
        #expect(Self.isClose(layout.blockHeight, block))
    }

    @Test("a taller wall keeps Brainrot-sized tiles and frees the rest, in whole device pixels")
    func tallerWallsFreeTheirHeight() {
        // A Pro Max's wall: 2.9 tiles across 440 pt makes them 91.95 pt tall, 275 pixels at 3x,
        // where filling the wall would make them 133.83.
        let proMax = CreatureWallLayout(height: 417.5, width: 440, displayScale: 3)
        #expect(proMax.rows == 3)
        let proMaxTile: CGFloat = 275.0 / 3
        #expect(proMax.tileHeight == proMaxTile)
        let proMaxBlock: CGFloat = 291
        #expect(Self.isClose(proMax.blockHeight, proMaxBlock))
        // A phone's gaps are the phone's own 8 pt.
        #expect(proMax.spacing == CreatureWallLayout.baseSpacing)

        // Never more than three rows, however tall.
        #expect(CreatureWallLayout(height: 2000, width: 1032, displayScale: 2, scale: 1.5).rows == CreatureWallLayout.preferredRows)
    }

    @Test("an iPad's tiles grow with the page rather than with the screen, and the gaps between them too")
    func iPadTilesGrowWithThePage() {
        // A 13-inch iPad's wall, its page half as large again: sized as across the widest phone's
        // 440 pt at 1.5, so 137.93 pt tall, 275 pixels at 2x - where 2.9 across the iPad's own
        // 1032 pt made them 215.5, and three rows half its screen.
        let thirteen = CreatureWallLayout(height: 625, width: 1032, displayScale: 2, scale: 1.5)
        #expect(thirteen.rows == 3)
        let thirteenTile: CGFloat = 137.5
        #expect(thirteen.tileHeight == thirteenTile)
        // Its gaps half as large again, 12 pt, and its rows 436.5 pt of the wall's 625.
        let thirteenGap: CGFloat = 12
        #expect(thirteen.spacing == thirteenGap)
        let thirteenBlock: CGFloat = 436.5
        #expect(Self.isClose(thirteen.blockHeight, thirteenBlock))
        // Four and a bit tiles across the screen, where there were 2.9.
        let across = 1032 / thirteen.pitch
        let four: CGFloat = 4
        let fourAndAHalf: CGFloat = 4.5
        #expect(across > four)
        #expect(across < fourAndAHalf)

        // An 11-inch iPad's, its page 834 / 600 times as large: 611.6 pt across, so 127.82 pt
        // tiles, 255 pixels; and 11.12 pt gaps, rounded to 22 pixels.
        let eleven = CreatureWallLayout(height: 500, width: 834, displayScale: 2, scale: 834.0 / 600.0)
        let elevenTile: CGFloat = 127.5
        #expect(eleven.tileHeight == elevenTile)
        let elevenGap: CGFloat = 11
        #expect(eleven.spacing == elevenGap)

        // An iPad page drawn at a phone's size - on its side, with no room to grow - stops at a
        // Pro Max's tile: 91.95 pt, 183 pixels.
        let atPhoneSize = CreatureWallLayout(height: 625, width: 1032, displayScale: 2)
        let proMaxTile: CGFloat = 91.5
        #expect(atPhoneSize.tileHeight == proMaxTile)
        #expect(atPhoneSize.spacing == CreatureWallLayout.baseSpacing)
    }

    @Test("an iPhone SE's tiles shrink to fit three rows, and a wall the text has shrunk drops one")
    func shorterWallsShrinkThenDropRows() {
        // An SE's wall, from its 20 pt status bar: three rows of 54.33 pt fill it, 108 pixels
        // at 2x - smaller than Brainrot's size and above the floor.
        let se = CreatureWallLayout(height: 179, width: Self.miniWidth, displayScale: 2)
        #expect(se.rows == 3)
        let seTile: CGFloat = 54
        #expect(se.tileHeight == seTile)
        #expect(seTile >= CreatureWallLayout.minTileHeight)

        // Larger text takes more of the page: three rows would be 38 pt tiles, so two of 61.
        let smaller = CreatureWallLayout(height: 130, width: Self.miniWidth, displayScale: 2)
        #expect(smaller.rows == 2)
        let smallerTile: CGFloat = 61
        #expect(smaller.tileHeight == smallerTile)

        // Too little for one tile worth reading: no tiles at all.
        let none = CreatureWallLayout(height: 40, width: Self.miniWidth, displayScale: 3)
        #expect(none.rows == 0)
        let zero: CGFloat = 0
        #expect(none.tileHeight == zero)
        #expect(none.blockHeight == zero)
        #expect(none.featuredRow == nil)
        #expect(none.entries(forRow: 0, width: Self.miniWidth, count: 32).isEmpty)
    }

    @Test("a narrow wall's tiles stay readable, however many fit across it")
    func narrowWallsKeepReadableTiles() {
        // 2.9 across 200 pt would be 41.8 pt tiles, under the floor.
        #expect(CreatureWallLayout.largestTileHeight(width: 200) == CreatureWallLayout.minTileHeight)
        let narrow = CreatureWallLayout(height: 400, width: 200, displayScale: 2)
        #expect(narrow.tileHeight == CreatureWallLayout.minTileHeight)
    }

    @Test("the featured row is the middle of three, the lower of two, and the only one of one")
    func featuredRowIsTheMiddle() {
        #expect(Self.miniWall.featuredRow == 1)
        #expect(CreatureWallLayout(height: 130, width: Self.miniWidth, displayScale: 2).featuredRow == 1)
        let one = CreatureWallLayout(height: 60, width: Self.miniWidth, displayScale: 3)
        #expect(one.rows == 1)
        #expect(one.featuredRow == 0)
    }

    @Test("the rows either side of a still middle row drift apart, and with nobody held still they alternate")
    func rowsDriftApartFromTheMiddle() {
        let layout = Self.miniWall
        let held = (0..<layout.rows).map { layout.driftsLeftward(row: $0, middleHoldsStill: true) }
        // The middle row's own entry is never read, since that row holds still.
        #expect(held == [true, true, false])
        // The row above the middle goes left and the row below it right.
        #expect(held[0] && !held[2])

        // With nobody held still, the rows alternate from the top.
        let free = (0..<layout.rows).map { layout.driftsLeftward(row: $0, middleHoldsStill: false) }
        #expect(free == [true, false, true])
    }

    @Test("rows are laid in a brick pattern around a tile centred in the wall")
    func rowsAreBricksAroundACentredTile() {
        let layout = Self.miniWall
        // The centred tile's leading edge is at (375 - 129.25) / 2 = 122.875. The middle row
        // starts its strip 14.375 pt left of the row, so its tiles' edges fall at
        // -14.375 + 137.25k: -14.375, then 122.875.
        let middle: CGFloat = 14.375
        #expect(Self.isClose(layout.stagger(row: 1, width: Self.miniWidth), middle))
        // A row one away has its edges half a tile along, at 191.5: -83 + 2 x 137.25.
        let neighbour: CGFloat = 83
        #expect(Self.isClose(layout.stagger(row: 0, width: Self.miniWidth), neighbour))
        #expect(Self.isClose(layout.stagger(row: 2, width: Self.miniWidth), neighbour))
    }

    @Test("each row drifts through an equal share of the roster, enough to fill it, and the rows show every creature")
    func rowsShareTheRoster() {
        let layout = Self.miniWall
        let count = 32
        let rows = (0..<layout.rows).map { layout.entries(forRow: $0, width: Self.miniWidth, count: count) }
        // A third of 32, rounded up: eleven each, more than the four that fill a row.
        #expect(rows.map(\.count) == [11, 11, 11])
        #expect(Set(rows.flatMap { $0 }) == Set(0..<count))

        // A small roster on a 13-inch iPad's row of 226.9 pt tiles, its page half as large again:
        // enough to fill it once with one to spare, six, and no creature twice in a row.
        let wide = CreatureWallLayout(height: 625, width: 1032, displayScale: 2, scale: 1.5)
        let entries = wide.entries(forRow: 0, width: 1032, count: 8)
        #expect(entries.count == 6)
        #expect(Set(entries).count == entries.count)
    }

    @Test("the featured row puts the chosen creature in its middle, its neighbours either side")
    func featuredRowCentresTheChoice() {
        let entries = Self.miniWall.entries(around: 0, width: Self.miniWidth, count: 32)
        #expect(entries == [30, 31, 0, 1, 2])
        #expect(entries[entries.count / 2] == 0)
    }
}
