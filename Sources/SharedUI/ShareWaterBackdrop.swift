import Models
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The water a share card is drawn on: the tank's own journey scene, rendered
/// through the only pieces that survive an offscreen capture.
///
/// The cards used to paint `ThemeBackdrop` — a flat biome gradient — so a card
/// shared from a Satoyama tank on `petal-raft` looked nothing like the pink
/// water the user had been watching for a week. This draws the journey instead:
/// the keyframe's own stops and hue shift, its light rays, and a still frame of
/// its particle field (`VisibleParticleField`, using the static renderer because
/// the live field is Metal and renders blank through `ImageRenderer`).
///
/// **It follows the ambient appearance, and that is the whole point** — the card
/// has to look like the tank the user is standing in front of. `ThemeBackdrop`
/// (the fallback below) pins the dark stops because every label drawn on it is
/// hardcoded white; pinning here made a Light-mode `maple-fall` tank — pale gold
/// water — share as dark brown, which is exactly the mismatch this view exists
/// to remove.
///
/// What makes that safe is that the **ink adapts instead of the water**: the
/// cards colour their labels through `ShareCardInk`, which flips to near-black
/// over a scene that is bright in Light mode. That is the tank's own rule
/// (`SceneOverlay.isBrightInLightMode`), so the card inherits the app's
/// treatment rather than inventing a second one.
///
/// `SharingService` injects the app's live appearance into the render, because
/// `ImageRenderer` inherits no trait from the screen — without that the card
/// would silently default to Light for a Dark-mode user.
///
/// `scene` is optional so the card keeps a defined fallback: a journey id that
/// fails to resolve, or any caller that hasn't been given a scene, renders the
/// flat `ThemeBackdrop` the cards drew before. That is a real degradation path,
/// not a placeholder — an archived record whose journey left the catalog still
/// shares.
public struct ShareWaterBackdrop: View {

    private let scene: JourneyScene?
    private let theme: SpeciesTheme
    private let hasHeader: Bool
    private let showsParticles: Bool
    private let particleExclusionRects: [CGRect]

    @Environment(\.colorScheme) private var colorScheme

    public init(
        scene: JourneyScene?,
        theme: SpeciesTheme,
        hasHeader: Bool = true,
        showsParticles: Bool = true,
        particleExclusionRects: [CGRect] = []
    ) {
        self.scene = scene
        self.theme = theme
        self.hasHeader = hasHeader
        self.showsParticles = showsParticles
        self.particleExclusionRects = particleExclusionRects
    }

    public var body: some View {
        ZStack {
            if let scene {
                TankWaterGradient(
                    palette: Self.palette(scene.keyframe.gradientColorIDs, theme: theme),
                    hueShiftDegrees: scene.keyframe.hueShiftDegrees
                )
                if hasHeader {
                    // Cards with a header protect their text bands with a contrast wash.
                    ShareCardInk.resolve(scene: scene, theme: theme, colorScheme: colorScheme)
                        .scrim
                        .opacity(ShareCardInk.scrimStrength)
                        .mask(Self.scrimMask)
                    texture(for: scene).mask(Self.legibilityMask)
                } else {
                    // Headerless portraits use the scene directly: no contrast wash at
                    // either end, and no text-band mask changing the scene's lighting.
                    texture(for: scene)
                }
            } else {
                ThemeBackdrop(theme)
            }
        }
        .accessibilityHidden(true)
    }

