import Models
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Glass enablement (the snapshot-test seam)

private struct PixfinGlassEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    /// Whether Liquid Glass surfaces render as glass (`true` in the app).
    ///
    /// Snapshot tests set this `false` so glass falls back to an opaque
    /// material. Liquid Glass doesn't render in the offscreen snapshot path —
    /// `.glassProminent` / `.glassEffect` blank the `UIHostingController`
    /// capture — and `accessibilityReduceTransparency` (the real "make glass
    /// opaque" lever) is a *read-only* environment value a test can't inject.
    /// This writable key is the test seam; the helpers below also honor Reduce
    /// Transparency for real users, so an accessibility-minded user gets the
    /// same opaque fallback the snapshots do.
    var pixfinGlassEnabled: Bool {
        get { self[PixfinGlassEnabledKey.self] }
        set { self[PixfinGlassEnabledKey.self] = newValue }
    }
}

// MARK: - Prominent glass button style (with opaque fallback)

private struct GlassProminentButtonStyleModifier: ViewModifier {
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if glassEnabled && !reduceTransparency {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Translucent glass CTA button style

/// A full-width, translucent Liquid Glass capsule CTA — the reusable form of the
/// tank's "Start a new tank" completion button. A white label over clear glass so
/// the scene behind reads through; both `glassSurface` and the scene foreground
/// fall back to an opaque capsule + adaptive text under Reduce Transparency and
/// in snapshots. Reusable on any screen sitting over the water (tank completion,
/// onboarding, …). The label passed in is just the content (a `Text` or a
/// `ProgressView`) — this style owns the font / color / width / padding / glass,
/// so callers keep `.disabled(...)` and `.accessibilityIdentifier(...)` on the
/// `Button` itself.
///
/// **Pass a `tint` for a control that has to out-compete the scene rather than
/// sit in it** (every primary control on the paywall). It is a wash behind the
/// clear glass, the same composition the species picker's rows use: the capsule
/// still passes the water through and still refracts, and it carries the colour.
///
/// It had an `outline` too, a stroke for a clear capsule sitting on a glass card
/// rather than on water. Its one user was the paywall's offer of the monthly plan,
/// which the special offer replaced, so it went with it; git history has it, should
/// a capsule on a card come back.
///
/// Two things it deliberately is not. Not `.buttonStyle(.glassProminent)`, which
/// is Apple's *filled* prominent variant and renders as a solid accent capsule
/// with a faint sheen - tried on the paywall and rejected, because it stands out
/// by ceasing to be glass on a screen built over a live water scene. And not
/// `Glass.tint`, which lands close enough to that filled look for the same
/// objection to apply.
public struct GlassButtonStyle: ButtonStyle {

    let tint: Color?

    /// The room the style leaves above and below its label. Public so a label on a
    /// page drawn larger than its phone size can pad itself the rest of the way, and
    /// the capsule grows with the words in it.
    public static let verticalPadding: CGFloat = 16

    public init(tint: Color? = nil) {
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        // Wrapped in a `View` so it can read `@Environment(\.isEnabled)` — a
        // `ButtonStyle` can't hold `@Environment` directly, and a custom style
        // (unlike `.borderedProminent`) gets NO automatic disabled dimming, so
        // a `.disabled(...)` button would otherwise render fully lit.
        GlassButtonStyleBody(configuration: configuration, tint: tint)
    }
}

private struct GlassButtonStyleBody: View {

    let configuration: ButtonStyleConfiguration
    let tint: Color?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.headline)
            // The label follows the scene whether or not the capsule is tinted -
            // white over the water, dark in Light mode over a scene that is bright
            // there. **Forcing white on the tinted variant is the tempting wrong
            // answer**: measured against the paywall's backdrop, white on a wash
            // this translucent is 2.51:1 in Light, where the adaptive label is
            // 6.79:1. Contrast improves as the capsule gets *more* see-through,
            // not less.
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity)
            .padding(.vertical, GlassButtonStyle.verticalPadding)
            // Always clear glass: the tint is a wash behind it, and `.regular`'s
            // frosting would eat the wash it is there to show.
            .glassSurface(in: Capsule(), interactive: true, clear: true, tint: tint)
            // The glass fill provides no hit region — make the whole capsule
            // tappable (the Liquid Glass hit-testing gotcha).
            .contentShape(Capsule())
            // Disabled reads as inert; enabled resting stays at 1.0 so
            // enabled-state snapshots don't move. Subtle press feedback too.
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
    }
}

