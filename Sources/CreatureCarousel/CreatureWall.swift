import Models
import SharedUI
import SwiftUI

// MARK: - Layout

/// How a wall of a given size is cut into rows of tiles.
///
/// **Three rows, Brainrot's own count, of Brainrot's own size**: a tile is as big as about 2.9
/// of them across the wall allow (`tilesAcross`) - about 92 pt tall on a Pro Max and 78 on a 12
/// mini, where Brainrot's are about 90 on its - and the rows start at the wall's top, just below
/// the status bar. **Whatever height they leave is free water** between them and the words. An
/// earlier cut grew the tiles to fill the wall instead, which made them half as big again on a
/// Pro Max and left the page no room to breathe.
///
/// **Smaller where three of that size do not fit**, filling the wall: about 54 pt on an iPhone
/// SE. **Fewer only where three would be too small to read** (`minTileHeight`): two, then one,
/// then none, as the larger text sizes take the page's room. The wall is what gives way, so the
/// prices under it never have to.
///
/// **On an iPad the tiles grow with the page, not with the screen** (`scale`): they are sized as
/// across the widest phone's width at the page's scale (`widestPhoneWidth`), about 138 pt tall on
/// a 13-inch iPad and 128 on an 11-inch one, so the wider wall shows more creatures, four and a
/// bit across a 13-inch iPad, and the gaps between them and the drift grow with them. Sized across
/// its own width, as a phone's are, a 13-inch iPad's tiles were 215 pt tall, and three rows took
/// half the screen over words still at a phone's size.
///
/// **Tiles are rounded to whole device pixels**, as the carousel's are
/// (`CreatureCarouselGeometry.side`), so a drifting row lands every tile edge on the same pixel
/// grid wherever the drift has it. The gaps between them are too.
public struct CreatureWallLayout: Hashable, Sendable {

    /// Between two tiles, across a row and between rows, at the page's phone size: larger with
    /// the page on an iPad (`spacing`).
    public static let baseSpacing: CGFloat = 8
    /// A tile's width over its height: Brainrot's, about 1.65 to 1 on its paywall, wider than
    /// square so a long-bodied creature has room and the row reads as a strip of tanks.
    public static let aspect: CGFloat = 1.65
    /// How many tiles fit across the wall at their largest: Brainrot's, about 2.9, so a row
    /// shows two whole tanks and part of one at each end. It is what sizes a tile on a phone.
    public static let tilesAcross: CGFloat = 2.9
    /// The widest wall whose tiles are sized across its own width: the widest iPhone's, 440 pt.
    /// A wider one - an iPad's - sizes them as across this width at the page's scale, so it shows
    /// more tiles rather than larger ones.
    public static let widestPhoneWidth: CGFloat = 440
    /// The rows the wall draws wherever their tiles are tall enough to read.
    public static let preferredRows = 3
    /// Below this a tile is too small to read as a creature in its tank, so the wall drops a row.
    /// Low enough that an iPhone SE keeps three rows, about 54 pt at the default text size, a
    /// size or two larger as well.
    public static let minTileHeight: CGFloat = 44

    /// How many rows the wall draws, from 0 - no wall at all - up to `preferredRows`.
    public let rows: Int
    /// Each tile's height, whole device pixels.
    public let tileHeight: CGFloat
    /// How much larger than its phone size the page around the wall is drawn: 1 on every phone,
    /// and up to half as large again on an iPad, where the tiles, the gaps between them and the
    /// drift grow by as much.
    public let scale: CGFloat
    /// Between two tiles, across a row and between rows: `baseSpacing` at the page's scale, whole
    /// device pixels.
    public let spacing: CGFloat

    /// - Parameter scale: How much larger than its phone size the page around the wall is drawn.
    public init(height: CGFloat, width: CGFloat, displayScale: CGFloat, scale: CGFloat = 1) {
        let pixels = max(1, displayScale)
        let pageScale = max(1, scale)
        let spacing = (Self.baseSpacing * pageScale * pixels).rounded() / pixels
        let available = max(0, height)
        var rows = Self.preferredRows
        while rows > 0, Self.tileHeight(rows: rows, in: available, spacing: spacing) < Self.minTileHeight { rows -= 1 }
        self.rows = rows
        self.scale = pageScale
        self.spacing = spacing
        let fitted = min(
            Self.largestTileHeight(width: width, scale: pageScale),
            Self.tileHeight(rows: rows, in: available, spacing: spacing)
        )
        self.tileHeight = rows > 0 ? (fitted * pixels).rounded(.down) / pixels : 0
    }

