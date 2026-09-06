import Models
import SwiftUI

/// The carousel's closing frame: the lifetime creature roster as a grid of
/// matured sprites over a lifetime count.
///
/// Shared from the Gallery tab's toolbar, and used as the closing frame of the
/// marketing carousel. "Here is everything you've raised" is the collection
/// hook the whole loop is selling, and unlike a single-creature portrait it
/// gets better the longer someone plays.
///
/// Free-tier users share the three creatures they can actually see — the
/// gallery's cap is what the card renders, so the post never shows something
/// the app has locked behind the paywall.
///
/// `internal`: `SharingService` and the card export build it, and
/// `@testable import SharedUI` exposes it to snapshot tests.
struct CreatureRosterCard: View {

    /// Matured creatures in display order — the caller decides (the Gallery
    /// shares newest-first). Overflow is dropped from the END, so the most
    /// important entries should come first.
    let creatures: [RosterCreature]
    /// The TRUE lifetime count for the headline. Differs from
    /// `creatures.count` when the caller passes a subset — a free user shares
    /// the 3 the gallery lets them see, and a 100-creature roster overflows the
    /// densest grid. Defaults to what's drawn.
    let total: Int
    let format: ShareCardFormat

    init(creatures: [RosterCreature], total: Int? = nil, format: ShareCardFormat) {
        self.creatures = creatures
        self.total = total ?? creatures.count
        self.format = format
    }

    /// See the note on the other share cards: `Int.formatted()` reads
    /// `Locale.autoupdatingCurrent`, not the SwiftUI environment.
    @Environment(\.locale) private var locale

    /// One roster cell — a species to draw and the name the user gave it.
    struct RosterCreature: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let name: String
        public let species: Species
        public let variantID: String?

