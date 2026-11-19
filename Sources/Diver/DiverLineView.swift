import Models
import SharedUI
import SwiftUI

// MARK: - The line

/// The diver's line, revealed a word at a time with the shared word reveal (`WordRevealRenderer`)
/// in the paywall reel's style: heavy, in the over-water scene's foreground style, its hero word
/// in the accent arriving larger and settling. It wraps rather than shrinks, and stops growing at
/// the first accessibility text size, past which a line beside the diver would not fit.
///
/// The reveal starts again whenever the line changes. It is drawn whole without a reveal where
/// the host asks for that (`reveals: false`, the snapshot suites) and under Reduce Motion.
/// VoiceOver reads the whole line at once, as the diver saying it.
public struct DiverLineView: View {

    let line: DiverLine
    let reveals: Bool

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many of the line's words have come in, animated from nothing to the line's end.
    @State private var revealed = 0.0

    /// - Parameters:
    ///   - line: What the diver says.
    ///   - reveals: Whether the line comes in a word at a time; `false` draws it whole.
    public init(_ line: DiverLine, reveals: Bool = true) {
        self.line = line
        self.reveals = reveals
    }

    public var body: some View {
        let text = line.text(locale: locale)
        let words = RevealedWords(text)
        let animates = reveals && !reduceMotion
        Text(text)
            // Wrapped rather than shrunk, so every line is drawn at one size.
            .fixedSize(horizontal: false, vertical: true)
            .textRenderer(WordRevealRenderer(
                revealed: animates ? revealed : WordRevealRenderer.whole,
                words: words
            ))
            .font(.title2.weight(.heavy))
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Your diving buddy says: \(String(text.characters))", bundle: .module))
            .task(id: Reveal(text: text, animates: animates)) {
                await reveal(words, animates: animates)
            }
    }

    /// What starts the reveal over: a new line, or the reveal turning on or off.
    private struct Reveal: Equatable {
        let text: AttributedString
        let animates: Bool
    }

    /// Puts the line back to nothing at once, then brings its words in at the reveal's pace.
    private func reveal(_ words: RevealedWords, animates: Bool) async {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { revealed = 0 }
        guard animates else { return }
        // One frame at nothing before the animation, so a new line never starts part-drawn.
        try? await Task.sleep(for: .milliseconds(32))
        guard !Task.isCancelled else { return }
        withAnimation(.linear(duration: words.revealDuration)) { revealed = words.end }
    }
}

// MARK: - The diver with its line

/// The diver with its line beside it: the diver at the trailing edge and the line in the room to
/// its leading side, leading-aligned and centred on the helmet. In a right-to-left language the
/// sides mirror with the layout.
public struct DiverWithLine: View {

    let line: DiverLine
    let appearance: DiverAppearance
    let pose: DiverPose
    let expression: DiverExpression
    let lampBrightness: Double
    let reveals: Bool
    let diverWidth: CGFloat

    /// - Parameters:
    ///   - line: What the diver says.
    ///   - appearance, pose, expression, lampBrightness: The diver, as `DiverView` draws it.
    ///   - reveals: Whether the line comes in a word at a time; `false` draws it whole.
    ///   - diverWidth: The width the diver's canvas takes; the line has the rest.
    public init(
        line: DiverLine,
        appearance: DiverAppearance = .default,
        pose: DiverPose = .rest,
        expression: DiverExpression = .happy,
        lampBrightness: Double = 1,
        reveals: Bool = true,
        diverWidth: CGFloat = 200
    ) {
        self.line = line
        self.appearance = appearance
        self.pose = pose
        self.expression = expression
        self.lampBrightness = lampBrightness
        self.reveals = reveals
        self.diverWidth = diverWidth
    }

    public var body: some View {
        HStack(alignment: .diverHelmet, spacing: 8) {
            DiverLineView(line, reveals: reveals)
                .alignmentGuide(.diverHelmet) { $0[VerticalAlignment.center] }
            DiverView(
                appearance: appearance,
                pose: pose,
                expression: expression,
                lampBrightness: lampBrightness
            )
            .frame(width: diverWidth)
            .alignmentGuide(.diverHelmet) { $0.height * DiverGeometry.helmetCentreShare }
        }
    }
}

extension VerticalAlignment {
    /// The middle of the diver's helmet, which a line beside it is centred on.
    private enum DiverHelmet: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[VerticalAlignment.center]
        }
    }

    static var diverHelmet: VerticalAlignment { VerticalAlignment(DiverHelmet.self) }
}
