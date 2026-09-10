#if canImport(UIKit)
import AppDependencies
import Models
import SharedUI
import Testing
import UIKit

@testable import ThemePicker

/// The new-tank flow's 56pt swatch tiles - one per row on the theme step and one
/// per row on the scene step - and the wash behind them.
///
/// Both steps follow one rule: **a row previews the water picking it produces**.
/// The scene step is the literal case (the row *is* a journey); the theme step
/// resolves the theme's default journey, which matters because three of the five
/// themes render a *dedicated* journey palette, so their `Theme.<Biome>.Stop*`
/// gallery identity is a different colour from the one the row produces. The
/// reef is the clearest: its identity palette opens on coral while
/// `tropical-reef-swim` is a vivid turquoise.
///
/// The tile shows the **middle two stops** of the keyframe, and this suite is
/// what pins that window at both ends - each end breaks the glyph on some scene,
/// and neither failure is visible from any one theme's rows.
///
/// **Caveat this suite states rather than models:** the rendered tile also
/// applies the keyframe's hue shift via `.hueRotation`, which SwiftUI performs
/// in a space this test does not reproduce. The shifts run -58° to +40°; the
/// largest belong to `dragon-gate`, which moves toward yellow-green and so
/// *raises* luminance on a tile whose glyph is already dark. The 4.02:1 worst
/// case against a 3:1 floor is the margin sized to absorb that.
@MainActor
struct NewTankFlowSwatchTests {

    /// WCAG 2.1 SC 1.4.11 (non-text contrast). The 4.5:1 body-text floor is
    /// deliberately not taken: the glyph is `accessibilityHidden` and identifies
    /// nothing the row's own name text does not already say.
    private static let minimumGlyphRatio = 3.0

    private static let catalog = BundledJourneyRepository().allJourneys()

    // MARK: The tiles

