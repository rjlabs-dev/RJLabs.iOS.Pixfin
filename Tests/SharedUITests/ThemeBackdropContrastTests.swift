#if canImport(UIKit)
import Models
import Testing
import UIKit

@testable import SharedUI

/// Contrast floor for `ThemeBackdrop` — the biome gradient every surface that
/// draws white chrome over a theme paints: the home-screen widget, the
/// Gallery-entry and Creature-detail hero cards, and the share cards' *fallback*
/// water (they draw the journey's own palette now — see
/// `ShareWaterBackdropContrastTests` — and land here only when a journey id
/// fails to resolve).
///
/// The backdrop pins itself to each theme's **dark** stops precisely so this
/// holds. Following the ambient appearance did not: the Light stops are pale by
/// design and measured **1.15:1** (Satoyama Stop1) to **4.86:1** (Deep Sea
/// Stop1) against white, so four of the five themes failed even the 3:1
/// large-text floor at every stop, and only Deep Sea passed anywhere. That is
/// worst on the widget, which draws no text shadow and — on Freshwater, the
/// free tier's only theme — is the widget most new users will place.
///
/// A stop is a gradient *endpoint*, so no pixel is ever more extreme than the
/// worst of the four; checking the endpoints bounds every interpolated pixel
/// between them.
///
/// The floor is asserted per stop rather than as a single palette minimum so a
/// failure names the colorset to open.
@MainActor
struct ThemeBackdropContrastTests {

    /// WCAG 2.1 SC 1.4.3 for text below the large-text threshold. Every label
    /// on these surfaces is small (the widget's captions are `.caption2`), so
    /// the 3:1 large-text allowance is deliberately not taken.
    private static let minimumRatio = 4.5

    /// Measured against **opaque** white, which is what the widget draws after
    /// its secondary lines lost the `.opacity(0.85)` that had been the one
    /// thing keeping them under the floor on Freshwater's palest stop.
    ///
    /// The two hero cards, and the share cards on their theme fallback, still
    /// de-emphasise some labels with a 0.85 / 0.7 white, and those tiers are
    /// **not** covered here: on Freshwater's Stop4 alone they composite to
    /// 4.05:1 and 3.30:1. (On journey water both tiers clear the floor, which
    /// `ShareWaterBackdropContrastTests` does assert.)
    /// Every other theme's worst stop stays clear at both (5.84:1 and 4.55:1),
    /// so the gap is one colorset: `Theme.Freshwater.Stop4`'s dark variant is
    /// the lightest stop in the whole dark catalog at 4.89:1, against 7.33:1
    /// for the next lightest, and darkening just that one would close both
    /// tiers. It is a shipped Dark-mode design value, so it is left alone
    /// rather than changed as a side effect of a contrast fix.
    @Test("white chrome clears 4.5:1 on every theme's dark gradient stops", arguments: SpeciesTheme.allCases)
    func darkStopsClearTheBodyTextFloor(theme: SpeciesTheme) {
        for id in theme.galleryGradientColorIDs {
            guard let color = UIColor(named: id, in: .sharedUI, compatibleWith: nil) else {
                Issue.record("\(id) is not in SharedUI's asset catalog")
                continue
            }
            let stop = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            let ratio = contrastRatio(.white, stop)
            #expect(
                ratio >= Self.minimumRatio,
                """
                \(id) renders white text at \(String(format: "%.2f", ratio)):1 on its dark \
                variant, under the \(Self.minimumRatio):1 floor. Darken the stop rather than \
                lightening the text: every surface drawing this gradient hardcodes white.
                """
            )
        }
    }

    /// The Light stops are what `ThemeBackdrop` exists to avoid resolving, so
    /// this records the gap rather than asserting a floor on them. It fails only
    /// if a Light palette ever gets dark enough to make the pin pointless — at
    /// which point the pin, this test and the type's doc comment should all go.
    @Test("the light stops still need the pin")
    func lightStopsWouldStillFail() {
        let worstPerTheme = SpeciesTheme.allCases.compactMap { theme -> Double? in
            theme.galleryGradientColorIDs
                .compactMap { UIColor(named: $0, in: .sharedUI, compatibleWith: nil) }
                .map { contrastRatio(.white, $0.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))) }
                .min()
        }
        #expect(worstPerTheme.count == SpeciesTheme.allCases.count)
        #expect(
            worstPerTheme.contains { $0 < Self.minimumRatio },
            "Every theme's Light stops now clear \(Self.minimumRatio):1 — ThemeBackdrop's pin is obsolete."
        )
    }

    // MARK: Helpers

    /// WCAG 2.1 relative luminance, on the sRGB components the asset catalog
    /// stores. `UIColor.getRed` returns those directly for a colorset authored
    /// in sRGB, so there is no colour-space conversion to do here.
    private func relativeLuminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    private func contrastRatio(_ a: UIColor, _ b: UIColor) -> Double {
        let (l1, l2) = (relativeLuminance(a), relativeLuminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
#endif
