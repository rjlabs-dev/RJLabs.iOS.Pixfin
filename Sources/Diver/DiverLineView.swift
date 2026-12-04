import AppDependencies
import Dependencies
import Models
import SharedUI
import Sharing
import SwiftUI

// MARK: - The line

/// The diver's line, revealed a word at a time with the shared word reveal (`WordRevealRenderer`)
/// in the paywall reel's style: heavy, in the over-water scene's foreground style over a soft
/// legibility shadow (`sceneOverlayLegibilityShadow`, never under blue key words), its hero word
/// in the accent arriving larger and settling. It wraps rather than shrinks, and stops growing at
/// the first accessibility text size, past which a line beside the diver would not fit.
///
/// The reveal starts again whenever the line changes. It is drawn whole without a reveal where
/// the host asks for that (`reveals: false`, the snapshot suites; `drawsWhole: true`, a line the
/// reader has already seen come in) and under Reduce Motion.
/// VoiceOver reads the whole line at once, as Pixfin, the diver, saying it ("Pixfin says: …").
///
/// With Pixfin's voice on (`@Shared(.diverVoiceEnabled)`), a revealed line is also read aloud as
/// its first word comes in (`DiverVoiceService`); VoiceOver keeps it silent. The host hears when
/// the voice starts saying a line and when it has said it to the end (`onVoice`), so it can keep
/// the line up until the voice is done.
public struct DiverLineView: View {