// MARK: - Glass fill in a shape (with opaque fallback)

private struct GlassSurfaceModifier<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    /// `.clear` Liquid Glass (high transparency, minimal blur) instead of the
    /// default `.regular` frosted variant — for controls sitting over media-rich
    /// / vibrant content (the water FAB over the tank), matching iOS's own clear
    /// glass controls (e.g. the Camera capture button).
    let clear: Bool
    /// A colour **wash behind the glass** - the composition the species picker's
    /// rows use, and the reason this is not `Glass.tint`. Apple's tinted glass
    /// sits close to the filled `.glassProminent` look, which reads as a solid
    /// capsule; a wash at `tintWashOpacity` under clear glass keeps the scene
    /// moving through it while still carrying the colour. `nil` is the untinted
    /// glass every other surface in the app uses.
    ///
    /// Pair it with `clear: true`. Over `.regular` the frosting eats most of the
    /// wash, which is the look this exists to avoid.
    let tint: Color?
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        // `.glassEffect` is iOS/iPadOS; guard it out of the watch build (which
        // links SharedUI but never uses `glassSurface`) so this compiles there.
        #if os(watchOS)
        // Never reached — no watch view calls `glassSurface`; a plain opaque
        // fill just keeps SharedUI compiling for the watch target.
        content.background(Color.gray.opacity(0.2), in: shape)
        #else
        if glassEnabled && !reduceTransparency {
            let base: Glass = clear ? .clear : .regular
            content
                .background(washed, in: shape)
                .glassEffect(interactive ? base.interactive() : base, in: shape)
        } else if tint != nil {
            // A tinted surface keeps its colour in the fallback - the tint is what
            // carries the control's identity, so a Reduce-Transparency user (and
            // every snapshot) must still get a blue button rather than a grey one.
            // The same wash over the opaque panel, so the fallback approximates the
            // live composite rather than inventing a second, more saturated look.
            content
                .background(washed, in: shape)
                .background(Color(uiColor: .secondarySystemBackground), in: shape)
        } else {
            // Opaque fallback — deliberately NOT `.regularMaterial`. Materials
            // render transparent in the offscreen snapshot path, and the
            // vibrancy `.secondary` text sitting on a material drops out under
            // `ImageRenderer` — so cards came out backgroundless with missing
            // feature text (titles survived; secondary body/features didn't). An
            // opaque system background renders reliably and gives that text
            // proper contrast; it's also the correct Reduce-Transparency
            // treatment for real users (fully opaque, no translucency).
            content.background(Color(uiColor: .secondarySystemBackground), in: shape)
        }
        #endif
    }

    /// `.clear` when untinted, so the same two branches serve both cases.
    private var washed: Color { tint?.opacity(GlassMetrics.tintWashOpacity) ?? .clear }
}

/// Tuned numbers the glass helpers share, outside them because
/// `GlassSurfaceModifier` is generic over its shape and a generic type cannot
/// hold a static stored property.
private enum GlassMetrics {

    /// How much of the tint a `glassSurface(tint:)` wash carries. Matches
    /// `Species.rowTintOpacity` - the species picker's rows are the same
    /// composition and the look this was tuned against.
    ///
    /// **Do not raise it to make a label whiter.** The relationship runs the other
    /// way: measured against the paywall's own backdrop, white text on this wash
    /// goes from 4.02:1 at full strength down to 2.51:1 at 0.5, while the adaptive
    /// label the style actually uses goes the opposite way and reaches 6.79:1 in
    /// Light and 7.57:1 in Dark. A translucent capsule wants adaptive text, not a
    /// stronger tint.
    static let tintWashOpacity: Double = 0.5
}

