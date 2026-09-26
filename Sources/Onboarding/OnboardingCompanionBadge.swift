import Models
import SharedUI
import SwiftUI

/// The companion's face in a small circle: its hero art on the tour's clear glass, with a thin
/// stroke. The meet page's bar draws it as its thumb, and the top band as the disc it keeps on the
/// question pages (`OnboardingCompanionBadge`), so the two are one object at two sizes.
///
/// **A small circle takes the hero** rather than a growth-stage sprite: the hero is drawn to read
/// at that size, where a creature in profile would be a thin band across the disc. A creature with
/// no art yet draws its placeholder symbol.
///
/// **It takes no touch.** The meet page's bar under its thumb takes the drag, and the band's disc
/// is not a control.
struct OnboardingCompanionDisc: View {

    let species: Species
    let diameter: CGFloat

    var body: some View {
        Group {
            if let hero = species.image(.hero) {
                hero
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.system(size: Self.placeholderSize(for: diameter), weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .sceneOverlayForegroundStyle(secondary: true)
            }
        }
        .padding(Self.artInset(for: diameter))
        .frame(width: diameter, height: diameter)
        .glassSurface(in: Circle(), clear: true)
        .overlay {
            Circle().strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }

    /// How far the art keeps in from the rim: 5 pt on the meet page's 36 pt thumb, and the same
    /// share of the circle at any other size. Multiplied before it is divided, so the thumb's is
    /// exactly 5.
    static func artInset(for diameter: CGFloat) -> CGFloat {
        diameter * 5 / 36
    }

    /// The placeholder symbol's size: 15 pt on the 36 pt thumb, and the same share at any other.
    static func placeholderSize(for diameter: CGFloat) -> CGFloat {
        diameter * 5 / 12
    }
}

/// The companion's disc at the end of the top band on the question pages
/// (`OnboardingFlow.showsCompanionBadge`): the creature the reader named, in sight while they
/// answer, the way the second reference app's mascot sits at the end of its own bar taking
/// notes. It hops at every answer that changes.
///
/// **The hop** is keyed to `nudge` (`OnboardingFeature.State.companionNudge`), which moves only on
/// a real change: up to 1.15 times its size with a few degrees of tilt, then back on a spring,
/// about a third of a second in all. The tilt leans the other way at every other answer, so a
/// run of taps reads as the creature nodding along rather than one movement repeated. Nothing
/// plays on arrival, since an animator plays only when its trigger changes, and nothing under
/// Reduce Motion. No haptic: the rows' own selection tick already plays.
///
/// **Not a control, and nothing for VoiceOver**: the page titles say the name where it matters.
/// It is hidden while VoiceOver runs rather than always, because an element hidden from
/// assistive technologies leaves the accessibility tree UI tests read as well, and they check
/// which pages draw it. In that tree it has no label, and it tells Switch Control, Voice Control
/// and Full Keyboard Access it takes no action, so none of them stops on it.
struct OnboardingCompanionBadge: View {

    let badge: OnboardingTopBar.Badge

    /// The disc's diameter, inside the band's 52 pt: a little under the back arrow's 44 pt.
    static let diameter: CGFloat = 40

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    /// What a hop animates: the disc swelling and leaning, and its shape.
    struct Hop {
        var scale: CGFloat = 1
        var tilt: Angle = .zero

        static let peakScale: CGFloat = 1.15
        static let tiltDegrees: Double = 6
        /// The quick rise to the peak.
        static let riseSeconds: Double = 0.1
        /// The spring back to rest, which takes the rest of the third of a second.
        static let settle = Spring(duration: 0.25, bounce: 0.35)
    }

    var body: some View {
        hopping
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier(AccessibilityID.Onboarding.companionBadge)
            .accessibilityRespondsToUserInteraction(false)
            .accessibilityHidden(voiceOverEnabled)
    }

    @ViewBuilder
    private var hopping: some View {
        let disc = OnboardingCompanionDisc(species: badge.species, diameter: Self.diameter)
        if badge.reduceMotion {
            disc
        } else {
            let tilt = Angle.degrees(badge.nudge.isMultiple(of: 2) ? Hop.tiltDegrees : -Hop.tiltDegrees)
            disc.keyframeAnimator(initialValue: Hop(), trigger: badge.nudge) { content, hop in
                content
                    .scaleEffect(hop.scale)
                    .rotationEffect(hop.tilt)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(Hop.peakScale, duration: Hop.riseSeconds)
                    SpringKeyframe(1, spring: Hop.settle)
                }
                KeyframeTrack(\.tilt) {
                    CubicKeyframe(tilt, duration: Hop.riseSeconds)
                    SpringKeyframe(.zero, spring: Hop.settle)
                }
            }
        }
    }
}
