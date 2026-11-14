import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import GlanceShowcase
import Models
import Onboarding
import Progression
import SharedUI
import SwiftUI
import WidgetKit
import Widgets
import WidgetGuideUI

/// The guided flow's first page (its second on the new-tank gate, after the carousel): a short
/// explainer video of the reader's days with their own companion, over "No payment due now" and
/// "Try for $0.00", which leads on to the prices and buys nothing. Brainrot's and Cal AI's
/// "try it" page with the walk page folded into it (2026-11-14).
///
/// **"Your days with {name}"** heads it, under "Based on your answers" where the reader gave some
/// (`isBasedOnAnswers`): the loop is a run of days with the companion, and the plan is one of the
/// things it holds, so the heading names the companion rather than the plan. It read "Your plan
/// with {name}", the walk page's heading, when the two pages first merged. A reader with nobody
/// chosen gets "Your days with your companion", the stand-in creature, and the sentences name
/// the stand-in by the name its tank shows.
///
/// **It plays like an explainer video, words first and then the picture** (`PaywallShowcaseScene`).
/// Each scene opens with the stage empty and one short sentence typing itself in, letter by
/// letter, large in its middle: what the next moment means for the reader
/// (`PaywallShowcaseCaption`), naming their companion and picking out their own number or time in
/// the accent. It holds long enough to read; then the words fade and the phone fades in, playing
/// exactly what the sentence said. Never both at once: a reader looks at one thing at a time.
/// Segments over the stage fill as each scene plays, so the reader can see how long it is and
/// where it ends, and a tap on the right or the left half of the stage skips a scene forward or
/// back, so the reader sets the pace. It replaced, the same day, a subtitle under the playing
/// phone, which most readers never looked down to, and before that a card of three lines.
///
/// **One loop, a day in the life of the reader's first tank** (`PaywallShowcaseBeat`): a phone
/// rises in on the companion's tank on its first day; a walk closes today's ring and the creature
/// takes its first stage-up; the camera pushes into the ring, Cal AI's zoom, and back out, days
/// later, and, for a reader whose obstacle is the weather, on into the tank's sunny sky; the
/// phone turns to a resting Home Screen with the medium widget and the camera pushes into that;
/// the camera pulls back out as the Home Screen's widget grows to the large one, then the
/// extra-large one, each under a sunny sky (on an iPad or a Duo, whose Home Screens hold one
/// size, the phone fades and each stands alone in its place); the phone slides away for the
/// wrist, the same tank on the watch; it comes back with the walk reminder landing at the
/// reader's own walk time; and the creature grows up. The order puts the watch first for a
/// reader who said on the tour that the companion should live there and not on the Home Screen.
///
/// **Every sky is a made-up sunny day**, the weather scene's included: the tank's sky and the
/// widgets never show the reader's forecast, so the page fetches none.
///
/// **Every picture is one the app already draws**, from one snapshot of one tank: the tank tab
/// as page one and the prices page's phone draw it (`CompanionTankPhoneScreen`), the widget as
/// the widget how-to draws it on its Home Screen (`HomeScreenWidgetPicture`), the watch as the
/// placement page draws it (`WatchGlanceMockup`), and the reminder as the tour's reminders page
/// draws it (`OnboardingReminderPreview`). The stage-ups are the tank's own flourish, which the
/// creature plays whenever its stage changes.
///
/// **It waits for the reader's week.** Until Health has answered (`State.planIsReady`) a spinner
/// stands in for the stage and the loop does not start, so the goal the tank and the sentences
/// say is never one the week is a moment from replacing.
///
/// **Under Reduce Motion nothing slides or zooms**: the beats cross-fade in place, held longer,
/// and each sentence fades in whole rather than typing. VoiceOver reads the loop as one sentence
/// and every scene's sentence in turn, and the tap areas are hidden from it. The loop runs only while the scene is active. **It names
/// no price** but the free week's zero.
struct PaywallShowcasePage: View {

    let store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    let statusBarBottom: CGFloat
    let homeIndicatorOverlap: CGFloat
    /// The beat the loop starts on, and the one it holds on when it does not run: the snapshot
    /// suites pass each beat in turn.
    var initialBeat: PaywallShowcaseBeat = .arrive
    /// Whether the loop moves on by itself. Off in the snapshot suites.
    var animates: Bool = true
    /// The device drawn, pinned by the snapshot suites; `nil` draws the reader's own.
    var pinnedDevice: MockupDevice? = nil

    @SharedReader(.onboardingProfile) private var profile: OnboardingProfile
    @Dependency(\.date.now) private var now
    @Dependency(\.notificationsService) private var notificationsService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    /// The body style's size at the reader's text size, which `PaywallPageScale` grows the page
    /// less for.
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @State private var beat: PaywallShowcaseBeat?
    /// The scene playing, which the progress segments and the skips count from.
    @State private var sceneNumber = 0
    /// Whether the scene in front is showing its sentence or its picture.
    @State private var phase: PaywallShowcaseScene.Phase = .words
    /// How many of the sentence's characters have typed in (`Typewriter`); `.max` for all.
    @State private var typed = 0
    /// Counts the letters that have tapped: each one plays the next tap.
    @State private var keystrokes = 0
    /// The posture an iPhone Duo's hinge reports, which the drawn device follows as it folds.
    @State private var duoPosture: DuoPosture?
    /// Whether the reminder the tour offered is really set, which the reminder sentence says.
    @State private var reminderScheduled = false
    /// When the scene in front began, which its progress segment fills from.
    @State private var sceneStartedAt = Date.now
    /// Counts the reader's skips, so the loop starts again from the scene they skipped to.
    @State private var skips = 0
    /// The reaction the creature is playing in the scene in front, handed to the tank the moment
    /// it starts (`reactionDelay` into its beat) and cleared as the next scene starts. Its id
    /// counts every reaction started, so each one is new to the tank exactly once: nothing else
    /// - a scene changing, the words coming up, a skip - can make it look new and play it again.
    @State private var reactionCue: CreatureShowcaseView.Cue?
    @State private var reactionsStarted = 0
    /// Whether the walk reminder has landed on the phone, a moment into its beat, as a
    /// notification arrives.
    @State private var notificationShown = false
    /// How the reader reached the scene about to start, for its report: the video playing on,
    /// unless a tap on the stage skipped to it.
    @State private var pendingMove: (direction: PaywallShowcaseSceneArrival.Direction, trigger: PaywallShowcaseSceneArrival.Trigger) = (.forward, .autoplay)

    /// The height under the status bar the page wants at its phone size, which an iPad's height
    /// is measured against to draw it larger (`PaywallPageScale`).
    static let scaleReferenceRoom: CGFloat = 780

    /// How much larger than its phone size the page is drawn: the paywall's rule
    /// (`PaywallPageScale`), against the room this page wants (`scaleReferenceRoom`).
    static func pageScale(width: CGFloat, room: CGFloat, textGrowth: CGFloat) -> CGFloat {
        PaywallPageScale.scale(
            width: width,
            room: room,
            referenceRoom: scaleReferenceRoom,
            textGrowth: textGrowth
        )
    }