// MARK: - Which scene the over-water chrome sits on

private struct SceneOverlayBrightInLightKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SceneOverlayWaterIsWarmKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Whether the scene behind over-water chrome is **bright in Light mode**
    /// (its gradient is near-white at the top in Light appearance). When it is,
    /// `sceneOverlayForegroundStyle` / `sceneOverlayNavigationBarStyle` render
    /// **dark** text in Light mode instead of white — every scene is dark enough
    /// for white in Dark mode. Set per screen via `sceneOverlayBackdrop(journeyID:)`.
    /// Default `false` keeps the always-white behavior, so the tank (which darkens
    /// its water behind chrome with legibility scrims, not this flag) is unchanged.
    var sceneOverlayBackdropIsBrightInLight: Bool {
        get { self[SceneOverlayBrightInLightKey.self] }
        set { self[SceneOverlayBrightInLightKey.self] = newValue }
    }

    /// Whether the water behind this subtree is warm (sand, gold, autumn, leaf green) rather
    /// than blue, purple or rose: `SceneOverlay.isWarmWater(journeyID:)`. Set with
    /// `sceneOverlayWater(journeyID:)`; `false` by default, the blue water most scenes are.
    var sceneOverlayWaterIsWarm: Bool {
        get { self[SceneOverlayWaterIsWarmKey.self] }
        set { self[SceneOverlayWaterIsWarmKey.self] = newValue }
    }

    /// Whether over-water words are drawn white here - the opposite of the adaptive dark ink
    /// `sceneOverlayForegroundStyle` picks over the opaque fallback or a bright scene in Light
    /// mode. Read-only: for a view that has to colour one run of a `Text` to suit the ink
    /// around it (the diving buddy's key words).
    var sceneOverlayUsesWhiteInk: Bool {
        !SceneOverlay.usesAdaptiveInk(
            liveGlass: pixfinGlassEnabled && !accessibilityReduceTransparency,
            colorScheme: colorScheme,
            backdropIsBrightInLight: sceneOverlayBackdropIsBrightInLight
        )
    }
}

/// The single place that decides which journey scenes are **bright in Light
/// mode**, so over-water text/chrome flips to dark there. The listed journeys
/// use light gradients (freshwater / turquoise reef-swim / warm sunset, four of
/// Satoyama's five, and Amazon's two daylight scenes of four); every other
/// journey is a dark palette that reads
/// white in both appearances. Kept next to the chrome helpers that consume it
/// so the light/dark text decision lives in one spot. The set uses canonical
/// journey IDs, and the lookup resolves legacy aliases.
///
/// **The night scenes are deliberate omissions, and there are now three.**
/// `firefly-dusk` is the one Satoyama scene dark enough in Light mode to want
/// white chrome, which is the entire point of a dusk palette. Amazon's
/// `blackwater-night` and `night-lilies` are darker still — measured at the top
/// stop in Light appearance, firefly-dusk opens at V77, night-lilies at V68 and
/// blackwater-night at V58 — so all three keep white chrome. Adding any of them
/// here to "finish the set" would put dark text on deep purple water.
public enum SceneOverlay {
    static let brightInLightJourneyIDs: Set<String> = [
        "freshwater-drift",
        "quiet-pond",
        "tropical-reef-swim",
        "sunset-reef",
        "dragon-gate",
        "petal-raft",
        "maple-fall",
        "snow-viewing",
        // Amazon's three daylight scenes. Flooded Forest and River Storm render
        // over the jungle-green theme stops, which open at V88 in Light
        // appearance, and Golden Shallows over its sand, which opens at V96 —
        // squarely in pale-scene territory alongside freshwater-drift and
        // quiet-pond.
        "flooded-forest",
        "golden-shallows",
        "river-storm",
    ]

