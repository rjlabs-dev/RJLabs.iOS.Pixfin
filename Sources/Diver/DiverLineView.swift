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
/// VoiceOver reads the whole line at once, as Pixfin, the diver, saying it ("Pixfin says: …").
public struct DiverLineView: View {

    let line: DiverLine
    let reveals: Bool
    let revealDelay: Duration

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many of the line's words have come in, animated from nothing to the line's end.
    @State private var revealed = 0.0

    /// - Parameters:
    ///   - line: What the diver says.
    ///   - reveals: Whether the line comes in a word at a time; `false` draws it whole.
    ///   - revealDelay: How long a revealed line waits, drawn as nothing, before its first word
    ///     comes in: room for the host's own entrance, such as the diver rising into place, so the
    ///     line starts once the diver has arrived. Nothing waits where the line is drawn whole.
    public init(_ line: DiverLine, reveals: Bool = true, revealDelay: Duration = .zero) {
        self.line = line
        self.reveals = reveals
        self.revealDelay = revealDelay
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
            .accessibilityLabel(Text("Pixfin says: \(String(text.characters))", bundle: .module))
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
        // One frame at nothing before the animation, so a new line never starts part-drawn, and
        // the host's delay on top of it.
        try? await Task.sleep(for: .milliseconds(32) + revealDelay)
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
    let diverLabel: Text?
    let revealDelay: Duration
    let reservedLines: [DiverLine]

    /// - Parameters:
    ///   - line: What the diver says.
    ///   - appearance, pose, expression, lampBrightness: The diver, as `DiverView` draws it.
    ///   - reveals: Whether the line comes in a word at a time; `false` draws it whole.
    ///   - diverWidth: The width the diver's canvas takes; the line has the rest.
    ///   - diverAccessibilityLabel: What VoiceOver reads for the diver beside its line, or `nil`
    ///     to leave the diver out as decoration and let the line speak for both. Given, the diver
    ///     is read first and then what it says.
    ///   - revealDelay: How long a revealed line waits before its first word (`DiverLineView`).
    ///   - reservesRoomFor: Lines the host will switch to in the same place. The line's room is
    ///     kept as tall as the tallest of them, so nothing around it moves as the lines change.
    public init(
        line: DiverLine,
        appearance: DiverAppearance = .default,
        pose: DiverPose = .rest,
        expression: DiverExpression = .happy,
        lampBrightness: Double = 1,
        reveals: Bool = true,
        diverWidth: CGFloat = 200,
        diverAccessibilityLabel: Text? = nil,
        revealDelay: Duration = .zero,
        reservesRoomFor reservedLines: [DiverLine] = []
    ) {
        self.line = line
        self.appearance = appearance
        self.pose = pose
        self.expression = expression
        self.lampBrightness = lampBrightness
        self.reveals = reveals
        self.diverWidth = diverWidth
        self.diverLabel = diverAccessibilityLabel
        self.revealDelay = revealDelay
        self.reservedLines = reservedLines
    }

    public var body: some View {
        HStack(alignment: .diverHelmet, spacing: 8) {
            ZStack(alignment: .leading) {
                // Laid out but never drawn or read: they only hold the room open.
                ForEach(Array(reservedLines.enumerated()), id: \.offset) { _, reserved in
                    DiverLineView(reserved, reveals: false)
                        .hidden()
                        .accessibilityHidden(true)
                }
                DiverLineView(line, reveals: reveals, revealDelay: revealDelay)
            }
            .alignmentGuide(.diverHelmet) { $0[VerticalAlignment.center] }
            DiverView(
                appearance: appearance,
                pose: pose,
                expression: expression,
                lampBrightness: lampBrightness,
                accessibilityLabel: diverLabel
            )
            .frame(width: diverWidth)
            .alignmentGuide(.diverHelmet) { $0.height * DiverGeometry.helmetCentreShare }
            // Who is speaking before what is said, where the diver is described at all.
            .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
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
