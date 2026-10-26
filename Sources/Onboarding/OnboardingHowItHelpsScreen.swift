import Models
import SharedUI
import SwiftUI

/// The tour's eighth page: "Here's how Pip helps", then a card for each obstacle the reader
/// ticked on the page before, saying what Pixfin does about it. The reference app's
/// "Designed to help you stay on track", made the reader's own: every card answers something
/// they said.
///
/// **Every card is something the app does**, never a promise it would like to make: walk
/// reminders at a time the reader picks, and the widget and the watch; a plan about five
/// minutes longer than the reader's usual walk, which is the daily goal's 500 steps at 100 a
/// minute; steps counted wherever they are taken; a new growth stage, and the journey's
/// scenery shifting as the steps come in; no streak, since a day missed loses nothing; and a
/// plan set from the reader's own week that moves with it; and a companion that grows with
/// steps, giving the reader a reason to trade scrolling for a short walk. A card for something
/// the app does not do does not belong here.
///
/// **In the obstacle page's order**, whatever order the obstacles were ticked in, read back
/// from the answers (`OnboardingFeature.State.keptObstacles`). The page is on the reader's
/// path only once there is at least one (`OnboardingFlow.isOnPath`), so it never opens empty.
///
/// **Laid out like a question page, with the cards where the options go**: the title at the
/// top leading edge (`OnboardingPageHeader`), then the cards centred in the room left, and
/// scrolling when there is none - seven cards under a long name outgrow most phones. The cards
/// are the question rows' glass over the water without the rows' marks, since they are not
/// choices.
///
/// **Its Continue is the shell's**, in the pinned bar, and never disabled: the page asks for
/// nothing (`OnboardingStepControls`).
struct OnboardingHowItHelpsScreen: View {

    /// The obstacles the tour kept, in the obstacle page's order: a card each.
    let obstacles: [OnboardingProfile.Obstacle]
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingPageHeader(
                        title: title,
                        subtitle: nil,
                        step: .howItHelps,
                        focusedStep: focusedStep
                    )

                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                    cards

                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left
                // under the title and the cards sit in the middle of it. Taller, with many
                // cards or a large text size, and the page scrolls.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Every obstacle ticked puts seven cards under the title, which by estimate outgrows
            // every phone, the largest barely. A card wholly below the pinned bar shows nothing
            // of itself, so this is what says it is there. A page that fits - one to four
            // cards, on most phones - has no indicator to flash.
            .scrollIndicatorsFlash(onAppear: true)
        }
    }

    private var cards: some View {
        VStack(spacing: OnboardingQuestionMetrics.rowSpacing) {
            ForEach(obstacles, id: \.self) { obstacle in
                OnboardingHowItHelpsCard(
                    symbol: obstacle.helpSymbol,
                    line: obstacle.helpLine,
                    sentence: obstacle.helpSentence(name: name)
                )
                .accessibilityIdentifier(obstacle.helpCardAccessibilityID)
            }
        }
    }

    /// "Here's how Pip helps", or how Pixfin helps with no name kept. The name is the reader's
    /// own text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.HowItHelps.Title.NoName", bundle: .module) }
        return Text("Onboarding.HowItHelps.Title \(name)", bundle: .module)
    }
}

/// One card on the how-it-helps page: a symbol in a disc, a bold line and one sentence, on the
/// question rows' clear glass over the water.
///
/// **Not a button, and with no mark.** It answers something the reader said rather than
/// asking them anything, so nothing about it may read as a choice: no mark at its end, and the
/// thin stroke of a row not chosen rather than the chosen row's accent one.
///
/// **One element to VoiceOver**, its line and its sentence read together. The symbol is
/// decorative: the line says what it would.
///
/// **A little narrower at its leading edge than a question row** - a 40 pt disc and a 12 pt
/// gap, where a row has 44 and 16 - so the longest English lines ("A plan that starts where
/// you are", 252 pt in the headline font) stay on one line from a 390 pt phone up, where a
/// row's metrics would drop one word onto a second.
struct OnboardingHowItHelpsCard: View {

