#if canImport(UIKit)
import AppDependencies
import Models
import Testing
import UIKit

@testable import SharedUI

/// `Species.rowTint` - the colour each row is painted on the "Pick a creature"
/// step, after the grey thumbnail tile was dropped.
///
/// The tint is a **tag colour**: it identifies a row, it does not describe the
/// animal. Sampling the hero art was tried first and does not work - the catalog
/// is warm-toned cartoon creatures, so within a theme the dominant hues collapse
/// (goldfish 28°, guppy 27°, betta 8°, which is the whole free tier on one
/// colour). This suite is what keeps the authored replacement honest.
@MainActor
struct SpeciesRowTintTests {

    /// The wash may not become a fill. The flow is built on water the user can
    /// see moving, and an opaque row is a hole punched in it.
    private static let maximumTintOpacity = 0.7

    /// Rows on one screen share a theme, so this is the separation that decides
    /// whether the step reads as distinct rows. The ring is even by
    /// construction, so the real floor is 360/8 = 45° (Amazon, the largest
    /// roster); the bar sits under that to leave tuning room.
    private static let minimumHueSeparation = 40.0

    private static let catalog = BundledSpeciesRepository().allSpecies()

    @Test("every species has a row tint in the catalog")
    func tintsResolve() {
        #expect(Self.catalog.count == 32)
        for species in Self.catalog {
            #expect(
                UIColor(named: species.rowTintColorID, in: .sharedUI, compatibleWith: nil) != nil,
                "\(species.rowTintColorID) is missing - a named-color lookup that misses renders blank rather than failing"
            )
        }
    }

    /// **Deliberately not a contrast floor on the tint**, which is the assertion
    /// this suite originally carried and which was measuring the wrong thing.
    /// The row's label sits on the tint *composited over the journey water*, and
    /// across every real theme-and-journey pairing the water sets the floor: the
    /// worst case is **2.31:1 with no tint at all** (`moonlit-reef` in Light
    /// mode, whose gradient opens bright while `SceneOverlay` classifies the
    /// journey dark and puts white text on it), and the wash moves it by about a
    /// tenth of a point at any strength from 0.3 to 0.7. Asserting a floor here
    /// would credit this constant for something it does not control - and would
    /// pass while that 2.31:1 went unfixed on
    /// `SceneOverlay.brightInLightJourneyIDs`, which is where it belongs.
    ///
    /// So what is guarded is the thing the constant *does* control: whether the
    /// scene still reads through.
    @Test("the row tint stays a wash")
    func tintStaysAWash() {
        #expect(
            Species.rowTintOpacity > 0,
            "A zero wash leaves every row in identical glass, which is what it exists to fix."
        )
        #expect(
            Species.rowTintOpacity <= Self.maximumTintOpacity,
            """
            The row tint is \(Species.rowTintOpacity), over the \(Self.maximumTintOpacity) \
            ceiling - past it the row stops being water the user can see through and becomes a \
            solid card, which is the one thing this step may not be.
            """
        )
    }

    /// The whole point of the authored ring. A theme's rows are what a user sees
    /// side by side, so this is the assertion that would have failed on sampled
    /// colours.
    @Test("no two rows in a theme share a hue", arguments: SpeciesTheme.allCases)
    func huesAreSeparatedWithinATheme(theme: SpeciesTheme) {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let hues = Self.catalog
            .filter { $0.theme == theme }
            .compactMap { species -> (String, CGFloat)? in
                guard let tint = resolved(species, light) else { return nil }
                return (species.id, hue(of: tint))
            }
        #expect(hues.count > 1)
        for (i, a) in hues.enumerated() {
            for b in hues[(i + 1)...] {
                let separation = hueGap(a.1, b.1)
                #expect(
                    separation >= Self.minimumHueSeparation,
                    """
                    \(a.0) and \(b.0) sit \(String(format: "%.0f", separation))° apart in \(theme), \
                    under the \(Self.minimumHueSeparation)° bar - two rows on one screen would read \
                    as the same colour.
                    """
                )
            }
        }
    }

    /// A tag colour that inverts with the appearance stops being an identity -
    /// and the pin is also what keeps a near-black anglerfish legible, since the
    /// row has to stay light in Dark mode too.
    @Test("row tints are pinned - identical in both appearances")
    func tintsArePinned() {
        for species in Self.catalog {
            guard
                let lightTint = resolved(species, UITraitCollection(userInterfaceStyle: .light)),
                let darkTint = resolved(species, UITraitCollection(userInterfaceStyle: .dark))
            else { continue }
            #expect(
                lightTint == darkTint,
                "\(species.rowTintColorID) differs between appearances - the row tint is a tag colour and must not invert"
            )
        }
    }

    /// They are solved to one luminance at a fixed saturation so the list reads
    /// as a set rather than a ladder. The band is loose because the blues and
    /// violets cannot reach the target at full value.
    @Test("the tints sit in one luminance band")
    func tintsShareALuminanceBand() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let luminances = Self.catalog.compactMap { resolved($0, light).map(relativeLuminance) }
        #expect(luminances.count == Self.catalog.count)
        let spread = (luminances.max() ?? 0) - (luminances.min() ?? 0)
        #expect(
            spread <= 0.25,
            "row tints span \(String(format: "%.2f", spread)) in luminance - the list will read as a ladder rather than a set"
        )
    }

    // MARK: Helpers

    private func resolved(_ species: Species, _ trait: UITraitCollection) -> UIColor? {
        guard let color = UIColor(named: species.rowTintColorID, in: .sharedUI, compatibleWith: nil) else {
            Issue.record("\(species.rowTintColorID) is not in SharedUI's asset catalog")
            return nil
        }
        return color.resolvedColor(with: trait)
    }

    private func hue(of color: UIColor) -> CGFloat {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return h * 360
    }

    private func hueGap(_ a: CGFloat, _ b: CGFloat) -> Double {
        let d = abs(Double(a) - Double(b)).truncatingRemainder(dividingBy: 360)
        return min(d, 360 - d)
    }

    /// WCAG 2.1 relative luminance, on the sRGB components the asset catalog
    /// stores.
    private func relativeLuminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}
#endif
