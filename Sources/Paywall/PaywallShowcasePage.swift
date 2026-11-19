import AppDependencies
import AudioServices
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
/// **It plays like a narrated reel: the words and the picture at once** (`PaywallShowcaseScene`).
/// Each scene cuts in under a curtain of rising bubbles (`PaywallShowcaseBubbleWipe`) with its
/// one short sentence large across the top of the stage and its picture already playing under
/// it. The sentence comes in a word at a time, at a speaking pace (`WordRevealRenderer`):
/// what the moment means for the reader (`PaywallShowcaseCaption`), its hero word - their own
/// number, time or companion, in the accent - arriving larger and settling into place with one
/// tap. Nothing waits for the reading: the scene holds only as long as its picture plays, or a
/// beat past its last word where the words run longer. Every other scene the water behind it
/// glows in the accent, so each cut reads as one. Segments over the stage fill as each scene
/// plays, so the reader can see how long it is and where it ends, and a tap on the right or the
/// left half of the stage skips a scene forward or back, so the reader sets the pace.
///
/// **It opens on the payoff**: the companion grown, on its completed tank, before Day 1 shows how
/// it gets there - the reel's own order, the result before the how.
///
/// It replaced (2026-11-14) words typed a letter at a time on an empty stage, held to be read
/// before the picture played, which left the stage without a picture for close to half the
/// video; before that, a subtitle under the playing phone, which most readers never looked down
/// to, and a card of three lines.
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
/// as onboarding page one draws it (`CompanionTankPhoneScreen`), the widget as
/// the widget how-to draws it on its Home Screen (`HomeScreenWidgetPicture`), the watch as the
/// placement page draws it (`WatchGlanceMockup`), and the reminder as the tour's reminders page
/// draws it (`OnboardingReminderPreview`). The stage-ups are the tank's own flourish, which the
/// creature plays whenever its stage changes.
///
/// **It waits for the reader's week.** Until Health has answered (`State.planIsReady`) a spinner
/// stands in for the stage and the loop does not start, so the goal the tank and the sentences
/// say is never one the week is a moment from replacing.
///
/// **Under Reduce Motion nothing slides or zooms**: the scenes and the beats cross-fade in place,
/// held longer, with no bubbles, and each sentence is there whole. VoiceOver reads the loop as one sentence
/// and every scene's sentence in turn, and the tap areas are hidden from it. The loop runs only while the scene is active. **It names
/// no price** but the free trial's zero.
struct PaywallShowcasePage: View {

    let store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    let statusBarBottom: CGFloat
    let homeIndicatorOverlap: CGFloat
    /// The beat the loop starts on, and the one it holds on when it does not run: the snapshot
    /// suites pass each beat in turn.
    var initialBeat: PaywallShowcaseBeat = .teaserGrown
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
    /// The scene whose sentence the stage shows: the one in front once the cut into it has
    /// covered the stage.
    @State private var captionNumber = 0
    /// How many of the sentence's words have come in (`WordRevealRenderer`), animated
    /// from nothing to the sentence's end as the scene plays.
    @State private var revealed = WordRevealRenderer.whole
    /// Counts the hero words that have landed: each one plays the next tap.
    @State private var heroTaps = 0
    /// Whether the stage's sentence and picture are drawn: off for the moment of a cut, and
    /// until the first scene has cut in.
    @State private var stageVisible = false
    /// Counts the goals met in the close-up on the ring: each one plays the success.
    @State private var goalsMet = 0
    /// Counts the cuts: each one starts the bubbles' curtain.
    @State private var wipes = 0
    /// Whether a later stage plays the tank's stage-up: not for the frame a cut swaps the next
    /// scene in, out of sight, so the creature opens each scene at that scene's stage rather than
    /// playing the stages between as stage-ups in sight. Only a beat inside a scene grows it.
    /// The phone is not drawn afresh for it: rebuilding its water, particles and creature at
    /// every cut stalled the frames right after it.
    @State private var stageGrowsInPlace = true
    /// The tank's counters climbing to the beat in front from where the beat before left them,
    /// while they do (`PaywallShowcaseCount`).
    @State private var counting: PaywallShowcaseCount?
    /// The video's music bed (`AmbientAudioID.paywallShowcase`): played once from the first
    /// scene, faded out under the celebration as the creature lands on the plan, and stopped
    /// when the page goes or the app does. The page's own player, on the sound effects'
    /// session, so it keeps to the silent switch and mixes with whatever else is playing.
    @State private var musicBed = SustainedSoundEffectPlayer(AmbientAudioID.paywallShowcase)
    /// The posture an iPhone Duo's hinge reports, which the drawn device follows as it folds.
    @State private var duoPosture: DuoPosture?
    /// Whether the reminder the tour offered is really set, which the reminder sentence says.
    @State private var reminderScheduled = false
    /// When the scene in front began, which its progress segment fills from.
    @State private var sceneStartedAt: Date?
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