    /// Where the wash lands on a card with a header: the top band and everything from the
    /// TODAY row down. **Zero across the middle**, which is the creature — the
    /// part of the card a viewer actually reads as "my tank", and the part that
    /// must be the journey's own colour untouched.
    ///
    /// The bands are generous at the edges and fade quickly, so the boundary
    /// never reads as a hard line across the water.
    private static let scrimMask = LinearGradient(
        stops: [
            .init(color: .white, location: 0.00),
            .init(color: .white, location: 0.20),
            .init(color: .white.opacity(0), location: 0.32),
            .init(color: .white.opacity(0), location: 0.52),
            .init(color: .white, location: 0.64),
            .init(color: .white, location: 1.00),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    @ViewBuilder
    private func texture(for scene: JourneyScene) -> some View {
        ZStack {
            if let rays = scene.keyframe.lightRays {
                LightRaysView(style: rays)
            }
            // The disturbed surface, at a fixed frame. A photograph of a storm
            // shows a broken top edge, so the card draws one — and unlike the
            // particle field beside it this needs no still *reimplementation*,
            // because the live layer is already pure `Canvas` with its clock
            // handed in from outside. Passing no time is the whole difference
            // between the animated one and this.
            if let depth = SurfaceShimmerView.depthFraction(for: scene.keyframe.particleConfig) {
                SurfaceShimmerView(depthFraction: depth)
            }
            // A card whose subject is a photo leaves them out (`showsParticles`): drifting
            // specks and fish around someone's picture read as clutter, not water.
            if showsParticles, let particle = scene.keyframe.particleConfig {
                VisibleParticleField(
                    config: particle,
                    seed: StaticParticleField.seed(for: scene.journeyID),
                    exclusionRects: particleExclusionRects
                )
            }
        }
    }

    /// Eases the rays and particles off the two bands that carry type — the day
    /// counter and creature name at the top, the segmented bars and wordmark at
    /// the bottom — and leaves them at full strength across the middle, where
    /// the creature is and where the water should read as water.
    ///
    /// **Much gentler than it was**, for two reasons that compound: the ink now
    /// adapts to the water (`ShareCardInk`) rather than being white over
    /// whatever it lands on, so the mask no longer has to carry legibility on
    /// its own; and emptying the end bands is the most visible way to make a
    /// card look thin, which is the opposite of what it should look like. It
    /// thins the texture at the edges rather than clearing it. Headerless cards skip this
    /// mask altogether and keep the scene's full texture.
    ///
    /// Fractional rather than absolute so it lands the same way on both the feed
    /// and story aspects, whose middles stretch while their end bands don't.
    private static let legibilityMask = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.72), location: 0.00),
            .init(color: .white.opacity(1.00), location: 0.16),
            .init(color: .white.opacity(1.00), location: 0.62),
            .init(color: .white.opacity(0.80), location: 0.80),
            .init(color: .white.opacity(0.70), location: 1.00),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The asset ids the gradient will draw, falling back to the theme's own
    /// stops when a keyframe names none (the placeholder keyframe does). The
    /// fallback is the theme gradient rather than `TankWaterGradient`'s flat
    /// teal because a card is a finished artifact — a defined biome colour beats
    /// a debug tint.
    ///
    /// Split from `palette` so `ShareCardInk` can measure the *same* stops the
    /// gradient renders. Resolving to `Color` first would be a dead end: a
    /// SwiftUI `Color` has no readable components, so the ink would have to
    /// re-derive the id list and could re-derive it differently.
    ///
    /// **`nonisolated` deliberately.** Conforming to `View` infers `@MainActor`
    /// for the whole type, statics included, and this is pure string logic that
    /// has no business being isolated — `ShareCardInk.resolve` is a plain value
    /// computation and would have had to become `@MainActor` itself just to call
    /// it. Isolating the pure half to reach the impure one is the wrong way
    /// round; the keyword stays.
    nonisolated static func paletteIDs(_ ids: [String], theme: SpeciesTheme) -> [String] {
        ids.isEmpty ? theme.galleryGradientColorIDs : ids
    }

    static func palette(_ ids: [String], theme: SpeciesTheme) -> [Color] {
        paletteIDs(ids, theme: theme).map { Color($0, bundle: .module) }
    }
}

// MARK: - Measured particle clearance

private struct ShareCardParticleExclusion {
    let bounds: Anchor<CGRect>
    let clearance: CGFloat
}

