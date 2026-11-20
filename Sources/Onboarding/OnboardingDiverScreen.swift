import Diver
import Models
import SharedUI
import SwiftUI

/// The tour's page after the companion is met: "Meet Pixfin", the cartoon diver who drops in on
/// the tank to celebrate the companion's milestones, waving and greeting the companion by name
/// ("Hi Pip! I'm Pixfin, your diving buddy."), with one sentence under it saying what it does.
/// Pixfin is the app's own name and the diver is the app's face; this page is where the app
/// introduces it, so it is "Pixfin, your diving buddy" here and just "Pixfin" everywhere after.
///
/// **Why it is here.** The reader meets a character who will celebrate their companion with them,
/// right after meeting the companion and before the questions and the price. Every promise on the
/// page is a visit the tank really makes: the diver peeks in when the daily goal is met, at each
/// new stage, and on the day the companion is grown up.
///
/// **The entrance**: on the way forward, a beat after the push lands, the diver rises into place,
/// and only then does its line come in a word at a time (`DiverWithLine`'s reveal). Under Reduce
/// Motion it does not rise but fades in, its line drawn whole. A return to the page, VoiceOver and
/// the snapshot suites (with the creature scenes off) get it in place, its line whole. Nothing
/// waits on the entrance: Continue is the shell's and never dimmed (`OnboardingStepControls`).
///
/// **VoiceOver** reads the title as a header, where focus lands on arrival as on the neighbouring
/// pages, then the diver once ("Pixfin, your diving buddy, waving"), then its line whole, then
/// the sentence.
///
/// **No name kept** - a state the tour cannot reach, since the naming page's Continue waits for a
/// name - draws the diver waving without a line, since its greeting is to the companion by name,
/// and the sentence's no-name copy.
///
/// **Laid out like the how-it-helps page**: the title at the top leading edge
/// (`OnboardingPageHeader`), the diver and the sentence centred in the room left, scrolling when
/// there is none.
struct OnboardingDiverScreen: View {

    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    /// Whether the reader arrived going forward with VoiceOver off: the case the diver makes its
    /// entrance in, the creature scenes' switch allowing.
    let arrivesForward: Bool
    let reduceMotion: Bool
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// Off in the snapshot suites, where the diver is drawn in place with its line whole, as its
    /// own idle motion stops with the same switch.
    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled

    /// Whether the diver has made its entrance. Starts true when there is none to make.
    @State private var hasEntered: Bool

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the shell that builds this screen.
    init(
        name: String?,
        arrivesForward: Bool,
        reduceMotion: Bool,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    ) {
        self.name = name
        self.arrivesForward = arrivesForward
        self.reduceMotion = reduceMotion
        self.focusedStep = focusedStep
        self._hasEntered = State(initialValue: !arrivesForward)
    }

    /// Whether the diver makes its entrance on this arrival.
    private var entersOnArrival: Bool {
        arrivesForward && scenesEnabled
    }

    var body: some View {
        GeometryReader { viewport in
            let contentWidth = Self.contentWidth(forPageWidth: viewport.size.width)
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingPageHeader(
                        title: Text("Onboarding.Diver.Title", bundle: .module),
                        subtitle: nil,
                        step: .diver,
                        focusedStep: focusedStep
                    )

                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                    VStack(alignment: .leading, spacing: Self.sentenceGap) {
                        diver(contentWidth: contentWidth)
                        sentence
                    }
                    .frame(width: contentWidth)

                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left under
                // the title and the diver sits in the middle of it. Taller, at a large text size,
                // and the page scrolls.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .task { await enter() }
    }

    // MARK: The diver

    @ViewBuilder
    private func diver(contentWidth: CGFloat) -> some View {
        let diverWidth = Self.diverWidth(forContentWidth: contentWidth)
        let inPlace = hasEntered || !entersOnArrival
        Group {
            if let name {
                DiverWithLine(
                    line: .greeting(name: name),
                    appearance: .default,
                    pose: .wave,
                    expression: .happy,
                    reveals: entersOnArrival,
                    diverWidth: diverWidth,
                    diverAccessibilityLabel: diverLabel,
                    revealDelay: Self.lineDelay
                )
            } else {
                DiverView(
                    appearance: .default,
                    pose: .wave,
                    expression: .happy,
                    accessibilityLabel: diverLabel
                )
                .frame(width: diverWidth)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        // Rises from below into its place, which the layout keeps for it from the start, so
        // nothing else on the page moves as it arrives. Under Reduce Motion it only fades in.
        .offset(y: inPlace || reduceMotion ? 0 : Self.riseDistance)
        .opacity(inPlace ? 1 : 0)
        .accessibilityIdentifier(AccessibilityID.Onboarding.diver)
    }

    /// "Pixfin, your diving buddy, waving": the diver described once, before what it says.
    private var diverLabel: Text {
        Text("Onboarding.Diver.Accessibility.Diver", bundle: .module)
    }

    /// What the buddy does, in the name the tour kept. The name is the reader's own text, so it
    /// goes in as an argument, never as part of a key.
    private var sentence: some View {
        Group {
            if let name {
                Text("Onboarding.Diver.Sentence \(name)", bundle: .module)
            } else {
                Text("Onboarding.Diver.Sentence.NoName", bundle: .module)
            }
        }
        .font(.body)
        .sceneOverlayForegroundStyle(secondary: true)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The diver's entrance: a beat after the push lands, it rises (or fades) into place. Leaving
    /// the page inside that beat cancels it.
    private func enter() async {
        guard entersOnArrival, !hasEntered else { return }
        do {
            try await Task.sleep(for: OnboardingTypewriter.leadIn)
        } catch {
            return
        }
        withAnimation(reduceMotion
            ? .easeOut(duration: Self.fadeDuration)
            : .spring(duration: Self.riseDuration, bounce: 0.25)
        ) {
            hasEntered = true
        }
    }

    // MARK: Metrics

    /// The width the diver and the sentence share: the page's, less its margins, held to a card's
    /// width on an iPad, where the full width would push the line far from the title.
    static func contentWidth(forPageWidth width: CGFloat) -> CGFloat {
        min(max(0, width - 2 * OnboardingQuestionMetrics.horizontalMargin), maxContentWidth)
    }

    /// The diver's canvas: a little under half the content's width, so it is the page's picture
    /// and its line still has a little over half beside it, on the smallest phone (about 150 pt
    /// for the diver and 170 pt for the line) as on an iPad (capped at 260 pt).
    static func diverWidth(forContentWidth width: CGFloat) -> CGFloat {
        min(width * 0.46, maxDiverWidth)
    }

    static let maxContentWidth: CGFloat = 560
    static let maxDiverWidth: CGFloat = 260
    /// Between the diver with its line and the sentence under them.
    static let sentenceGap: CGFloat = 24
    /// How far below its place the diver starts its rise.
    static let riseDistance: CGFloat = 80
    /// The rise, and the fade that stands for it under Reduce Motion.
    static let riseDuration = 0.7
    static let fadeDuration = 0.4
    /// How long after the page appears the line's first word comes in: the push and its beat,
    /// then the rise.
    static let lineDelay: Duration = OnboardingTypewriter.leadIn + .seconds(riseDuration)
}