    public static func isBrightInLightMode(journeyID: String) -> Bool {
        brightInLightJourneyIDs.contains(journeyID)
    }

    /// The journeys whose water is WARM - sand, gold, autumn orange, leaf green - rather than
    /// blue, purple or rose. Measured off the stops at the line's depth in Light appearance:
    /// Golden Shallows (hue ~45), Maple Fall (~30 easing to red), Snow Viewing (~45, a warm
    /// grey), Dragon Gate (~95 ramping toward gold), Sunset Reef (the reef stops pushed 18-38
    /// degrees into a golden band), and Amazon's Flooded Forest and River Storm (~125). A
    /// colour picked out on the water has to differ from it in hue as well as brightness, so a
    /// yellow that stands out on blue water vanishes on these, and the buddy's key words keep the
    /// app's blue accent here instead.
    static let warmWaterJourneyIDs: Set<String> = [
        "golden-shallows",
        "maple-fall",
        "snow-viewing",
        "dragon-gate",
        "sunset-reef",
        "flooded-forest",
        "river-storm",
    ]

    public static func isWarmWater(journeyID: String) -> Bool {
        warmWaterJourneyIDs.contains(journeyID)
    }

    /// Whether over-water words take the system's adaptive `.primary` / `.secondary` rather than
    /// white: over the opaque snapshot / Reduce Transparency panel, which is light, and over live
    /// glass on a scene that is bright in Light mode while in Light mode. White otherwise - Dark
    /// mode, where every scene is dark, or a dark scene in Light mode.
    ///
    /// The rule `sceneOverlayForegroundStyle` applies, kept here so a view that has to pick the ink
    /// for one run of a `Text` - a number in the stronger ink than the words around it - picks the
    /// same one (`WalkPlanBarLabel`).
    static func usesAdaptiveInk(
        liveGlass: Bool,
        colorScheme: ColorScheme,
        backdropIsBrightInLight: Bool
    ) -> Bool {
        !liveGlass || (colorScheme == .light && backdropIsBrightInLight)
    }

    /// The nav-bar color scheme for over-water chrome: `.dark` to force a white
    /// title + back chevron over the water, and **`nil` for the system's own
    /// adaptive chrome** (a dark title in Light mode - correct over a
    /// bright-in-Light scene and over the opaque snapshot / Reduce-Transparency
    /// panel - and white in Dark mode).
    ///
    /// **`nil` rather than "don't apply the modifier", and that distinction is
    /// the whole reason this is a function.** `toolbarColorScheme` takes an
    /// optional precisely so the default can be expressed as a *value*.
    /// Expressing it as a branch instead (`if ... { content.toolbarColorScheme(...) }
    /// else { content }`) hands SwiftUI a `_ConditionalContent`, and flipping
    /// branches gives the **entire wrapped subtree** a new structural identity,
    /// tearing down and rebuilding everything the screen root wraps. That is not
    /// theoretical: the new-tank flow's pickers apply this at their root over a
    /// journey that changes as the user selects, so picking Deep Sea - the one
    /// theme whose scene is dark where the other four are bright - flipped the
    /// branch, rebuilt the screen, and dumped the `ScrollView`'s content offset,
    /// jumping the list to the top under the user's thumb. Keep this a value.
    static func navigationBarColorScheme(
        liveGlass: Bool,
        colorScheme: ColorScheme,
        backdropIsBrightInLight: Bool
    ) -> ColorScheme? {
        guard liveGlass else { return nil }
        return colorScheme == .light && backdropIsBrightInLight ? nil : .dark
    }
}

// MARK: - Text/icon color over the tank scene (white on glass, adaptive on the fallback)

private struct SceneOverlayForegroundModifier: ViewModifier {
    let secondary: Bool
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var brightInLight

