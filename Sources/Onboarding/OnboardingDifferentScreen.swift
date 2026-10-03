import Models
import SharedUI
import SwiftUI

/// The tour's eleventh page: "Pixfin works differently", then two cards - what most step apps
/// do, and what Pixfin does instead - with three matching lines on each. The reference app's
/// without-and-with block on its results page, made the reader's own: the reasons they gave for
/// stopping another app lead both cards, set in the heavier weight.
///
/// **Every line on Pixfin's card is something the app does**: no streak to lose, since a day
/// missed takes nothing away; every step growing the companion; a walk reminder at a time the
/// reader picks, and the widget; steps read from Apple Health, with nothing to log; and a new
/// growth stage and a new place to swim as the steps come in. A line for something the app
/// does not do does not belong here.
///
/// **Which rows** (`OnboardingProfile.OtherAppsReason.differentRows`): every reason the reader
/// gave leads, in the page's order, topped up with the first others to three; without one - a
/// reader who answered no, whose reason page never came - the first three, none set apart. The
/// reasons are read back from the answers only while the yes that asked for them stands
/// (`OnboardingFeature.State.keptOtherAppsReasons`).
///
/// **Laid out like the how-it-helps page**: the title at the top leading edge
/// (`OnboardingPageHeader`), then the two cards centred in the room left, and scrolling when
/// there is none. Its Continue is the shell's, in the pinned bar, and never disabled: the page
/// asks for nothing (`OnboardingStepControls`).
struct OnboardingDifferentScreen: View {

    /// The reasons the reader gave for stopping, in the reason page's order, which lead both
    /// cards in the heavier weight, or none for the page's first three, none of them set apart.
    let reasons: [OnboardingProfile.OtherAppsReason]
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingPageHeader(
                        title: Text("Onboarding.Different.Title", bundle: .module),
                        subtitle: nil,
                        step: .different,
                        focusedStep: focusedStep
                    )

                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                    cards

                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left
                // under the title and the cards sit in the middle of it. Taller, on the
                // smallest phones or at a large text size, and the page scrolls.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            // By estimate the second card runs past the pinned bar on an SE-sized phone in every
            // language, and on a 5.4-inch one in German, French and Italian; from a 6.1-inch
            // phone up the page fits. A page that fits has no indicator to flash.
            .scrollIndicatorsFlash(onAppear: true)
        }
    }

    private var cards: some View {
        let rows = OnboardingProfile.OtherAppsReason.differentRows(leadingWith: reasons)
        return VStack(spacing: OnboardingQuestionMetrics.rowSpacing) {
            OnboardingDifferentCard(
                side: .mostApps,
                title: Text("Onboarding.Different.MostApps", bundle: .module),
                lines: rows.map { row in
                    OnboardingDifferentCard.Line(id: row, text: row.mostAppsLine, isEmphasised: reasons.contains(row))
                }
            )
            .accessibilityIdentifier(AccessibilityID.Onboarding.differentMostApps)

            // The app's name is the same word in every language, so there is nothing for a
            // translator to do with it.
            OnboardingDifferentCard(
                side: .pixfin,
                title: Text(verbatim: "Pixfin"),
                lines: rows.map { row in
                    OnboardingDifferentCard.Line(id: row, text: row.pixfinLine(name: name), isEmphasised: reasons.contains(row))
                }
            )
            .accessibilityIdentifier(AccessibilityID.Onboarding.differentPixfin)
        }
    }
}

/// One card on the different page: a title, then a line for each reason the page draws, each
/// behind the card's mark - a cross on the card for most step apps, a check on Pixfin's.
///
/// **The marks are symbols, never colour alone.** The cross is in the secondary ink and the
/// check in the accent, but a reader who sees neither colour still reads which card is which
/// from the glyphs, and from the titles above them.
///
/// **The question rows' clear glass and thin stroke, with no mark at its end**, as the
/// how-it-helps page's cards have: it states something rather than asking, so nothing about it
/// may read as a choice.
///
/// **One element to VoiceOver**, its title and its lines read together. The marks are
/// decorative there: the title says whose lines they are.
struct OnboardingDifferentCard: View {

    /// Which of the two cards this is, which decides the mark in front of every line.
    enum Side: Hashable, Sendable {
        /// What most step apps do: a cross.
        case mostApps
        /// What Pixfin does instead: a check.
        case pixfin

        /// The SF Symbol in front of each line.
        var symbol: String {
            switch self {
            case .mostApps: "xmark"
            case .pixfin:   "checkmark"
            }
        }
    }

    /// One line on the card: what one reason says on this side.
    struct Line: Identifiable {
        let id: OnboardingProfile.OtherAppsReason
        let text: Text
        /// The reason the reader gave, which leads the card in the heavier weight.
        let isEmphasised: Bool
    }

    let side: Side
    let title: Text
    let lines: [Line]

    /// The marks' column, as wide on both cards whatever the glyph, so the lines on the two
    /// cards start at the same edge. Scaled with the text beside it.
    @ScaledMetric(relativeTo: .body) private var markWidth: CGFloat = 20

