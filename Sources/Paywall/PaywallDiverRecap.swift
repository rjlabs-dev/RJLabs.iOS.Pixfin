import CreatureSimulation
import Diver
import Models
import SharedUI
import SwiftUI

/// A sound the scene above the plans plays, through the paywall's own sound service
/// (`PaywallFeature.Action.soundCued`).
public enum PaywallSound: Hashable, Sendable {
    /// A reaction's own sound, as the reaction starts: the new creature's flip as it arrives.
    case reaction(Reaction)
    /// The bubbles a creature leaves behind as it swims off: the finished one, then the chosen
    /// one. None under Reduce Motion, where it fades out instead.
    case bubbleCurtain
}

/// Pixfin above the plans: the buddy the reader knows from the tank recaps what they achieved,
/// then introduces the creature they chose for the next tank and encourages them to keep going.
///
/// **With a finished tank** (`PaywallFeature.Recap`), the creature finished last swims above the
/// buddy at its last stage while Pixfin says it grew all the way up, the days and steps its tank
/// took, how many memories it kept when it kept any, and then the reader's walking before they met against their walking while raising it
/// (`PaywallFeature.WalkingChange`), or, when that did not rise or could not be read, how many of
/// the catalog's species the Gallery holds. Then it swims off with its
/// bubbles, the chosen creature arrives at its first stage with a flip, and Pixfin's last line,
/// "Next up: {name}! Let's keep walking together.", stays beside the plans. Once the line has
/// been read, the chosen creature swims off to the right in its bubbles as the finished one did,
/// and Pixfin slides over to peek in from the page's right edge, half its body past it, leaning
/// in and waving the reader along like someone at a door (`DiverPose.beckon`): the journey goes
/// on. **Before any tank is
/// finished** the chosen creature is there from the start and Pixfin says only "Let's grow
/// {name} together."
///
/// Each line holds for the tank's own reading time; a tap on the scene skips to the next. It
/// plays only while the prices are in front and the app is active, and never holds anything up:
/// the plans and the button work from the first frame. Under Reduce Motion nothing swims: the
/// creatures cross-fade. VoiceOver reads every line at once, as one heading.
struct PaywallDiverRecap: View {
    /// The creature chosen for the next tank, its colouring and the name it goes by.
    let companion: Species
    let companionVariantID: String?
    let companionName: String
    let recap: PaywallFeature.Recap?
    /// The walking Pixfin compares on the third line, as the reducer has it: `nil` until its
    /// read lands, and for good when there is nothing to say.
    let walkingChange: PaywallFeature.WalkingChange?
    let reduceMotion: Bool
    let pageWidth: CGFloat
    let isVisible: Bool
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let playSound: @MainActor (PaywallSound) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.paywallPageScale) private var scale

    /// Which of `lines` Pixfin is saying.
    @State private var beat = 0
    /// Where the finished creature is in its exit.
    @State private var departure = Departure.staying
    /// The flip the chosen creature arrives with.
    @State private var arrival: CreatureShowcaseView.Cue?
    /// `walkingChange` as Pixfin says it: taken while the third line is still to come, so a read
    /// that lands late never rewrites a line already on screen.
    @State private var saidWalkingChange: PaywallFeature.WalkingChange?
    /// Where the chosen creature is in its own exit, once its line has been read: Pixfin
    /// beckons after it from the moment it sets off.
    @State private var onward = Departure.staying

    private enum Departure {
        case staying, swimming, fading, gone
    }

    private struct Playback: Equatable {
        let beat: Int
        let isActive: Bool
    }

    enum Metrics {
        /// The diver's canvas on a phone: a little under half the column, no wider than this.
        static let maxDiverWidth: CGFloat = 150
        static let diverShare: CGFloat = 0.4
        /// The least room the creatures swim in above the diver.
        static let minCreatureHeight: CGFloat = 96
        /// The largest the creature is drawn.
        static let maxCreatureSide: CGFloat = 240
    }

    /// What Pixfin says, in order: the recap's lines, or the one introduction. After the finished
    /// tank's numbers come its memories when it kept any, then the walking before and while the
    /// reader raised the finished creature when it rose. The Gallery's count stands in for the
    /// walking only on a tank that kept no memories: beside them it is one Gallery line too many.
    /// The last is the chosen creature's introduction, which `comeOn` replaces once it swims on.
    static func lines(
        companionName: String,
        recap: PaywallFeature.Recap?,
        walkingChange: PaywallFeature.WalkingChange? = nil
    ) -> [DiverLine] {
        guard let recap else { return [.growTogether(name: companionName)] }
        return [
            .paywallGrewUp(name: recap.name),
            .completionStats(days: recap.days, steps: recap.steps),
        ] + (recap.memories > 0 ? [.paywallMemories(count: recap.memories)] : [])
            + (walkingChange.map {
                [.paywallWalkingChange(before: $0.before, during: $0.during, name: recap.name, gain: $0.gain)]
            } ?? (recap.memories > 0 ? [] : [.paywallGallery(found: recap.speciesFound, total: recap.speciesTotal)]))
            + [.paywallNextUp(name: companionName)]
    }

    /// What Pixfin says in place of the last line once the chosen creature swims off ahead,
    /// beckoning after it, or `nil` where nothing swims off (no recap).
    static func comeOn(companionName: String, recap: PaywallFeature.Recap?) -> DiverLine? {
        recap == nil ? nil : .paywallComeOn(name: companionName)
    }

    /// The beat of the walking line, past which `saidWalkingChange` stays as it is: after the
    /// tank's numbers and its memories.
    private var walkingBeat: Int {
        guard let recap else { return 0 }
        return recap.memories > 0 ? 3 : 2
    }

    private var lines: [DiverLine] {
        Self.lines(companionName: companionName, recap: recap, walkingChange: saidWalkingChange)
    }

    /// The lines the bubble keeps room for: every one Pixfin can say here, the Gallery's count
    /// included while the walking line may still replace it, and the one it beckons with, so
    /// neither a read landing nor the creature swimming off moves the scene.
    private var roomLines: [DiverLine] {
        guard let recap else { return lines }
        return lines
            + [.paywallGallery(found: recap.speciesFound, total: recap.speciesTotal)]
            + [Self.comeOn(companionName: companionName, recap: recap)].compactMap { $0 }
    }

    /// Whether the line being said is the last, which introduces the chosen creature.
    private var isOnLastLine: Bool {
        beat >= lines.count - 1
    }

    var body: some View {
        let margin = PaywallPlansPage.Metrics.horizontalMargin * scale
        let contentWidth = min(max(0, pageWidth - 2 * margin), PaywallPlansPage.Metrics.maxContentWidth * scale)
        let diverWidth = min(contentWidth * Metrics.diverShare, Metrics.maxDiverWidth * scale)
        let line = currentLine
        VStack(spacing: 8 * scale) {
            Color.clear
                .frame(width: contentWidth)
                .frame(minHeight: Metrics.minCreatureHeight * scale, maxHeight: .infinity)
                .background { creatures }
            DiverWithLine(
                line: line,
                pose: pose,
                expression: expression,
                // Whole under Reduce Motion, which the snapshot suites pass too.
                reveals: !reduceMotion,
                diverWidth: diverWidth,
                reservesRoomFor: roomLines,
                diverShift: beckonsFromTheEdge
                    // The body's middle, the canvas's, onto the page's right edge.
                    ? diverWidth / 2 + (pageWidth - contentWidth) / 2
                    : 0
            )
            .frame(width: contentWidth)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .onChange(of: walkingChange, initial: true) { _, change in
            guard beat < walkingBeat else { return }
            saidWalkingChange = change
        }
        .task(id: Playback(beat: beat, isActive: isVisible && scenePhase == .active)) {
            await play(Playback(beat: beat, isActive: isVisible && scenePhase == .active))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Paywall.Diver.Says \(spokenLines)", bundle: .module))
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused(focusedStep, equals: .plans)
        .accessibilityIdentifier(AccessibilityID.Paywall.plansHeadline)
    }

    /// Every line, joined, for VoiceOver, which reads the scene once rather than as it plays.
    private var spokenLines: String {
        (lines + [Self.comeOn(companionName: companionName, recap: recap)].compactMap { $0 })
            .map { String($0.text(locale: locale).characters) }
            .joined(separator: " ")
    }

    /// Whether Pixfin has moved over to peek in from the page's right edge, half its body past
    /// it, beckoning after the chosen creature (`DiverPose.beckon`). Not under Reduce Motion,
    /// where it beckons from its place.
    private var beckonsFromTheEdge: Bool {
        onward != .staying && !reduceMotion
    }

    /// The line being said, which the pose and expression follow: once the chosen creature has
    /// set off, the one Pixfin beckons after it with.
    private var currentLine: DiverLine {
        if onward != .staying, let comeOn = Self.comeOn(companionName: companionName, recap: recap) {
            return comeOn
        }
        return lines[min(beat, lines.count - 1)]
    }

    private var pose: DiverPose {
        switch currentLine {
        case .paywallGrewUp: .wave
        case .completionStats, .paywallMemories: .rest
        case .paywallWalkingChange, .paywallGallery: .raised
        case .paywallNextUp: .highFive
        case .paywallComeOn: .beckon
        default: .wave
        }
    }

    private var expression: DiverExpression {
        switch currentLine {
        case .paywallGrewUp: .cheering
        case .paywallWalkingChange, .paywallGallery: .amazed
        default: .happy
        }
    }

    // MARK: The creatures

    /// The finished creature at its last stage until it has left, then the chosen one at its
    /// first until it has left too.
    @ViewBuilder
    private var creatures: some View {
        if let recap, departure != .gone {
            showcase(
                species: recap.species,
                stage: recap.species.growthStage(at: recap.species.stageCount - 1),
                variantID: recap.variantID,
                cue: nil,
                swimsOff: departure == .swimming,
                onSwamOff: { leave() }
            )
            .opacity(departure == .fading ? 0 : 1)
            .id("raised")
        } else if onward != .gone {
            showcase(
                species: companion,
                stage: companion.growthStage(at: 0),
                variantID: companionVariantID,
                cue: reduceMotion ? nil : arrival,
                swimsOff: onward == .swimming,
                onSwamOff: { onward = .gone }
            )
            .opacity(onward == .fading ? 0 : 1)
            .id("chosen")
            .transition(.opacity)
        }
    }

    private func showcase(
        species: Species,
        stage: GrowthStage,
        variantID: String?,
        cue: CreatureShowcaseView.Cue?,
        swimsOff: Bool,
        onSwamOff: @escaping @MainActor () -> Void
    ) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width > 0, size.height > 0 {
                // Room above and at the sides for a flip.
                let side = max(0, min(size.width * 0.6, size.height - 36 * scale, Metrics.maxCreatureSide * scale))
                let width = side / size.width
                let height = side / size.height
                CreatureShowcaseView(
                    creatures: [.init(
                        species: species,
                        stage: stage,
                        frame: CGRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height),
                        variantID: variantID
                    )],
                    reduceMotion: reduceMotion,
                    cue: cue,
                    swimsOffscreen: swimsOff,
                    onSwamOffscreen: onSwamOff
                )
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    // MARK: Playing

    private func play(_ playback: Playback) async {
        guard playback.isActive, departure != .swimming, departure != .fading else { return }
        guard !isOnLastLine else { return }
        guard await pause(.seconds(Self.holdTime(for: lines[playback.beat], locale: locale, reduceMotion: reduceMotion)))
        else { return }
        advance()
    }

    /// How long `line` stays up: the shared word reveal's time to bring it in and read it, and
    /// the tank's hold after it.
    static func holdTime(for line: DiverLine, locale: Locale, reduceMotion: Bool) -> Double {
        let words = RevealedWords(line.text(locale: locale)).count
        return WordRevealRenderer.readingTime(words: words, reveals: !reduceMotion, reduceMotion: reduceMotion)
            + hold
    }

    /// The pause after a line has been read, as the tank's buddy holds one.
    static let hold = 2.0

    /// A tap moves on to the next line at once, except while a creature is on its way out.
    private func skip() {
        guard isVisible, !isOnLastLine, departure == .staying || departure == .gone else { return }
        advance()
    }

    /// The next line. The last one waits for the finished creature to leave first.
    private func advance() {
        let next = beat + 1
        guard next < lines.count else { return }
        if next == lines.count - 1, recap != nil, departure == .staying {
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.3)) { departure = .fading } completion: { leave() }
            } else {
                departure = .swimming
                playSound(.bubbleCurtain)
            }
            return
        }
        beat = next
    }

    /// The finished creature has gone: the chosen one arrives with a flip, and Pixfin introduces it.
    private func leave() {
        guard departure != .gone else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            departure = .gone
            beat = lines.count - 1
        }
        let lastLine = lines[lines.count - 1]
        Task { @MainActor in
            if !reduceMotion {
                guard await pause(.milliseconds(500)) else { return }
                arrival = .init(id: 1, reaction: .flip)
                playSound(.reaction(.flip))
            }
            // Once its introduction has been read, it goes on ahead as the finished one did.
            guard await pause(.seconds(Self.holdTime(for: lastLine, locale: locale, reduceMotion: reduceMotion)))
            else { return }
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.3)) { onward = .fading } completion: { onward = .gone }
            } else {
                onward = .swimming
                playSound(.bubbleCurtain)
            }
        }
    }

    private func pause(_ duration: Duration) async -> Bool {
        try? await Task.sleep(for: duration)
        return !Task.isCancelled
    }
}
