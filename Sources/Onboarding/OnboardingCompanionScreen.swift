import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The tour's second page: "Who will you walk with?" over the carousel of every
/// creature, each in a tank of its own, and the reader choosing one. The first real
/// decision in the tour, and the one that makes the rest of it about someone.
///
/// **It is the paywall's carousel, not a second one** (`CreatureCarouselView`): the same
/// tanks, water, name plaques, morph cycling, drift, ring and check, and the same one
/// adjustable element to VoiceOver. A reader who chooses here meets no carousel on the
/// paywall after the tour - it opens on the prices, with this choice on its purchase
/// button - so the two pages never ask the question twice.
///
/// **Laid out like a question page, with the row where the options go**: the title at the
/// top leading edge and the line under it (`OnboardingPageHeader`), then the row centred in
/// the room left. The row runs edge to edge rather than inside the page's margins, since a
/// tank cut off at the screen's edge is what says there is more to scroll to. Its tanks
/// are a third of the whole screen's height, as on the paywall.
///
/// **Its Continue is the shell's**, in the pinned bar, disabled until a tank is chosen and
/// carrying the chosen creature's disc once one is (`OnboardingStepControls`).
struct OnboardingCompanionScreen: View {

    /// The creature chosen, whose tank wears the ring.
    let chosenSpeciesID: Species.ID?
    let reduceMotion: Bool
    /// Whether this page is the one showing, which the carousel's drift waits on. The
    /// shell mounts only the page on screen, so it holds while this page is up; it is
    /// passed rather than assumed because the carousel takes it from both pages that
    /// draw it, and the paywall's pager keeps its neighbours alive.
    let isActive: Bool
    /// The height of the whole screen the tour fills, safe areas included, which the
    /// row's tanks are a third of.
    let screenHeight: CGFloat
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let onChoose: @MainActor (Species) -> Void

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingPageHeader(
                        title: Text("Onboarding.Companion.Title", bundle: .module),
                        subtitle: Text("Onboarding.Companion.Subtitle", bundle: .module),
                        step: .companion,
                        focusedStep: focusedStep,
                        // "Tap" is the wrong instruction for someone who double-taps: the
                        // row tells VoiceOver how to choose itself.
                        hidesSubtitleFromVoiceOver: true
                    )
                    .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)

                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                    CreatureCarouselView(
                        screenHeight: screenHeight,
                        reduceMotion: reduceMotion,
                        isActive: isActive,
                        chosenSpeciesID: chosenSpeciesID,
                        accessibilityID: AccessibilityID.Onboarding.companionCarousel,
                        onChoose: onChoose
                    )

                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left
                // under the title and the row sits in the middle of it. Taller, at the
                // largest text sizes, and the page scrolls.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
