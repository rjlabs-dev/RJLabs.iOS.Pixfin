import SwiftUI

/// A page that shows one creature's tank above its copy: the tank, then the headline and the
/// line under it, as one block centred in the page. The paywall's trial offer is laid out this
/// way, and so is the tour's commit page before the paywall, whose tank is the one the trial
/// offer opens on - so the two cannot come out at different sizes.
///
/// **The tank takes the room the copy leaves it, up to `maxTankSide`**, which both pages set to
/// the carousel's own tank (`CreatureCarouselGeometry.side`), so a reader who tapped a tank on
/// the carousel meets it at the size they tapped it. A larger text size or a name at the
/// 32-character cap shrinks it rather than pushing the copy off the page; below
/// `Metrics.minTankSide` it gives its room up, and where the copy alone outgrows the page the
/// page grows to hold it, and scrolls.
///
/// **A layout of its own because of the order the room is worked out in**, the tour's naming
/// page's reason: the tank's size depends on how tall the copy turns out at this width and text
/// size, and the page is a scroll view, whose content is offered no height to share out. So it
/// is handed the viewport's height, measures the copy, and gives the tank the rest.
///
/// It lived in the paywall while the trial offer was the only page drawing it. Its own place is
/// what lets the tour draw the same tank at the same size without linking the paywall.
///
/// Two subviews, the tank and the copy.
public struct CreatureCarouselTankLayout: Layout {

    /// The height of the page above its pinned bar.
    let pageHeight: CGFloat
    /// The largest the tank may be: the carousel's tank. Zero draws none.
    let maxTankSide: CGFloat
    let displayScale: CGFloat

    public init(pageHeight: CGFloat, maxTankSide: CGFloat, displayScale: CGFloat) {
        self.pageHeight = pageHeight
        self.maxTankSide = maxTankSide
        self.displayScale = displayScale
    }

    public enum Metrics {
        /// Between the tank and the copy, and the least room above the block and below it.
        public static let spacing: CGFloat = 24
        /// The tank's and the headline's clearance from the page's edges: the button's margin.
        public static let horizontalMargin: CGFloat = 24
        /// The line under the headline keeps further in, as the carousel's hint does.
        public static let lineMargin: CGFloat = 32
        /// The smallest tank worth drawing, the size the tour's meet page gives its creature
        /// up at: smaller, it reads as an icon rather than as the reader's companion.
        public static let minTankSide: CGFloat = 120
    }

    /// Where each child goes, and how tall the page is.
    public struct Plan: Equatable, Sendable {
        public var tankSide: CGFloat
        public var copyHeight: CGFloat
        /// Where the block starts, from the top of the page.
        public var blockTop: CGFloat
        /// The page's height: the page's own, or more where the copy needs more, and then it
        /// scrolls.
        public var height: CGFloat
    }

    /// The tank's side: the room the copy leaves it, no larger than `maxSide` or the page's
    /// width inside its margins, and zero where that is less than `Metrics.minTankSide`.
    ///
    /// **A whole number of device pixels**, the carousel's own rule
    /// (`CreatureCarouselGeometry.side`). The tank's water is a particle field, and a particle
    /// layer that moves - with the push between pages, on the paywall and the tour alike - has to
    /// keep a whole-pixel size, or its edges round differently frame to frame and the field is
    /// re-simulated each time.
    public static func tankSide(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        let room = pageHeight - copyHeight - 3 * Metrics.spacing
        let side = min(room, maxSide, width - 2 * Metrics.horizontalMargin)
        guard side >= Metrics.minTankSide else { return 0 }
        let scale = max(1, displayScale)
        return (side * scale).rounded(.down) / scale
    }

    /// The whole page, from the measured height of its copy.
    public static func plan(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> Plan {
        let side = tankSide(
            pageHeight: pageHeight,
            copyHeight: copyHeight,
            width: width,
            maxSide: maxSide,
            displayScale: displayScale
        )
        let block = side + (side > 0 ? Metrics.spacing : 0) + copyHeight
        let height = max(pageHeight, block + 2 * Metrics.spacing)
        return Plan(
            tankSide: side,
            copyHeight: copyHeight,
            blockTop: (height - block) / 2,
            height: height
        )
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width ?? subviews[1].sizeThatFits(.unspecified).width
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let page = plan(width: bounds.width, subviews: subviews)
        let (tank, copy) = (subviews[0], subviews[1])

        var y = bounds.minY + page.blockTop
        tank.place(
            at: CGPoint(x: bounds.midX, y: y),
            anchor: .top,
            proposal: ProposedViewSize(width: page.tankSide, height: page.tankSide)
        )
        if page.tankSide > 0 {
            y += page.tankSide + Metrics.spacing
        }

        copy.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.copyHeight)
        )
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        Self.plan(
            pageHeight: pageHeight,
            copyHeight: subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height,
            width: width,
            maxSide: maxTankSide,
            displayScale: displayScale
        )
    }
}
