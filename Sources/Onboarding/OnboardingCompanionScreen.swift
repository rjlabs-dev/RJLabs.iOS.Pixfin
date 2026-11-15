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
/// tank cut off at the screen's edge is what says there is more to scroll to - the screen's
/// edge, past the page's: under a folded Duo's side column too (`sideInsets`). Its tanks
/// are a third of the whole screen's height, as on the paywall.
///
/// **Its Continue is the shell's**, in the pinned bar, disabled until a tank is chosen and
/// carrying the chosen creature inside its right edge once one is (`OnboardingStepControls`).
///
/// **Its words type themselves in as it arrives**, as Brainrot's second page's do: the title a
/// letter at a time once the push has landed, then the line under it, each letter with a heavy
/// tap (`OnboardingTypedPageHeader`). The row is there throughout and can be tapped while they
/// type, but holds still until a second after the last letter lands and only then starts to
/// drift (`CreatureCarouselView.waitsToDrift`). On the way back to the page, and under Reduce Motion or
/// VoiceOver, the words are simply there and the row keeps its own hold.
struct OnboardingCompanionScreen: View {

    /// The creature chosen, whose tank wears the ring.
    let chosenSpeciesID: Species.ID?
    let reduceMotion: Bool
    /// Whether this page is the one showing, which the carousel's drift waits on. The
    /// shell mounts only the page on screen, so it holds while this page is up; it is
    /// passed rather than assumed because the carousel takes it from both pages that
    /// draw it, and the paywall's pager keeps its neighbours alive.
    let isActive: Bool
    /// Whether the title and the line under it type in on this arrival, or are simply there
    /// (`OnboardingTypewriter.typesOnArrival`), which the shell decides from the way the reader
    /// came and their settings.
    let typesHeader: Bool
    /// The height of the whole screen the tour fills, safe areas included, which the
    /// row's tanks are a third of.
    let screenHeight: CGFloat
    /// The screen's side safe areas, the folded Duo's column down the right, which the row runs
    /// on under while the words stay on the page.
    let sideInsets: OnboardingConceptGround.Outsets
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let onChoose: @MainActor (Species) -> Void

    /// Whether the words are all there, which the row waits on before it drifts: from the start on
    /// an arrival that draws them whole, and once the last letter lands on one that types them.
    @State private var wordsTyped: Bool

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the shell that builds the page.
    init(
        chosenSpeciesID: Species.ID?,
        reduceMotion: Bool,
        isActive: Bool,
        typesHeader: Bool,
        screenHeight: CGFloat,
        sideInsets: OnboardingConceptGround.Outsets = .init(),
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        onChoose: @escaping @MainActor (Species) -> Void
    ) {
        self.chosenSpeciesID = chosenSpeciesID
        self.reduceMotion = reduceMotion
        self.isActive = isActive
        self.typesHeader = typesHeader
        self.screenHeight = screenHeight
        self.sideInsets = sideInsets
        self.focusedStep = focusedStep
        self.onChoose = onChoose
        self._wordsTyped = State(initialValue: !typesHeader)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingTypedPageHeader(
                        titleKey: "Onboarding.Companion.Title",
                        subtitleKey: "Onboarding.Companion.Subtitle",
                        step: .companion,
                        focusedStep: focusedStep,
                        // "Tap" is the wrong instruction for someone who double-taps: the
                        // row tells VoiceOver how to choose itself.
                        hidesSubtitleFromVoiceOver: true,
                        // A size up from the other pages' lines, by product call: it is the
                        // one line telling the reader the tanks can be tapped.
                        subtitleFont: .title3,
                        types: typesHeader,
                        onTyped: { wordsTyped = true }
                    )
                    .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)

                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                    CreatureCarouselView(
                        screenHeight: screenHeight,
                        reduceMotion: reduceMotion,
                        isActive: isActive,
                        waitsToDrift: !wordsTyped,
                        chosenSpeciesID: chosenSpeciesID,
                        order: .onboarding,
                        accessibilityID: AccessibilityID.Onboarding.companionCarousel,
                        onChoose: onChoose
                    )
                    .padding(.leading, -sideInsets.leading)
                    .padding(.trailing, -sideInsets.trailing)

                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left
                // under the title and the row sits in the middle of it. Taller, at the
                // largest text sizes, and the page scrolls.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            // The scroll view's own clip would cut the row at the page's side; this one lets it
            // run on into the side safe areas and still cuts it above and below the page.
            .scrollClipDisabled()
            .clipShape(OnboardingSideOutsetClip(outsets: sideInsets, reachesVertically: false))
        }
    }
}