    /// How long the music bed takes to fade out under the celebration as the creature lands.
    static let musicHandOver = 0.8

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

    /// How far the sentence has come in: in the snapshot suites, which do not play, whole.
    private var shownRevealed: Double { animates ? revealed : WordRevealRenderer.whole }

    /// The scene whose sentence is drawn: in the snapshot suites, the one holding the beat they
    /// pinned.
    private var captionIndex: Int {
        let scenes = scenes
        guard !animates, let pinned = scenes.firstIndex(where: { $0.beats.contains(initialBeat) }) else {
            return scenes.isEmpty ? 0 : min(captionNumber, scenes.count - 1)
        }
        return pinned
    }

    /// Whether the sentences come in a word at a time: not under Reduce Motion, which asks for
    /// things to be there rather than to arrive, nor under VoiceOver, which reads them whole.
    private var revealsWords: Bool { !reduceMotion && !voiceOverEnabled }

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
        // The music bed stops with the scene and with the page: the reel picks up again where
        // it was when the app comes back, the music only when the video starts over.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { musicBed.stop() }
        }
        .onDisappear { musicBed.stop() }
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

    /// The stage: the scene's sentence over its picture, a spinner until the week is in, the
    /// bubbles of a cut, the halves a tap skips by, and what the beats buzz and sound. Split out
    /// of `content` and its pieces into functions of their own, which the type checker could not
    /// get through as one expression.
    private func stage(scale: CGFloat) -> some View {
        GeometryReader { proxy in
            stageContent(scale: scale, size: proxy.size)
        }
        .background { sceneGlow }
        .clipped()
        .overlay {
            if !reduceMotion {
                PaywallShowcaseBubbleWipe(trigger: wipes)
            }
        }
        .overlay { skipAreas }
        .sensoryFeedback(.impact(weight: .heavy), trigger: heroTaps)
        .sensoryFeedback(.success, trigger: goalsMet)
        .task(id: counting) {
            // The counters stop climbing once they have landed, so the stage stops redrawing.
            guard let counting else { return }
            let left = counting.startedAt.addingTimeInterval(PaywallShowcaseCount.duration).timeIntervalSinceNow
            try? await Task.sleep(for: .seconds(max(0, left)))
            if !Task.isCancelled, self.counting == counting { self.counting = nil }
        }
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
            VStack(spacing: 6 * scale) {
                if showsCaption {
                    sentence(scale: scale)
                }
                GeometryReader { picture in
                    stagePicture(size: picture.size)
                }
                // A zoomed phone runs past the picture's room; cut to it, so it never covers
                // the sentence above.
                .clipped()
            }
            .opacity(stageVisible || !animates ? 1 : 0)
            .frame(width: size.width, height: size.height)
        } else {
            ProgressView()
                .frame(width: size.width, height: size.height)
        }
    }

    /// Whether the scene in front has words: every scene but the end, whose picture says it, and
    /// takes the whole stage.
    private var showsCaption: Bool {
        let scenes = scenes
        return scenes.indices.contains(captionIndex) && scenes[captionIndex].caption.showsWords
    }

    /// The water glowing in the accent behind every other scene, so each cut reads as one, as
    /// the reel's light and dark scenes take turns. Faint, so the words over it keep their
    /// contrast.
    private var sceneGlow: some View {
        RadialGradient(
            colors: [Color.accentColor.opacity(0.3), Color.accentColor.opacity(0)],
            center: .center,
            startRadius: 0,
            endRadius: 340
        )
        .opacity(animates && store.planIsReady && captionIndex % 2 == 1 ? 1 : 0)
        .animation(.easeInOut(duration: 0.35), value: captionIndex)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func stagePicture(size: CGSize) -> some View {
        if currentBeat.isEnd {
            PaywallShowcaseOutcome(
                goal: dailyGoal,
                species: store.drawnCompanion,
                now: now,
                reduceMotion: reduceMotion,
                revealed: true,
                released: currentBeat != .outcome,
                cue: currentBeat == .wiggle || currentBeat == .offer ? cue : nil,
                showsOffer: currentBeat == .offer && store.showcaseOffersTrial,
                // The stage-up's sound on every stage the rider grows into, as every growth
                // here plays.
                onStageUp: { if animates { store.send(.showcaseSoundCued(.stageUp)) } },
                // The bed hands over to the celebration, in its relative key, as the creature lands.
                onLanded: { if animates { musicBed.fadeOut(over: Self.musicHandOver) } }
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
            notificationShown: notificationShown,
            counting: animates ? counting : nil,
            growsInPlace: stageGrowsInPlace
        )
        // A fold or an unfold redraws the device rather than morphing one into the other.
        .id(device)
    }

    /// The reaction the creature plays: the one started in the scene in front, if any.
    private var cue: CreatureShowcaseView.Cue? { reactionCue }

    /// The beat as it is now, whether its picture is in sight, and whether its reaction has
    /// started: what the haptics and the sounds follow, so one on a scene's first beat plays as
    /// the cut lands on it, and a reaction's with the reaction. Nothing is in sight in the
    /// snapshot suites, which do not play.
    private var moment: PaywallShowcaseMoment {
        let inSight = animates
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
            new.inSight && new.beat != old.beat && new.beat.growsInSight
        }

        private static func completes(_ old: PaywallShowcaseMoment, _ new: PaywallShowcaseMoment) -> Bool {
            new.inSight && new.beat != old.beat && new.beat.completesTank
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

    /// Plays the scenes in turn, from the one in front, each cutting in with its sentence over
    /// its picture (`play(_:)`), and stops on the last: the reader's outcome, held over the button, as a video
    /// ends rather than starting again. A tap on the stage's left half plays a scene again, and
    /// on its right half from the last starts the video over.
    private func runLoop() async {
        let scenes = scenes
        guard !scenes.isEmpty else { return }
        var index = sceneIndex
        // The music bed plays from the video's start: the first time, and whenever the reader
        // starts it over from its end. A run that picks up mid-video, back from the background or
        // after a skip, leaves it as it is.
        if index == 0 {
            musicBed.stop()
            musicBed.start()
        }
        while !Task.isCancelled {
            await play(scenes[index])
            guard !Task.isCancelled, index + 1 < scenes.count else { return }
            index += 1
            sceneNumber = index
        }
    }

    /// One scene: the cut - the bubbles rising through the stage as the scene before fades under
    /// them, and this one fading in as they clear - then its sentence coming in a word at a time
    /// over its picture, which plays its beats at once, each held for its own time, and holds a
    /// beat past the last word where the words run longer. Longer under Reduce Motion, where the
    /// sentence is there whole, the cut is a cross-fade and nothing moves to watch.
    private func play(_ scene: PaywallShowcaseScene) async {
        let slow = reduceMotion ? PaywallShowcaseScene.reduceMotionHold : 1
        let index = sceneIndex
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
        guard let first = scene.beats.first else { return }

        // The cut: the bubbles rise and the scene before fades under them.
        if !reduceMotion {
            wipes += 1
            store.send(.showcaseSoundCued(.bubbleCurtain))
        }
        withAnimation(.easeIn(duration: PaywallShowcaseScene.cut * 0.8)) { stageVisible = false }
        guard await pause(PaywallShowcaseScene.cut) else { return }

        // Covered now, so the scene can stand where it starts without being seen to move: the
        // phone below the stage for the opening, from where it rises in, and the sentence
        // nowhere yet.
        let words = RevealedWords(sentence(for: scene.caption))
        let rises = first.risesIn && !reduceMotion
        let from = beat
        withTransaction(still) {
            stageGrowsInPlace = false
            captionNumber = index
            revealed = revealsWords ? 0 : WordRevealRenderer.whole
            beat = rises ? .offstage : first
            startCount(from: from, to: first)
        }
        withAnimation(.easeOut(duration: PaywallShowcaseScene.cut)) { stageVisible = true }
        if revealsWords, scene.caption.showsWords {
            withAnimation(.linear(duration: words.end * PaywallShowcaseScene.wordInterval)) {
                revealed = words.end
            }
        }
        // A frame for the swap to land - the creature at the scene's stage, the phone below the
        // stage for the opening - before the scene's own growths may play and the phone rises.
        guard await pause(1.0 / 30) else { return }
        if rises {
            // Still swapping stages at once: the phone below the stage draws Day 1's tank, and
            // the rise hands it the opening's, which must not grow through the stages between.
            withAnimation(.smooth(duration: 0.8)) { beat = first }
            guard await pause(1.0 / 30) else { return }
        }
        stageGrowsInPlace = true
        // The hero word taps as it lands, while the picture plays on; stopped with the scene.
        let revealing = revealsWords && scene.caption.showsWords
        let heroTap = Task { await tapHero(of: words, revealing: revealing) }
        defer { heroTap.cancel() }
        let clock = ContinuousClock()
        let started = clock.now

        for (offset, next) in scene.beats.enumerated() {
            if offset > 0 {
                let from = beat
                withAnimation(reduceMotion ? .easeInOut(duration: 0.5) : .smooth(duration: next.moveDuration)) {
                    beat = next
                }
                startCount(from: from, to: next)
            }
            let hold = next.hold * slow
            if next.meetsGoal {
                // The count lands on the goal, the ring closes, and the success plays with it.
                let landing = reduceMotion ? 0 : next.countDelay + PaywallShowcaseCount.duration
                guard await pause(min(hold, landing)) else { return }
                goalsMet += 1
                guard await pause(max(0, hold - landing)) else { return }
            } else if next == .reminder {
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
            } else if scene.beats.indices.contains(offset + 1), scene.beats[offset + 1].soundsStageUp {
                // The stage-up's sound swells in, peaking a few tenths of a second after it
                // starts, so it is sent ahead of the growth or the bloom it belongs to: its peak
                // lands with the rings rather than trailing them.
                let lead = min(hold, PaywallShowcaseBeat.stageUpSoundLead)
                guard await pause(hold - lead) else { return }
                store.send(.showcaseSoundCued(.stageUp))
                guard await pause(lead) else { return }
            } else {
                guard await pause(hold) else { return }
            }
        }

        // Words that run longer than the picture hold a beat past their last word, so they are
        // read before the next cut.
        let reading = PaywallShowcaseScene.readingTime(
            words: scene.caption.showsWords ? words.count : 0,
            reveals: revealsWords,
            reduceMotion: reduceMotion
        )
        let played = started.duration(to: clock.now)
        let seconds = Double(played.components.seconds) + Double(played.components.attoseconds) / 1e18
        if reading > seconds {
            guard await pause(reading - seconds) else { return }
        }
    }

    /// Taps as the sentence's first hero word lands, if it has one and it comes in a word at a
    /// time: a sentence that is simply there has no moment to tap on.
    private func tapHero(of words: RevealedWords, revealing: Bool) async {
        guard revealing, let hero = words.firstHero else { return }
        guard await pause((Double(hero) + 0.35) * PaywallShowcaseScene.wordInterval) else { return }
        heroTaps += 1
    }

    /// Starts the tank's counters climbing from where `from` left them to `to`, where the two
    /// differ by a walk or by days (`PaywallShowcaseCount.start`); otherwise leaves them still.
    private func startCount(from: PaywallShowcaseBeat?, to: PaywallShowcaseBeat) {
        guard !reduceMotion, let from, let species = store.drawnCompanion,
              let start = PaywallShowcaseCount.start(from: from, to: to, goal: dailyGoal, species: species)
        else {
            counting = nil
            return
        }
        counting = PaywallShowcaseCount(from: start, startedAt: .now.addingTimeInterval(to.countDelay))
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
            ? scenes[index].duration(
                reduceMotion: reduceMotion,
                words: RevealedWords(sentence(for: scenes[index].caption)).count,
                reveals: revealsWords
            )
            : 1
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates || scenePhase != .active)) { timeline in
            let played: Double = if animates, let sceneStartedAt {
                min(1, max(0, timeline.date.timeIntervalSince(sceneStartedAt) / max(0.1, duration)))
            } else {
                0
            }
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

    /// The scene's one sentence, large across the top of the stage over its playing picture,
    /// coming in a word at a time (`WordRevealRenderer`): the whole sentence is laid out
    /// from the start and only its words are drawn as they arrive, so nothing re-wraps. It keeps
    /// three lines' room whatever it says, so the picture under it stands still from one scene to
    /// the next, and wraps rather than shrinks. Decorative to VoiceOver, which
    /// reads every scene's sentence from the stage instead.
    private func sentence(scale: CGFloat) -> some View {
        let scenes = scenes
        let caption = scenes.indices.contains(captionIndex) ? scenes[captionIndex].caption : nil
        let text = caption.flatMap { $0.showsWords ? sentence(for: $0) : nil }
        return ZStack {
            // Three lines' room, whatever the sentence says.
            Text(verbatim: "A\nA\nA")
                .hidden()
            if let text {
                // Wrapped rather than shrunk, so every sentence is drawn at one size.
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textRenderer(WordRevealRenderer(revealed: shownRevealed, words: RevealedWords(text)))
            }
        }
        .paywallFont(.title, weight: .heavy)
        .sceneOverlayForegroundStyle()
        .multilineTextAlignment(.center)
        // The words need room to be read at a glance; past the first accessibility size they
        // would not fit the stage.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: 480 * scale)
        .padding(.horizontal, 28 * scale)
        .padding(.top, 4 * scale)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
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
                // The end's offer, which the video fades into.
                if store.showcaseOffersTrial {
                    Text("Paywall.Showcase.FreeTrial", bundle: .module)
                }
            }
        } else {
            Text("Loading your walking plan", bundle: .module)
        }
    }

    /// One sentence, its hero picked out in the accent: the reader's own number or time, or
    /// their companion's name where the sentence has neither. Localized in the locale the page
    /// is drawn in, as an attributed string, so one value gives both the text drawn and the words
    /// the reveal counts (`RevealedWords`).
    private func sentence(for caption: PaywallShowcaseCaption) -> AttributedString {
        let name = highlight(sentenceName)
        switch caption {
        case .teaser:
            return localized("This is \(name), all grown up.")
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

    /// The reader's walk time from the tour, as a time of day, when it names one.
    private var clockTime: Date? {
        guard let hour = profile.walkTime?.hour, (0..<24).contains(hour),
              let minute = profile.walkTime?.minute, (0..<60).contains(minute) else { return nil }
        return Calendar.current.date(from: DateComponents(hour: hour, minute: minute))
    }

    // MARK: The bar

    /// "🐠 No payment due now" over "Try for $0.00", Brainrot's pair. Without a free trial left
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
/// tap on the stage skips over. It cuts in, then plays its sentence and its beats at once.
struct PaywallShowcaseScene: Hashable {
    let caption: PaywallShowcaseCaption
    let beats: [PaywallShowcaseBeat]

    /// The cut into a scene, up to the moment it covers the stage and the scene swaps in: the
    /// bubbles' rise to the middle (`PaywallShowcaseBubbleWipe.cover`), a cross-fade under
    /// Reduce Motion.
    static let cut = PaywallShowcaseBubbleWipe.cover
    /// The time between one word of a sentence coming in and the next: the shared word reveal's
    /// narrator's pace (`WordRevealRenderer.wordInterval`).
    static let wordInterval = WordRevealRenderer.wordInterval
    /// How long a sentence stays up past its last word where it runs longer than its picture: the
    /// shared reveal's read tail.
    static let readTail = WordRevealRenderer.readTail
    /// How much longer everything holds under Reduce Motion, where nothing moves to watch: the
    /// shared reveal's hold, so the pictures and the words slow down together.
    static let reduceMotionHold = WordRevealRenderer.reduceMotionHold

    /// How long a sentence of `words` words needs from the cut landing: to come in a word at a
    /// time where it `reveals`, and to be read; longer under Reduce Motion. Nothing for a scene
    /// with no words. The shared reveal's reading time (`WordRevealRenderer.readingTime`).
    static func readingTime(words: Int, reveals: Bool, reduceMotion: Bool) -> Double {
        WordRevealRenderer.readingTime(words: words, reveals: reveals, reduceMotion: reduceMotion)
    }

    /// How long the scene plays: the cut, then its beats' holds, or its sentence's reading time
    /// where that is longer (`words` words, revealed a word at a time where it `reveals`); longer
    /// under Reduce Motion.
    func duration(reduceMotion: Bool, words: Int, reveals: Bool) -> Double {
        let slow = reduceMotion ? Self.reduceMotionHold : 1
        let pictures = beats.map(\.hold).reduce(0, +) * slow
        let reading = Self.readingTime(
            words: caption.showsWords ? words : 0,
            reveals: reveals,
            reduceMotion: reduceMotion
        )
        return Self.cut + max(pictures, reading)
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
/// reader's tank has got. `offstage` is the frame before `teaser`, the phone below the stage, so
/// the loop can start again from below without the camera sweeping back across it.
enum PaywallShowcaseBeat: Hashable, CaseIterable, Sendable {
    case offstage
    /// The opening, the payoff first: the phone rises in on the companion's tank a walk short of
    /// full, the creature a stage short of grown. The reel's order - the result, then how it gets
    /// there - before Day 1 starts the story.
    case teaser
    /// The opening's tank turning into its completed screen once the phone has risen, so the
    /// celebration's aura arrives in sight, with its expanding ring and flash - drawn on the
    /// completed screen from the start, they played while the phone was still below the stage.
    /// The creature still a stage short.
    case teaserArriving
    /// The creature grows on the opening's completed screen, as the tank's last segment grows it
    /// and completes the tank at once: the stage-up's halo and bubbles, its sound and the
    /// completion's payoff haptic; then, once the halo has gone, the tank's barrel roll. Drawn
    /// grown from the start, the opening showed no stage-up at all.
    case teaserGrown
    /// The phone rises in on the tank's first day, nothing walked.
    case arrive
    /// A walk: today's ring fills halfway and the creature takes its first stage-up, with the
    /// stage-up's sound and heavy tap.
    case walk
    /// Cal AI's zoom into the ring, where today's count climbs the rest of the way to the goal
    /// once the camera has settled, the ring closes and "Goal met" lands with the success the
    /// app plays for a met goal.
    case zoomGoal
    /// Back out, days later, the creature a stage from grown.
    case daysLater
    /// The push into the tank's sunny sky, its sun and its dry-until readout, for a reader whose
    /// obstacle is the weather. Always the made-up sunny day, never the reader's forecast.
    case zoomSky
    /// The phone on the Home Screen, the camera in on the medium widget: the scene cuts in
    /// already zoomed, so the widget is read at once.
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
    /// The end, the reader's plan: a line rising from today's goal to 8,000 a day on its date,
    /// with their creature riding it and growing at every stage, the numbers and the days counting
    /// up, and the grown creature landing at the end in the completion's aura
    /// (`PaywallShowcaseOutcome`). Without words: the picture says it.
    case outcome
    /// Landed, the grown creature comes out of the plan: the card fades, and the creature leaves
    /// the line's tip for the middle of the stage, growing to most of it.
    case release
    /// The freed creature does the tank's wiggle (`Reaction.wiggle`), with its sound and tap.
    /// Under Reduce Motion it holds still, as a reaction handed to a creature is never played
    /// there.
    case wiggle
    /// The creature fades into the free trial's offer, "14-day free trial", centred, over an
    /// arrow bouncing down at "Try for $0.00". Where this Apple ID has no free trial left the
    /// creature stays, with no offer to make. The loop stops here, over the button.
    case offer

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
        let widgets: [PaywallShowcaseBeat] = [.zoomWidget, .widgetLarge]
            + (hasExtraLargeWidget ? [.widgetExtraLarge] : [])
        let glances: [PaywallShowcaseBeat] = watchFirst
            ? [.watch] + widgets
            : widgets + [.watch]
        let sky: [PaywallShowcaseBeat] = obstacle == .weather ? [.zoomSky] : []
        return [.teaser, .teaserArriving, .teaserGrown, .arrive, .walk, .zoomGoal, .daysLater] + sky + glances
            + [.reminder, .outcome, .release, .wiggle, .offer]
    }

    /// How long the beat stays on screen before the next, its sentence coming in over it: long
    /// enough to see what the sentence says, and short enough that something changes about
    /// every two seconds, as a reel's cuts do (2026-11-14; up to a second longer each before).
    var hold: Double {
        switch self {
        case .offstage:   0
        case .teaser:     0.8
        case .teaserArriving: 0.35
        case .teaserGrown: 2.6
        case .arrive:     0.9
        case .walk:       2.1
        case .zoomGoal:   2.3
        case .daysLater:  2.4
        case .zoomSky:    2.2
        case .zoomWidget: 1.5
        case .widgetLarge: 1.4
        case .widgetExtraLarge: 1.6
        case .watch:      2.2
        case .reminder:   2.4
        case .outcome:    PaywallShowcaseOutcome.playTime
        case .release:    1.1
        case .wiggle:     1.6
        case .offer:      2.0
        }
    }

    /// How long the camera takes to get here.
    var moveDuration: Double {
        switch self {
        case .zoomGoal, .zoomWidget, .zoomSky: 0.7
        case .watch, .reminder, .widgetLarge, .widgetExtraLarge: 0.6
        // The freed creature's way from the line's tip to the middle of the stage.
        case .release: 0.9
        default:                     0.5
        }
    }

    /// How long into the beat its counters wait before they climb: the zoom into the ring
    /// settling first, so the count and the ring closing are seen close up.
    var countDelay: Double {
        self == .zoomGoal ? 0.5 : 0
    }

    /// Whether today's goal is met as this beat's count lands: the close-up on the ring, which
    /// plays the success the app plays for a met goal.
    var meetsGoal: Bool { self == .zoomGoal }

    /// Whether the beat is the end's, drawn by the plan's card rather than the phone: the ride,
    /// the creature coming out of it, its wiggle and the offer.
    var isEnd: Bool {
        self == .outcome || self == .release || self == .wiggle || self == .offer
    }

    /// Whether its scene opens with the phone rising in from below the stage rather than cutting
    /// in: the opening's, once.
    var risesIn: Bool { self == .teaser }

    /// Where the completed screen is in its celebration on this beat, or `nil` for the active
    /// tank.
    var completion: CompanionTankCompletion? {
        switch self {
        case .teaserArriving: .arriving
        case .teaserGrown: .grown
        default:           nil
        }
    }

    /// The tank reaction the creature plays as this beat comes into sight, or `nil`: the barrel
    /// roll (`Reaction.flip`) on the opening, once its growth's halo has gone; the bubble burst
    /// (`Reaction.fart`, the one reaction that releases bubbles) on the tank days later, under
    /// the plan's sentence; and the barrel roll again once the completed screen's rings have
    /// settled. None under Reduce Motion, where a creature is never handed a reaction.
    func reaction(reduceMotion: Bool) -> Reaction? {
        guard !reduceMotion else { return nil }
        switch self {
        case .teaserGrown: return .flip
        case .daysLater: return .fart
        case .wiggle:    return .wiggle
        default:         return nil
        }
    }

    /// Whether the creature grows as this beat arrives, in sight: its first stage-up on the
    /// first walk, and its last on the completed screen. Never the first beat of a scene, so a
    /// beat before it in the same scene is there to send its sound from.
    var growsInSight: Bool { self == .walk || self == .teaserGrown }

    /// Whether the creature's growth on this beat also completes its tank, the final segment
    /// being both: the opening's and the end's, which play the completion's payoff haptic.
    var completesTank: Bool { self == .teaserGrown }

    /// Whether the stage-up's sound plays as this beat arrives: every growth in sight. Never the
    /// first beat of a scene, so a beat before it in the same scene is there to send its sound
    /// from.
    var soundsStageUp: Bool { growsInSight }

    /// How far ahead of a growth its stage-up sound is sent. The sound swells in, quiet for its
    /// first fifth of a second and loudest at about 0.4 s, and reaching the audio engine takes a
    /// little more, so sent with the growth it trailed the rings it belongs to (measured off a
    /// device recording, 2026-11-14).
    static let stageUpSoundLead = 0.25

    /// How far into the reminder's beat its notification arrives: once the camera has settled on
    /// the top of the phone.
    static let notificationDelay = 0.5

    /// How far into the beat its reaction starts: a second for the bubbles, so the creature is
    /// seen at rest on the tank days later before it blows them, once; on the opening once its
    /// growth's halo has gone; and at once for the spin, whose wait was the completed screen's rings
    /// settling.
    var reactionDelay: Double {
        switch self {
        case .daysLater: 1.0
        case .teaserGrown: 1.4
        default:         0
        }
    }

    /// Which screen the phone shows.
    var showsHomeScreen: Bool {
        self == .zoomWidget || self == .widgetLarge || self == .widgetExtraLarge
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
        case .walk:
            // Halfway to the goal: the ring closes in the close-up that follows.
            return .init(tankSteps: past(1), walkSteps: goal / 2, walkGoal: goal, dayNumber: 1)
        case .zoomGoal:
            return .init(tankSteps: past(1), walkSteps: goal, walkGoal: goal, dayNumber: 1)
        case .daysLater, .zoomSky, .zoomWidget, .widgetLarge, .widgetExtraLarge, .watch:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal * 3 / 4, walkGoal: goal, dayNumber: max(1, grownUp - 1))
        case .reminder:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal / 5, walkGoal: goal, dayNumber: grownUp)
        case .teaser:
            // The moment before the tank completes: the bar a walk short of full, the creature a
            // stage short of grown, today's walk most of the way.
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal * 4 / 5, walkGoal: goal, dayNumber: grownUp)
        case .teaserArriving, .teaserGrown, .outcome, .release, .wiggle, .offer:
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

// MARK: - The counters

/// The tank's counters climbing, as the reel's view counter ticks up rather than standing at its
/// number: today's walk and its ring from where the beat before left them, and the day, to the
/// beat in front's, over `duration`, fast at first and easing in. The tank's steps and its
/// creature's stage never count: the bar and the growth stay the beat's own, so the stage-ups
/// land as their beats do.
///
/// **Only forward, and only where a walk or days pass**: the first walk's ring filling (Day 1,
/// nothing to the goal), the days later (Day 1 to the day before it grows up, a fresh walk under
/// way), and the reminder's day. A beat that only moves the camera counts nothing, nor one that
/// goes back, after a skip back, nor the completed screen, whose days are its own stat, nor the
/// end's plan card, which counts its own numbers.
struct PaywallShowcaseCount: Hashable {
    /// Where the counters start.
    let from: CompanionTankProgress
    let startedAt: Date

    /// How long a count takes.
    static let duration = 1.1

    /// Where the counters start on the way from `previous` to `next`, or `nil` where nothing
    /// counts: the day before's, today's walk from nothing, where days pass; today's walk from
    /// where it stood, where it goes on.
    static func start(
        from previous: PaywallShowcaseBeat,
        to next: PaywallShowcaseBeat,
        goal: Int,
        species: Species
    ) -> CompanionTankProgress? {
        guard previous != .offstage, next.completion == nil, previous.completion == nil,
              !next.isEnd, !previous.isEnd else { return nil }
        let before = previous.progress(goal: goal, species: species)
        let after = next.progress(goal: goal, species: species)
        if after.dayNumber > before.dayNumber {
            return CompanionTankProgress(tankSteps: after.tankSteps, walkSteps: 0, walkGoal: after.walkGoal, dayNumber: before.dayNumber)
        }
        if after.dayNumber == before.dayNumber, after.walkSteps > before.walkSteps {
            return CompanionTankProgress(tankSteps: after.tankSteps, walkSteps: before.walkSteps, walkGoal: after.walkGoal, dayNumber: before.dayNumber)
        }
        return nil
    }

    /// The counters at `date`, on the way to `target`.
    func progress(to target: CompanionTankProgress, at date: Date) -> CompanionTankProgress {
        Self.progress(from: from, to: target, fraction: date.timeIntervalSince(startedAt) / Self.duration)
    }

    /// The counters `fraction` of the way from `from` to `to`, eased out: whole steps and days,
    /// the tank's steps always `to`'s.
    static func progress(from: CompanionTankProgress, to: CompanionTankProgress, fraction: Double) -> CompanionTankProgress {
        let clamped = min(1, max(0, fraction))
        let eased = 1 - pow(1 - clamped, 3)
        func between(_ start: Int, _ end: Int) -> Int {
            start + Int((Double(end - start) * eased).rounded())
        }
        return CompanionTankProgress(
            tankSteps: to.tankSteps,
            walkSteps: between(from.walkSteps, to.walkSteps),
            walkGoal: to.walkGoal,
            dayNumber: between(from.dayNumber, to.dayNumber)
        )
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
    /// The tank's counters climbing to this beat's, while they do: today's walk and its ring,
    /// and the day, on the phone, the widget and the watch alike.
    var counting: PaywallShowcaseCount? = nil
    /// Whether a later stage plays the tank's stage-up, or swaps in at once on a cut.
    var growsInPlace = true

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
            let target = beat.progress(goal: goal, species: species)
            // One structure whether the counters climb or not, so nothing on the stage is drawn
            // afresh - the creature least of all - as a count starts or ends.
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: counting == nil || reduceMotion)) { timeline in
                let progress = counting.map { $0.progress(to: target, at: timeline.date) } ?? target
                picture(species: species, progress: progress)
            }
        }
    }

    @ViewBuilder
    private func picture(species: Species, progress: CompanionTankProgress) -> some View {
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
                    cue: cue,
                    growsInPlace: growsInPlace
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
        case .teaser, .teaserArriving, .teaserGrown, .arrive, .walk, .daysLater, .outcome, .release, .wiggle, .offer:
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
