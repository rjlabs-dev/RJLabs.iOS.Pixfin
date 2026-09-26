import CreatureSimulation
import Models
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The page after the plan on a new reader's path: "Pixfin is made for walkers like you", over
/// the companion they chose and named, grown up, with a gold star above its trailing shoulder.
/// A second after the page arrives Apple's own rating dialog opens over it - asked for by the
/// reducer's move onto the page, never by anything on it (`OnboardingFeature.openRatingPage`).
///
/// **The page asks for nothing itself.** It sets the mood, and the dialog asks. No star average,
/// no ratings or user count, no testimonial, since none of them would be true; and no copy
/// telling the reader to tap a star, since the system may show nothing - at most three times a
/// year, never once the reader has turned the requests off, never in TestFlight. The star is the
/// page's only hint of what comes next. Its Continue, in the shell's pinned bar, is enabled
/// throughout and never waits for the dialog.
///
/// **The companion grown up**, because the plan page before it has just said how soon walking
/// gets it there; the commit page after it, and the paywall's free week after that, show the same
/// companion on its first day, in the tank the reader fills.
/// It swims in the page's water on the tank's own motion, answers a tap and a double tap with the
/// tank's reactions, which count as `onboarding_creature_tapped` with this page's step, and
/// cheers once as the page lands: the loop-the-loop the tank plays for a met daily goal.
///
/// **Laid out like the meet page** (`OnboardingMeetLayout`): the picture above a centred title
/// and line, one block centred in the page, the creature giving way to the copy and dropped at
/// accessibility text sizes, the star going with it. It scrolls only where it must.
///
/// **Reduce Motion**: no cheer, and the star is simply there.
struct OnboardingRatingScreen: View {

    /// The companion the tour kept, drawn at its last growth stage. `nil` only for a page opened
    /// without one, which the tour never does: it draws no creature and no star.
    let companion: Species?
    let reduceMotion: Bool
    /// The height of the screen the tour gets, its safe areas left out, which grows the picture
    /// on an iPad as it grows the meet page's.
    let screenHeight: CGFloat
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The cheer handed to the creature once the page has landed: `nil` until then, and for good
    /// under Reduce Motion.
    @State private var cheer: CreatureShowcaseView.Cue?

    enum Metrics {
        /// The star's point size on a phone, grown with the picture on an iPad.
        static let starSize: CGFloat = 40
        /// Where the star sits against the top trailing corner of the creature's frame, as a
        /// share of its size: a little in from the corner, and lifted clear of the creature but
        /// for a tenth of itself, so it reads as above the shoulder rather than on it.
        static let starShift = CGSize(width: 0.2, height: -0.9)
    }

    /// Spelled out because the private state and environment above would otherwise make the
    /// memberwise initializer private, out of reach of the shell that builds the page.
    init(
        companion: Species?,
        reduceMotion: Bool,
        screenHeight: CGFloat,
        onCreatureGesture: @escaping @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    ) {
        self.companion = companion
        self.reduceMotion = reduceMotion
        self.screenHeight = screenHeight
        self.onCreatureGesture = onCreatureGesture
        self.focusedStep = focusedStep
    }