    @Test("every journey's swatch stops resolve")
    func swatchStopsResolve() {
        #expect(!Self.catalog.isEmpty)
        for journey in Self.catalog {
            let ids = shownStopIDs(of: journey)
            #expect(
                ids.count == NewTankFlowScene.swatchStopRange.count,
                "\(journey.id) draws \(ids.count) swatch stops - its keyframe is short of stops"
            )
            for id in ids {
                #expect(
                    UIColor(named: id, in: .sharedUI, compatibleWith: nil) != nil,
                    "\(id) is not in SharedUI's asset catalog - a missed named-color lookup renders blank rather than failing"
                )
            }
        }
    }

    /// A stop is a gradient *endpoint*, so no pixel of the tile is more extreme
    /// than the worst of the two; checking the endpoints bounds every
    /// interpolated pixel between them.
    ///
    /// Every journey, not just the five defaults: the scene step lists them all,
    /// and the two that the stop window exists to rescue (`moonlit-reef`,
    /// `firefly-dusk`) are reachable only from there.
    @Test("the glyph clears the non-text floor on every journey's tile")
    func glyphClearsTheNonTextFloor() {
        for journey in Self.catalog {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let glyph = glyphColor(journeyID: journey.id, style: style)
                for id in shownStopIDs(of: journey) {
                    guard let stop = resolved(id, style) else { continue }
                    let ratio = contrastRatio(glyph, stop)
                    #expect(
                        ratio >= Self.minimumGlyphRatio,
                        """
                        \(journey.id) renders its tile glyph at \
                        \(String(format: "%.2f", ratio)):1 on \(id) in \
                        \(style == .light ? "light" : "dark") mode, under the \
                        \(Self.minimumGlyphRatio):1 non-text floor. The tile shows real water, \
                        so the fix is the glyph decision or the stop window - not a recolour of \
                        the journey, which a tank in flight also renders.
                        """
                    )
                }
            }
        }
    }

    /// Records why the window is the middle two rather than the top three or the
    /// bottom three. Both ends are load-bearing and each fails on scenes the
    /// other end is fine with, so this asserts them separately - a single
    /// combined check would pass on one failure and hide the other.
    ///
    /// Counter-assertions: they fail only if the palettes ever move enough that
    /// the window could widen, at which point it and this test should both go.
    @Test("both dropped stops are load-bearing", arguments: [0, 3])
    func droppedStopsWouldFail(index: Int) {
        let offenders = Self.catalog.filter { journey in
            let ids = journey.keyframe(atProgress: NewTankFlowScene.progress).gradientColorIDs
            guard ids.indices.contains(index) else { return false }
            guard let stop = resolved(ids[index], .light) else { return false }
            return contrastRatio(glyphColor(journeyID: journey.id, style: .light), stop) < Self.minimumGlyphRatio
        }
        #expect(
            !offenders.isEmpty,
            """
            Stop\(index + 1) now clears \(Self.minimumGlyphRatio):1 on every journey, so the \
            swatch window could include it and swatchStopRange is narrower than it needs to be.
            """
        )
    }

    /// The point of the whole change, pinned on the theme step: a row previews
    /// the water it will produce. Repointing the tile at `galleryGradientColorIDs`
    /// would compile, look plausible, and quietly show the reef as coral again.
    @Test("the themes with a dedicated journey palette do not draw their gallery identity")
    func dedicatedJourneyPalettesWin() {
        for theme in [SpeciesTheme.tropicalReef, .deepSea, .satoyama] {
            let shown = shownStopIDs(of: NewTankFlowScene.journey(forTheme: theme))
            let identity = theme.galleryGradientColorIDs
            #expect(
                !shown.allSatisfy(identity.contains),
                """
                \(theme)'s swatch is drawing the gallery identity palette. Its default journey \
                ships a dedicated one, so the tile is showing a colour the row does not produce.
                """
            )
        }
    }

    // MARK: The card's wash

    /// The ceiling on `SpeciesTheme.underTextTintOpacity`. Past this the tint
    /// rather than the scene decides the card's brightness, at which point the
    /// label on it can no longer be scene-adaptive - a different change from
    /// turning the number up.
    private static let washCeiling = 0.40

    /// The card carries its label on the tint while the tile does not, which is
    /// why one is a wash and the other is the water at full strength. Full
    /// strength is off the table in **both** directions at once: on the theme
    /// step the card's text follows the *selected* scene, so it re-colours on all
    /// five cards together while each card keeps its own tint.
    @Test("a full-strength wash under text fails whichever colour the scene picks")
    func fullStrengthWashFailsBothTextColours() {
        var worstAgainstWhite = Double.infinity
        var worstAgainstBlack = Double.infinity

        for journey in Self.catalog {
            for id in shownStopIDs(of: journey) {
                guard let stop = resolved(id, .light) else { continue }
                worstAgainstWhite = min(worstAgainstWhite, contrastRatio(.white, stop))
                worstAgainstBlack = min(worstAgainstBlack, contrastRatio(.black, stop))
            }
        }

        #expect(
            worstAgainstWhite < 4.5,
            "Every swatch stop now clears 4.5:1 against white (worst \(String(format: "%.2f", worstAgainstWhite)):1) - the wash could be a fill."
        )
        #expect(
            worstAgainstBlack < 4.5,
            "Every swatch stop now clears 4.5:1 against black (worst \(String(format: "%.2f", worstAgainstBlack)):1) - the wash could be a fill."
        )
    }

    /// The guard that matters in practice: the failure mode is somebody raising
    /// the wash because the tint looks too subtle on device.
    ///
    /// A floor is deliberately **not** asserted instead. The wash sits under
    /// clear Liquid Glass over moving water, and `.glassEffect(.clear)` does its
    /// own blur and lightening that is not a documented formula, so unlike the
    /// tile's the composited card colour cannot be computed - only the
    /// perturbation the wash adds to it.
    @Test("the card's wash stays a wash")
    func washStaysAWash() {
        #expect(
            SpeciesTheme.underTextTintOpacity > 0,
            "A zero wash leaves every card in identical glass, which is what it exists to fix."
        )
        #expect(
            SpeciesTheme.underTextTintOpacity <= Self.washCeiling,
            """
            The wash is \(SpeciesTheme.underTextTintOpacity), over the \(Self.washCeiling) \
            ceiling. Past it a card's brightness is set by the tint rather than by the scene, \
            so the label has to stop being scene-adaptive to follow it.
            """
        )
    }

    // MARK: Helpers

    /// The asset ids a tile actually draws, straight off the same resolution
    /// path the views use - so a change to the keyframe progress or the stop
    /// window moves this suite with it.
    private func shownStopIDs(of journey: Journey) -> [String] {
        let keyframe = journey.keyframe(atProgress: NewTankFlowScene.progress)
        let ids = keyframe.gradientColorIDs
        guard ids.count > NewTankFlowScene.swatchStopRange.lowerBound else { return [] }
        let upper = min(ids.count, NewTankFlowScene.swatchStopRange.upperBound)
        return Array(ids[NewTankFlowScene.swatchStopRange.lowerBound..<upper])
    }

    /// Mirrors `ThemeCell.glyphColor(journeyID:)` and `JourneyCell.glyphColor`:
    /// `.primary` over a scene that is bright in Light mode while in Light mode,
    /// white otherwise. `.primary` resolves to `UIColor.label` for the trait.
    private func glyphColor(journeyID: String, style: UIUserInterfaceStyle) -> UIColor {
        let useDark = style == .light && SceneOverlay.isBrightInLightMode(journeyID: journeyID)
        return useDark
            ? UIColor.label.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            : .white
    }

    private func resolved(_ id: String, _ style: UIUserInterfaceStyle) -> UIColor? {
        guard let color = UIColor(named: id, in: .sharedUI, compatibleWith: nil) else {
            Issue.record("\(id) is not in SharedUI's asset catalog")
            return nil
        }
        return color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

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