        public init(id: UUID, name: String, species: Species, variantID: String? = nil) {
            self.id = id
            self.name = name
            self.species = species
            self.variantID = variantID
        }
    }

    // MARK: - Adaptive grid

    /// How the grid is laid out for a given column count. The card is a fixed
    /// size, so everything derives arithmetically — no `GeometryReader`, which
    /// would report nothing useful under `ImageRenderer` anyway.
    struct Layout {
        let columns: Int
        let spacing: CGFloat
        let cellWidth: CGFloat
        let spriteHeight: CGFloat
        let cellPadding: CGFloat
        let showsNames: Bool
        let cellHeight: CGFloat
        /// Rows actually drawn — enough for the roster, never more than fits.
        let rows: Int
        /// How many cells this density COULD hold (`columns × maxRows`), which
        /// is the number that decides whether a column count fits the roster.
        /// Distinct from `columns * rows`, which is only what's drawn.
        let capacity: Int
    }

    /// The grid adapts to roster size rather than capping at one density,
    /// because what the card is *about* changes with the count. A handful of
    /// creatures — the individual animals are the content, so they get big
    /// sprites and their names. A hundred — the quantity is the content, names
    /// are unreadable at that size anyway, and a dense wall is the flex.
    ///
    /// So: pick the SMALLEST column count that fits the whole roster, and fall
    /// back to the densest legible grid when none does. Past ~6 columns the
    /// sprites stop being recognizable and the card stops being worth posting,
    /// so that's the floor — an overflowing roster shows its most recent
    /// entries while the headline keeps stating the true lifetime total, which
    /// is the number the post is bragging about regardless.
    var layout: Layout {
        let candidates = [3, 4, 5, 6].map { layout(columns: $0, count: creatures.count) }
        return candidates.first { $0.capacity >= creatures.count } ?? candidates[candidates.count - 1]
    }

    private func layout(columns: Int, count: Int) -> Layout {
        let spacing: CGFloat = columns >= 6 ? 6 : (columns >= 5 ? 8 : 12)
        let contentWidth = format.size.width - cardPadding * 2
        let cellWidth = (contentWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let cellPadding: CGFloat = columns >= 6 ? 4 : (columns >= 5 ? 6 : 10)
        // Names only while the cell is wide enough to read one. "Snowflake
        // Moray" is the stress case and it already scales down to fit.
        let showsNames = columns <= 4
        let chrome = (showsNames ? nameHeight : 0) + cellPadding * 2

        // The width-driven floor. Used only to decide how many rows COULD fit,
        // which is what makes a column count "fit" the roster.
        let minSprite = max(22, cellWidth * 0.58)
        let maxRows = max(1, Int((gridHeightBudget + spacing) / (minSprite + chrome + spacing)))
        let neededRows = max(1, Int((Double(count) / Double(columns)).rounded(.up)))
        let rows = min(maxRows, neededRows)

        // Then grow the sprite into the vertical room those rows actually
        // leave. Sizing on width alone wastes most of the card whenever the
        // roster is short — 11 creatures rendered as a thin band of stamps with
        // half the card empty above and below. Capped against the cell width so
        // a tall cell can't stretch a sprite past its own aspect.
        let perRow = (gridHeightBudget - spacing * CGFloat(rows - 1)) / CGFloat(rows)
        let spriteHeight = max(minSprite, min(cellWidth * 0.95, perRow - chrome))

        return Layout(
            columns: columns,
            spacing: spacing,
            cellWidth: cellWidth,
            spriteHeight: spriteHeight,
            cellPadding: cellPadding,
            showsNames: showsNames,
            cellHeight: spriteHeight + chrome,
            rows: rows,
            capacity: columns * maxRows
        )
    }

    private let cardPadding: CGFloat = 28
    private let nameHeight: CGFloat = 16

    /// Vertical room left for the grid once the header and wordmark have taken
    /// theirs. Measured against the authored layout rather than read at
    /// runtime; the card is a fixed size and the snapshot suite pins the
    /// result, so a drift here shows up as a diff.
    private var gridHeightBudget: CGFloat {
        let content = format.size.height - cardPadding * 2
        let header: CGFloat = 73      // count + caption
        let wordmark: CGFloat = 16
        let stackSpacing: CGFloat = 18 * 4  // header · spacer · grid · spacer · wordmark
        return content - header - wordmark - stackSpacing
    }

    private var visible: [RosterCreature] {
        Array(creatures.prefix(layout.columns * layout.rows))
    }

    /// `visible` chunked into rows.
    private var rows: [[RosterCreature]] {
        let columns = layout.columns
        return stride(from: 0, to: visible.count, by: columns).map {
            Array(visible[$0..<min($0 + columns, visible.count)])
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(verbatim: total.formatted(.number.locale(locale)))
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("Share.Roster.Raised", bundle: .module)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .textCase(.uppercase)
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .foregroundStyle(.white)

            // Spacers both sides of the grid so a part-full roster sits centred
            // rather than hanging off the header with a void beneath it — most
            // visible on the taller story card, where 6 creatures fill 2 of 5
            // available rows.
            Spacer(minLength: 0)

            // Eager VStack-of-HStacks rather than a LazyVGrid: `ImageRenderer`
            // rasterizes offscreen with no scroll viewport, and a lazy
            // container has no reason to materialize its rows there — which
            // renders the grid blank. Every card is at most 15 cells, so the
            // laziness bought nothing anyway.
            let layout = self.layout
            VStack(spacing: layout.spacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: layout.spacing) {
                        ForEach(row) { creature in
                            cell(creature, layout: layout)
                        }
                        // Pad a short final row so its cells keep the same
                        // width as a full row's, instead of stretching. The
                        // filler MUST carry the cell height too: a bare
                        // `Color.clear` has no intrinsic size, so it grows to
                        // fill whatever vertical space is going and drags the
                        // final row far below the others.
                        if row.count < layout.columns {
                            ForEach(0..<(layout.columns - row.count), id: \.self) { _ in
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .frame(height: layout.cellHeight)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .background {
            // Theme-neutral open water: the roster holds creatures from every
            // biome, so the backdrop belongs to none of them — the same reason
            // the Gallery tab's own scene is theme-neutral.
            LinearGradient(
                colors: (1...4).map { Color("Scene.OpenWater.Stop\($0)", bundle: .module) },
                startPoint: .top,
                endPoint: .bottom
            )
        }
        // The Open Water stops follow system luminance — pale in Light, deep
        // navy in Dark — and every label on this card is white. Pin the card to
        // the dark variants so it renders identically whatever appearance the
        // exporting device happens to be in, instead of coming out white-on-pale.
        .environment(\.colorScheme, .dark)
    }

    private func cell(_ creature: RosterCreature, layout: Layout) -> some View {
        VStack(spacing: 4) {
            Group {
                if let stage = creature.species.growthStages.last,
                   let art = creature.species.image(.stage(stage), variant: creature.variantID) {
                    art.resizable().scaledToFit()
                } else {
                    Image(systemName: creature.species.symbolPlaceholder)
                        .font(.system(size: layout.spriteHeight * 0.55, weight: .light))
                        .foregroundStyle(.white)
                        .symbolRenderingMode(.hierarchical)
                }
            }
            .frame(height: layout.spriteHeight)
            // Inset the sprite, not the whole cell: wide species (clownfish,
            // moray, blue tang) otherwise run edge to edge in the tile, and the
            // cell's own padding can't fix that without also squeezing the name
            // — "Snowflake Moray" already needs the full width. Scales with the
            // cell so a dense grid doesn't spend most of its width on padding.
            .padding(.horizontal, layout.cellWidth * 0.12)

            if layout.showsNames {
                Text(verbatim: creature.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: nameHeight)
            }
        }
        .padding(.vertical, layout.cellPadding)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(
                cornerRadius: layout.columns >= 5 ? 10 : 16,
                style: .continuous
            )
            .fill(.white.opacity(0.14))
        }
    }
}