    /// Spelled out because the private metric above would otherwise make the memberwise
    /// initializer private, out of reach of the page.
    init(side: Side, title: Text, lines: [Line]) {
        self.side = side
        self.title = title
        self.lines = lines
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // A size above the lines, so a line set in the heavier weight - the reader's own
            // reason - never reads as a second title.
            title
                .font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
                #if DEBUG
                .modifier(CaptureMarker(id: AccessibilityID.Onboarding.differentTitle(card: cardID)))
                #endif

            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        mark
                        line.text
                            .font(line.isEmphasised ? .body.weight(.semibold) : .body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    #if DEBUG
                    .modifier(CaptureMarker(
                        id: AccessibilityID.Onboarding.differentLine(card: cardID, reason: line.id.rawValue),
                        spansRow: true
                    ))
                    #endif
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sceneOverlayForegroundStyle()
        .padding(16)
        .glassSurface(in: shape, clear: true)
        .overlay {
            shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .accessibilityElement(children: Self.linesAreElements ? .contain : .combine)
    }

    /// Whether the card's title and lines are elements of their own rather than parts of the
    /// card's one: only while the 05_NoStreaks screenshot is captured (`CaptureMarker`), never
    /// otherwise.
    private static var linesAreElements: Bool {
        #if DEBUG
        CaptureMarker.isCapturing
        #else
        false
        #endif
    }

    #if DEBUG
    /// The card's id, which the page sets on it and a captured title's or line's id extends.
    private var cardID: String {
        switch side {
        case .mostApps: AccessibilityID.Onboarding.differentMostApps
        case .pixfin:   AccessibilityID.Onboarding.differentPixfin
        }
    }
    #endif

    @ViewBuilder
    private var mark: some View {
        let glyph = Image(systemName: side.symbol)
            .font(.body.weight(.semibold))
            .frame(width: markWidth)
            .accessibilityHidden(true)
        switch side {
        case .mostApps: glyph.sceneOverlayForegroundStyle(secondary: true)
        case .pixfin:   glyph.foregroundStyle(Color.accentColor)
        }
    }
}

#if DEBUG
/// Where a different-page card's title or line sits, for the 05_NoStreaks capture: an invisible
/// element over its frame, under `id`, while the screenshot is captured
/// (`UITestLaunchArgument.screenshotNoStreaks`), and nothing at any other time. The capture
/// records where Pixfin's title and streak line are, to lift them out of the page; the card is
/// one element to VoiceOver otherwise, so nothing inside it has a frame of its own.
///
/// Over the view's own frame rather than on it: an element made of the line's words would take
/// the frame of the words alone, where the line is a row of the card. `spansRow` runs it the
/// card's width, as its row does - the lines are already set to the card's leading edge, so
/// nothing drawn moves.
private struct CaptureMarker: ViewModifier {

    let id: String
    var spansRow = false

    /// Read once: the flag is a launch argument, so it cannot change while the app runs.
    static let isCapturing = UITestLaunchArgument.screenshotNoStreaks.isEnabled

    func body(content: Content) -> some View {
        if Self.isCapturing {
            content
                .frame(maxWidth: spansRow ? .infinity : nil, alignment: .leading)
                .background {
                    Color.clear
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: id))
                        .accessibilityIdentifier(id)
                }
        } else {
            content
        }
    }
}
#endif

// MARK: - What each pair says

extension OnboardingProfile.OtherAppsReason {

    /// The reasons whose pairs the different page draws, in order.
    ///
    /// **The reader's reasons lead**, in the order given, then the first others in the page's
    /// order until there are three, so the page answers what they said before anything else and
    /// every reason they gave gets its pair. **Without one, the first three**: a reader who
    /// answered no on the other-apps page, and a tour that never asked.
    static func differentRows(leadingWith reasons: [Self]) -> [Self] {
        let others = allCases.filter { !reasons.contains($0) }
        return reasons + others.prefix(max(0, 3 - reasons.count))
    }

    /// What most step apps do: the reason's line on the first card.
    @MainActor var mostAppsLine: Text {
        switch self {
        case .streak:  Text("Onboarding.Different.Streak.MostApps", bundle: .module)
        case .meaning: Text("Onboarding.Different.Meaning.MostApps", bundle: .module)
        case .forgot:  Text("Onboarding.Different.Forgot.MostApps", bundle: .module)
        case .effort:  Text("Onboarding.Different.Effort.MostApps", bundle: .module)
        case .boring:  Text("Onboarding.Different.Boring.MostApps", bundle: .module)
        }
    }

    /// What Pixfin does instead: the reason's line on Pixfin's card. Two of them say the
    /// companion's name, and "your companion" in its place with no name kept (`nil`). The name
    /// is the reader's own text, so it goes in as an argument, never as part of a key.
    @MainActor func pixfinLine(name: String?) -> Text {
        switch self {
        case .streak:
            return Text("Onboarding.Different.Streak.Pixfin", bundle: .module)
        case .meaning:
            guard let name else { return Text("Onboarding.Different.Meaning.Pixfin.NoName", bundle: .module) }
            return Text("Onboarding.Different.Meaning.Pixfin \(name)", bundle: .module)
        case .forgot:
            guard let name else { return Text("Onboarding.Different.Forgot.Pixfin.NoName", bundle: .module) }
            return Text("Onboarding.Different.Forgot.Pixfin \(name)", bundle: .module)
        case .effort:
            return Text("Onboarding.Different.Effort.Pixfin", bundle: .module)
        case .boring:
            return Text("Onboarding.Different.Boring.Pixfin", bundle: .module)
        }
    }
}