    /// The tile height `rows` rows would take to fill `height`, the gaps between them taken out.
    private static func tileHeight(rows: Int, in height: CGFloat, spacing: CGFloat) -> CGFloat {
        guard rows > 0 else { return 0 }
        return (height - CGFloat(rows - 1) * spacing) / CGFloat(rows)
    }

    /// The tallest a tile gets in a wall `width` wide, on a page drawn `scale` times its phone
    /// size: `tilesAcross` of them across the wall, or across `widestPhoneWidth` at the page's
    /// scale where the wall is wider than that. Never under `minTileHeight`, so a narrow wall's
    /// tiles stay readable.
    static func largestTileHeight(width: CGFloat, scale: CGFloat = 1) -> CGFloat {
        let across = min(max(0, width), widestPhoneWidth * max(1, scale))
        return max(minTileHeight, across / tilesAcross / aspect)
    }

    /// Each tile's width.
    public var tileWidth: CGFloat { tileHeight * Self.aspect }
    /// From one tile's leading edge to the next one's.
    public var pitch: CGFloat { tileWidth + spacing }
    /// The rows' total height, from the top of the first to the bottom of the last: the wall's own
    /// height where three rows fill it, and less where the tiles reach their largest first.
    public var blockHeight: CGFloat {
        rows > 0 ? CGFloat(rows) * tileHeight + CGFloat(rows - 1) * spacing : 0
    }

    /// The middle row: the one that holds a featured creature still - the middle row of three,
    /// the lower of two - and the one the rest of the wall is laid out around. `nil` with no rows.
    public var featuredRow: Int? { rows > 0 ? rows / 2 : nil }

    /// Whether row `row` drifts left. Counted from the middle row out, so the rows either side of
    /// a still middle row move apart and every second row turns round. A wall with nothing held
    /// still alternates from its top row.
    public func driftsLeftward(row: Int, middleHoldsStill: Bool) -> Bool {
        guard middleHoldsStill, let middle = featuredRow else { return row.isMultiple(of: 2) }
        let distance = abs(row - middle)
        return row < middle ? !distance.isMultiple(of: 2) : distance.isMultiple(of: 2)
    }

    /// How far left of a row's leading edge its strip starts, in `0..<pitch`: Brainrot's brick
    /// pattern, laid around a tile centred in the wall. A row an even number of rows from the
    /// middle has a tile edge where the centred tile's is, and one an odd number has its edges
    /// half a tile along, so the rows' gaps never line up.
    public func stagger(row: Int, width: CGFloat) -> CGFloat {
        guard pitch > 0 else { return 0 }
        let distance = abs(row - (featuredRow ?? 0))
        let edge = (width - tileWidth) / 2 + (distance.isMultiple(of: 2) ? 0 : pitch / 2)
        var phase = edge.truncatingRemainder(dividingBy: pitch)
        if phase < 0 { phase += pitch }
        return phase == 0 ? 0 : pitch - phase
    }

    /// The roster indices row `row` drifts through, in order: an equal share of the roster, so
    /// the rows together show every creature, and never fewer than fill the row's width once
    /// with one to spare, so a row on a wide iPad does not show one creature twice side by side.
    /// `count` is the roster's size.
    public func entries(forRow row: Int, width: CGFloat, count: Int) -> [Int] {
        guard rows > 0, count > 0, pitch > 0 else { return [] }
        let share = Double(count) / Double(rows)
        let start = Int((Double(row) * share).rounded())
        let fill = Int((width / pitch).rounded(.up)) + 1
        let length = min(count, max(Int(share.rounded(.up)), fill))
        return (0..<length).map { CreatureCarouselRoster.wrap(start + $0, count) }
    }

    /// The roster indices the featured row holds, left to right, with `featured` in the middle:
    /// enough either side to reach past both edges of a row `width` wide.
    public func entries(around featured: Int, width: CGFloat, count: Int) -> [Int] {
        guard rows > 0, count > 0, pitch > 0 else { return [] }
        let side = Int(((width / 2) / pitch).rounded(.up))
        return (-side...side).map { CreatureCarouselRoster.wrap(featured + $0, count) }
    }
}

// MARK: - The wall

/// Every creature in the catalog, in rows of tiles: Brainrot's wall of its mascot's poses, as
/// the creatures a reader can raise. The paywall's prices page draws it at the top, from just
/// below the status bar and under the navigation bar, where Brainrot draws its own.
///
/// **Each tile is the creature's tank, still**: the water of a journey from its own biome - the
/// carousel's pairing, so the wall and the carousel agree about where every creature swims -
/// and the creature's hero art, the simple card art the species picker and the Encyclopedia
/// draw at small sizes. No SpriteKit and no particle field: a few dozen tiles move at once, and
/// the drift is what brings the wall to life.
///
/// **The rows drift, alternating directions, and the creature the reader chose holds still.**
/// With a creature featured, its row stands still with it in the middle, ringed the way the
/// carousel marks a chosen tank but with no name on it, while the rows around it drift past - the
/// reader's own companion among everyone still to raise. With nobody featured every row drifts.
/// The rows hold still for a moment first (`holdBeforeDrift`), so the page arrives settled, and
/// never move under Reduce Motion.
///
/// **Decorative to VoiceOver.** The page's headline names the companion, and the creatures are a
/// picture of the collection rather than anything to act on.
public struct CreatureWall: View {