    let line: DiverLine
    let reveals: Bool
    let drawsWhole: Bool
    let revealDelay: Duration
    let onVoice: @MainActor (DiverLine, _ speaking: Bool) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sceneOverlayUsesWhiteInk) private var whiteInk
    @Environment(\.sceneOverlayWaterIsWarm) private var warmWater
    /// Pixfin's voice: whether the reader has it on, and what says the line.
    @Shared(.diverVoiceEnabled) private var voiceEnabled
    @Dependency(\.diverVoiceService) private var voice
    /// How many of the line's words have come in, animated from nothing to the line's end.
    @State private var revealed = 0.0

    /// - Parameters:
    ///   - line: What the diver says.
    ///   - reveals: Whether the line comes in a word at a time; `false` draws it whole.
    ///   - drawsWhole: Draws the line whole at once, as `reveals: false` does, but still reads it
    ///     aloud where Pixfin's voice is on: a line the reader has seen come in before.
    ///   - revealDelay: How long a revealed line waits, drawn as nothing, before its first word
    ///     comes in: room for the host's own entrance, such as the diver rising into place, so the
    ///     line starts once the diver has arrived. Nothing waits where the line is drawn whole.
    ///   - onVoice: Called with the line and `true` as Pixfin's voice starts saying it, and with
    ///     `false` once it has said it to the end (at once where VoiceOver keeps it silent). Never
    ///     called for a line the voice does not read (the voice off, a line drawn whole); a line
    ///     replaced or taken off the screen while being said gets no `false`.
    public init(
        _ line: DiverLine,
        reveals: Bool = true,
        drawsWhole: Bool = false,
        revealDelay: Duration = .zero,
        onVoice: @escaping @MainActor (DiverLine, _ speaking: Bool) -> Void = { _, _ in }
    ) {
        self.line = line
        self.reveals = reveals
        self.drawsWhole = drawsWhole
        self.revealDelay = revealDelay
        self.onVoice = onVoice
    }

    public var body: some View {
        let text = line.text(locale: locale)
        // Hero words are read off the accent, so before the key words are recoloured.
        let words = RevealedWords(text)
        let animates = reveals && !drawsWhole && !reduceMotion
        let keyColour = Self.keyWordColour(onWarmWater: warmWater)
        let shown = whiteInk ? Self.keyWords(of: text, in: keyColour) : text
        let renderer = WordRevealRenderer(
            revealed: animates ? revealed : WordRevealRenderer.whole,
            words: words
        )
        // The legibility shadow is for white words. Under the blue accent (the warm journeys'
        // key words) it smudges the letters, so there the line is drawn in two exactly
        // overlapping layers: the shadowed one with the key words clear, and above it the key
        // words alone, unshadowed. Each glyph is drawn once, and the reveal runs the same in both.
        ZStack(alignment: .topLeading) {
            if whiteInk && keyColour == Color.accentColor {
                styled(Self.keyWords(of: shown, in: .clear, matching: keyColour), renderer: renderer)
                    .sceneOverlayLegibilityShadow()
                styled(Self.onlyKeyWords(of: shown, in: keyColour), renderer: renderer)
            } else {
                // Drawn straight on the water with no panel, so white alone washes out over the
                // light journeys' pale mid-water.
                styled(shown, renderer: renderer)
                    .sceneOverlayLegibilityShadow()
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Pixfin says: \(String(text.characters))", bundle: .module))
        .task(id: Reveal(text: text, animates: animates)) {
            // Read aloud alongside the reveal, where the reader has Pixfin's voice on. A child
            // task, so a line replaced or taken off the screen stops being said.
            // Decided here, on the main actor: an `async let`'s initializer runs off it.
            let spokenText = reveals && voiceEnabled ? String(text.characters) : nil
            async let spoken: Void = say(spokenText)
            await reveal(words, animates: animates)
            await spoken
        }
    }

    /// The line's text as it is drawn: wrapped, revealed, heavy, in the over-water ink.
    private func styled(_ text: AttributedString, renderer: WordRevealRenderer) -> some View {
        Text(text)
            // Wrapped rather than shrunk, so every line is drawn at one size.
            .fixedSize(horizontal: false, vertical: true)
            .textRenderer(renderer)
            .font(.title2.weight(.heavy))
            .sceneOverlayForegroundStyle()
    }

    /// The colour the line's key words (the accent runs: the companion's name, the stage, the
    /// words a line marks) take under white ink straight on the water.
    ///
    /// Not the app's blue accent: it is a mid-tone like the water, so it read at about the
    /// water's own brightness, and the legibility shadow under it blurred the letters into a
    /// dark smudge rather than edging them. A light colour keeps the crisp edge white has over
    /// that shadow. It must also differ from the water in HUE, so it follows the water: yellow,
    /// Pixfin's own suit (the system yellow), on blue, purple and rose water, and the app's own
    /// blue accent on the warm journeys' sand, gold, autumn and green, where yellow vanishes and
    /// the blue is both darker than the water and opposite it in hue. (A pale sky blue was tried
    /// there first and read washed out.) Under the adaptive dark ink (a light panel or a bright
    /// scene in Light mode) the accent stays too: there it is the colour that reads.
    static func keyWordColour(onWarmWater: Bool) -> Color {
        onWarmWater ? Color.accentColor : Color.yellow
    }

    /// `text` with every run in `matching` (the accent by default) in `colour`, and nothing else
    /// changed.
    static func keyWords(
        of text: AttributedString,
        in colour: Color,
        matching key: Color = Color.accentColor
    ) -> AttributedString {
        var recoloured = text
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == key {
            recoloured[range].swiftUI.foregroundColor = colour
        }
        return recoloured
    }

    /// `text` with only its `key`-coloured runs showing: every other run clear, so it lays out
    /// exactly as the whole line does and draws nothing but the key words.
    static func onlyKeyWords(of text: AttributedString, in key: Color) -> AttributedString {
        var keyOnly = text
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color != key {
            keyOnly[range].swiftUI.foregroundColor = Color.clear
        }
        return keyOnly
    }

    /// What starts the reveal over: a new line, or the reveal turning on or off.
    private struct Reveal: Equatable {
        let text: AttributedString
        let animates: Bool
    }

    /// Reads `line` aloud as its first word comes in, after the same wait, and returns once it
    /// has been said. Only a line that is revealed is said: one drawn whole (the snapshot suites,
    /// the room `DiverWithLine` reserves) never is.
    private func say(_ text: String?) async {
        guard let text else { return }
        try? await Task.sleep(for: .milliseconds(32) + revealDelay)
        guard !Task.isCancelled else { return }
        let line = line
        onVoice(line, true)
        // Only a line said to its end is reported done: one cut off by another line, or left
        // by this view while another copy of it still waits on the voice, is not, so the host
        // keeps the line up for whoever is still saying it.
        guard await voice.speak(text, locale: locale), !Task.isCancelled else { return }
        onVoice(line, false)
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
    let diverShift: CGFloat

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
    ///   - diverShift: How far the diver is drawn to the right of its place, in points, the line
    ///     staying where it is: the paywall's beckon puts half the body past the screen's edge.
    ///     A change springs there.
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
        reservesRoomFor reservedLines: [DiverLine] = [],
        diverShift: CGFloat = 0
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
        self.diverShift = diverShift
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
            .offset(x: diverShift)
            .animation(.spring(duration: 0.9, bounce: 0.2), value: diverShift)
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