    /// Whether the plan really came from the tour's questions. A reader who never answered them
    /// gets the same page, and the line saying it was based on their answers would be untrue.
    static func isBasedOnAnswers(_ profile: OnboardingProfile) -> Bool {
        profile.activity != nil || profile.goals != nil || profile.obstacles != nil
    }

    /// The device drawn: the reader's own, an iPhone Duo folded or open as they hold it.
    private var device: MockupDevice {
        pinnedDevice ?? MockupDevice.current(duoPosture: duoPosture)
    }

    private var currentBeat: PaywallShowcaseBeat { beat ?? initialBeat }

    /// The name the heading says: the reader's, or the chosen creature's suggested one.
    private var companionName: String? {
        store.chosenName ?? store.chosenSpecies?.defaultCompanionName
    }

    /// The name the sentences say: the heading's, or, with nobody chosen, the stand-in's
    /// suggested name, which its tank on the stage shows.
    private var sentenceName: String {
        companionName ?? store.drawnCompanion?.defaultCompanionName ?? ""
    }

    private var dailyGoal: Int { store.stepPace?.dailyGoal ?? store.starterGoal }

    private var obstacles: WalkObstacles {
        WalkObstacles(
            obstacles: profile.obstacles ?? [],
            prior: profile.triedOtherApps == .yes ? profile.otherAppsReasons ?? [] : []
        )
    }

    private var sequence: [PaywallShowcaseBeat] {
        PaywallShowcaseBeat.sequence(
            placements: store.tourPlacements ?? profile.placements ?? [],
            hasExtraLargeWidget: PaywallShowcaseStage.extraLargeWidget(on: device) != nil,
            obstacle: obstacles.first
        )
    }

    private var scenes: [PaywallShowcaseScene] {
        PaywallShowcaseScene.scenes(along: sequence, obstacles: obstacles)
    }

    private var sceneIndex: Int {
        scenes.isEmpty ? 0 : min(sceneNumber, scenes.count - 1)
    }

    /// What the stage shows: the scene's sentence or its picture, and in the snapshot suites,
    /// which do not play, the first scene's sentence typed in whole.
    private var shownPhase: PaywallShowcaseScene.Phase { animates ? phase : .words }
    private var shownTyped: Int { animates ? typed : .max }

    var body: some View {
        // On an iPad the whole page is drawn larger, its type and the button included, as far
        // as both the width and the height allow (`PaywallPageScale`). The stage takes what is
        // left.
        GeometryReader { screen in
            let scale = Self.pageScale(
                width: screen.size.width,
                room: screen.size.height - max(0, statusBarBottom),
                textGrowth: bodySize / 17
            )
            content(scale: scale)
                .environment(\.paywallPageScale, scale)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.showcase)
        .onHingePostureChange { duoPosture = $0 }
        .task(id: TaskKey(active: scenePhase == .active, animates: animates, ready: store.planIsReady, skips: skips)) {
            guard animates, scenePhase == .active, store.planIsReady else { return }
            await runLoop()
        }
        .task(id: scenePhase) {
            reminderScheduled = false
            // Every loop has the reminder's scene, so its sentence is always said.
            guard scenePhase == .active,
                  let time = profile.walkTime,
                  OnboardingFeature.hasScheduledTourReminder(at: time) else { return }
            let authorized = await notificationsService.isAuthorized()
            if !Task.isCancelled { reminderScheduled = authorized }
        }
    }

