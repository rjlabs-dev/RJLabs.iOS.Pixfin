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
        configuration.label
            .font(.headline)
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .glassSurface(in: Capsule(), interactive: true, clear: true)
            // The glass fill provides no hit region — make the whole capsule
            // tappable (the Liquid Glass hit-testing gotcha).
            .contentShape(Capsule())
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

// MARK: - Text/icon color over the tank scene (white on glass, adaptive on the fallback)

private struct SceneOverlayForegroundModifier: ViewModifier {
    let secondary: Bool
    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        switch (glassEnabled && !reduceTransparency, secondary) {
        // Over live glass the backdrop is the dark-ish tank water, so fixed
        // white reads regardless of the system light/dark setting.
        case (true, false):  content.foregroundStyle(.white)
        case (true, true):   content.foregroundStyle(.white.opacity(0.75))
        // The opaque fallback panel (Reduce Transparency / snapshots) is a light
        // `.secondarySystemBackground`, where white would vanish — pair it with
        // the adaptive semantic colors instead.
        case (false, false): content.foregroundStyle(.primary)
        case (false, true):  content.foregroundStyle(.secondary)
        }
    }
}

public extension View {
    /// Prominent Liquid Glass button style, falling back to `.borderedProminent`
    /// when glass is disabled (snapshot tests) or Reduce Transparency is on.
    /// Drop-in for `.buttonStyle(.glassProminent)`.
    func glassProminentButtonStyle() -> some View {
        modifier(GlassProminentButtonStyleModifier())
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