private struct ShareCardParticleExclusionKey: PreferenceKey {
    static var defaultValue: [ShareCardParticleExclusion] { [] }

    static func reduce(value: inout [ShareCardParticleExclusion], nextValue: () -> [ShareCardParticleExclusion]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    /// Protect the rendered content, including a gap around it. For creature
    /// artwork, attach before its flexible outer frame to measure the fitted art.
    func shareCardParticleExclusion(clearance: CGFloat = 6) -> some View {
        anchorPreference(key: ShareCardParticleExclusionKey.self, value: .bounds) {
            [ShareCardParticleExclusion(bounds: $0, clearance: clearance)]
        }
    }

    func shareWaterBackground(
        scene: JourneyScene?,
        theme: SpeciesTheme,
        hasHeader: Bool = true,
        showsParticles: Bool = true
    ) -> some View {
        backgroundPreferenceValue(ShareCardParticleExclusionKey.self) { exclusions in
            GeometryReader { proxy in
                ShareWaterBackdrop(
                    scene: scene,
                    theme: theme,
                    hasHeader: hasHeader,
                    showsParticles: showsParticles,
                    particleExclusionRects: exclusions.map {
                        proxy[$0.bounds].insetBy(dx: -$0.clearance, dy: -$0.clearance)
                    }
                )
            }
        }
    }
}

// MARK: - Ink

/// The colour a share card draws its labels in, and the wash that makes it
/// readable, given the water behind them.
///
/// The cards used to hardcode white, which is why the backdrop had to pin the
/// dark stops — and pinning is what made a Light-mode tank share as a dark card.
/// Inverting that (adapt the ink, keep the water) is what lets the card look
/// like the tank.
///
/// **The ink is measured off the palette, not read from a list, and the reason
/// is a real counter-example rather than a preference.** The tank decides its
/// chrome colour from `SceneOverlay.isBrightInLightMode(journeyID:)`, and
/// borrowing that was the first cut. It does not survive here, because the two
/// surfaces put text in different places: the tank's chrome sits on glass
/// capsules in the top band, while a card writes bare text down most of the
/// gradient. `moonlit-reef` is the case that breaks it — `SceneOverlay` calls it
/// dark, so the rule picks white, and white on its **Light** Stop1 measures
/// 2.31:1. Measuring picks black there instead.
///
/// **Neither ink clears the floor on its own**, which is the finding that shaped
/// the rest: a gradient's mid-tones are mid-tone for both, and the best either
/// can do on `moonlit-reef` in Light is 2.70:1. So the ink is paired with
/// `scrimStrength` — a wash in the ink's *own* direction behind the bands that
/// carry text. That pairing is what reaches **4.75:1 at worst across all
/// seventeen journeys in both appearances**, and it has a property worth
/// keeping: a bright scene takes a *white* scrim, so it is never darkened. The
/// thing the card was criticised for cannot come back through this door.
public struct ShareCardInk: Equatable, Sendable {

    /// True when the labels are drawn dark, over water light enough to take it.
    public let isDark: Bool

    public init(isDark: Bool) {
        self.isDark = isDark
    }

    /// Opacity of the wash behind the card's text bands. Solved rather than
    /// chosen: 0.20 leaves `firefly-dusk` at 4.26:1 and 0.25 takes it to 4.75:1,
    /// so this is the first value on the 0.05 grid that clears 4.5:1 everywhere.
    /// Raise it only with the measurement redone; lower it and `firefly-dusk`,
    /// `moonlit-reef`, `night-lilies` and `deep-sea-descent` fail in Light.
    public static let scrimStrength: Double = 0.25