    private func content(scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            heading(scale: scale)
                .padding(.horizontal, 24 * scale)
                .padding(.top, max(0, statusBarBottom) + 8 * scale)

            progress(scale: scale)
                .frame(maxWidth: 320 * scale)
                .padding(.horizontal, 40 * scale)
                .padding(.top, 12 * scale)
                .opacity(store.planIsReady ? 1 : 0)

            stage(scale: scale)

            bottomBar(scale: scale)
        }
    }

    // MARK: The stage

    /// The stage: the scene's sentence or its picture, a spinner until the week is in, the
    /// halves a tap skips by, and what the beats buzz and sound. Split out of `content` and
    /// its pieces into functions of their own, which the type checker could not get through
    /// as one expression.
    private func stage(scale: CGFloat) -> some View {
        GeometryReader { proxy in
            stageContent(scale: scale, size: proxy.size)
        }
        .clipped()
        .overlay { skipAreas }
        .modifier(BeatCues(
            moment: moment,
            reduceMotion: reduceMotion,
            cue: { store.send(.showcaseSoundCued($0)) }
        ))
        .accessibilityElement(children: .contain)
        .accessibilityChildren { stageForVoiceOver }
        .accessibilityIdentifier(AccessibilityID.Paywall.showcaseStage)
    }

    @ViewBuilder
    private func stageContent(scale: CGFloat, size: CGSize) -> some View {
        if store.planIsReady {
            ZStack {
                stagePicture(size: size)
                    .opacity(shownPhase == .picture ? 1 : 0)
                sentence(scale: scale)
                    .opacity(shownPhase == .words ? 1 : 0)
            }
            .frame(width: size.width, height: size.height)
        } else {
            ProgressView()
                .frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder
    private func stagePicture(size: CGSize) -> some View {
        if currentBeat == .outcome {
            PaywallShowcaseOutcome(
                goal: dailyGoal,
                species: store.drawnCompanion,
                now: now,
                reduceMotion: reduceMotion,
                revealed: !animates || shownPhase == .picture,
                // The stage-up's sound on every stage the rider grows into, as every growth
                // here plays.
                onStageUp: { if animates { store.send(.showcaseSoundCued(.stageUp)) } }
            )
            .frame(width: size.width, height: size.height)
            // VoiceOver hears what the picture shows: the plan, from today to its end, for the
            // reader's goal.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(outcomeSentence))
        } else {
            showcaseStage(size: size)
        }
    }

    private func showcaseStage(size: CGSize) -> some View {
        PaywallShowcaseStage(
            beat: currentBeat,
            species: store.drawnCompanion,
            journeyID: store.drawnCompanionJourneyID,
            name: companionName ?? "",
            goal: dailyGoal,
            reduceMotion: reduceMotion,
            now: now,
            device: device,
            size: size,
            cue: cue,
            notificationShown: notificationShown
        )
        // A fold or an unfold redraws the device rather than morphing one into the other.
        .id(device)
    }

    /// The reaction the creature plays: the one started in the scene in front, if any.
    private var cue: CreatureShowcaseView.Cue? { reactionCue }

    /// The beat as it is now, whether its picture is in sight, and whether its reaction has
    /// started: what the haptics and the sounds follow, so one on a scene's first beat waits for
    /// the picture to fade in, and a reaction's for the reaction.
    private var moment: PaywallShowcaseMoment {
        let inSight = animates && shownPhase == .picture
        return PaywallShowcaseMoment(beat: currentBeat, inSight: inSight, reacting: inSight && reactionCue != nil)
    }

    /// The tank's haptics and sounds on the beats that have them, as the tank plays them, each
    /// as its beat's picture comes into sight.
    ///
    /// **Haptics.** A stage-up is one heavy tap (`HapticsService.stageAdvanced`), on the first
    /// walk's growth. The last growth is the tank completing, the final segment being both events
    /// at once, so it plays the completion's payoff (`HapticsService.celebrate`): the success and
    /// the heavy tap together, as the creature grows on the completed screen - not as the screen
    /// arrives, which is not what the tank buzzes for. A reaction - the bubbles, the spin - taps
    /// as the tank's reactions do; under Reduce Motion none is played, so neither is its tap.
    ///
    /// **Sounds.** Each reaction's, sent to the feature, whose sound service plays them as the
    /// app does (`PaywallShowcaseSound`). The stage-up's is the scene player's, sent a moment
    /// ahead of its growth (`PaywallShowcaseBeat.stageUpSoundLead`).
    private struct BeatCues: ViewModifier {
        let moment: PaywallShowcaseMoment
        let reduceMotion: Bool
        let cue: @MainActor (PaywallShowcaseSound) -> Void

        func body(content: Content) -> some View {
            content
                .sensoryFeedback(.impact(weight: .heavy), trigger: moment, condition: Self.grows)
                .sensoryFeedback(.success, trigger: moment, condition: Self.completes)
                .sensoryFeedback(BubbleHoldFeedback.milestoneFeedback, trigger: moment, condition: Self.reacts)
                .onChange(of: moment) { old, new in
                    guard let sound = PaywallShowcaseSound(from: old, to: new, reduceMotion: reduceMotion) else { return }
                    cue(sound)
                }
        }

        private static func grows(_ old: PaywallShowcaseMoment, _ new: PaywallShowcaseMoment) -> Bool {
            new.inSight && new.beat != old.beat && (new.beat == .walk || new.beat == .grownUp)
        }

        private static func completes(_ old: PaywallShowcaseMoment, _ new: PaywallShowcaseMoment) -> Bool {
            new.inSight && new.beat != old.beat && new.beat == .grownUp
        }

        private static func reacts(_ old: PaywallShowcaseMoment, _ new: PaywallShowcaseMoment) -> Bool {
            new.reacting && !old.reacting
        }
    }

    /// What lets the loop restart when the scene comes back, once the week is read, or from the
    /// scene the reader skipped to, without restarting it on every other change.
    private struct TaskKey: Hashable {
        let active: Bool
        let animates: Bool
        let ready: Bool
        let skips: Int
    }

    // MARK: The loop

    /// Plays the scenes in turn, from the one in front, each its sentence, then its picture
    /// (`play(_:)`), and stops on the last: the reader's outcome, held over the button, as a video
    /// ends rather than starting again. A tap on the stage's left half plays a scene again, and
    /// on its right half from the last starts the video over.
    private func runLoop() async {
        let scenes = scenes
        guard !scenes.isEmpty else { return }
        var index = sceneIndex
        while !Task.isCancelled {
            await play(scenes[index])
            guard !Task.isCancelled, index + 1 < scenes.count else { return }
            index += 1
            sceneNumber = index
        }
    }

    /// One scene: the phone fades out and the sentence types in, letter by letter, and holds
    /// long enough to read; then the sentence fades and the phone fades in and plays the scene's
    /// beats, each held for its own time. Longer under Reduce Motion, where the sentence fades in
    /// whole and nothing moves to watch.
    private func play(_ scene: PaywallShowcaseScene) async {
        let slow = reduceMotion ? PaywallShowcaseScene.reduceMotionHold : 1
        sceneStartedAt = .now
        // The scene's arrival, for the showcase's drop-off curve.
        store.send(.showcaseSceneAppeared(PaywallShowcaseSceneArrival(
            scene: scene.caption.analyticsID,
            position: sceneIndex + 1,
            direction: pendingMove.direction,
            trigger: pendingMove.trigger
        )))
        pendingMove = (.forward, .autoplay)
        // The last scene's reaction is over: nothing reacts until this scene starts its own, and
        // the reminder's banner has gone.
        reactionCue = nil
        notificationShown = false
        var still = Transaction()
        still.disablesAnimations = true
        // Under Reduce Motion or VoiceOver the sentence is simply there, and fades in with the
        // stage; otherwise it starts untyped, whatever the last one reached.
        let types = !reduceMotion && !voiceOverEnabled
        withTransaction(still) { typed = types ? 0 : .max }
        withAnimation(.easeInOut(duration: PaywallShowcaseScene.handOver)) { phase = .words }
        guard await pause(PaywallShowcaseScene.handOver) else { return }

        // Out of sight now, so the phone can stand where the scene starts without being seen to
        // move: below the stage for the first scene, from where it rises in.
        guard let first = scene.beats.first else { return }
        withTransaction(still) { beat = first == .arrive ? .offstage : first }

        if types, scene.caption.showsWords {
            let characters = Array(sentence(for: scene.caption).characters)
            let typedIn = await Typewriter.play(
                Typewriter.beats([Typewriter.Line(characters)]),
                land: { typed = $0.typed },
                tap: { keystrokes += 1 }
            )
            guard typedIn else { return }
            typed = .max
        }
        if scene.caption.showsWords {
            guard await pause(PaywallShowcaseScene.reading * slow) else { return }
        }

        withAnimation(.easeInOut(duration: PaywallShowcaseScene.handOver)) { phase = .picture }
        if first == .arrive, !reduceMotion {
            withAnimation(.smooth(duration: 0.8)) { beat = .arrive }
        } else if first == .arrive {
            withTransaction(still) { beat = .arrive }
        }
        for (offset, next) in scene.beats.enumerated() {
            if offset > 0 {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.5) : .smooth(duration: next.moveDuration)) {
                    beat = next
                }
            }
            let hold = next.hold * slow
            if next == .reminder {
                // The camera settles on the top of the phone, then the reminder arrives as a
                // notification does: dropping in under the status bar with the system's tone.
                guard await pause(PaywallShowcaseBeat.notificationDelay) else { return }
                withAnimation(reduceMotion ? .easeIn(duration: 0.3) : .spring(response: 0.42, dampingFraction: 0.72)) {
                    notificationShown = true
                }
                store.send(.showcaseSoundCued(.notification))
                guard await pause(max(0, hold - PaywallShowcaseBeat.notificationDelay)) else { return }
            } else if let reaction = next.reaction(reduceMotion: reduceMotion) {
                // The creature reacts a moment into the beat, once it has been seen at rest, and
                // once: a cue with an id the tank has not had yet.
                guard await pause(next.reactionDelay) else { return }
                reactionsStarted += 1
                reactionCue = CreatureShowcaseView.Cue(id: reactionsStarted, reaction: reaction)
                guard await pause(max(0, hold - next.reactionDelay)) else { return }
            } else if scene.beats.indices.contains(offset + 1), scene.beats[offset + 1].growsInSight {
                // The stage-up's sound swells in, peaking a few tenths of a second after it
                // starts, so it is sent ahead of the growth it belongs to: its peak lands with
                // the rings rather than trailing them.
                let lead = min(hold, PaywallShowcaseBeat.stageUpSoundLead)
                guard await pause(hold - lead) else { return }
                store.send(.showcaseSoundCued(.stageUp))
                guard await pause(lead) else { return }
            } else {
                guard await pause(hold) else { return }
            }
        }
    }

    /// Sleeps `seconds`, and says whether the loop should go on.
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    /// Moves to the scene `by` scenes on, wrapping round the loop, and plays it from its
    /// sentence.
    private func skip(by offset: Int) {
        let scenes = scenes
        guard !scenes.isEmpty, store.planIsReady, animates else { return }
        sceneNumber = (sceneIndex + offset + scenes.count) % scenes.count
        pendingMove = (offset < 0 ? .back : .forward, .tap)
        skips += 1
    }

    /// The stage's halves: the right one skips a scene on, the left one back, as a story does.
    /// Hidden from VoiceOver, which reads every scene's sentence in turn instead.
    private var skipAreas: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { skip(by: -1) }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { skip(by: 1) }
        }
        .accessibilityHidden(true)
    }

    // MARK: The heading

    /// "Your days with {name}", under "Based on your answers" where there are some. The page's
    /// title, so it takes VoiceOver's focus when the page arrives.
    private func heading(scale: CGFloat) -> some View {
        VStack(spacing: 3 * scale) {
            if Self.isBasedOnAnswers(profile) {
                Text("Based on your answers", bundle: .module)
                    .paywallFont(.subheadline, weight: .semibold)
                    .sceneOverlayForegroundStyle(secondary: true)
            }

            Group {
                if let companionName {
                    Text("Your days with \(companionName)", bundle: .module)
                } else {
                    Text("Your days with your companion", bundle: .module)
                }
            }
            .paywallFont(.title2, weight: .bold)
            .sceneOverlayForegroundStyle()
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focusedStep, equals: .showcase)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    // MARK: The progress

    /// One segment a scene, as a story's: the ones played full, the one in front filling as it
    /// plays, the ones to come empty. Decorative to VoiceOver.
    private func progress(scale: CGFloat) -> some View {
        let scenes = scenes
        let index = sceneIndex
        let duration = scenes.indices.contains(index)
            ? scenes[index].duration(reduceMotion: reduceMotion, typing: typingTime(of: scenes[index]))
            : 1
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates || scenePhase != .active)) { timeline in
            let played = animates
                ? min(1, max(0, timeline.date.timeIntervalSince(sceneStartedAt) / max(0.1, duration)))
                : 0
            HStack(spacing: 4 * scale) {
                ForEach(scenes.indices, id: \.self) { segment in
                    let fill = segment < index ? 1 : segment == index ? played : 0
                    GeometryReader { bar in
                        Capsule()
                            .fill(.primary.opacity(0.18))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(.primary.opacity(0.7))
                                    .frame(width: bar.size.width * fill)
                            }
                    }
                    .frame(height: 3 * scale)
                }
            }
        }
        .sceneOverlayForegroundStyle()
        .accessibilityHidden(true)
    }

    // MARK: The sentence

    /// The scene's one sentence, large in the middle of the empty stage, typing itself in on the
    /// app's typewriter (`Typewriter`, `TypedTextRenderer`), the onboarding companion page's: the
    /// whole sentence is laid out from the start and only its letters are drawn as they arrive,
    /// so the words never re-wrap, each with a tap.
    private func sentence(scale: CGFloat) -> some View {
        let scenes = scenes
        let caption = scenes.indices.contains(sceneIndex) ? scenes[sceneIndex].caption : nil
        let text = caption.flatMap { $0.showsWords ? sentence(for: $0) : nil }
        return Group {
            if let text {
                Text(text)
                    .typed(TypedTextRenderer(typed: shownTyped, count: text.characters.count))
            }
        }
        .paywallFont(.title, weight: .bold)
        .sceneOverlayForegroundStyle()
        .multilineTextAlignment(.center)
        // The words need room to be read at a glance; past the first accessibility size they
        // would not fit the stage.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: 480 * scale)
        .padding(.horizontal, 32 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sensoryFeedback(Typewriter.keystroke, trigger: keystrokes)
    }

    /// How long `scene`'s sentence takes to type, from its first letter to its last.
    private func typingTime(of scene: PaywallShowcaseScene) -> Double {
        guard !reduceMotion, !voiceOverEnabled, scene.caption.showsWords,
              let last = Typewriter.beats([Typewriter.Line(Array(sentence(for: scene.caption).characters))]).last
        else { return 0 }
        let parts = last.offset.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    /// What VoiceOver reads for the stage, which it cannot watch: the loop in a sentence, then
    /// every scene's sentence in the loop's order. Only the spinner's label until the week is in.
    @ViewBuilder
    private var stageForVoiceOver: some View {
        if store.planIsReady {
            VStack {
                stageLabel
                ForEach(scenes, id: \.caption) { scene in
                    Text(sentence(for: scene.caption))
                }
            }
        } else {
            Text("Loading your walking plan", bundle: .module)
        }
    }

    /// One sentence, the reader's own number, time or count of days picked out in the accent:
    /// localized in the locale the page is drawn in, as an attributed string, so one value gives
    /// both the text drawn and the characters the typewriter counts.
    private func sentence(for caption: PaywallShowcaseCaption) -> AttributedString {
        let name = sentenceName
        switch caption {
        case let .growsWithSteps(lead):
            switch lead {
            case .plain:
                return localized("Every step you take grows \(name).")
            case .busy:
                return localized("Even a short walk grows \(name).")
            case .start:
                return localized("Start easy. Every step grows \(name).")
            case .scrolling:
                return localized("Swap some scrolling for steps that grow \(name).")
            case .effort:
                return localized("Just walk. \(name) grows with every step.")
            }
        case .dailyGoal:
            return localized("Your daily goal: \(highlight(dailyGoal.formatted(.number.locale(locale)))) steps")
        case .planTarget:
            if let arrival = planArrival {
                let target = highlight(WalkPlanProjection.targetSteps.formatted(.number.locale(locale)))
                let day = highlight(arrival.formatted(.dateTime.month(.abbreviated).day().locale(locale)))
                return localized("Then up to \(target) steps a day by \(day)")
            }
            return localized("Keep up your \(highlight(dailyGoal.formatted(.number.locale(locale)))) steps a day.")
        case .sky:
            return localized("Your tank’s sky shows when it’s dry enough to walk.")
        case .homeScreen:
            return localized("\(name) lives on your Home Screen.")
        case .wrist:
            return localized("\(name) comes along on your wrist.")
        case let .reminder(forgetting):
            if reminderScheduled, let clockTime {
                let time = highlight(clockTime.formatted(.dateTime.hour().minute().locale(locale)))
                return forgetting
                    ? localized("A nudge at \(time), so you never forget.")
                    : localized("A gentle nudge at \(time).")
            }
            return localized("A gentle nudge, whenever you want one.")
        case .outcome:
            return outcomeSentence
        case .grownUp:
            if let days = daysToGrowUp {
                return localized("\(name) grows up in about \(days) days.")
            }
            return localized("Keep walking, and \(name) grows up.")
        }
    }

    /// The end, in the reader's words: from today's goal to 8,000 a day by the plan's date, for the
    /// goal they ticked first on the tour (the goal page's order), or "without forcing it" with
    /// none; and for a reader already there, their own number kept up with no streak to break.
    /// Only the plan's arithmetic and the reader's own reason: nothing promised about the body.
    private var outcomeSentence: AttributedString {
        let from = highlight(dailyGoal.formatted(.number.locale(locale)))
        guard let arrival = planArrival else {
            return localized("\(from) steps a day, kept up without a streak to break.")
        }
        let to = highlight(WalkPlanProjection.targetSteps.formatted(.number.locale(locale)))
        let day = highlight(arrival.formatted(.dateTime.month(.abbreviated).day().locale(locale)))
        let goals = profile.goals ?? []
        switch OnboardingProfile.Goal.allCases.first(where: goals.contains) {
        case .energy:
            return localized("From \(from) to \(to) steps a day by \(day), for more energy.")
        case .mood:
            return localized("From \(from) to \(to) steps a day by \(day), for a better mood.")
        case .weight:
            return localized("From \(from) to \(to) steps a day by \(day), toward your weight goal.")
        case .fitness:
            return localized("From \(from) to \(to) steps a day by \(day), to get fitter.")
        case .habit:
            return localized("From \(from) to \(to) steps a day by \(day), as a daily habit.")
        case .outside:
            return localized("From \(from) to \(to) steps a day by \(day), with more time outside.")
        case nil:
            return localized("From \(from) to \(to) steps a day by \(day), without forcing it.")
        }
    }

    /// `value` from the paywall's catalog, in the locale the page is drawn in, the lookup `Text`
    /// makes.
    private func localized(_ value: String.LocalizationValue) -> AttributedString {
        AttributedString(localized: LocalizedStringResource(
            value,
            locale: locale,
            bundle: .atURL(Bundle.module.bundleURL)
        ))
    }

    private func highlight(_ value: String) -> AttributedString {
        var highlighted = AttributedString(value)
        highlighted.swiftUI.foregroundColor = Color.accentColor
        return highlighted
    }

    /// The day the plan reaches 8,000 steps a day, rising about 500 a week from the goal
    /// (`WalkPlanProjection`), or `nil` for a goal already there, where the plan is to keep it.
    private var planArrival: Date? {
        WalkPlanProjection.daysToTarget(fromGoal: dailyGoal).flatMap {
            calendar.date(byAdding: .day, value: $0, to: now)
        }
    }

    /// How many days the tank in the loop, a first tank, takes at the plan's goal
    /// (`StepPace.daysToGrowUp`), the number its completed screen then shows. `nil` past a
    /// fortnight, where a number of days would tell somebody who walks very little to give up.
    private var daysToGrowUp: Int? {
        StepPace.daysToGrowUp(steps: ProgressionBudgets.stepsBudget(forTankOrdinal: 1), goal: dailyGoal)
    }

    /// The reader's walk time from the tour, as a time of day, when it names one.
    private var clockTime: Date? {
        guard let hour = profile.walkTime?.hour, (0..<24).contains(hour),
              let minute = profile.walkTime?.minute, (0..<60).contains(minute) else { return nil }
        return Calendar.current.date(from: DateComponents(hour: hour, minute: minute))
    }

    // MARK: The bar

    /// "🐠 No payment due now" over "Try for $0.00", Brainrot's pair. Without a free week left
    /// on this Apple ID the line says the subscription can be cancelled and the button is the
    /// flow's Continue: neither may promise a trial StoreKit has said there is none of.
    private func bottomBar(scale: CGFloat) -> some View {
        VStack(spacing: 14 * scale) {
            HStack(spacing: 6 * scale) {
                // The app's own creature, as on the prices page, where Brainrot puts its brain.
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Group {
                    if store.showcaseOffersTrial {
                        Text("Paywall.Showcase.NoPaymentDue", bundle: .module)
                    } else {
                        Text("Paywall.Plans.CancelAnytime", bundle: .module)
                    }
                }
                .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)

            Button {
                store.send(.nextTapped)
            } label: {
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: buttonTitle,
                    reduceMotion: reduceMotion,
                    scale: scale
                )
                .paywallButtonLabel()
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.showcaseContinue)
        }
        .frame(maxWidth: 504 * scale)
        .padding(.horizontal, 18 * scale)
        .padding(.top, 14 * scale)
        .padding(.bottom, max(12 * scale, homeIndicatorOverlap + 4))
    }

    private var buttonTitle: Text {
        store.showcaseOffersTrial
            ? Text("Paywall.Showcase.TryFor \(store.trialStartPrice)", bundle: .module)
            : Text("Paywall.Guided.Continue", bundle: .module)
    }

    /// The loop in a sentence, for VoiceOver, which cannot watch it.
    private var stageLabel: Text {
        if let companionName {
            Text("Paywall.Showcase.Accessibility \(companionName)", bundle: .module)
        } else {
            Text("Paywall.Showcase.Accessibility.NoName", bundle: .module)
        }
    }
}

