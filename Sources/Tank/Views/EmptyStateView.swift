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

    /// Opens the paywall, or `nil` for a subscriber - the Premium crown, alone in
    /// the top-right corner where the tank screens keep their pill row.
    ///
    /// **Alone, because nothing else here has anything to act on.** There is no tank
    /// to log water for, to set a reminder against or to share, and the Stats screen
    /// is all zeros before a first tank exists. It still renders through the shared
    /// `QuickStatPillsView` rather than as a hand-drawn capsule, so the crown is the
    /// same glass at the same size in the same place on all three screens - a
    /// matched pair drifts, one object cannot.
    ///
    /// **The empty state was excluded from this pill at first**, on the grounds that
    /// onboarding had just presented the paywall. That is true for a few seconds and
    /// then stops being: a user who declined it returns here on every launch until
    /// they start a tank. It also contradicted the pill's own premise, which is that
    /// there was no route to the paywall from the screen the app opens on - and for
    /// a user with no tank this is that screen.
    var onPremiumTapped: (() -> Void)? = nil

    /// Drives the CTA's attention pulse and the scene's ambient particles: under
    /// Reduce Motion the ring is a static rim and the bubbles clamp to a calm
    /// ceiling. Threaded from `TankFeature.State` per the codebase's
    /// observe-in-view / store-on-state convention.
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            TankBackgroundView(
                palette: SceneGradients.stillWater,
                // Marine life in silhouette rather than bubbles — this is the one
                // screen with no creature in it, and a field of anonymous bubbles
                // said nothing about what the app is for. Shapes you can name do.
                //
                // Density rides the unified ramp at this screen's fixed progress; only
                // speed is trimmed, because this is not a tank and a full tank's pace
                // behind static content reads as restless.
                particle: ParticleConfig(kind: .driftingCreatures, speed: 0.2),
                progress: 0.45,
                reduceMotion: reduceMotion
            )
            .ignoresSafeArea()

            // Above the centred column rather than inside it, so the crown sits in
            // the corner at the same inset as the tank screens' row and the hero
            // block stays centred in the whole screen instead of being pushed down
            // by a row it has nothing to do with.
            if let onPremiumTapped {
                VStack {
                    HStack {
                        Spacer()
                        QuickStatPillsView(onPremiumTap: onPremiumTapped)
                    }
                    Spacer()
                }
                // The active and completed screens' `floatingChrome` insets, so all
                // three put their pills in the same place.
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }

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
        // Still Water is deep and saturated in **both** appearances now, so the
        // over-water chrome stays white throughout. It used to declare itself
        // bright-in-Light — which was true of the old palette, a near-white wash
        // at 7-27% saturation, and is the reason the text flipped to dark there.
        .sceneOverlayBackdrop(brightInLightMode: false)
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
        // Accent-tinted, like every other CTA carrying the attention pulse. A clear
        // capsule takes its colour from what is behind it, and behind this is the
        // water - so the one control moving the screen forward ended up with no
        // colour of its own. The two travel together now: if it pulses, it is tinted.
        .glassButtonStyle(tint: .accentColor)
        .attentionPulse(reduceMotion: reduceMotion)
        .accessibilityIdentifier(AccessibilityID.CreateTank.entry)
        .padding(.horizontal, 12)
    }
}
