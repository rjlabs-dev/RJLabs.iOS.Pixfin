import SharedUI
import SwiftUI

// MARK: - Drawn larger on an iPad

/// How much larger than its phone size a paywall page is drawn: 1 on every phone, and on an iPad
/// as large as both its width and its height allow, up to half as large again. The showcase and
/// the prices page are both drawn at it, each against the room it wants at its phone size
/// (`PaywallShowcasePage.pageScale`, `PaywallPlansPage.pageScale`).
///
/// **Every size on a page grows** - the type, the pictures and the gaps between them - rather than
/// the phone's page spreading out, so it is the same page, nearer the reader. A 13-inch iPad drew
/// both pages at a phone's size: the walk page in a column under half the screen's width, and the
/// prices page's words under a wall of tiles sized to the screen.
enum PaywallPageScale {

    /// The width a page grows from: either page's column at its widest, with a little water either
    /// side. Wider than any phone - the widest is 440 pt - so only an iPad draws a page larger.
    static let referenceWidth: CGFloat = 600
    /// The most a page grows: half as large again, which a 13-inch iPad draws.
    static let maxScale: CGFloat = 1.5

    /// The scale for a page `width` wide with `room` under the status bar, which wants
    /// `referenceRoom` there at its phone size, for a reader whose text is `textGrowth` times its
    /// default size.
    ///
    /// **1 on every phone**: a page grows from `referenceWidth`, which no phone is as wide as, so a
    /// phone draws it as it always has. **On an iPad, as large as both its width and its height
    /// allow**, up to `maxScale`.
    ///
    /// **Less for a reader whose text is already larger**, by as much as it is: a page is sized
    /// around the default text, which their setting has grown already. At the larger
    /// accessibility sizes there is nothing left to grow it by.
    static func scale(width: CGFloat, room: CGFloat, referenceRoom: CGFloat, textGrowth: CGFloat) -> CGFloat {
        guard width > 0, room > 0, referenceRoom > 0 else { return 1 }
        let fits = min(width / referenceWidth, room / referenceRoom)
        return min(maxScale, max(1, fits / max(1, textGrowth)))
    }
}

private struct PaywallPageScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// How much larger than its phone size the paywall page around a view is drawn
    /// (`PaywallPageScale`): 1 on every phone, and anywhere outside a page that grows. Every view on
    /// a page multiplies its own sizes by it and draws its type with `paywallFont`, so the page
    /// grows as one.
    var paywallPageScale: CGFloat {
        get { self[PaywallPageScaleKey.self] }
        set { self[PaywallPageScaleKey.self] = newValue }
    }
}

extension View {
    /// `style` at the paywall page's scale (`paywallPageScale`), with `weight` in place of the
    /// style's own where one is given.
    func paywallFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View {
        modifier(PaywallFont(style: style, weight: weight))
    }

    /// A glass button's label at the paywall page's scale: its words, and the room above and
    /// below them. The style sets its label in the headline style and pads it at the phone's size
    /// (`GlassButtonStyle.verticalPadding`), so on a page drawn larger the label sets its own words
    /// and pads itself the rest of the way, and the capsule grows with them. At the phone's size it
    /// adds nothing.
    func paywallButtonLabel() -> some View {
        modifier(PaywallButtonLabel())
    }
}

/// A text style at the paywall page's scale.
///
/// **The style itself wherever the page is at its phone size**, so a phone draws exactly the fonts
/// it always has. Larger, it is the system face at the style's own size times the scale, the
/// style's size read through `ScaledMetric`, so it still grows and shrinks with the reader's text
/// size as the style itself would.
///
/// A size rather than a `scaleEffect`, which would draw the text at its own size and magnify the
/// drawing, and leave it soft.
private struct PaywallFont: ViewModifier {

    let style: Font.TextStyle
    let weight: Font.Weight?
    @Environment(\.paywallPageScale) private var pageScale
    /// The style's size at the reader's text size.
    @ScaledMetric private var size: CGFloat

    init(style: Font.TextStyle, weight: Font.Weight?) {
        self.style = style
        self.weight = weight
        _size = ScaledMetric(wrappedValue: Self.defaultSize(of: style), relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        guard pageScale > 1 else { return .system(style, weight: weight) }
        return .system(size: size * pageScale, weight: weight ?? Self.defaultWeight(of: style))
    }

    /// The style's size at the default text size, as iOS sets it.
    static func defaultSize(of style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// The style's own weight: semibold for the headline, regular for every other style.
    static func defaultWeight(of style: Font.TextStyle) -> Font.Weight {
        style == .headline ? .semibold : .regular
    }
}

/// `paywallButtonLabel`: the headline at the page's scale, and the style's padding grown with it.
private struct PaywallButtonLabel: ViewModifier {

    @Environment(\.paywallPageScale) private var pageScale

    func body(content: Content) -> some View {
        content
            .paywallFont(.headline)
            .padding(.vertical, GlassButtonStyle.verticalPadding * max(0, pageScale - 1))
    }
}