    let featuredSpeciesID: Species.ID?
    let reduceMotion: Bool
    /// How much larger than its phone size the page around the wall is drawn
    /// (`CreatureWallLayout.scale`).
    let scale: CGFloat

    /// How long the rows hold still before they drift.
    static let holdBeforeDrift: Duration = .seconds(1.5)
    /// How fast a row drifts at the page's phone size, in points a second: calm, from a tile every
    /// eight seconds across an iPhone SE's small tiles to one every thirteen across a Pro Max's.
    /// As much faster as the page is larger on an iPad, whose tiles are larger by as much, so a
    /// tile passes there as often as on a Pro Max.
    static let driftSpeed: CGFloat = 12

    @Environment(\.displayScale) private var displayScale

    /// - Parameters:
    ///   - featuredSpeciesID: The creature to hold still in the middle of the wall, or `nil` for a
    ///     wall that drifts all over. One the carousel does not carry is no creature.
    ///   - scale: How much larger than its phone size the page around the wall is drawn: 1 on a
    ///     phone, more on an iPad, where the tiles grow with the page rather than with the screen.
    public init(featuredSpeciesID: Species.ID?, reduceMotion: Bool, scale: CGFloat = 1) {
        self.featuredSpeciesID = featuredSpeciesID
        self.reduceMotion = reduceMotion
        self.scale = scale
    }

    public var body: some View {
        GeometryReader { proxy in
            let layout = CreatureWallLayout(
                height: proxy.size.height,
                width: proxy.size.width,
                displayScale: displayScale,
                scale: scale
            )
            let count = CreatureCarouselRoster.entries.count
            let featured = featuredSpeciesID.flatMap(Self.rosterIndex(of:))
            VStack(spacing: layout.spacing) {
                ForEach(0..<layout.rows, id: \.self) { row in
                    rowView(row, layout: layout, width: proxy.size.width, featured: featured, count: count)
                }
            }
            // The first row at the wall's top, just below the status bar. Whatever height the
            // rows leave - the room their size frees on a taller phone - is water between them
            // and the words.
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .accessibilityHidden(true)
    }

    /// Where the carousel's roster carries `speciesID`, or `nil` for a creature it does not.
    static func rosterIndex(of speciesID: Species.ID) -> Int? {
        CreatureCarouselRoster.entries.firstIndex { $0.species.id == speciesID }
    }

    @ViewBuilder
    private func rowView(
        _ row: Int,
        layout: CreatureWallLayout,
        width: CGFloat,
        featured: Int?,
        count: Int
    ) -> some View {
        if let featured, row == layout.featuredRow {
            CreatureWallStillRow(
                indices: layout.entries(around: featured, width: width, count: count),
                featuredIndex: featured,
                layout: layout,
                width: width
            )
        } else {
            CreatureWallDriftingRow(
                indices: layout.entries(forRow: row, width: width, count: count),
                layout: layout,
                width: width,
                leftward: layout.driftsLeftward(row: row, middleHoldsStill: featured != nil),
                stagger: layout.stagger(row: row, width: width),
                reduceMotion: reduceMotion
            )
            // A new layout is a new row: its loop is a different length, so its drift starts
            // afresh rather than carrying on toward the old one's end.
            .id(layout)
        }
    }
}

// MARK: - Rows

/// The featured row: the chosen creature centred, and its neighbours in the carousel's order
/// either side, holding still.
private struct CreatureWallStillRow: View {

    let indices: [Int]
    let featuredIndex: Int
    let layout: CreatureWallLayout
    let width: CGFloat

    var body: some View {
        HStack(spacing: layout.spacing) {
            ForEach(Array(indices.enumerated()), id: \.offset) { position, index in
                // Only the middle tile is the featured one: its species can come round again at
                // the row's ends on a narrow roster, and those are its neighbours' places.
                CreatureWallTile(
                    entryIndex: index,
                    width: layout.tileWidth,
                    height: layout.tileHeight,
                    scale: layout.scale,
                    isFeatured: index == featuredIndex && position == indices.count / 2
                )
            }
        }
        .fixedSize()
        .frame(width: width, height: layout.tileHeight)
        .clipped()
    }
}

/// A drifting row: its creatures in order, repeated so the loop never shows an edge, moving at
/// `CreatureWall.driftSpeed`, at the page's scale, once the hold is over.
private struct CreatureWallDriftingRow: View {