    let symbol: String
    let line: Text
    let sentence: Text

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 40, height: 40)
                // The question rows' disc, so the answers look like they belong to the
                // questions the reader has just answered.
                .background(Circle().fill(.quaternary))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                line
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                sentence
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sceneOverlayForegroundStyle()
        .padding(16)
        .glassSurface(in: shape, clear: true)
        .overlay {
            shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - What each card says

extension OnboardingProfile.Obstacle {

    /// The SF Symbol leading the obstacle's card: the answer's, where the obstacles page's row
    /// wore the obstacle's. A bell where that row had a bell struck through, a house for the
    /// weather, a timer for the few minutes, and so on.
    var helpSymbol: String {
        switch self {
        case .forget:     "bell.fill"
        case .busy:       "timer"
        case .scrolling:  "figure.walk"
        case .weather:    "house.fill"
        case .boring:     "sparkles"
        case .motivation: "heart.fill"
        case .start:      "chart.line.uptrend.xyaxis"
        }
    }

    /// The card's bold line: what Pixfin does about the obstacle, in a few words.
    @MainActor var helpLine: Text {
        switch self {
        case .forget:     Text("Onboarding.HowItHelps.Forget.Line", bundle: .module)
        case .busy:       Text("Onboarding.HowItHelps.Busy.Line", bundle: .module)
        case .scrolling:  Text("Onboarding.HowItHelps.Scrolling.Line", bundle: .module)
        case .weather:    Text("Onboarding.HowItHelps.Weather.Line", bundle: .module)
        case .boring:     Text("Onboarding.HowItHelps.Boring.Line", bundle: .module)
        case .motivation: Text("Onboarding.HowItHelps.Motivation.Line", bundle: .module)
        case .start:      Text("Onboarding.HowItHelps.Start.Line", bundle: .module)
        }
    }

    /// The card's sentence. Five of them say the companion's name, and "your companion" in its
    /// place with no name kept (`nil`); the two about the plan never say it.
    @MainActor func helpSentence(name: String?) -> Text {
        switch self {
        case .forget:
            guard let name else { return Text("Onboarding.HowItHelps.Forget.Sentence.NoName", bundle: .module) }
            return Text("Onboarding.HowItHelps.Forget.Sentence \(name)", bundle: .module)
        case .busy:
            return Text("Onboarding.HowItHelps.Busy.Sentence", bundle: .module)
        case .scrolling:
            guard let name else { return Text("Onboarding.HowItHelps.Scrolling.Sentence.NoName", bundle: .module) }
            return Text("Onboarding.HowItHelps.Scrolling.Sentence \(name)", bundle: .module)
        case .weather:
            guard let name else { return Text("Onboarding.HowItHelps.Weather.Sentence.NoName", bundle: .module) }
            return Text("Onboarding.HowItHelps.Weather.Sentence \(name)", bundle: .module)
        case .boring:
            guard let name else { return Text("Onboarding.HowItHelps.Boring.Sentence.NoName", bundle: .module) }
            return Text("Onboarding.HowItHelps.Boring.Sentence \(name)", bundle: .module)
        case .motivation:
            guard let name else { return Text("Onboarding.HowItHelps.Motivation.Sentence.NoName", bundle: .module) }
            return Text("Onboarding.HowItHelps.Motivation.Sentence \(name)", bundle: .module)
        case .start:
            return Text("Onboarding.HowItHelps.Start.Sentence", bundle: .module)
        }
    }

    /// The card's accessibility id: `onboarding.how-it-helps.card.<obstacle>`, the obstacle's
    /// option id hyphenated, as its row's is on the page before.
    var helpCardAccessibilityID: String {
        AccessibilityID.Onboarding.howItHelpsCard(optionID.kebabCased)
    }
}