// MARK: - The scenes

/// A run of beats that share one sentence: one segment of the showcase's progress, and what a
/// tap on the stage skips over. It plays its sentence first, on the empty stage, then its beats.
struct PaywallShowcaseScene: Hashable {
    let caption: PaywallShowcaseCaption
    let beats: [PaywallShowcaseBeat]

    /// What the stage shows: the sentence typing in, or the picture it said.
    enum Phase: Hashable {
        case words, picture
    }

    /// The cross-fade between the picture and the words, either way.
    static let handOver = 0.4
    /// How long it holds, typed in whole, to be read before the picture comes.
    static let reading = 1.8
    /// How much longer everything holds under Reduce Motion, where nothing moves to watch.
    static let reduceMotionHold = 1.4

    /// How long the scene plays: the words, `typing` to type in and then read, then its beats'
    /// holds; the reading and the beats longer under Reduce Motion.
    func duration(reduceMotion: Bool, typing: Double) -> Double {
        let slow = reduceMotion ? Self.reduceMotionHold : 1
        let words = caption.showsWords ? Self.handOver + typing + Self.reading * slow : Self.handOver
        return words + beats.map(\.hold).reduce(0, +) * slow
    }

    /// The scenes `sequence` plays, in order: each run of consecutive beats with one sentence.
    static func scenes(along sequence: [PaywallShowcaseBeat], obstacles: WalkObstacles) -> [Self] {
        var scenes: [Self] = []
        for beat in sequence {
            let caption = PaywallShowcaseCaption.caption(for: beat, obstacles: obstacles)
            if let last = scenes.last, last.caption == caption {
                scenes[scenes.count - 1] = Self(caption: caption, beats: last.beats + [beat])
            } else {
                scenes.append(Self(caption: caption, beats: [beat]))
            }
        }
        return scenes
    }
}

