import SwiftUI

// MARK: - Attention pulse (the celebration rim, reused as a "tap me" cue)

/// The look of an ``View/attentionPulse(reduceMotion:style:)`` ring — color,
/// weight, spread, and how bright it breathes. Configurable so the same cue can
/// be a soft accent rim on a quiet screen or a bright glowing rim on a
/// celebratory one. Two presets cover the app's cases; build a custom value for
/// anything else.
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

    public init(
        color: Color = .accentColor,
        lineWidth: CGFloat = 4,
        spread: CGFloat = 7,
        blur: CGFloat = 7,
        restingOpacity: Double = 0.45,
        peakOpacity: Double = 0.9,
        staticOpacity: Double = 0.55,
        blendMode: BlendMode = .normal
    ) {
        self.color = color
        self.lineWidth = lineWidth
        self.spread = spread
        self.blur = blur
        self.restingOpacity = restingOpacity
        self.peakOpacity = peakOpacity
        self.staticOpacity = staticOpacity
        self.blendMode = blendMode
    }

    /// Soft accent rim for a quiet screen (the empty-tank CTA).
    public static let subtle = AttentionPulseStyle()

    /// Brighter, wider, additively-glowing rim for a celebratory / high-emphasis
    /// surface (the tank-completion "Start a new tank" CTA). White + `.screen`
    /// so it reads over the dark completion water, where the accent-blue subtle
    /// rim washes out.
    public static let prominent = AttentionPulseStyle(
        color: .white,
        lineWidth: 6,
        spread: 10,
        blur: 9,
        restingOpacity: 0.6,
        peakOpacity: 1.0,
        staticOpacity: 0.75,
        blendMode: .screen
    )
}

/// A softly breathing ring drawn *behind* a control to pull the eye to it — the
/// reusable form of the completed-tank celebration rim halo. It is decorative
/// and non-interactive: it self-hides from VoiceOver, sits in the control's
/// `.background` so it adds no hit region, and never intercepts taps.
///
/// The motion is the same idiom the celebration aura uses — a single
/// `.easeInOut(duration: 1.9).repeatForever(autoreverses: true)` breath on scale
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
                .scaleEffect(reduceMotion ? 1.0 : (animating ? 1.06 : 0.94))
                .opacity(
                    reduceMotion
                        ? style.staticOpacity
                        : (animating ? style.peakOpacity : style.restingOpacity)
                )
                .blendMode(style.blendMode)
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

    /// Draws a breathing ring behind this view to draw attention to it (e.g. a
    /// primary CTA on an otherwise-quiet screen), using a `Capsule` silhouette to
    /// match a prominent / glass button. Pass the current Reduce Motion flag;
    /// under it the ring renders as a static rim instead of pulsing. Pass a
    /// `style` to change the ring's color / weight / brightness (default
    /// ``AttentionPulseStyle/subtle``; use ``AttentionPulseStyle/prominent`` for
    /// a bright glow over dark media).
    func attentionPulse(
        reduceMotion: Bool,
        style: AttentionPulseStyle = .subtle
    ) -> some View {
        attentionPulse(reduceMotion: reduceMotion, in: Capsule(), style: style)
    }

    /// Variant of ``attentionPulse(reduceMotion:style:)`` whose ring matches an
    /// arbitrary control silhouette (e.g. a `RoundedRectangle`).
    func attentionPulse(
        reduceMotion: Bool,
        in shape: some Shape,
        style: AttentionPulseStyle = .subtle
    ) -> some View {
        modifier(AttentionPulseModifier(reduceMotion: reduceMotion, ringShape: shape, style: style))
    }
}
