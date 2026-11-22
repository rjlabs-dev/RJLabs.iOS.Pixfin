import CoreGraphics

/// How big the diver is drawn on a wide page, the one rule every screen that draws it follows.
///
/// Each screen sizes the diver's canvas for a phone in its own way (a share of the room it has,
/// held to a cap that suits that screen). On an iPad those caps left the diver a speck in a lot
/// of empty water, so on a page `wideMinWidth` wide or more the canvas grows to at least
/// `widePageShare` of the page's width, up to `maxWidth`. A phone, however large, keeps the
/// screen's own size. The line beside the diver keeps the width it would have had beside the
/// phone-sized diver; each screen adds the growth to its block rather than taking it from the line.
///
/// The tank, where the diver lives, draws it bigger than the tour does, as on a phone: it passes
/// `tankPageShare` and `tankMaxWidth`.
public enum DiverSizing {

    /// The narrowest page counted as wide: past every phone, short of every iPad.
    public static let wideMinWidth: CGFloat = 600
    /// The diver's share of a wide page's width, which wins once it is the larger.
    public static let widePageShare: CGFloat = 0.4
    /// The largest the diver's canvas is drawn in the tour.
    public static let maxWidth: CGFloat = 420
    /// The tank's share of a wide page: its buddy stands bigger than the tour's.
    public static let tankPageShare: CGFloat = 0.55
    /// The largest the diver's canvas is drawn on the tank.
    public static let tankMaxWidth: CGFloat = 540

    /// The diver's canvas for a page: `phoneWidth`, the screen's own size for it, on a phone, and
    /// on a wide page the larger of that and `share` of the page, held to `maxWidth`.
    public static func canvasWidth(
        phoneWidth: CGFloat,
        pageWidth: CGFloat,
        share: CGFloat = DiverSizing.widePageShare,
        maxWidth: CGFloat = DiverSizing.maxWidth
    ) -> CGFloat {
        guard pageWidth >= wideMinWidth else { return phoneWidth }
        return max(phoneWidth, min(pageWidth * share, maxWidth))
    }

    /// How much wider the diver is drawn than the screen's own size for it: what a screen adds to
    /// its block so the line beside the diver keeps its width.
    public static func growth(
        phoneWidth: CGFloat,
        pageWidth: CGFloat,
        share: CGFloat = DiverSizing.widePageShare,
        maxWidth: CGFloat = DiverSizing.maxWidth
    ) -> CGFloat {
        canvasWidth(phoneWidth: phoneWidth, pageWidth: pageWidth, share: share, maxWidth: maxWidth) - phoneWidth
    }
}
