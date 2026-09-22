import SwiftUI

// MARK: - Attention pulse (the celebration rim, reused as a "tap me" cue)

/// The look of an ``View/attentionPulse(reduceMotion:style:)`` ring — color,
/// weight, spread, how bright it breathes, and how far it scales between its
/// hidden-at-rest and bloomed-out states. The app ships one standard preset,
/// ``ping``; build a custom value for anything else.
public struct AttentionPulseStyle: Equatable, Sendable {

    /// Ring color. Defaults to the app accent (matching a `.tint` foreground).
    public var color: Color
    /// Stroke weight of the ring.
    public var lineWidth: CGFloat
    /// How far the ring sits *outside* the control's edge (as inverse padding).
    public var spread: CGFloat
    /// Softening blur on the ring.
    public var blur: CGFloat
    /// Opacity at the dim end of the breath.
    public var restingOpacity: Double
    /// Opacity at the bright end of the breath.
    public var peakOpacity: Double
    /// Frozen opacity under Reduce Motion (a deliberate static mid/high value).
    public var staticOpacity: Double
    /// Compositing mode. `.screen` makes the ring *add light* so a bright rim
    /// glows over dark media (the celebration water); `.normal` is a flat rim.
    public var blendMode: BlendMode

    /// Scale at the dim/resting end of the breath. `< 1` shrinks the ring *inside*
    /// the control silhouette so it hides behind it (pair with a low `restingOpacity`
    /// for a "ping out from behind the button" effect); `1` keeps it concentric at the
    /// spread-outside edge (always covering — the tank CTAs).
    public var restScale: CGFloat
    /// Scale at the bright/exposed end of the breath — how far the halo blooms out
    /// past the control edge.
    public var peakScale: CGFloat

    public init(
        color: Color = .accentColor,
        lineWidth: CGFloat = 4,
        spread: CGFloat = 7,
        blur: CGFloat = 7,
        restingOpacity: Double = 0.45,
        peakOpacity: Double = 0.9,
        staticOpacity: Double = 0.55,
        blendMode: BlendMode = .normal,
        restScale: CGFloat = 1.0,
        peakScale: CGFloat = 1.06
    ) {
        self.color = color
        self.lineWidth = lineWidth
        self.spread = spread
        self.blur = blur
        self.restingOpacity = restingOpacity
        self.peakOpacity = peakOpacity
        self.staticOpacity = staticOpacity
        self.blendMode = blendMode
        self.restScale = restScale
        self.peakScale = peakScale
    }

    /// The standard attention cue used by every CTA in the app — a "ping": the ring
    /// shrinks behind the button and fades to nothing at rest, then blooms into a full
    /// glowing halo past the rounded ends. Green reads as a "go / proceed" cue for the
    /// start / subscribe CTAs; `.normal` blend. Its hue sits closer to the cyan water
    /// scenes than a complementary color would, so the shrink-and-bloom *motion* does
    /// most of the attention-drawing. Reduce Motion collapses the breath to a static
    /// visible rim (`staticOpacity`).
    public static let ping = AttentionPulseStyle(
        color: .green,
        lineWidth: 6,
        spread: 10,
        blur: 10,
        restingOpacity: 0.0,
        peakOpacity: 1.0,
        staticOpacity: 0.7,
        blendMode: .normal,
        restScale: 0.7,
        peakScale: 1.10
    )
}

/// A softly breathing ring drawn *behind* a control to pull the eye to it — the
/// reusable form of the completed-tank celebration rim halo. It is decorative
/// and non-interactive: it self-hides from VoiceOver, sits in the control's
/// `.background` so it adds no hit region, and never intercepts taps.
///
/// The motion is the same idiom the celebration aura uses — a single
/// `.easeInOut(duration: 2.3).repeatForever(autoreverses: true)` breath on scale
/// and opacity — frozen to a static rim under Reduce Motion (which also makes it
/// deterministic in the offscreen snapshot path). Appearance is driven by
/// ``AttentionPulseStyle``.
private struct AttentionPulseModifier<RingShape: Shape>: ViewModifier {

    let reduceMotion: Bool
    let ringShape: RingShape
    let style: AttentionPulseStyle

    @State private var animating = false

    func body(content: Content) -> some View {
        content.background {
            ringShape
                .stroke(style.color, lineWidth: style.lineWidth)
                .padding(-style.spread)                 // sit outside the control edge
                .blur(radius: style.blur)
                // Reduce Motion shows a static, covering rim (scale 1.0 = concentric,
                // `spread` outside). Otherwise breathe between the style's rest and peak
                // scales: a `restScale` below 1 tucks the ring inside the control
                // silhouette (hidden behind it) so it pings outward into a full halo,
                // while a `restScale` of 1 keeps it always covering (the tank CTAs).
                .scaleEffect(reduceMotion ? 1.0 : (animating ? style.peakScale : style.restScale))
                .opacity(
                    reduceMotion
                        ? style.staticOpacity
                        : (animating ? style.peakOpacity : style.restingOpacity)
                )
                .blendMode(style.blendMode)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear { syncAnimation() }
                // `reduceMotion` is a value the caller can flip mid-life rather
                // than a launch-time trait, so the animation follows the value
                // rather than the appearance. Starting it only `onAppear` meant a
                // ring that was frozen when its view first appeared never
                // animated again.
                //
                // The case that found it is gone: the new-tank flow's CTAs used
                // to freeze their pulse while disabled, and its creature step
                // arrived disabled, so that step's ring never animated at all.
                // No step in that flow pulses now, and none of them disables its
                // Continue either - the pulse is down to one call site, the
                // paywall's subscribe button. The rule still holds there and is
                // cheaper than the bug it prevents.
                .onChange(of: reduceMotion) { _, _ in syncAnimation() }
        }
    }

    /// Starts or freezes the breathing loop to match `reduceMotion`, idempotently.
    private func syncAnimation() {
        guard !reduceMotion else {
            // Drop straight back to the static rim. Without disabling animations
            // here the `repeatForever` loop keeps running toward the new value
            // instead of stopping, and the next unfreeze has nothing to restart.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { animating = false }
            return
        }
        guard !animating else { return }
        withAnimation(.easeInOut(duration: 2.3).repeatForever(autoreverses: true)) {
            animating = true
        }
    }
}

public extension View {

    /// Draws a breathing ring behind this view to draw attention to it (e.g. a
    /// primary CTA), using a `Capsule` silhouette to match a prominent / glass
    /// button. Pass the current Reduce Motion flag; under it the ring renders as a
    /// static rim instead of pulsing. Defaults to the app-standard
    /// ``AttentionPulseStyle/ping``; pass a custom `style` for a different look.
    func attentionPulse(
        reduceMotion: Bool,
        style: AttentionPulseStyle = .ping
    ) -> some View {
        attentionPulse(reduceMotion: reduceMotion, in: Capsule(), style: style)
    }

    /// Variant of ``attentionPulse(reduceMotion:style:)`` whose ring matches an
    /// arbitrary control silhouette (e.g. a `RoundedRectangle`).
    func attentionPulse(
        reduceMotion: Bool,
        in shape: some Shape,
        style: AttentionPulseStyle = .ping
    ) -> some View {
        modifier(AttentionPulseModifier(reduceMotion: reduceMotion, ringShape: shape, style: style))
    }
}
