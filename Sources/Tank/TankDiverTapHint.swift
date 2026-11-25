import Diver
import SharedUI
import SwiftUI

// MARK: - The tap tip's ghost finger

/// The tap tip's hint: once the tip's line ("Psst! Tap me any time…") has come in whole, a
/// translucent fingertip fades in over the resting diver's helmet, taps its faceplate once - a
/// single tap is all a tap on the diver takes - and fades away. On the touch the diver squashes a
/// little toward the edge it stands on and springs back, and a thin ring ripples out from the
/// fingertip once. It plays once, with the tip, which is said once ever; nothing repeats or
/// pulses after it.
///
/// Under Reduce Motion the finger fades in resting on the faceplate and fades out: no press, no
/// squash, no ring. Decorative to VoiceOver, which reads the tip's line, and it takes no touch.
struct TankDiverTapHint: View {

    /// Where the finger is, frame by frame.
    struct Values: Equatable, Sendable {
        /// The finger's opacity.
        var opacity = 0.0
        /// How far the finger hovers off the faceplate: 1 up and away, 0 touching.
        var hover = 1.0
        /// The finger's scale: a little smaller while it presses.
        var press = 1.0
        /// The ring's spread from the touch, 0 to 1; nothing drawn at either end.
        var ring = 0.0
        /// The diver's squash on the touch, 0 to 1.
        var squash = 0.0
    }

    /// How long after the tip's line has come in whole the finger appears: a beat to read it.
    nonisolated static let lead = 0.3
    /// How long the finger is up, from fading in to gone.
    nonisolated static let duration = 1.2
    /// When the fingertip touches the faceplate, from its start.
    nonisolated static let touch = 0.5

    /// How long a line of `words` takes to come in whole on the tank: the diver's arrival, which
    /// its reveal waits for, a frame, and its words.
    nonisolated static func lineIn(_ words: RevealedWords) -> Duration {
        TankFeature.diverArrival + .milliseconds(32) + .seconds(words.revealDuration)
    }

    /// The finger's timeline, from nothing to nothing.
    @KeyframesBuilder<Values>
    nonisolated static func keyframes() -> some Keyframes<Values> {
        KeyframeTrack(\.opacity) {
            LinearKeyframe(1, duration: 0.25)
            LinearKeyframe(1, duration: 0.65)
            LinearKeyframe(0, duration: 0.3)
        }
        KeyframeTrack(\.hover) {
            LinearKeyframe(1, duration: 0.25)
            CubicKeyframe(0, duration: touch - 0.25)
            LinearKeyframe(0, duration: 0.08)
            CubicKeyframe(1, duration: 0.3)
        }
        KeyframeTrack(\.press) {
            LinearKeyframe(1, duration: touch - 0.1)
            CubicKeyframe(0.86, duration: 0.1)
            LinearKeyframe(0.86, duration: 0.08)
            CubicKeyframe(1, duration: 0.2)
        }
        KeyframeTrack(\.ring) {
            LinearKeyframe(0, duration: touch)
            CubicKeyframe(1, duration: 0.55)
        }
        KeyframeTrack(\.squash) {
            LinearKeyframe(0, duration: touch)
            CubicKeyframe(1, duration: 0.07)
            SpringKeyframe(0, duration: 0.45, spring: .bouncy)
            // The bounce is still going when its keyframe ends: brought to rest by the time the
            // finger is gone, so the diver does not snap back when the hint is taken down.
            LinearKeyframe(0, duration: duration - touch - 0.07 - 0.45)
        }
    }

    /// How far the diver squashes on the touch: wider and shorter by these shares.
    nonisolated static let squashWidth = 0.04
    nonisolated static let squashHeight = 0.06

    let values: Values
    /// The diver's canvas width, which the finger is sized and placed by.
    let canvasWidth: CGFloat
    let reduceMotion: Bool

    /// `nonisolated` so the diver's keyframe animator, whose content closure is `Sendable`, can
    /// build it: it only stores values.
    nonisolated init(values: Values, canvasWidth: CGFloat, reduceMotion: Bool) {
        self.values = values
        self.canvasWidth = canvasWidth
        self.reduceMotion = reduceMotion
    }

    var body: some View {
        let viewport = DiverReach.viewport(canvasWidth: canvasWidth)
        let radius = viewport.radius
        // On the faceplate's lower right, clear of the eyes, so the face still shows.
        let contact = CGPoint(
            x: viewport.centre.x + radius * 0.3,
            y: viewport.centre.y + radius * 0.4
        )
        let size = radius * 2.3
        let moves = reduceMotion ? 0.0 : 1.0
        let hover = values.hover * moves * radius * 0.9
        let ring = values.ring * moves
        ZStack(alignment: .topLeading) {
            if ring > 0, ring < 1 {
                let diameter = radius * (0.5 + 1.6 * ring)
                Circle()
                    .stroke(.white.opacity(0.85 * (1 - ring)), lineWidth: max(1.5, radius * 0.08))
                    .frame(width: diameter, height: diameter)
                    .position(contact)
            }
            Image(systemName: "hand.point.up.left.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.9))
                .shadow(color: .black.opacity(0.35), radius: radius * 0.12, y: radius * 0.05)
                .frame(width: size, height: size)
                .scaleEffect(1 - (1 - values.press) * moves, anchor: Self.fingertip)
                // The glyph's fingertip, not its frame's corner, lands on the contact point.
                .offset(
                    x: contact.x - size * Self.fingertip.x + hover,
                    y: contact.y - size * Self.fingertip.y + hover
                )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(values.opacity)
        // Placed on the diver's canvas, which is drawn left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where the fingertip is in the `hand.point.up.left.fill` glyph's square frame.
    private static let fingertip = UnitPoint(x: 0.14, y: 0.06)
}