// MARK: - The beats

/// One moment of the showcase's loop: what the stage shows, where its camera is, and how far the
/// reader's tank has got. `offstage` is the frame before `arrive`, the phone below the stage, so
/// the loop can start again from below without the camera sweeping back across it.
enum PaywallShowcaseBeat: Hashable, CaseIterable, Sendable {
    case offstage
    /// The phone rises in on the tank's first day, nothing walked.
    case arrive
    /// A walk: today's ring closes and the creature takes its first stage-up, with the stage-up's
    /// sound and heavy tap.
    case walk
    /// Cal AI's zoom into the ring and the goal it met.
    case zoomGoal
    /// Back out, days later, the creature a stage from grown.
    case daysLater
    /// The push into the tank's sunny sky, its sun and its dry-until readout, for a reader whose
    /// obstacle is the weather. Always the made-up sunny day, never the reader's forecast.
    case zoomSky
    /// The phone turns to the Home Screen with the medium widget on it.
    case widget
    /// The zoom into the widget.
    case zoomWidget
    /// The large widget on the Home Screen in the medium one's place.
    case widgetLarge
    /// The extra-large widget in the large one's place: iOS 27's portrait tile on an iPhone,
    /// the wide one on an iPad.
    case widgetExtraLarge
    /// The phone away to the left, the watch in its place.
    case watch
    /// The phone back on the tank, the walk reminder landing over it.
    case reminder
    /// The tank a moment before it completes: the bar a walk short of full, the creature a
    /// stage short of grown, today's walk most of the way. What the last scene's picture fades in
    /// on, so the completion that follows plays in sight rather than while the words are up.
    case nearlyGrown
    /// The tank's completed screen cross-fading in, the celebration's aura arriving with its
    /// ring and flash, "Tank complete!", the days and steps, and "Start a new tank": the
    /// creature still a stage short of grown, about to grow. No haptic: the tank buzzes for the
    /// growth, not for the screen.
    case celebrating
    /// The creature grows, once, on the completed screen: the tank's stage-up, its rings and
    /// bubbles, with its sound and the completion's payoff, the success and a heavy tap
    /// together.
    case grownUp
    /// The rings settled, the grown creature's barrel roll (`Reaction.flip`), with its sound and
    /// the tap every tank reaction plays.
    /// Under Reduce Motion it holds still, as a reaction handed to a creature is never played
    /// there.
    case spin
    /// The end: not the tank but the reader, without words. Their plan as a line rising from
    /// today's goal to 8,000 a day on its date, with their creature riding it and growing at
    /// every stage, the numbers and the days counting up, and the grown creature landing at the
    /// end in the completion's aura (`PaywallShowcaseOutcome`). The loop stops here, over the
    /// button.
    case outcome

