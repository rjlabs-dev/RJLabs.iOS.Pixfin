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

/// A full-width, translucent (clear) Liquid Glass capsule CTA — the reusable
/// form of the tank's "Start a new tank" completion button. A white label over
/// clear glass so the scene behind reads through; both `glassSurface` and the
/// scene foreground fall back to an opaque capsule + adaptive text under Reduce
/// Transparency and in snapshots. Reusable on any screen sitting over the water
/// (tank completion, onboarding, …). The label passed in is just the content
/// (a `Text` or a `ProgressView`) — this style owns the font / color / width /
/// padding / glass, so callers keep `.disabled(...)` and `.accessibilityIdentifier(...)`
/// on the `Button` itself.
public struct GlassButtonStyle: ButtonStyle {

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        // Wrapped in a `View` so it can read `@Environment(\.isEnabled)` — a
        // `ButtonStyle` can't hold `@Environment` directly, and a custom style
        // (unlike `.borderedProminent`) gets NO automatic disabled dimming, so
        // a `.disabled(...)` button would otherwise render fully lit.
        GlassButtonStyleBody(configuration: configuration)
    }
}

private struct GlassButtonStyleBody: View {

    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.headline)
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .glassSurface(in: Capsule(), interactive: true, clear: true)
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
            content.glassEffect(interactive ? base.interactive() : base, in: shape)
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
}

// MARK: - Which scene the over-water chrome sits on

private struct SceneOverlayBrightInLightKey: EnvironmentKey {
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
}

/// The single place that decides which journey scenes are **bright in Light
/// mode**, so over-water text/chrome flips to dark there. The listed journeys
/// use light gradients (freshwater / turquoise reef-swim / warm sunset, four of
/// Satoyama's five, and Amazon's two daylight scenes of four); every other
/// journey is a dark palette that reads
/// white in both appearances. Kept next to the chrome helpers that consume it
/// so the light/dark text decision lives in one spot. Ids are the stable,
/// permanent journey ids.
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
        // Amazon's two daylight scenes. Both render over the jungle-green theme
        // stops, which open at V88 in Light appearance — squarely in pale-scene
        // territory alongside freshwater-drift and quiet-pond.
        "flooded-forest",
        "river-storm",
    ]

    public static func isBrightInLightMode(journeyID: String) -> Bool {
        brightInLightJourneyIDs.contains(journeyID)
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
        let live = glassEnabled && !reduceTransparency
        // Dark (adaptive semantic) text when the opaque fallback is showing
        // (snapshots / Reduce Transparency → a light panel), OR when live glass
        // sits over a scene that's bright in Light mode while in Light mode.
        // Otherwise white: Dark mode (every scene is dark), or a dark scene in
        // Light mode.
        let useDark = !live || (colorScheme == .light && brightInLight)
        switch (useDark, secondary) {
        case (true, false):  content.foregroundStyle(.primary)
        case (true, true):   content.foregroundStyle(.secondary)
        case (false, false): content.foregroundStyle(.white)
        case (false, true):  content.foregroundStyle(.white.opacity(0.75))
        }
    }
}

// MARK: - Navigation-bar chrome over the tank scene

private struct SceneOverlayNavigationBarModifier: ViewModifier {
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var brightInLight

    @ViewBuilder
    func body(content: Content) -> some View {
        // `toolbarColorScheme(_:for: .navigationBar)` is iOS/iPadOS — the watch
        // never puts a picker over the water, so no-op there to keep SharedUI
        // compiling for the watch target.
        #if os(iOS)
        let live = glassEnabled && !reduceTransparency
        // Same rule as `sceneOverlayForegroundStyle`, applied to the large title
        // + back chevron: force white over the water, EXCEPT in Light mode over a
        // scene that's bright in Light mode — there the default adaptive chrome
        // (dark title) reads and white would wash out.
        if live && !(colorScheme == .light && brightInLight) {
            content.toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            // Default adaptive chrome: a dark title in Light mode (correct over
            // the bright scene AND the opaque snapshot / Reduce-Transparency
            // panel), white in Dark mode.
            content
        }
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
    func sceneOverlayBackdrop(brightInLightMode: Bool) -> some View {
        environment(\.sceneOverlayBackdropIsBrightInLight, brightInLightMode)
    }

    /// Full-width translucent Liquid Glass capsule CTA — the tank "Start a new
    /// tank" button's look, reusable on any screen sitting over the water. White
    /// label over clear glass; opaque capsule + adaptive text fallback for Reduce
    /// Transparency / snapshots. The style owns the label's font / width /
    /// padding, so pass a bare `Text` (or `ProgressView`) as the button label.
    func glassButtonStyle() -> some View {
        buttonStyle(GlassButtonStyle())
    }

    /// Liquid Glass fill in `shape`, falling back to an opaque background when
    /// glass is disabled (snapshot tests) or Reduce Transparency is on. Drop-in
    /// for `.glassEffect(.regular[.interactive()], in: shape)`. Pass `clear: true`
    /// for the high-transparency `.clear` variant (controls over vibrant content).
    func glassSurface<S: Shape>(in shape: S, interactive: Bool = false, clear: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(shape: shape, interactive: interactive, clear: clear))
    }

    /// Foreground for text/icons over the tank scene — directly or on a Liquid
    /// Glass surface. White when the glass renders (the water backdrop is
    /// dark-ish in both light + dark appearances), and adaptive `.primary` /
    /// `.secondary` over the opaque fallback (Reduce Transparency / snapshots),
    /// which is light. Pass `secondary: true` for caption-weight text.
    func sceneOverlayForegroundStyle(secondary: Bool = false) -> some View {
        modifier(SceneOverlayForegroundModifier(secondary: secondary))
    }
}
