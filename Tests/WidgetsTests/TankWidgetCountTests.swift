#if os(iOS)
import Foundation
import Models
import SwiftUI
import Testing

@testable import Widgets

/// The count beside the tank's bar, on the families with room for words, keeps to one line in
/// every language. Offered its share of the row, it wrapped inside a number wherever it ran
/// longer than English's: German's compact notation keeps thousands whole, so the largest
/// iPhone's medium tile drew "53.600/60.0" with "00" under it, and Spanish and Portuguese broke
/// "54 mil/60 mil" in two. The count is set at its own width now, and the bar beside it gives way.
///
/// The count is written out rather than formatted: the widget formats it in the device's own
/// language, which a test run doesn't choose.
@MainActor
struct TankWidgetCountTests {

    /// The column the medium tile gives its words on the largest iPhone, whose tile is 374 pt wide
    /// (the size the App Store deck draws it at): inside WidgetKit's margins, beside the creature.
    private static let mediumColumn: CGFloat = (374 - 2 * TankWidgetShowcase.systemContentMargin - 14) / 2

    /// German's count on that tile, from a tank 53,600 steps into its 60,000.
    private static let germanCount = "53.600/60.000"

    @Test("a count wider than its share of the row stays on one line, the bar giving way")
    func longCountStaysOnOneLine() throws {
        let style = TankWidgetView.BarStyle.compact
        // The case that wrapped: a count wider than half the room the icon leaves, which is what
        // the count and the bar were each offered.
        let share = (Self.mediumColumn - style.iconWidth - 2 * style.spacing) / 2
        #expect(Self.width(of: Self.germanCount, style: style) > share)

        let shortRow = try #require(Self.rowHeight(count: "1/2", style: style))
        let longRow = try #require(Self.rowHeight(count: Self.germanCount, style: style))
        #expect(longRow == shortRow)
    }

    /// The row's height across the medium column: one line's while the count keeps to one.
    private static func rowHeight(count: String, style: TankWidgetView.BarStyle) -> CGFloat? {
        let widget = TankWidgetView(entry: TankWidgetEntry(date: Date(timeIntervalSince1970: 0), snapshot: .empty))
        let renderer = ImageRenderer(
            content: widget
                .labelledBar(icon: "figure.walk", value: 0.9, trailing: count, tint: .green, style: style)
                .frame(width: mediumColumn)
        )
        renderer.scale = 1
        return renderer.uiImage?.size.height
    }

    /// The count's width on one line, in the row's type.
    private static func width(of count: String, style: TankWidgetView.BarStyle) -> CGFloat {
        let renderer = ImageRenderer(content: Text(verbatim: count).font(style.font.monospacedDigit()).fixedSize())
        renderer.scale = 1
        return renderer.uiImage?.size.width ?? 0
    }
}
#endif