    let indices: [Int]
    let layout: CreatureWallLayout
    let width: CGFloat
    let leftward: Bool
    /// How far left of the row's leading edge the strip starts, so a row sits half a tile
    /// along from the one beside it.
    let stagger: CGFloat
    let reduceMotion: Bool

    /// Whether the hold is over and the strip is moving. Not `private`: a private stored property
    /// makes the memberwise initializer private too, out of reach of the wall that builds the row.
    @State var drifting = false

    /// One pass of the row's creatures, gaps included: the distance after which the strip looks
    /// exactly as it started.
    private var loop: CGFloat { CGFloat(indices.count) * layout.pitch }

    /// How fast the strip moves: the wall's speed, as much faster as the page is larger.
    private var speed: CGFloat { CreatureWall.driftSpeed * layout.scale }

    /// Passes enough to cover the row wherever the drift has it: the one in view, and the next
    /// one coming in.
    private var copies: Int {
        guard loop > 0 else { return 0 }
        return Int(((width + stagger) / loop).rounded(.up)) + 1
    }

    var body: some View {
        HStack(spacing: layout.spacing) {
            ForEach(0..<(copies * indices.count), id: \.self) { slot in
                CreatureWallTile(
                    entryIndex: indices[slot % indices.count],
                    width: layout.tileWidth,
                    height: layout.tileHeight,
                    scale: layout.scale,
                    isFeatured: false
                )
            }
        }
        .fixedSize()
        // Leftward the strip walks from its start to one loop along; rightward from one loop
        // along back to its start. Either way the frame it ends on is the frame it began with,
        // so the repeat is seamless.
        .offset(x: -stagger + (leftward ? (drifting ? -loop : 0) : (drifting ? 0 : -loop)))
        .animation(
            drifting ? .linear(duration: Double(loop / speed)).repeatForever(autoreverses: false) : nil,
            value: drifting
        )
        .frame(width: width, height: layout.tileHeight, alignment: .leading)
        .clipped()
        .task(id: reduceMotion) {
            guard !reduceMotion else {
                drifting = false
                return
            }
            try? await Task.sleep(for: CreatureWall.holdBeforeDrift)
            guard !Task.isCancelled else { return }
            drifting = true
        }
    }
}

// MARK: - The tile

/// One creature in its tank: its journey's water, still, and its hero art.
///
/// A drifting row moves its strip with an animated offset, which SwiftUI interpolates without
/// asking the tiles for their bodies again, so a tile is built once per row and never per frame.
private struct CreatureWallTile: View {

    let entryIndex: Int
    let width: CGFloat
    let height: CGFloat
    /// How much larger than its phone size the page around the wall is drawn, which the ring
    /// grows with: everything else on the tile is a share of its size already.
    let scale: CGFloat
    /// The reader's own creature, held still in the middle of its row: ringed, with no name on
    /// it, and drawn like every other tile otherwise.
    let isFeatured: Bool

    var body: some View {
        let entry = CreatureCarouselRoster.entries[entryIndex]
        let cornerRadius = height * 0.2
        ZStack {
            TankWaterGradient(palette: entry.palette, hueShiftDegrees: entry.hueShiftDegrees)

            creature(entry.species)
                .padding(.top, height * 0.1)
                .padding(.bottom, height * 0.08)
                .padding(.horizontal, width * 0.1)
        }
        .frame(width: width, height: height)
        .overlay {
            if isFeatured {
                ring(cornerRadius: cornerRadius)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private func creature(_ species: Species) -> some View {
        if let art = species.image(.hero) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.85))
                .padding(height * 0.08)
        }
    }

    /// The carousel's chosen ring: an accent stroke with a thin white line inside it, so one of
    /// the two shows on every water, from snow to the deep.
    private func ring(cornerRadius: CGFloat) -> some View {
        let lineWidth: CGFloat = 3 * scale
        return ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: lineWidth)
            RoundedRectangle(cornerRadius: max(0, cornerRadius - lineWidth), style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: lineWidth / 2)
                .padding(lineWidth)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Wall · a companion held still") {
    CreatureWall(featuredSpeciesID: "jellyfish", reduceMotion: false)
        .frame(height: 260)
}

#Preview("Wall · nobody chosen") {
    CreatureWall(featuredSpeciesID: nil, reduceMotion: false)
        .frame(height: 260)
        .preferredColorScheme(.dark)
}
#endif