    @ViewBuilder
    func body(content: Content) -> some View {
        // Dark (adaptive semantic) text when the opaque fallback is showing
        // (snapshots / Reduce Transparency → a light panel), OR when live glass
        // sits over a scene that's bright in Light mode while in Light mode.
        // Otherwise white: Dark mode (every scene is dark), or a dark scene in
        // Light mode.
        let useDark = SceneOverlay.usesAdaptiveInk(
            liveGlass: glassEnabled && !reduceTransparency,
            colorScheme: colorScheme,
            backdropIsBrightInLight: brightInLight
        )
        switch (useDark, secondary) {
        case (true, false):  content.foregroundStyle(.primary)
        case (true, true):   content.foregroundStyle(.secondary)
        case (false, false): content.foregroundStyle(.white)
        case (false, true):  content.foregroundStyle(.white.opacity(0.75))
        }
    }
}

private struct SceneOverlayLegibilityShadowModifier: ViewModifier {
    @Environment(\.sceneOverlayUsesWhiteInk) private var underWhite

    func body(content: Content) -> some View {
        // The same ink rule as `SceneOverlayForegroundModifier`, so the shadow is under
        // white words only. Opacities rather than a branch, so the view keeps one identity.
        content
            .shadow(color: .black.opacity(underWhite ? 0.35 : 0), radius: 1.5, y: 1)
            .shadow(color: .black.opacity(underWhite ? 0.3 : 0), radius: 10)
    }
}

// MARK: - Navigation-bar chrome over the tank scene

private struct SceneOverlayNavigationBarModifier: ViewModifier {
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var brightInLight

    func body(content: Content) -> some View {
        // `toolbarColorScheme(_:for: .navigationBar)` is iOS/iPadOS — the watch
        // never puts a picker over the water, so no-op there to keep SharedUI
        // compiling for the watch target.
        #if os(iOS)
        // Same rule as `sceneOverlayForegroundStyle`, applied to the inline title
        // + back chevron: force white over the water, EXCEPT in Light mode over a
        // scene that's bright in Light mode — there the default adaptive chrome
        // (dark title) reads and white would wash out.
        //
        // **Always applied, with the "default chrome" case carried as `nil`.**
        // An `if`/`else` that applied the modifier on one branch and returned
        // bare `content` on the other is a `_ConditionalContent`, so flipping the
        // branch re-identifies everything this screen root wraps - see
        // `SceneOverlay.navigationBarColorScheme`, which owns the rule and the
        // reason. Never turn this back into a branch.
        content.toolbarColorScheme(
            SceneOverlay.navigationBarColorScheme(
                liveGlass: glassEnabled && !reduceTransparency,
                colorScheme: colorScheme,
                backdropIsBrightInLight: brightInLight
            ),
            for: .navigationBar
        )
        #else
        content
        #endif
    }
}

public extension View {
    /// Prominent Liquid Glass button style, falling back to `.borderedProminent`
    /// when glass is disabled (snapshot tests) or Reduce Transparency is on.
    /// Drop-in for `.buttonStyle(.glassProminent)`.
    func glassProminentButtonStyle() -> some View {
        modifier(GlassProminentButtonStyleModifier())
    }

    /// Renders navigation-bar chrome (large title + system back chevron) white
    /// over the water scene, matching `sceneOverlayForegroundStyle` — including
    /// its Light-mode-over-a-bright-scene exception (dark title there). Falls back
    /// to the default adaptive chrome under Reduce Transparency / snapshots.
    /// iOS-only; a no-op on watchOS.
    func sceneOverlayNavigationBarStyle() -> some View {
        modifier(SceneOverlayNavigationBarModifier())
    }

    /// Declares the scene (by journey id) behind this subtree's over-water
    /// chrome, so descendant `sceneOverlayForegroundStyle` /
    /// `sceneOverlayNavigationBarStyle` pick **dark** text in Light mode for the
    /// bright scenes (freshwater / pond / reef-swim / sunset) and **white**
    /// otherwise. Apply on the screen root, OUTSIDE `sceneOverlayNavigationBarStyle()`
    /// so the title reads the same value the content does.
    func sceneOverlayBackdrop(journeyID: String) -> some View {
        environment(
            \.sceneOverlayBackdropIsBrightInLight,
            SceneOverlay.isBrightInLightMode(journeyID: journeyID)
        )
    }