    /// The loop, in order. The watch leads the widget for a reader who put the companion on
    /// their wrist and not on their Home Screen, so the place they chose is the first they see.
    /// The widgets run medium, large, extra-large; the last is left out on a device whose
    /// system has no extra-large tile (an iPhone before iOS 27). The push into the sky follows
    /// the tank days later only for a reader whose `obstacle` is the weather.
    static func sequence(
        placements: Set<OnboardingProfile.Placement>,
        hasExtraLargeWidget: Bool = true,
        obstacle: WalkObstacles.Obstacle? = nil
    ) -> [PaywallShowcaseBeat] {
        let watchFirst = placements.contains(.watch) && !placements.contains(.homeScreen)
        let widgets: [PaywallShowcaseBeat] = [.widget, .zoomWidget, .widgetLarge]
            + (hasExtraLargeWidget ? [.widgetExtraLarge] : [])
        let glances: [PaywallShowcaseBeat] = watchFirst
            ? [.watch] + widgets
            : widgets + [.watch]
        let sky: [PaywallShowcaseBeat] = obstacle == .weather ? [.zoomSky] : []
        return [.arrive, .walk, .zoomGoal, .daysLater] + sky + glances
            + [.reminder, .nearlyGrown, .celebrating, .grownUp, .spin, .outcome]
    }

    /// How long the beat stays on screen before the next, once its scene's sentence has been
    /// read: long enough to see what the sentence said.
    var hold: Double {
        switch self {
        case .offstage:   0
        case .arrive:     1.6
        case .walk:       2.6
        case .zoomGoal:   2.6
        case .daysLater:  2.6
        case .zoomSky:    2.6
        case .widget:     1.2
        case .zoomWidget: 2.0
        case .widgetLarge: 2.0
        case .widgetExtraLarge: 2.2
        case .watch:      2.8
        case .reminder:   3.0
        case .nearlyGrown: 1.2
        case .celebrating: 0.35
        case .grownUp:    2.2
        case .spin:       2.8
        case .outcome:    PaywallShowcaseOutcome.playTime
        }
    }

    /// How long the camera takes to get here.
    var moveDuration: Double {
        switch self {
        case .zoomGoal, .zoomWidget, .zoomSky: 0.9
        case .watch, .reminder, .widgetLarge, .widgetExtraLarge: 0.75
        default:                     0.6
        }
    }

    /// Where the completed screen is in its celebration on this beat, or `nil` for the active
    /// tank.
    var completion: CompanionTankCompletion? {
        switch self {
        case .celebrating: .arriving
        case .grownUp, .spin, .outcome: .grown
        default:           nil
        }
    }

    /// The tank reaction the creature plays as this beat comes into sight, or `nil`: the bubble
    /// burst (`Reaction.fart`, the one reaction that releases bubbles) on the tank days later,
    /// under the plan's sentence, and the barrel roll (`Reaction.flip`) once the completed
    /// screen's rings have settled. None under Reduce Motion, where a creature is never handed
    /// a reaction.
    func reaction(reduceMotion: Bool) -> Reaction? {
        guard !reduceMotion else { return nil }
        switch self {
        case .daysLater: return .fart
        case .spin:      return .flip
        default:         return nil
        }
    }

    /// Whether the creature grows as this beat arrives, in sight: its first stage-up on the
    /// first walk, and its last on the completed screen. Never the first beat of a scene, so a
    /// beat before it in the same scene is there to send its sound from.
    var growsInSight: Bool { self == .walk || self == .grownUp }

    /// How far ahead of a growth its stage-up sound is sent. The sound swells in, quiet for its
    /// first fifth of a second and loudest at about 0.4 s, and reaching the audio engine takes a
    /// little more, so sent with the growth it trailed the rings it belongs to (measured off a
    /// device recording, 2026-11-14).
    static let stageUpSoundLead = 0.25

    /// How far into the reminder's beat its notification arrives: once the camera has settled on
    /// the top of the phone.
    static let notificationDelay = 0.7