    var body: some View {
        GeometryReader { viewport in
            // The meet page's two branches, for its reason: a scroll view clips its content, and
            // the creature's scene draws well past its own frame. By the time the page has to
            // scroll, the creature has given its room up.
            ViewThatFits(in: .vertical) {
                page(height: viewport.size.height)
                ScrollView {
                    page(height: viewport.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .task { await cheerOnceLanded() }
    }

    private func page(height: CGFloat) -> some View {
        OnboardingMeetLayout(
            pageHeight: height,
            creature: creatureSize,
            pictureScale: pictureScale
        ) {
            picture
            copy
        }
    }

    /// What the screen's height asks the picture to grow by: 1 on every phone.
    private var pictureScale: CGFloat {
        OnboardingPitchArt.Metrics.pictureScale(forPageHeight: screenHeight)
    }

    // MARK: The creature

    /// The creature the page draws, or `nil` for none: no companion, or an accessibility text
    /// size, where the page needs every point for its copy.
    private var creature: CreatureShowcaseView.Creature? {
        guard !dynamicTypeSize.isAccessibilitySize, let companion else { return nil }
        return OnboardingShowcase.ratingCreature(for: companion)
    }

    /// The creature's size on a phone, before the page's room is counted, or `.zero` for none -
    /// a sprite that has not shipped included.
    private var creatureSize: CGSize {
        guard
            let creature,
            let sprite = CreatureSpriteAtlas.spriteImage(for: creature.species, stage: creature.stage)
        else { return .zero }
        return OnboardingMeetLayout.creatureSize(forSprite: sprite.size)
    }

    /// The star's point size: `Metrics.starSize`, grown with the picture on an iPad.
    private var starSize: CGFloat {
        Metrics.starSize * max(1, pictureScale)
    }

    /// The creature in the page's water, its canvas exactly the size the layout gives it, its
    /// scene reaching past that by the room its reactions need, and the star over its trailing
    /// shoulder.
    ///
    /// **Drawn only once the layout gives it a size**, the meet page's rule: the layout's zero is
    /// a creature that has given its room up, and the star goes with it.
    private var picture: some View {
        GeometryReader { proxy in
            if let creature, proxy.size.width > 0, proxy.size.height > 0 {
                OnboardingCreatureCanvas(
                    creatures: [creature],
                    room: OnboardingMeetLayout.motionRoom(forCreature: proxy.size),
                    reduceMotion: reduceMotion,
                    cue: cheer,
                    onGesture: onCreatureGesture
                )
                .overlay(alignment: .topTrailing) {
                    OnboardingRatingStar(size: starSize, reduceMotion: reduceMotion)
                        .offset(
                            x: starSize * Metrics.starShift.width,
                            y: starSize * Metrics.starShift.height
                        )
                }
            }
        }
        // Decorative to VoiceOver, as the meet page's picture is: a touch plays a reaction as a
        // delight, and the copy says in words what the page is.
        .accessibilityHidden(true)
    }

    /// Hands the creature its cheer once the push onto the page has landed, so the cheer plays
    /// on a page the reader is looking at rather than on one still sliding in. Never under
    /// Reduce Motion, which the cheer's loop would be motion for.
    private func cheerOnceLanded() async {
        guard !reduceMotion, cheer == nil else { return }
        try? await Task.sleep(for: .seconds(OnboardingScreenContent.moveDuration))
        guard !Task.isCancelled else { return }
        cheer = CreatureShowcaseView.Cue(id: 1, reaction: .loop)
    }

    // MARK: The copy

    /// The headline and the line under it, centred: the meet page's copy. Neither says the
    /// companion's name, so neither has a no-name form.
    private var copy: some View {
        VStack(spacing: 12) {
            Text("Onboarding.Rating.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, OnboardingMeetLayout.Metrics.horizontalMargin)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .rating)

            // Why a rating matters, and nothing asking for one: the paywall's "Support an indie
            // developer" row already says who makes the app.
            Text("Onboarding.Rating.Line", bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, OnboardingMeetLayout.Metrics.subtitleMargin)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - The star

/// The rating page's gold star, just above the companion's trailing shoulder: the page's only
/// hint of what comes next. It pops in with a spring as the page lands, then catches the light
/// every few seconds. Under Reduce Motion it is simply there.
///
/// **Decorative**: hidden from VoiceOver with the picture it sits on, and it takes no taps, so a
/// touch on the creature under it still reaches the creature's scene.
///
/// **Its gold is a colorset** (`Onboarding.Rating.Star`), with a Light and a Dark variant, never
/// a colour written in code.
struct OnboardingRatingStar: View {

    /// The symbol's point size.
    let size: CGFloat
    let reduceMotion: Bool

    /// Whether the star has popped in: once the push onto the page has landed, and from the
    /// start under Reduce Motion.
    @State private var hasLanded = false

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the page.
    init(size: CGFloat, reduceMotion: Bool) {
        self.size = size
        self.reduceMotion = reduceMotion
    }

    /// The spring the star pops in on: quick, with a little overshoot.
    static let popAnimation: Animation = .spring(duration: 0.5, bounce: 0.45)

    var body: some View {
        let shown = reduceMotion || hasLanded
        glinting
            .scaleEffect(shown ? 1 : 0.2)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task { await popInOnceLanded() }
    }

    /// Pops the star in once the push onto the page has landed, the moment the creature cheers.
    /// Nothing under Reduce Motion, where it was there from the start.
    private func popInOnceLanded() async {
        guard !reduceMotion, !hasLanded else { return }
        try? await Task.sleep(for: .seconds(OnboardingScreenContent.moveDuration))
        guard !Task.isCancelled else { return }
        withAnimation(Self.popAnimation) { hasLanded = true }
    }

    private var gold: Color {
        Color("Onboarding.Rating.Star", bundle: .module)
    }

    private var star: some View {
        Image(systemName: "star.fill")
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(gold)
            // A soft halo in its own gold, which separates it from bright water and reads as a
            // glow on dark.
            .shadow(color: gold.opacity(0.6), radius: size * 0.3)
    }

    /// The star, catching the light every few seconds: a long rest, a quick brightening swell,
    /// and an easy return. Keyframes rather than phases, so the rest is a real stretch of time
    /// on the timeline rather than a phase change with nothing to animate. Still under Reduce
    /// Motion.
    @ViewBuilder
    private var glinting: some View {
        if reduceMotion {
            star
        } else {
            star.keyframeAnimator(initialValue: Glint(), repeating: true) { content, glint in
                content
                    .scaleEffect(glint.scale)
                    .brightness(glint.brightness)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    LinearKeyframe(1, duration: Glint.restSeconds)
                    CubicKeyframe(Glint.peakScale, duration: Glint.riseSeconds)
                    CubicKeyframe(1, duration: Glint.fallSeconds)
                }
                KeyframeTrack(\.brightness) {
                    LinearKeyframe(0, duration: Glint.restSeconds)
                    CubicKeyframe(Glint.peakBrightness, duration: Glint.riseSeconds)
                    CubicKeyframe(0, duration: Glint.fallSeconds)
                }
            }
        }
    }

    /// What a glint animates: the star swelling a little and brightening as it catches the light.
    struct Glint {
        var scale: CGFloat = 1
        var brightness: Double = 0

        /// How long the star rests between two glints.
        static let restSeconds: Double = 3
        /// The quick swell as it catches the light, and the easier return.
        static let riseSeconds: Double = 0.25
        static let fallSeconds: Double = 0.6
        /// How far it swells and brightens at the glint's peak.
        static let peakScale: CGFloat = 1.12
        static let peakBrightness: Double = 0.25
    }
}