    /// Declares directly whether the scene behind this subtree's over-water
    /// chrome is **bright in Light mode**, for standalone scenes that aren't a
    /// registered journey (e.g. the empty tank's ad-hoc "Still Water" backdrop,
    /// which follows system luminance — pale in Light, deep in Dark — and has no
    /// journey id). Same effect as `sceneOverlayBackdrop(journeyID:)`: `true`
    /// makes descendant `sceneOverlayForegroundStyle` / `sceneOverlayNavigationBarStyle`
    /// render **dark** text in Light mode and **white** in Dark mode.
    /// Declares the hue of the water behind this subtree, by journey id, for the colour a
    /// word picked out on it takes (`sceneOverlayWaterIsWarm`). Separate from
    /// `sceneOverlayBackdrop(journeyID:)` because the tank deliberately keeps its chrome white
    /// on every journey while still needing this.
    func sceneOverlayWater(journeyID: String) -> some View {
        environment(\.sceneOverlayWaterIsWarm, SceneOverlay.isWarmWater(journeyID: journeyID))
    }

    func sceneOverlayBackdrop(brightInLightMode: Bool) -> some View {
        environment(\.sceneOverlayBackdropIsBrightInLight, brightInLightMode)
    }

    /// Full-width translucent Liquid Glass capsule CTA — the tank "Start a new
    /// tank" button's look, reusable on any screen sitting over the water. White
    /// label over clear glass; opaque capsule + adaptive text fallback for Reduce
    /// Transparency / snapshots. The style owns the label's font / width /
    /// padding, so pass a bare `Text` (or `ProgressView`) as the button label.
    ///
    /// Pass a `tint` for a control that has to out-compete the scene instead of
    /// sitting in it: the capsule stays glass and takes the colour, and the label
    /// keeps following the scene. Reach for this rather than
    /// `glassProminentButtonStyle()` over a water scene - the prominent style is
    /// Apple's *filled* variant and renders as a solid capsule.
    func glassButtonStyle(tint: Color? = nil) -> some View {
        buttonStyle(GlassButtonStyle(tint: tint))
    }

    /// Liquid Glass fill in `shape`, falling back to an opaque background when
    /// glass is disabled (snapshot tests) or Reduce Transparency is on. Drop-in
    /// for `.glassEffect(.regular[.interactive()], in: shape)`. Pass `clear: true`
    /// for the high-transparency `.clear` variant (controls over vibrant content).
    func glassSurface<S: Shape>(
        in shape: S,
        interactive: Bool = false,
        clear: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(GlassSurfaceModifier(shape: shape, interactive: interactive, clear: clear, tint: tint))
    }

    /// Foreground for text/icons over the tank scene — directly or on a Liquid
    /// Glass surface. White when the glass renders (the water backdrop is
    /// dark-ish in both light + dark appearances), and adaptive `.primary` /
    /// `.secondary` over the opaque fallback (Reduce Transparency / snapshots),
    /// which is light. Pass `secondary: true` for caption-weight text.
    func sceneOverlayForegroundStyle(secondary: Bool = false) -> some View {
        modifier(SceneOverlayForegroundModifier(secondary: secondary))
    }

    /// A soft dark shadow under white words drawn straight on the water, with no glass panel
    /// behind them (the diving buddy's line). The water is pale at mid-depth on the light
    /// journeys, and a light ray or a bubble drifting behind makes it paler still, so bare white
    /// can fall to about 2:1 there. A tight shadow edges each letter and a wide one darkens the
    /// water just around the words, so the white reads on every journey and at every depth
    /// without a panel. Only under white ink: where `sceneOverlayForegroundStyle` picks the
    /// adaptive dark ink (the opaque fallback, a bright scene in Light mode) it draws nothing.
    func sceneOverlayLegibilityShadow() -> some View {
        modifier(SceneOverlayLegibilityShadowModifier())
    }
}
