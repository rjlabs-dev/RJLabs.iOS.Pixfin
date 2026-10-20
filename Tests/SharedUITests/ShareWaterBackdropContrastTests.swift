#if canImport(UIKit)
import AppDependencies
import Models
import SwiftUI
import Testing
import UIKit

@testable import SharedUI

/// Contrast floor for the share cards' journey water.
///
/// The cards **follow the app's appearance** rather than pinning the dark stops
/// (`ThemeBackdrop` still pins, and still backs the no-scene fallback). Pinning
/// was what made a Light-mode `maple-fall` tank — pale gold water — share as a
/// dark brown card. What replaced it is an adaptive *ink* (`ShareCardInk`,
/// measured off the palette) paired with a wash in that ink's own direction
/// behind the bands that carry text. Neither alone reaches the floor; together
/// they clear it at **4.75:1** worst across all seventeen journeys in both
/// appearances, and a bright scene only ever takes a *white* wash, so it is
/// never pushed back toward the dark card this replaced.
///
/// That makes the floor a two-appearance question, and this suite asks it in
/// both. A stop is a gradient *endpoint*, so no pixel between two of them is
/// more extreme than the worse one — checking endpoints bounds the gradient.
///
/// **The card's type is not spread evenly down that gradient**, which is what
/// makes the floor achievable at all: the header sits over the top stops, the
/// TODAY row no lower than the third, and the bar rows carry their own frosted
/// panel. The one element over the fourth stop is the wordmark, exempted below.
@MainActor
struct ShareWaterBackdropContrastTests {

    /// WCAG 2.1 SC 1.4.3 for text below the large-text threshold, matching the
    /// theme test.
    private static let minimumRatio = 4.5

    /// Every gradient a shipped journey can hand the backdrop, paired with the
    /// journeys that draw it — deduplicated, because six journeys reuse their
    /// theme's stops while every Satoyama journey brings its own.
    private static var palettesByJourney: [(journeyID: String, stopIDs: [String])] {
        BundledJourneyRepository().allJourneys().map { journey in
            // Every keyframe of a v1 journey names the same palette; taking the
            // union rather than the first keeps that from being an assumption.
            let ids = journey.keyframes.flatMap(\.gradientColorIDs)
            return (journey.id, Array(Set(ids)).sorted())
        }
    }

    // MARK: The card's own ink, per appearance