    /// How far into the beat its reaction starts: a second for the bubbles, so the creature is
    /// seen at rest on the tank days later before it blows them, once, and at once for the spin,
    /// whose wait was the completed screen's rings settling.
    var reactionDelay: Double {
        self == .daysLater ? 1.0 : 0
    }

    /// Which screen the phone shows.
    var showsHomeScreen: Bool {
        self == .widget || self == .zoomWidget || self == .widgetLarge || self == .widgetExtraLarge
    }

    /// Where the tank has got, as a share of the first tank's budget, and today's walk as a
    /// share of its goal, and which day of the tank it is. The days follow the goal: the tank
    /// grows up on the day walking the goal every day would grow it (`grownUpDay`), which the
    /// completed screen's "days to complete" says, and the days before it count up to that one.
    func progress(goal: Int, species: Species) -> CompanionTankProgress {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let segments = max(1, species.stageCount - 1)
        let perStage = budget / segments
        let grownUp = Self.grownUpDay(goal: goal)
        // A few steps past each line, so the stage it shows is certainly the one crossed.
        func past(_ stages: Int) -> Int { min(budget, perStage * stages + 120) }
        switch self {
        case .offstage, .arrive:
            return .init(tankSteps: 0, walkSteps: 0, walkGoal: goal, dayNumber: 1)
        case .walk, .zoomGoal:
            return .init(tankSteps: past(1), walkSteps: goal, walkGoal: goal, dayNumber: 1)
        case .daysLater, .zoomSky, .widget, .zoomWidget, .widgetLarge, .widgetExtraLarge, .watch:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal * 3 / 4, walkGoal: goal, dayNumber: max(1, grownUp - 1))
        case .reminder:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal / 5, walkGoal: goal, dayNumber: grownUp)
        case .nearlyGrown:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal * 4 / 5, walkGoal: goal, dayNumber: grownUp)
        case .celebrating, .grownUp, .spin, .outcome:
            return .init(tankSteps: budget, walkSteps: goal, walkGoal: goal, dayNumber: grownUp)
        }
    }

    /// The day the first tank grows up walking `goal` every day: its budget over the goal,
    /// rounded and at least one, as `StepPace.daysToGrowUp` counts it, so the completed screen
    /// says the number the sentence before it did. Past a fortnight too, where the sentence
    /// gives no number but the screen still counts the days.
    static func grownUpDay(goal: Int) -> Int {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        guard goal > 0 else { return 1 }
        return max(1, Int((Double(budget) / Double(goal)).rounded()))
    }
}

// MARK: - The stage

/// The showcase's picture for one beat: the phone, the watch and the reminder, placed by the
/// beat's camera in a stage of `size`. Every move between two beats is SwiftUI animating these
/// placements, so the stage holds no clock of its own.
struct PaywallShowcaseStage: View {

    let beat: PaywallShowcaseBeat
    let species: Species?
    let journeyID: Journey.ID?
    let name: String
    let goal: Int
    let reduceMotion: Bool
    let now: Date
    /// The reader's device, whose drawing, tank layout and Home Screen the stage shows.
    let device: MockupDevice
    let size: CGSize
    /// The reaction the creature plays on this beat, handed on to the tank (`reaction(reduceMotion:)`).
    var cue: CreatureShowcaseView.Cue? = nil
    /// Whether the walk reminder's banner is on the phone's screen.
    var notificationShown = false

    /// What each zoom fills the stage with, in points of `device.screen`: the steps panel with
    /// today's ring, and the widget.
    private var goalFocus: CGRect { CompanionTankPhoneScreen.walkPanelFrame(on: device) }
    /// The tank's sky with its sun and its readout, which the weather reader's zoom fills the
    /// stage with.
    private var skyFocus: CGRect { CompanionTankPhoneScreen.skyFrame(on: device) }
    /// Where the walk reminder lands, which its beat's camera eases in on.
    private var notificationFocus: CGRect { CompanionTankPhoneScreen.notificationBannerFrame(on: device) }
    private var widgetFocus: CGRect {
        HomeScreenWidgetPicture.widgetFrame(on: device, size: homeScreenWidgetSize)
    }

    /// Whether the larger widgets are placed on the Home Screen: on an iPhone, whose Home
    /// Screen the app draws at every size. An iPad's and a Duo's hold one size, so there the
    /// larger ones stand alone on the stage instead.
    private var placesLargerWidgets: Bool { device == .iPhone }

    /// The size the Home Screen holds the widget at on this beat.
    private var homeScreenWidgetSize: HomeScreenWidgetPicture.Size {
        guard placesLargerWidgets else { return .medium }
        switch beat {
        case .widgetLarge:      return .large
        case .widgetExtraLarge: return .extraLarge
        default:                return .medium
        }
    }

    var body: some View {
        if let species {
            let progress = beat.progress(goal: goal, species: species)
            let snapshot = CompanionTankPhoneScreen.snapshot(
                species: species,
                journeyID: journeyID,
                name: name,
                progress: progress,
                now: now
            )
            // Every widget the loop shows is drawn under a sunny sky, whatever the reader's.
            let widget = TankWidgetEntry.illustrativeSunny(date: now, snapshot: snapshot)
            let width = phoneWidth
            let shot = camera(phoneWidth: width)
            ZStack {
                phone(species: species, progress: progress, widget: widget)
                    .frame(width: width, height: width / aspect)
                    .scaleEffect(shot.phoneScale)
                    .offset(shot.phoneOffset)
                    .opacity(shot.phoneOpacity)

                if placesLargerWidgets {
                    // On the Home Screen instead.
                } else if beat == .widgetLarge {
                    widgetTile(widget, family: .systemLarge, canvas: TankWidgetShowcase.largeCanvas)
                        .transition(tileTransition)
                } else if beat == .widgetExtraLarge, let extraLarge = Self.extraLargeWidget(on: device) {
                    widgetTile(widget, family: extraLarge.family, canvas: extraLarge.canvas)
                        .transition(tileTransition)
                }

                WatchGlanceMockup(snapshot: snapshot, width: watchWidth)
                    .offset(x: shot.watchOffsetX)
                    .opacity(shot.watchOpacity)
            }
            .frame(width: size.width, height: size.height)
        }
    }

    // MARK: The pictures

    @ViewBuilder
    private func phone(species: Species, progress: CompanionTankProgress, widget: TankWidgetEntry) -> some View {
        DeviceMockup(device) {
            ZStack {
                CompanionTankPhoneScreen(
                    species: species,
                    journeyID: journeyID,
                    name: name,
                    reduceMotion: reduceMotion,
                    now: now,
                    progress: progress,
                    device: device,
                    // The loop ends on the tank's own celebration: the completed screen,
                    // where the creature grows once and then spins.
                    completion: beat.completion,
                    cue: cue
                )
                .opacity(beat.showsHomeScreen ? 0 : 1)

                if beat.showsHomeScreen {
                    // A new size is a new Home Screen, which cross-fades in as the camera moves.
                    HomeScreenWidgetPicture(device: device, widget: widget, size: homeScreenWidgetSize)
                        .id(homeScreenWidgetSize)
                        .transition(.opacity)
                }

                notificationBanner(species: species)
            }
            .frame(width: device.screen.width, height: device.screen.height)
        }
    }