    /// The fallback backdrop (`ThemeBackdrop`) pins its own dark stops, so a
    /// card with no scene keeps white ink whatever the appearance — which is
    /// what those cards have always drawn, at a contrast the theme test holds.
    public static func resolve(
        scene: JourneyScene?,
        theme: SpeciesTheme,
        colorScheme: ColorScheme
    ) -> ShareCardInk {
        guard let scene else { return ShareCardInk(isDark: false) }
        let palette = ShareWaterBackdrop.paletteIDs(scene.keyframe.gradientColorIDs, theme: theme)
        return ShareCardInk(isDark: prefersDarkInk(palette: palette, colorScheme: colorScheme))
    }

    /// Headerless portraits put both the name and wordmark in the bottom third of the
    /// unmodified water gradient. Choose their ink from those stops alone: a bright
    /// surface must not force black lettering over a dark footer, as on Still Water.
    public static func resolveFooter(
        scene: JourneyScene?,
        theme: SpeciesTheme,
        colorScheme: ColorScheme
    ) -> ShareCardInk {
        guard let scene else { return ShareCardInk(isDark: false) }
        let palette = ShareWaterBackdrop.paletteIDs(scene.keyframe.gradientColorIDs, theme: theme)
        return ShareCardInk(isDark: prefersDarkInk(palette: Array(palette.suffix(2)), colorScheme: colorScheme))
    }

    /// Picks whichever ink reads better against the **worst** stop the card's
    /// bare text can land on.
    ///
    /// Worst-case rather than mean, because one unreadable line is what a reader
    /// notices. Full cards use the first three stops; headerless portraits pass only
    /// their footer stops, where both of their labels sit.
    static func prefersDarkInk(palette: [String], colorScheme: ColorScheme) -> Bool {
        #if os(iOS)
        let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        let traits = UITraitCollection(userInterfaceStyle: style)
        let luminances = palette.prefix(3).compactMap { id -> Double? in
            UIColor(named: id, in: .module, compatibleWith: nil)
                .map { relativeLuminance($0.resolvedColor(with: traits)) }
        }
        guard !luminances.isEmpty else { return false }
        // Contrast against black rises with luminance, against white it falls,
        // so comparing the worst of each is comparing the two inks directly.
        let worstOnBlackInk = luminances.map { (($0 + 0.05) / 0.05) }.min() ?? 0
        let worstOnWhiteInk = luminances.map { (1.05 / ($0 + 0.05)) }.min() ?? 0
        return worstOnBlackInk >= worstOnWhiteInk
        #else
        // The watch links `SharedUI` but never renders a card, and it has no
        // `UITraitCollection` to resolve a named colour against.
        return false
        #endif
    }

    /// A label tier. The cards' existing hierarchy (full / 0.95 / 0.85 / 0.7) is
    /// preserved as opacities of whichever ink is in play, so adapting the
    /// colour doesn't flatten the typography.
    public func tier(_ opacity: Double = 1) -> Color {
        (isDark ? Color.black : Color.white).opacity(opacity)
    }

    /// The wash behind the text bands — the ink's own direction, so it pushes
    /// the water away from the text rather than toward it.
    public var scrim: Color { isDark ? .white : .black }

    /// The wordmark, which sits at the card's darkest point and is the one
    /// element the contrast floor is not held on: it is a logotype, exempt under
    /// WCAG 1.4.3, and even with the wash the worst case — `moonlit-reef` in
    /// Light — is 3.27:1. Full strength on bright water because that is where it
    /// needs every bit it can get; the established 0.7 on dark water, where it
    /// reads comfortably.
    public var wordmark: Color { isDark ? tier(1) : tier(0.7) }

    /// The frosted panel under the bar rows. **Always a white wash, in both
    /// inks** — its job is to lift the water away from the text, and it is the
    /// *text* that changed colour, not the direction the panel has to push. It
    /// leans heavier under dark ink, which needs more separation from a mid-tone
    /// than white ink needs from a deep one.
    public func panelFill(_ base: Double) -> Color {
        .white.opacity(isDark ? min(1, base * 1.9) : base)
    }

    #if os(iOS)
    /// WCAG 2.1 relative luminance on the sRGB components the catalog stores.
    private static func relativeLuminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
    #endif
}
