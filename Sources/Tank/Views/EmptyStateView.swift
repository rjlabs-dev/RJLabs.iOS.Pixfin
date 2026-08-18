import Models
import SharedUI
import SwiftUI
import TankBackground

/// First-launch empty state. The user sees this until they tap the CTA which
/// opens the new-tank flow (theme → species → naming pushed onto Tank's
/// navigation stack). Once a tank exists this view is replaced by the
/// active-tank layout.
///
/// It sits over a standalone "Still Water" water scene — a clean, theme-neutral
/// aquarium (pale aqua in Light, deep teal in Dark) with gentle rising bubbles.
/// It's deliberately none of the journeys: there's no tank yet to pick a theme,
/// so it renders through `TankBackgroundView`'s ad-hoc palette + particle
/// initializer rather than a `Journey`, and declares itself bright-in-Light so
/// the over-water text reads dark in Light mode and white in Dark mode.
struct EmptyStateView: View {

    let onCreateTapped: () -> Void

    /// Drives the CTA's attention pulse and the scene's ambient particles: under
    /// Reduce Motion the ring is a static rim and the bubbles clamp to a calm
    /// ceiling. Threaded from `TankFeature.State` per the codebase's
    /// observe-in-view / store-on-state convention.
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            TankBackgroundView(
                palette: Self.stillWaterPalette,
                // Density rides the unified ramp at this screen's fixed progress; only
                // speed is trimmed, because this is not a tank and a full tank's pace
                // behind static content reads as restless.
                particle: ParticleConfig(kind: .bubbles, speed: 0.2),
                progress: 0.45,
                reduceMotion: reduceMotion
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer(minLength: 0)
                heroIcon
                VStack(spacing: 8) {
                    Text("Tank.EmptyState.Hero", bundle: .module)
                        .font(.title2.bold())
                        .sceneOverlayForegroundStyle()
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Tank.EmptyState.Subtitle", bundle: .module)
                        .font(.body)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                cta
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32)
        }
        // The Still Water scene is pale in Light mode, so over-water text flips
        // to dark there (and stays white in Dark mode) — the same rule the bright
        // journeys use, declared here without a journey id.
        .sceneOverlayBackdrop(brightInLightMode: true)
    }

    private var heroIcon: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 64, weight: .regular))
            .foregroundStyle(.tint)
            .symbolRenderingMode(.hierarchical)
            .frame(width: 140, height: 140)
            .background {
                Circle().fill(.tertiary)
            }
            .accessibilityHidden(true)
    }

    private var cta: some View {
        // Translucent clear-glass CTA over the water — the style owns the font /
        // width / padding / adaptive label, matching the new-tank flow this
        // opens into. The attention pulse draws the eye to it on the
        // otherwise-quiet empty screen.
        Button(action: onCreateTapped) {
            Text("Tank.EmptyState.CTA", bundle: .module)
        }
        .glassButtonStyle()
        .attentionPulse(reduceMotion: reduceMotion)
        .accessibilityIdentifier(AccessibilityID.CreateTank.entry)
        .padding(.horizontal, 12)
    }

    /// The Still Water gradient stops (top → bottom) — a clean, theme-neutral
    /// aqua that follows system luminance (pale in Light, deep teal in Dark).
    /// The colorsets live in `SharedUI`'s asset catalog with Light + Dark
    /// variants, so they resolve against that bundle, not Tank's.
    private static let stillWaterPalette: [Color] = (1...4).map {
        Color("Scene.StillWater.Stop\($0)", bundle: .sharedUI)
    }
}