    /// The header band and the TODAY row are the card's bare text — no panel
    /// under them — and they sit over the gradient's first three stops. This is
    /// the assertion that the adaptive ink actually works: the same three stops
    /// fail badly under a fixed white in Light appearance, which is why the ink
    /// adapts rather than the water being forced dark.
    @Test("bare card text clears 4.5:1 on the top three stops, in both appearances")
    func bareTextClearsTheFloor() {
        let palettes = Self.palettesByJourney
        #expect(palettes.count == 18, "expected every shipped journey, got \(palettes.count)")

        for (journeyID, stopIDs) in palettes {
            for scheme in [ColorScheme.light, .dark] {
                let ink = Self.ink(journeyID, scheme)
                // Stop4 carries only the wordmark — see the exemption below.
                for id in stopIDs where !id.hasSuffix("Stop4") {
                    guard let stop = Self.resolved(id, scheme) else {
                        Issue.record("\(id) is named by \(journeyID) but is not in SharedUI's catalog")
                        continue
                    }
                    let ratio = contrastRatio(resolve(ink.tier()), scrimmed(stop, ink))
                    #expect(
                        ratio >= Self.minimumRatio,
                        """
                        \(journeyID) in \(scheme == .light ? "light" : "dark") draws its bare card \
                        text at \(String(format: "%.2f", ratio)):1 on \(id), under the \
                        \(Self.minimumRatio):1 floor. Either the stop moved, or the palette's \
                        mid-tones now defeat both inks and `scrimStrength` has to rise.
                        """
                    )
                }
            }
        }
    }

    /// The bar rows sit on `panelFill`, whose whole job is to lift the water far
    /// enough from the ink to stay readable at the bottom of the gradient. This
    /// checks it against the two lowest stops, which is where those rows land.
    @Test("the bar rows clear 4.5:1 on their frosted panel, in both appearances")
    func panelledTextClearsTheFloor() {
        for (journeyID, stopIDs) in Self.palettesByJourney {
            for scheme in [ColorScheme.light, .dark] {
                let ink = Self.ink(journeyID, scheme)
                for id in stopIDs where id.hasSuffix("Stop3") || id.hasSuffix("Stop4") {
                    guard let stop = Self.resolved(id, scheme) else { continue }
                    let panel = composite(resolve(ink.panelFill(0.16)), over: scrimmed(stop, ink))
                    let ratio = contrastRatio(resolve(ink.tier()), panel)
                    #expect(
                        ratio >= Self.minimumRatio,
                        """
                        \(journeyID) in \(scheme == .light ? "light" : "dark") draws its bar row at \
                        \(String(format: "%.2f", ratio)):1 over \(id). Raise `panelFill`'s bright-ink \
                        multiplier rather than lightening the ink.
                        """
                    )
                }
            }
        }
    }

    /// The wordmark is the one element the floor is **not** held on, and the
    /// exemption is deliberate rather than a gap.
    ///
    /// It sits at the very bottom of the card, over the gradient's darkest stop,
    /// which is the one place the ink runs out of room even with the wash:
    /// `moonlit-reef` in Light measures **3.27:1**, the worst of the seventeen.
    /// WCAG 1.4.3 exempts logotypes, which is what a wordmark is, and it is
    /// already drawn at full strength on bright water rather than the 0.7 it
    /// takes on dark.
    ///
    /// This test records the exemption rather than asserting a floor — it fails
    /// only if the situation ever improves enough that the carve-out and the
    /// `wordmark` special case can both be deleted.
    @Test("the wordmark still needs its logotype exemption")
    func wordmarkStillNeedsTheExemption() {
        let shortfalls = Self.palettesByJourney.flatMap { journeyID, stopIDs -> [Double] in
            let ink = Self.ink(journeyID, .light)
            return stopIDs.filter { $0.hasSuffix("Stop4") }.compactMap { id in
                Self.resolved(id, .light).map {
                    contrastRatio(resolve(ink.wordmark), scrimmed($0, ink))
                }
            }
        }
        #expect(!shortfalls.isEmpty)
        #expect(
            shortfalls.contains { $0 < Self.minimumRatio },
            """
            Every journey's bottom stop now clears \(Self.minimumRatio):1 for the wordmark — \
            `ShareCardInk.wordmark`'s special case and this exemption can both go.
            """
        )
    }

    // MARK: Helpers

    private static func scene(journeyID: String) -> JourneyScene {
        JourneyScene(journey: BundledJourneyRepository().journey(id: journeyID)!, progress: 1)
    }

    /// The theme is only consulted when a keyframe names no stops of its own, so
    /// any value serves for a shipped journey. Freshwater is the arbitrary pick.
    private static func ink(_ journeyID: String, _ scheme: ColorScheme) -> ShareCardInk {
        ShareCardInk.resolve(
            scene: scene(journeyID: journeyID),
            theme: .freshwater,
            colorScheme: scheme
        )
    }

    /// The wash the backdrop lays behind the text bands, in the ink's own
    /// direction. Applied here because it is applied there — measuring the bare
    /// gradient would hold the card to a floor it was never asked to meet, and
    /// no ink clears 4.5:1 on the raw mid-tones of `moonlit-reef` or
    /// `firefly-dusk` in Light.
    private func scrimmed(_ stop: UIColor, _ ink: ShareCardInk) -> UIColor {
        composite(
            UIColor(ink.scrim).withAlphaComponent(CGFloat(ShareCardInk.scrimStrength)),
            over: stop
        )
    }

    private static func resolved(_ id: String, _ scheme: ColorScheme) -> UIColor? {
        UIColor(named: id, in: .sharedUI, compatibleWith: nil)?
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
    }

    /// `ShareCardInk` hands back a SwiftUI `Color`; the measurement needs
    /// components. Both inks are plain black or white at an opacity, so the
    /// round trip is lossless.
    private func resolve(_ color: Color) -> UIColor {
        UIColor(color)
    }

    /// Source-over composite, which is what a translucent fill resolves to
    /// against an opaque background.
    private func composite(_ top: UIColor, over bottom: UIColor) -> UIColor {
        var (tr, tg, tb, ta): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (br, bg, bb, ba): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        top.getRed(&tr, green: &tg, blue: &tb, alpha: &ta)
        bottom.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(
            red: tr * ta + br * (1 - ta),
            green: tg * ta + bg * (1 - ta),
            blue: tb * ta + bb * (1 - ta),
            alpha: 1
        )
    }

    /// WCAG 2.1 relative luminance on the sRGB components the catalog stores.
    /// The foreground may be translucent, so it is composited first.
    private func relativeLuminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    private func contrastRatio(_ foreground: UIColor, _ background: UIColor) -> Double {
        let fg = composite(foreground, over: background)
        let (l1, l2) = (relativeLuminance(fg), relativeLuminance(background))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
#endif
