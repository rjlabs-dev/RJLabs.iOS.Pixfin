import Models
import SwiftUI
import UIKit

/// A creature's growth-stage sprite as a hero card's centrepiece - the large
/// portrait that the gallery entry, the species roster header and the live
/// tank's creature detail each draw over a `ThemeBackdrop`.
///
/// It exists to hold one rule those three cards each broke independently:
/// **a sprite is never drawn wider than it has pixels for.**
///
/// All three are a fixed-height band spanning the full column, so the box handed
/// to the sprite widens with the canvas while its height stays put - 1272 x 176
/// pt in the gallery entry on a 13-inch iPad in landscape. 176 pt is 352 device
/// pixels at 2x, and the early growth stages are long thin slivers with nothing
/// like that many: the viperfish hatchling is 1406 x 136 px. Seventeen of the
/// 153 shipped stage sprites were being drawn past 1:1 in that band. Three of
/// them are width-bound, the box being wider than even their 7:1 aspect can
/// fill; the other fourteen are height-bound and stretched anyway, because
/// fitting a 255 px-tall blue tang hatchling to a 352 px band invents pixels on
/// its own. Either way the worst case is a 1.81x enlargement, which reads soft
/// and gummy against the crisp chrome around it. One of the seventeen is a
/// species' *terminal* sprite - the electric eel's `adult` - so that card opened
/// blurred with nothing the reader could have done differently.
///
/// **No source resolution fixes this**, which is why it is solved in layout
/// rather than in the catalog: the viperfish hatchling would have to ship at
/// 2544 x 246 to fill that band honestly, and the band grows again on the next
/// larger canvas.
///
/// So the width is capped at the sprite's own natural size, its pixels laid down
/// one to one on the display. Capping the *width* settles both shapes, because
/// `scaledToFit` brings the height down in proportion, and a sliver ends up
/// centred at 1:1 with the backdrop showing either side instead of spanning the
/// card. It is a shrink-or-nothing change: the cap only ever narrows the
/// proposal, and `scaledToFit`'s height is non-decreasing in the width it is
/// offered, so a layout that fit its band before still fits it. The cap binds
/// only where the box is wider than the art has pixels for, which is why every
/// phone layout and every sprite that was already inside its resolution renders
/// exactly as it did.
///
/// This is the same rule `CreatureSpriteTransfer` sizes its watch and widget
/// caches by, applied from the other end: there it decides how many pixels to
/// send, here it decides how many points to spend them over.
public struct CreatureHeroArt: View {

    /// The geometry of a hero card, named once and read by both the view that
    /// draws it and the tests that model it.
    ///
    /// The cap has no rendered baseline that binds it, so a unit test modelling
    /// this geometry is its only guard - and a guard that hand-copies the
    /// numbers it protects goes quietly green when a designer moves them. These
    /// are the numbers, in one place, so it cannot.
    public struct Metrics: Hashable, Sendable {

        /// The band's fixed height.
        public let bandHeight: CGFloat
        /// Padding between the sprite and the card's edges.
        public let inset: CGFloat
        /// Point size for the SF Symbol fallback. It is not capped - a symbol is
        /// drawn from a vector and has no resolution to outrun.
        public let placeholderSize: CGFloat

        public init(bandHeight: CGFloat, inset: CGFloat, placeholderSize: CGFloat) {
            self.bandHeight = bandHeight
            self.inset = inset
            self.placeholderSize = placeholderSize
        }

        /// The gallery entry's card and the creature detail's, deliberately the
        /// same shape: they are the same portrait of the same creature, archived
        /// in one and still growing in the other.
        public static let heroCard = Metrics(bandHeight: 240, inset: 32, placeholderSize: 96)

        /// The species roster's header. Shorter, because it states which species
        /// a list is about rather than being the subject of the screen.
        public static let rosterHeader = Metrics(bandHeight: 200, inset: 28, placeholderSize: 88)
    }

    private let species: Species
    private let stage: GrowthStage?
    private let variantID: String?
    private let metrics: Metrics

    @Environment(\.displayScale) private var displayScale

    /// - Parameters:
    ///   - species: The creature to draw.
    ///   - stage: Which growth stage's sprite. Optional because a malformed
    ///     catalog can leave a species with no stages at all, which takes the
    ///     placeholder rather than being a precondition failure.
    ///   - variantID: A purchased colour morph, or `nil` for canonical art.
    ///     Passed only by surfaces that draw one particular creature - the
    ///     gallery entry does, the species-roster header does not, because that
    ///     header stands for the species rather than for any one raising of it.
    ///   - metrics: Which card's geometry to draw into.
    public init(
        species: Species,
        stage: GrowthStage?,
        variantID: String? = nil,
        metrics: Metrics
    ) {
        self.species = species
        self.stage = stage
        self.variantID = variantID
        self.metrics = metrics
    }

    public var body: some View {
        if let stage, let art = species.uiImage(.stage(stage), variant: variantID) {
            Image(uiImage: art)
                .resizable()
                .scaledToFit()
                // Both ends of this position are load-bearing. **After**
                // `scaledToFit`, because proposals travel outside-in and the
                // outermost modifier is the last one written: the frame takes
                // the card's offer first and hands the aspect-fit view a
                // narrower one, which it cannot then ignore. And **before**
                // `padding`, because the cap describes the image - measuring it
                // against the padded box instead would shrink every sprite by a
                // further `inset * 2`.
                //
                // `maxWidth` rather than `width`, so this is a ceiling: a sprite
                // already inside its own resolution keeps the width it had
                // instead of being forced out to the cap.
                //
                // Coalesced to `.infinity` rather than passed through as nil: a
                // frame with every size characteristic absent is documented to
                // trap, and `.infinity` is the greedy frame this layout already
                // had. The degenerate case is unreachable while every shipped
                // rendition has a positive pixel width, which is the point - it
                // should stay a no-op, not a crash.
                .frame(maxWidth: CreatureArtSizing.naturalWidth(of: art, displayScale: displayScale) ?? .infinity)
                .padding(metrics.inset)
        } else {
            // Either the species carries no stages, or this product does not
            // ship the art catalog and the sprite resolved to nil.
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: metrics.placeholderSize, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }
}
