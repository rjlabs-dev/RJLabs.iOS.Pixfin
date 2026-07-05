import SwiftUI

// MARK: - Attention pulse (the celebration rim, reused as a "tap me" cue)

/// A softly breathing ring drawn *behind* a control to pull the eye to it — the
/// reusable form of the completed-tank celebration rim halo, adapted for light
/// chrome (tint-colored, normal blend, capsule-shaped rather than a screen-blend
/// circle over the dark water scene). It is decorative and non-interactive: it
/// self-hides from VoiceOver, sits in the control's `.background` so it adds no
/// hit region, and never intercepts taps.
///
/// The motion is the same idiom the celebration aura uses — a single
/// `.easeInOut(duration: 1.9).repeatForever(autoreverses: true)` breath on scale
/// and opacity — frozen to a static rim under Reduce Motion (which also makes it
/// deterministic in the offscreen snapshot path).
private struct AttentionPulseModifier<RingShape: Shape>: ViewModifier {

    let reduceMotion: Bool
    let ringShape: RingShape

    @State private var animating = false

    func body(content: Content) -> some View {
        content.background {
            ringShape
                .stroke(.tint, lineWidth: 4)
                .padding(-7)                       // sit just outside the control edge
                .blur(radius: 7)
                .scaleEffect(reduceMotion ? 1.0 : (animating ? 1.06 : 0.94))
                .opacity(reduceMotion ? 0.55 : (animating ? 0.9 : 0.45))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(
                        .easeInOut(duration: 1.9).repeatForever(autoreverses: true)
                    ) {
                        animating = true
                    }
                }
        }
    }
}

public extension View {

    /// Draws a breathing, tint-colored ring behind this view to draw attention to
    /// it (e.g. a primary CTA on an otherwise-quiet screen), using a `Capsule`
    /// silhouette to match a `.controlSize(.large)` prominent button. Pass the
    /// current Reduce Motion flag; under it the ring renders as a static rim
    /// instead of pulsing.
    func attentionPulse(reduceMotion: Bool) -> some View {
        attentionPulse(reduceMotion: reduceMotion, in: Capsule())
    }

    /// Variant of ``attentionPulse(reduceMotion:)`` whose ring matches an
    /// arbitrary control silhouette (e.g. a `RoundedRectangle`).
    func attentionPulse(reduceMotion: Bool, in shape: some Shape) -> some View {
        modifier(AttentionPulseModifier(reduceMotion: reduceMotion, ringShape: shape))
    }
}
