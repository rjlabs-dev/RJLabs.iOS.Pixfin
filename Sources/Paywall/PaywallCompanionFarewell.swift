import CreatureSimulation
import Models
import SharedUI
import SwiftUI

/// A sound the companion's farewell above the plans plays, through the paywall's own sound
/// service (`PaywallFeature.Action.soundCued`).
public enum PaywallSound: Hashable, Sendable {
    /// A reaction's own sound, as the reaction starts.
    case reaction(Reaction)
    /// The bubbles the companion leaves behind as it swims off. None under Reduce Motion, where
    /// it fades out instead.
    case bubbleCurtain
}

/// The chosen companion's first-stage greeting, trick, and farewell above the plans.
struct PaywallCompanionFarewell: View {
    let species: Species
    let name: String?
    let reduceMotion: Bool
    let pageWidth: CGFloat
    let compact: Bool
    let isVisible: Bool
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let playSound: @MainActor (PaywallSound) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.paywallPageScale) private var scale

    @State private var beat = Beat.greeting
    @State private var revealed = 0.0
    @State private var heroTaps = 0
    @State private var flip: CreatureShowcaseView.Cue?
    @State private var departure = Departure.waiting

    private enum Beat: CaseIterable, Hashable {
        case greeting, growth, trick, farewell
    }

    private enum Departure {
        case waiting, swimming, fading, gone
    }

    private struct Playback: Equatable {
        let beat: Beat
        let isActive: Bool
        let revealsWords: Bool
    }

    var body: some View {
        let margin = PaywallPlansPage.Metrics.horizontalMargin * scale
        let contentWidth = min(max(0, pageWidth - 2 * margin), PaywallPlansPage.Metrics.maxContentWidth * scale)
        let creatureWidth = contentWidth * 0.37
        let dialogueWidth = max(0, contentWidth - creatureWidth - 12 * scale)
        let playback = Playback(
            beat: beat,
            isActive: isVisible && scenePhase == .active,
            revealsWords: !reduceMotion && !voiceOverEnabled
        )
        dialogue(revealsWords: playback.revealsWords)
            .frame(width: dialogueWidth)
            .frame(width: contentWidth, alignment: .trailing)
            .frame(maxWidth: .infinity, minHeight: 86 * scale, maxHeight: .infinity)
            .background {
                // The sprite starts in the left column and can swim across the full scene.
                creature(columnWidth: creatureWidth, contentWidth: contentWidth)
            }
            .task(id: playback) { await play(playback) }
            .sensoryFeedback(.impact(weight: .heavy), trigger: heroTaps)
    }

    private func dialogue(revealsWords: Bool) -> some View {
        let messages = Beat.allCases.map { message(for: $0) }
        let text = message(for: beat)
        return ZStack(alignment: .leading) {
            // Reserve the longest message's height so the creature and plans stay in place.
            ForEach(messages.indices, id: \.self) { index in
                Text(messages[index])
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
            }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .textRenderer(WordRevealRenderer(
                    revealed: revealsWords ? revealed : WordRevealRenderer.whole,
                    words: RevealedWords(text)
                ))
                .id(beat)
                .transition(.opacity)
        }
        .paywallFont(compact ? .title3 : .title2, weight: .heavy)
        .sceneOverlayForegroundStyle()
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if beat == .greeting, isVisible { advance(to: .growth) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: messages.map { String($0.characters) }.joined(separator: " ")))
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused(focusedStep, equals: .plans)
        .accessibilityIdentifier(AccessibilityID.Paywall.plansHeadline)
    }

    private func creature(columnWidth: CGFloat, contentWidth: CGFloat) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            if departure != .gone, size.width > 0, size.height > 0 {
                let centerX = (size.width - contentWidth + columnWidth) / 2
                // Reserve room at the edge and above the sprite for its flip.
                let maxSide = max(0, min(2 * centerX - 20 * scale, size.height - 44 * scale, 260 * scale))
                let width = min(columnWidth * 0.9, maxSide) / size.width
                let height = maxSide / size.height
                CreatureShowcaseView(
                    creatures: [.init(
                        species: species,
                        stage: species.growthStage(at: 0),
                        frame: CGRect(
                            x: centerX / size.width - width / 2,
                            y: (1 - height) / 2,
                            width: width,
                            height: height
                        )
                    )],
                    reduceMotion: reduceMotion,
                    cue: reduceMotion ? nil : flip,
                    swimsOffscreen: departure == .swimming,
                    onSwamOffscreen: { departure = .gone }
                )
                .opacity(departure == .fading ? 0 : 1)
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func message(for beat: Beat) -> AttributedString {
        switch beat {
        case .greeting:
            if let name, !name.isEmpty {
                return localized("Thank you for naming me \(highlighted(AttributedString(name))). I like how it sounds.")
            }
            return localized("Thanks for picking me. I’m glad we met.")
        case .growth:
            let walk = highlighted(localized("walk"))
            let grow = highlighted(localized("grow"))
            return localized("Every \(walk) we take helps me \(grow).")
        case .trick:
            return localized("I’ve got a few tricks to show you along the way. Here’s my favorite!")
        case .farewell:
            return localized("I’ll see you in our tank.")
        }
    }

    private func highlighted(_ text: AttributedString) -> AttributedString {
        var text = text
        text.swiftUI.foregroundColor = Color.accentColor
        return text
    }

    private func localized(_ value: String.LocalizationValue) -> AttributedString {
        AttributedString(localized: LocalizedStringResource(
            value,
            locale: locale,
            bundle: .atURL(Bundle.module.bundleURL)
        ))
    }

    private func play(_ playback: Playback) async {
        guard playback.isActive, departure == .waiting else { return }
        let words = RevealedWords(message(for: playback.beat))
        let interval = WordRevealRenderer.wordInterval
        let startsReveal = playback.revealsWords && revealed < words.end
        // Give an incoming caption one frame at zero before animating its renderer.
        if startsReveal {
            guard await pause(.milliseconds(32)) else { return }
            withAnimation(.linear(duration: words.end * interval)) { revealed = words.end }
        }
        let heroTap = Task {
            guard startsReveal, let hero = words.firstHero else { return }
            guard await pause(.seconds((Double(hero) + 0.35) * interval)) else { return }
            heroTaps += 1
        }
        defer { heroTap.cancel() }

        let readingTime = WordRevealRenderer.readingTime(
            words: words.count,
            reveals: playback.revealsWords,
            reduceMotion: reduceMotion
        )
        // The whole caption still needs time to be read when the word reveal is off.
        guard await pause(.seconds(max(readingTime, Double(words.count) * interval + 1))) else { return }
        switch playback.beat {
        case .greeting:
            advance(to: .growth)
        case .growth:
            advance(to: .trick, animation: nil)
        case .trick:
            if !reduceMotion {
                if flip == nil {
                    flip = .init(id: 1, reaction: .flip)
                    playSound(.reaction(.flip))
                }
                guard await pause(Reaction.flip.duration) else { return }
            }
            advance(to: .farewell)
        case .farewell:
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.24)) {
                    departure = .fading
                } completion: {
                    departure = .gone
                }
            } else {
                departure = .swimming
                playSound(.bubbleCurtain)
            }
        }
    }

    private func advance(to next: Beat, animation: Animation? = .easeInOut(duration: 0.24)) {
        withAnimation(animation) {
            beat = next
            revealed = 0
        }
    }

    private func pause(_ duration: Duration) async -> Bool {
        try? await Task.sleep(for: duration)
        return !Task.isCancelled
    }
}