    /// The walk reminder as a notification on the phone's screen: under the status bar at the
    /// banner's place, dropping in from behind the Dynamic Island with a little spring and
    /// growing to its size as iOS draws one arriving; fading in place under Reduce Motion. Drawn
    /// at the phone's own text size, as the screen's content is.
    private func notificationBanner(species: Species) -> some View {
        let frame = notificationFocus
        return OnboardingReminderPreview(species: species, name: name.isEmpty ? nil : name, goal: goal)
            .frame(width: frame.width)
            .environment(\.dynamicTypeSize, .large)
            .scaleEffect(notificationShown || reduceMotion ? 1 : 0.92, anchor: .top)
            .offset(y: notificationShown || reduceMotion ? 0 : -(frame.maxY + 24))
            .opacity(notificationShown ? 1 : 0)
            .padding(.top, frame.minY)
            .frame(width: device.screen.width, height: device.screen.height, alignment: .top)
            .clipped()
            .allowsHitTesting(false)
    }

    /// The extra-large tile `device` has, with its canvas: iOS 27's portrait tile on an
    /// iPhone (a Duo included), the wide one on an iPad, and none on an iPhone before iOS 27.
    static func extraLargeWidget(on device: MockupDevice) -> (family: WidgetFamily, canvas: CGSize)? {
        if device == .iPad {
            return (.systemExtraLarge, TankWidgetShowcase.extraLargeCanvas)
        }
        if #available(iOS 27.0, *) {
            return (.systemExtraLargePortrait, TankWidgetShowcase.extraLargePortraitCanvas)
        }
        return nil
    }

    /// A widget alone on the stage: the shipped widget at its family's canvas, cut to a
    /// widget's corners, as large as the stage holds it.
    private func widgetTile(_ entry: TankWidgetEntry, family: WidgetFamily, canvas: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let fit = min(
            (size.width - 32) / canvas.width,
            (size.height - 24) / canvas.height,
            1.5
        )
        return TankWidgetShowcase(entry: entry, family: family)
            // The widget's own look whatever the screen's, as on the Home Screen: its type is
            // white over its journey's dark palette.
            .environment(\.colorScheme, .dark)
            // Held to the default text size, as the canvas does not grow with the words.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(width: canvas.width, height: canvas.height)
            .clipShape(shape)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            .scaleEffect(fit)
            .frame(width: size.width, height: size.height)
    }

    /// The widgets come and go in place; outside Reduce Motion each rises a little as it comes.
    private var tileTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9))
    }

    // MARK: The camera

    /// The drawing's width over its height: a phone's tall one, an iPad's, a folded Duo's, or an
    /// open Duo's nearly square one.
    private var aspect: CGFloat { device.size.width / device.size.height }

    /// The device, as large as the stage holds it whole, with a little room round it, and never
    /// past its full size, where it would be drawn soft. A phone takes most of the stage's width;
    /// the wider drawings are held by its height.
    private var phoneWidth: CGFloat {
        min(size.width * 0.74, (size.height - 24) * aspect, device.size.width)
    }

    private var watchWidth: CGFloat {
        min(size.width * 0.62, (size.height - 24) * WatchGlanceMockup.aspectRatio, 300)
    }

    private struct Camera {
        var phoneScale: CGFloat = 1
        var phoneOffset: CGSize = .zero
        var phoneOpacity: Double = 1
        var watchOffsetX: CGFloat = 0
        var watchOpacity: Double = 0
    }

    /// Where everything stands on this beat. Under Reduce Motion the phone never moves or
    /// scales; the watch and the reminder fade in where they stand.
    private func camera(phoneWidth: CGFloat) -> Camera {
        var camera = Camera()
        let phoneHeight = phoneWidth / aspect
        let offstageX = size.width / 2 + phoneWidth
        camera.watchOffsetX = reduceMotion ? 0 : offstageX

        switch beat {
        case .offstage:
            camera.phoneOffset = CGSize(width: 0, height: size.height / 2 + phoneHeight / 2 + 40)
        case .arrive, .walk, .daysLater, .widget, .nearlyGrown, .celebrating, .grownUp, .spin, .outcome:
            break
        case .zoomGoal:
            zoom(&camera, on: goalFocus, phoneWidth: phoneWidth, toWidth: size.width * 1.05)
        case .zoomSky:
            zoom(&camera, on: skyFocus, phoneWidth: phoneWidth, toWidth: size.width * 1.05)
        case .zoomWidget:
            zoom(&camera, on: widgetFocus, phoneWidth: phoneWidth, toWidth: size.width * 0.96)
        case .widgetLarge, .widgetExtraLarge:
            if placesLargerWidgets {
                // The camera pulls back out: a large or extra-large widget is big enough to read
                // on the whole phone, and the phone around it shows it is on the Home Screen.
                break
            }
            // The phone fades where the zoom left it, so the larger widget takes the medium
            // one's place rather than the phone's.
            zoom(&camera, on: widgetFocus, phoneWidth: phoneWidth, toWidth: size.width * 0.96)
            camera.phoneOpacity = 0
        case .watch:
            // Out of sight before it moves, so a phone faded behind the widgets never shows
            // sliding away.
            camera.phoneOpacity = 0
            if !reduceMotion {
                camera.phoneOffset = CGSize(width: -offstageX, height: 0)
            }
            camera.watchOffsetX = 0
            camera.watchOpacity = 1
        case .reminder:
            // In on the top of the phone, where the notification lands, near enough to read.
            zoom(&camera, on: notificationFocus.insetBy(dx: -8, dy: -12), phoneWidth: phoneWidth, toWidth: size.width * 0.98)
        }
        if reduceMotion {
            camera.phoneScale = 1
            camera.phoneOffset = .zero
        }
        return camera
    }

    /// Cal AI's push-in: scales the device so `focus` - a rectangle on its screen - spans
    /// `toWidth` of the stage, as far as the stage's height allows, and moves it so the
    /// rectangle's middle lands in the stage's middle.
    private func zoom(_ camera: inout Camera, on focus: CGRect, phoneWidth: CGFloat, toWidth: CGFloat) {
        let unit = phoneWidth / device.size.width
        let origin = device.screenOrigin
        let byWidth = toWidth / (focus.width * unit)
        let byHeight = (size.height * 0.9) / (focus.height * unit)
        let scale = max(1, min(byWidth, byHeight))
        // The focus's middle measured from the drawing's centre, in stage points before the zoom.
        let fromCentre = CGSize(
            width: (origin.x + focus.midX - device.size.width / 2) * unit,
            height: (origin.y + focus.midY - device.size.height / 2) * unit
        )
        camera.phoneScale = scale
        camera.phoneOffset = CGSize(width: -fromCentre.width * scale, height: -fromCentre.height * scale)
    }
}
