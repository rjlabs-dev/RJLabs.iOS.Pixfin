import Analytics
import ComposableArchitecture
import CreatureDetail
import Foundation
import Models

/// Owns the configuration-level state the SpriteKit scene reads to render the
/// central creature: which growth-stage sprite to draw, which keyframe to apply
/// to the backdrop + particles, which motion archetype the swim cycle uses,
/// the swim-parameter targets the per-frame motion math interpolates against,
/// the active reaction the scene plays in response to a tap, and the
/// presentation slot for the creature detail sheet.
///
/// Per-frame transforms (sine/cos position math, per-tick rotation) live in
/// the `TankScene` SKScene subclass; this reducer owns *targets only*. Targets
/// recompute when `Tank` updates its inputs via `mutating reduce(tank:growthSegment:
/// stepsSegment:journey:reduceMotion:)` — Tank's core reducer pushes after every
/// action so the scene always renders the latest derived values.
///
/// Touch dispatch flows the other way: the SKScene receives touch events and
/// dispatches gesture actions to a weak `Store` reference. Taps trigger timed
/// reactions, and a long press releases bubbles until the gesture ends.
/// Tapping the creature's name presents `CreatureDetailFeature`.
@Reducer
public struct CreatureSimulationFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        // MARK: Inputs (set by Tank via `reduce(...)`)

        public var currentTank: Tank?
        /// The growth segment the creature is DRAWN at - the steps bar's
        /// segments, one per stage transition. The parent pushes the one its
        /// bar has reached rather than the one its steps have bought, so while
        /// the bar travels the creature changes as the bar crosses each line,
        /// never ahead of it.
        public var growthSegment: Int
        /// The journey segment the scene is drawn at - the resolution the
        /// keyframes and the creature's position advance at. The bar's, like
        /// `growthSegment`.
        public var stepsSegment: Int
        public var journey: Journey?
        public var reduceMotion: Bool

        /// Vertical offset (points, up-positive) applied to the creature's
        /// resting/swim center so it sits centered in the visible water band
        /// between the top row and the bottom chrome - not at the full-bleed
        /// scene's center.
        ///
        /// **Derived, never pushed**: `sceneMidY - bandCenterY`, and 0 while
        /// either is unknown or on the completed screen (which frames the scene
        /// as a centered card). The scene reads this; nothing writes it from
        /// outside.
        public var creatureVerticalOffset: CGFloat

        /// Horizontal offset (points, right-positive) applied to the creature's resting/swim
        /// centre so it sits over the middle of the steps panel rather than the full-bleed
        /// scene's: on a folded iPhone Duo the tab bar stands in a column beside the panel, so
        /// the two centres differ. Derived like the vertical one, `panelCenterX - sceneMidX`,
        /// and 0 while either is unknown or on the completed screen.
        public var creatureHorizontalOffset: CGFloat
        /// Global midX of the view hosting the `SKView`, reported by `CreatureSimulationView`.
        public var sceneMidX: CGFloat
        /// Global midX of the steps panel, reported by the Tank view. `nil` until measured.
        public var panelCenterX: CGFloat?

        /// Global midY of the view actually hosting the `SKView`, reported by
        /// `CreatureSimulationView` itself.
        ///
        /// It used to be reported by the Tank screen's invisible scene SLOT, which
        /// is a different view in a different part of the hierarchy that merely
        /// stands where the scene would be. Two views can disagree about their
        /// rects - a slot nested inside safe-area-respecting phase content against
        /// a scene mounted full-bleed one level up - and any disagreement lands
        /// directly on the creature's resting position, silently and with no
        /// symptom except that it sits slightly off centre. Measuring the scene
        /// where the scene is removes the assumption rather than tuning it.
        public var sceneMidY: CGFloat

        /// Global midY of the water band the creature should rest in - between the
        /// bottom of the tank's top row and the top of the steps bar's panel. `nil`
        /// on the completed screen, which wants the creature at scene centre.
        public var bandCenterY: CGFloat?
        /// The sky layout's measured water limits, in global points. Nil in the original layout.
        public var waterBand: ClosedRange<CGFloat>?
        /// The creature's drawn height in points, as the scene last sized it (0 until it has):
        /// with `bandCenterY`, where its resting bottom edge is, which the diving buddy's line
        /// centres itself under.
        public var creatureDisplayHeight: CGFloat = 0
        /// The creature's drawn width in points, as the scene last sized it (0 until it has):
        /// with `creatureRestingCenterX`, where its resting leading edge is, which the diving
        /// buddy's line stands beside on a wide tank.
        public var creatureDisplayWidth: CGFloat = 0

        // MARK: Derived targets (recomputed in `recomputeTargets()`)

        /// Steps progress on `[0, 1]`. Drives keyframe interpolation + swim
        /// parameter interpolation.
        public var stepsFraction: Double

        /// Discrete growth-stage index, clamped to `[0, species.stageCount-1]`.
        /// Identifies which named growth stage the creature has reached
        /// (sprite swap, detail surfaces, analytics). It does NOT drive
        /// size — the creature renders at a constant size for every stage.
        public var stageIndex: Int

        /// Journey keyframe at the current `stepsFraction`. The scene reads
        /// `gradientColorIDs`, `hueShiftDegrees`, and `particleConfig` from
        /// here every render tick.
        public var activeKeyframe: Keyframe?

        /// Per-species motion class. Drives swim parameter endpoints and the
        /// scene's per-archetype overlays (jellyfish bell-pulse, seahorse
        /// dorsal-fin flutter, etc.).
        public var motionArchetype: MotionArchetype

        /// Interpolated swim parameter targets. Scene applies per-frame
        /// sine/cos math against these to compute node position/rotation.
        public var swimParams: SwimParams

        // MARK: Reaction lifecycle

        /// Non-nil while a tap reaction is playing. The scene observes this
        /// and runs the matching `SKAction` once per non-nil edge; the reducer
        /// clears it via `.reactionFinished` after `reaction.duration` so the
        /// next tap can fire.
        public var activeReaction: Reaction?

        /// Set while a recognized long press is releasing bubbles.
        var bubbleHoldStartedAt: Date?
        /// Set while someone else shows the reader what touching the creature does (the tank's
        /// diving buddy): the reader's taps, double taps and presses on it do nothing then, and
        /// are not reported.
        var touchesLocked = false
        package var areTouchesLocked: Bool { touchesLocked }
        package var isHoldingForBubbles: Bool { bubbleHoldStartedAt != nil }

        // MARK: Stage-transition lifecycle

        /// Non-nil while the per-stage transformation is playing. Set when
        /// the parent's steps bar reaches the line of a stage-up and sends
        /// `.stageAdvanced`; the scene observes the non-nil edge and
        /// plays the glow + sprite cross-fade once (keyed by `stage.id`),
        /// freezing swim motion meanwhile. Cleared via
        /// `.stageTransitionFinished` after `StageTransition.duration`, which
        /// is also what sets the parent's bar moving again.
        public var activeStageTransition: StageTransition?

        /// Whether the tank scene is on screen and drawing: the app is
        /// foregrounded AND the tank is the visible tab. Pushed by `Tank` from
        /// the two lifecycle signals it already tracks.
        ///
        /// Defaults to `true` deliberately. It gates the countdown that clears
        /// `activeStageTransition`, so a wrong default in this direction costs
        /// nothing (the old always-run behaviour), while defaulting to `false`
        /// and never being told otherwise would hold the flag forever and leave
        /// the creature frozen mid-transformation.
        public var isVisible: Bool

        /// A transformation is waiting to be seen: `activeStageTransition` is
        /// set, but its countdown has not started because the scene was not on
        /// screen when it was raised.
        ///
        /// A HealthKit step delivery can complete a tank with the app
        /// backgrounded or not even running, and the tank archives on the spot.
        /// Left to a plain timer, its bloom's whole window would elapse against
        /// a screen nobody is looking at, and the celebration would be gone
        /// before the user next opened the app. Holding the countdown until the
        /// scene is visible is what makes it survive to be watched.
        ///
        /// Stage-ups no longer land here in practice: the parent raises them
        /// only as its steps bar reaches their lines, which it does only in
        /// front of somebody. The mechanism is kept general rather than
        /// narrowed to the bloom, since a transformation raised out of sight
        /// is worth holding whichever kind it is.
        var stageTransitionAwaitingVisibility: Bool

        /// The completion bloom is owed but held until the creature has swum into its place
        /// on the completed screen (`creatureSettledInPlace`).
        ///
        /// The completed screen rests the creature at the scene's centre, well below where the
        /// active screen had it (lower still when the diving buddy's line had raised it to the
        /// top of the water), and the scene glides it there. Played at the archive, the halo and
        /// bubbles went off up top and the creature then sank out of them: it read as spinning
        /// first and moving after. Held, the creature goes down first and celebrates in place.
        var completionBloomAwaitsPlace = false

        /// Whether the completion bloom is waiting for the creature to reach its place, for
        /// the scene, which reports the arrival, and the parent's tests.
        public var isCompletionBloomAwaitingPlace: Bool { completionBloomAwaitsPlace }

        // MARK: Detail sheet presentation

        /// Presented by the creature's name button. The simulation view scopes
        /// its sheet through this presentation state.
        @Presents public var creatureDetail: CreatureDetailFeature.State?

        public init() {
            self.currentTank = nil
            self.growthSegment = 0
            self.stepsSegment = 0
            self.journey = nil
            self.reduceMotion = false
            self.creatureVerticalOffset = 0
            self.creatureHorizontalOffset = 0
            self.sceneMidX = 0
            self.panelCenterX = nil
            self.sceneMidY = 0
            self.bandCenterY = nil
            self.stepsFraction = 0
            self.stageIndex = 0
            self.activeKeyframe = nil
            self.motionArchetype = .fish
            // Seed exactly what `recomputeTargets()` deterministically
            // produces for this default input set (no tank → .fish calm
            // idle). Tank pushes inputs via `reduce(...)` on every action,
            // so a divergent placeholder here makes the simulation "settle"
            // on the first action and trips every exhaustive parent test.
            // Swim params are now a constant in-place idle (no step-driven
            // translation/escalation) — progress is shown via scene parallax.
            self.swimParams = SwimParams.interpolated(
                fraction: 0,
                archetype: .fish,
                reduceMotion: false
            )
            self.activeReaction = nil
            self.activeStageTransition = nil
            self.isVisible = true
            self.stageTransitionAwaitingVisibility = false
        }

        /// Folds the two measured rects into the offset the scene applies.
        ///
        /// Guarded on both being known, because they arrive in separate layout
        /// passes: acting on one alone would fling the creature to the top or
        /// bottom of the scene for a frame before the other landed.
        mutating func recomputeCreatureVerticalOffset() {
            recomputeCreatureHorizontalOffset()
            guard sceneMidY > 0, let bandCenterY, bandCenterY > 0 else {
                creatureVerticalOffset = 0
                return
            }
            // SpriteKit's y grows upward and SwiftUI's downward, so a band centre
            // ABOVE the scene centre (a smaller global y) becomes a positive,
            // upward offset.
            creatureVerticalOffset = sceneMidY - bandCenterY
        }

        /// The horizontal half of the same fold: the panel's centre less the scene's, once both
        /// are known and the creature rests in a band (never on the completed screen, which
        /// wants it at the scene's centre).
        mutating func recomputeCreatureHorizontalOffset() {
            guard sceneMidX > 0, let panelCenterX, panelCenterX > 0, bandCenterY != nil else {
                creatureHorizontalOffset = 0
                return
            }
            // SpriteKit's x and SwiftUI's both grow rightward.
            creatureHorizontalOffset = panelCenterX - sceneMidX
        }

        /// Where the creature rests across the screen, in global points: over the steps panel's
        /// middle. `nil` until the scene has been measured.
        public var creatureRestingCenterX: CGFloat? {
            sceneMidX > 0 ? sceneMidX + creatureHorizontalOffset : nil
        }

        /// Whether the creature's detail sheet is up over the tank. For the parent, which
        /// holds back anything it would play on the scene - the day's-goal cheer - while a
        /// sheet covers it.
        public var isPresentingCreatureDetail: Bool { creatureDetail != nil }

        /// Whether a transformation is parked waiting for someone to watch it.
        ///
        /// The parent checks this before sending `stageTransitionResumed`, so
        /// coming back to the tank costs an action only when there is genuinely
        /// a withheld advance to start.
        public var hasParkedStageTransition: Bool {
            activeStageTransition != nil && stageTransitionAwaitingVisibility
        }

        /// Tank pushes scene visibility down through this rather than through an
        /// action, because it changes on every foreground and tab switch and
        /// almost never has anything to do. The one case that does need an
        /// effect - a parked transformation to restart - the parent asks for
        /// explicitly via `stageTransitionResumed`.
        /// Locks or unlocks the reader's touches on the creature (`touchesLocked`). Locking lets
        /// go of a press the reader is holding, so its end cannot end someone else's.
        public mutating func reduce(touchesLocked locked: Bool) {
            if locked, !touchesLocked { bubbleHoldStartedAt = nil }
            touchesLocked = locked
        }

        public mutating func reduce(visible: Bool) {
            isVisible = visible
            if !visible { bubbleHoldStartedAt = nil }
        }

        /// Tank's core reducer calls this to push the latest rendering inputs
        /// down. Recomputes every derived target so the scene reads consistent
        /// state on its next `update(_:)` tick. O(1).
        ///
        /// Idempotent — calling with identical inputs produces identical
        /// targets, so Tank can safely call this on every action without
        /// worrying about over-pushing.
        public mutating func reduce(
            tank: Tank?,
            growthSegment: Int,
            stepsSegment: Int,
            journey: Journey?,
            reduceMotion: Bool
        ) {
            if currentTank?.id != tank?.id {
                bubbleHoldStartedAt = nil
                completionBloomAwaitsPlace = false
            }
            self.currentTank = tank
            self.growthSegment = growthSegment
            self.stepsSegment = stepsSegment
            self.journey = journey
            self.reduceMotion = reduceMotion
            self.recomputeTargets()
        }

        mutating func recomputeTargets() {
            let stepsTotal = max(1, currentTank?.stepsSegmentsPerBar ?? 1)

            self.stepsFraction = max(0, min(1, Double(stepsSegment) / Double(stepsTotal)))

            // The drawn segment clamped to the species' ladder, which is why the scene reads
            // `stageIndex` for the sprite rather than `growthSegment`: the two are the same
            // number except where a tank's snapshotted segment count and its species'
            // ladder have come apart.
            self.stageIndex = currentTank?.displayedStageIndex(forGrowthSegment: growthSegment) ?? 0

            self.activeKeyframe = journey?.keyframe(atProgress: stepsFraction)

            self.motionArchetype = currentTank
                .map { MotionArchetype.archetype(for: $0.companionSpecies) }
                ?? .fish

            // While the tank is completed the creature switches to the
            // livelier "thriving" profile so it visibly celebrates instead
            // of calmly idling. Suppressed under Reduce Motion (the extra
            // sway/tilt is added motion); the other completion cues — header,
            // aura, persistent border — still carry the "complete" read, so
            // RM users lose no information.
            let celebrating = (currentTank?.isCompleted == true) && !reduceMotion
            self.swimParams = celebrating
                ? SwimParams.celebration(for: motionArchetype)
                : SwimParams.interpolated(
                    fraction: stepsFraction,
                    archetype: motionArchetype,
                    reduceMotion: reduceMotion
                )
        }
    }

    // MARK: Action

    public enum Action: Sendable {
        /// The scene's single tap on the creature (or VoiceOver's activation of the scene):
        /// opens the creature's detail sheet.
        case creatureTapped

        /// Dispatched by the SKScene's double-tap recognizer. Plays a random reaction from
        /// the double-tap pool, the plume among them.
        case creatureDoubleTapped

        /// The scene recognized a long press on the creature. Start the bubble hold.
        case creatureLongPressed

        /// The long press ended or was cancelled. Let the emitted bubbles drift away.
        case creatureLongPressEnded

        /// Tapping the creature's name, on the completed tank's header, opens its detail sheet.
        case creatureNameTapped

        /// Sent by the parent when someone other than the reader double-taps the creature (the
        /// tank's diving buddy, showing the gesture): always the spin (`Reaction.flip`), so the
        /// showing is the same every time, not reported.
        case demonstratedDoubleTap
        /// The same for a long press: the bubble hold starts, not reported.
        case demonstratedLongPress
        /// The demonstrated long press lets go: the bubble hold ends.
        case demonstratedLongPressEnded

        /// Internal — dispatched after `reaction.duration` has elapsed to
        /// clear `activeReaction` so the next tap can fire.
        case reactionFinished

        /// Sent by the parent when its steps bar reaches the line of a stage
        /// `ProgressionFeature` reported - which is later than the delivery
        /// that bought it, by however long the bar takes to travel there.
        /// Starts the stage-transition flourish. `stage` / `index` come
        /// straight from the progression payload (Models types - no
        /// cross-feature dependency).
        case stageAdvanced(stage: GrowthStage, index: Int)

        /// Internal — dispatched after `StageTransition.duration` has elapsed
        /// to clear `activeStageTransition` (resumes swim motion, allows the
        /// next advance to animate).
        case stageTransitionFinished

        /// Sent by the parent when the scene comes back on screen holding a
        /// parked transformation - one raised while nothing was there to play
        /// it. Starts the countdown that was withheld at the time.
        ///
        /// The parent pushes plain visibility through `reduce(visible:)` and
        /// only sends this when `hasParkedStageTransition` says it would do
        /// something, so the common case costs no action at all.
        case stageTransitionResumed

        /// Forwarded by the parent when the tank completes (the steps bar at
        /// its terminal segment). Replays the stage-transition glow + bubble
        /// flourish at the creature's terminal stage, held until the creature has
        /// glided into its place on the completed screen (`creatureSettledInPlace`),
        /// so it moves down first and celebrates there. A completion the parent's
        /// bar travelled to has already played the stage-up into that stage and
        /// waited it out, so this follows it rather than landing on top of it;
        /// the `activeStageTransition == nil` guard means it never double-fires
        /// over one still playing. It is the only flourish a completion
        /// reconciled at launch gets, where the creature is already mature and
        /// nothing fresh advanced it.
        case completionBloom

        /// Sent by the scene once the creature's rest point has arrived on the completed
        /// screen's (the scene's centre) while a completion bloom waits for it. Plays the
        /// bloom there, so the creature moves into place first and celebrates after.
        case creatureSettledInPlace

        /// Internal — fired on a repeating cadence while the tank is
        /// completed (started by `.completionBloom`). Plays a gentle joyful
        /// reaction so the creature periodically celebrates instead of only
        /// idling. Self-cancels once the tank is no longer completed or
        /// Reduce Motion is enabled.
        case celebrationBeat

        /// Sent by the parent the first time a day's walking goal is seen met.
        /// The creature loops the loop - always `.loop`, never a random pick, so
        /// the one reaction nobody asked for is recognisably the goal's rather than
        /// a tap somebody forgot making.
        ///
        /// Dropped while anything else is playing, like a tap, and skipped under
        /// Reduce Motion, like a celebration beat: it is motion the user did not
        /// start, and the line under the steps bar turning to "Goal met" carries the
        /// same news without it. The parent only sends it once nothing is playing,
        /// so in practice the first guard never fires.
        case dailyWalkMet

        /// Pushed by `CreatureSimulationView` when the scene's own frame settles.
        /// Global midY, in points.
        case sceneMidYChanged(CGFloat)
        /// Pushed by `CreatureSimulationView` with the scene's global midX.
        case sceneMidXChanged(CGFloat)
        /// Pushed by the Tank view when the steps panel's global midX changes, so the creature
        /// rests over the panel's middle.
        case panelCenterXChanged(CGFloat)

        /// Pushed by the Tank view when the on-screen water band (the gap between
        /// the bottom of the top row and the top of the bottom chrome) changes, so
        /// the creature rests centred in it rather than at the full-bleed scene's
        /// centre. Global midY of that band; `nil` means "sit at scene centre",
        /// which is what the completed screen wants.
        ///
        /// The offset itself is no longer pushed. Both halves of the subtraction
        /// are now reported by the view that owns each rect, and the reducer does
        /// the arithmetic - so neither view has to know anything about the other's
        /// geometry, and the one that used to guess is out of the loop.
        case bandCenterChanged(CGFloat?)
        case waterBandChanged(top: CGFloat, bottom: CGFloat)
        /// The scene sized the creature: a new sprite, stage or tank size.
        case creatureDisplayHeightChanged(CGFloat)
        /// The scene sized the creature: its new drawn width.
        case creatureDisplayWidthChanged(CGFloat)

        /// Sheet plumbing for the creature detail.
        case creatureDetail(PresentationAction<CreatureDetailFeature.Action>)
    }

    /// Seconds between celebration beats while a tank is completed.
    /// `public` so tests (which `import CreatureSimulation` without
    /// `@testable`) can drive the loop deterministically, mirroring
    /// `StageTransition.duration`.
    public static let celebrationBeatInterval: Double = 7

    private enum CancelID { case celebrationBeat }

    // MARK: Dependencies

    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now
    @Dependency(\.withRandomNumberGenerator) var withRandomNumberGenerator

    /// Starts the countdown that clears `activeStageTransition` - but only once
    /// the scene is actually on screen to play the transformation.
    ///
    /// The window exists to be watched, so spending it against a screen nobody
    /// is looking at throws the transformation away. A HealthKit step delivery
    /// can raise a real stage advance with the app backgrounded, and the clock
    /// keeps running through that; by the
    /// time the user next opened the tank the flag would be long cleared and the
    /// creature would simply have changed, with no glow, no bubbles and no
    /// cross-fade. When that happens the advance is parked instead, and
    /// `visibilityChanged` starts the window on return.
    private func beginStageTransitionCountdown(state: inout State) -> Effect<Action> {
        guard state.isVisible else {
            state.stageTransitionAwaitingVisibility = true
            return .none
        }
        state.stageTransitionAwaitingVisibility = false
        return stageTransitionCountdown()
    }

    /// The countdown itself, with no say in whether it should run. Split from
    /// the decision above so resuming a parked transformation is self-contained:
    /// the parent has already decided the scene is back, and the resume path
    /// does not have to re-derive that from state the parent wrote separately.
    private func stageTransitionCountdown() -> Effect<Action> {
        .run { [duration = StageTransition.duration, clock] send in
            try? await clock.sleep(for: duration)
            await send(.stageTransitionFinished)
        }
    }

    /// Opens the creature's detail sheet, where the user can edit its name. Passes the
    /// canonical stage index down so the sheet's hero sprite matches the scene's:
    /// `stageIndex` is recomputed by `recomputeTargets()` on every input change, so it
    /// reflects the freshest derivation here.
    /// Plays a double tap's `reaction`. Dropped while a reaction OR a stage transition is
    /// already playing - the scene's SKAction is still in flight, so re-firing would restart it
    /// mid-animation and look glitchy (also keeps the transformation a clean share clip).
    private func play(_ reaction: Reaction, state: inout State) -> Effect<Action> {
        guard state.activeReaction == nil, state.activeStageTransition == nil else { return .none }
        state.activeReaction = reaction
        return .run { [duration = reaction.duration, clock] send in
            try? await clock.sleep(for: duration)
            await send(.reactionFinished)
        }
    }

    private func presentCreatureDetail(state: inout State) {
        guard let tank = state.currentTank else { return }
        state.creatureDetail = CreatureDetailFeature.State(
            tank: tank,
            stageIndex: state.stageIndex
        )
    }

    // MARK: Body

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .creatureTapped:
                // A tap opens the creature's detail sheet, whatever the creature is doing: the
                // reactions are on the double tap.
                guard !state.touchesLocked else { return .none }
                presentCreatureDetail(state: &state)
                return .none

            case .reactionFinished:
                state.activeReaction = nil
                return .none

            case .creatureDoubleTapped:
                // `play` drops it too; checked here first so a dropped tap draws no reaction.
                guard
                    !state.touchesLocked,
                    state.activeReaction == nil,
                    state.activeStageTransition == nil
                else { return .none }
                let reaction = withRandomNumberGenerator {
                    Reaction.doubleTapReactions.randomElement(using: &$0) ?? .wiggle
                }
                return play(reaction, state: &state)

            case .demonstratedDoubleTap:
                return play(.flip, state: &state)

            case let .stageAdvanced(stage, index):
                // Drop a new advance while one is already animating, rather
                // than restart it mid-flight (mirrors the tap-reaction
                // drop-while-active rule). The parent's bar waits out each
                // stage-up before it reaches the next line, so in practice
                // nothing arrives here while one is playing; if something
                // did, the scene still swaps to the right texture from
                // `stageIndex`, just without a flourish of its own.
                guard state.activeStageTransition == nil else { return .none }
                state.activeStageTransition = StageTransition(stage: stage, index: index)
                return beginStageTransitionCountdown(state: &state)

            case .stageTransitionFinished:
                state.activeStageTransition = nil
                state.stageTransitionAwaitingVisibility = false
                return .none

            case .stageTransitionResumed:
                // The scene came back holding a transformation raised while
                // nothing could play it: start its window now, so the user
                // watches the celebration they earned while the phone was away
                // rather than finding it already over.
                guard state.hasParkedStageTransition else { return .none }
                state.stageTransitionAwaitingVisibility = false
                return stageTransitionCountdown()

            case .completionBloom:
                guard state.currentTank?.companionSpecies != nil else {
                    return .none
                }

                var effects: [Effect<Action>] = []

                // One-shot bloom: reuse the stage-transition vocabulary at
                // the terminal stage, once the creature is in its place
                // (`creatureSettledInPlace`). Skipped if a transition is already
                // in flight. Otherwise the creature is already mature (its last
                // stage-up has finished, or it matured before launch), and
                // cross-fading to the already-current terminal sprite reads as a
                // glow/bubble pulse. The completed screen appearing re-sends this
                // while the archive's own bloom still waits, which only re-asks.
                if state.activeStageTransition == nil {
                    state.completionBloomAwaitsPlace = true
                }

                // Sustained periodic "joyful beat" so the creature keeps
                // celebrating, not just at the completion instant. Started
                // independently of the bloom guard above (a completion that
                // skipped the bloom still needs the beat). Suppressed under Reduce
                // Motion — the added reactions are motion the other
                // completion cues don't need. `cancelInFlight` keeps a single
                // loop across re-appearances; it self-cancels via
                // `.celebrationBeat` once the tank is no longer completed.
                if state.currentTank?.isCompleted == true, !state.reduceMotion {
                    effects.append(
                        .run { [clock] send in
                            while !Task.isCancelled {
                                try? await clock.sleep(
                                    for: .seconds(Self.celebrationBeatInterval)
                                )
                                if Task.isCancelled { break }
                                await send(.celebrationBeat)
                            }
                        }
                        .cancellable(id: CancelID.celebrationBeat, cancelInFlight: true)
                    )
                }

                if effects.isEmpty { return .none }
                return .merge(effects)

            case .creatureSettledInPlace:
                guard state.completionBloomAwaitsPlace else { return .none }
                state.completionBloomAwaitsPlace = false
                guard state.activeStageTransition == nil,
                      let species = state.currentTank?.companionSpecies
                else { return .none }
                let terminalIndex = max(0, species.stageCount - 1)
                state.activeStageTransition = StageTransition(
                    stage: species.growthStage(at: terminalIndex),
                    index: terminalIndex
                )
                return beginStageTransitionCountdown(state: &state)

            case .celebrationBeat:
                // Self-cancel once the tank is no longer completed (a new
                // tank was started) or Reduce Motion was switched on.
                guard state.currentTank?.isCompleted == true,
                      !state.reduceMotion
                else { return .cancel(id: CancelID.celebrationBeat) }
                // Don't fight an in-flight reaction or stage transition —
                // skip this beat; the loop continues for the next one.
                guard state.activeReaction == nil,
                      state.activeStageTransition == nil
                else { return .none }
                // Gentle joyful pick, same injected-RNG path as a tap so
                // tests stay deterministic; reuses the reaction lifecycle.
                let reaction = withRandomNumberGenerator {
                    Reaction.celebrationBeats.randomElement(using: &$0) ?? .wiggle
                }
                state.activeReaction = reaction
                return .run { [duration = reaction.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.reactionFinished)
                }

            case .dailyWalkMet:
                guard state.activeReaction == nil,
                      state.activeStageTransition == nil,
                      !state.reduceMotion
                else { return .none }
                state.activeReaction = .loop
                return .run { [duration = Reaction.loop.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.reactionFinished)
                }

            case let .sceneMidYChanged(midY):
                // View-measured layout values — stored, then folded into the
                // offset the scene reads on its next tick. No effect.
                state.sceneMidY = midY
                state.recomputeCreatureVerticalOffset()
                return .none

            case let .sceneMidXChanged(midX):
                state.sceneMidX = midX
                state.recomputeCreatureHorizontalOffset()
                return .none

            case let .panelCenterXChanged(midX):
                state.panelCenterX = midX
                state.recomputeCreatureHorizontalOffset()
                return .none

            case let .waterBandChanged(top, bottom):
                guard bottom > top else { return .none }
                state.waterBand = top...bottom
                state.bandCenterY = (top + bottom) / 2
                state.recomputeCreatureVerticalOffset()
                return .none

            case let .creatureDisplayHeightChanged(height):
                state.creatureDisplayHeight = height
                return .none

            case let .creatureDisplayWidthChanged(width):
                state.creatureDisplayWidth = width
                return .none

            case let .bandCenterChanged(centerY):
                state.waterBand = nil
                state.bandCenterY = centerY
                state.recomputeCreatureVerticalOffset()
                return .none

            case .creatureLongPressed where state.touchesLocked,
                 .creatureLongPressEnded where state.touchesLocked:
                return .none

            case .creatureLongPressed, .demonstratedLongPress:
                guard state.currentTank != nil, state.isVisible, state.bubbleHoldStartedAt == nil else {
                    return .none
                }
                state.bubbleHoldStartedAt = now
                return .none

            case .creatureLongPressEnded, .demonstratedLongPressEnded:
                state.bubbleHoldStartedAt = nil
                return .none

            case .creatureNameTapped:
                presentCreatureDetail(state: &state)
                return .none

            case .creatureDetail(.presented(.delegate(.dismissed))):
                state.creatureDetail = nil
                return .none

            case .creatureDetail:
                return .none
            }
        }
        .ifLet(\.$creatureDetail, action: \.creatureDetail) {
            CreatureDetailFeature()
        }
        .analytics { state, action in
            // All three creature-gesture events carry the same context:
            // which creature (species id) and which growth stage it is at.
            // Both default to "" when no tank is mounted — the scene only
            // attaches gesture recognizers once a creature exists, but the
            // analytics modifier observes the action even when the reducer
            // guards it out, so the keys stay present for a stable schema.
            let species = state.currentTank?.companionSpecies
            // The stage id and its index, from the one already-clamped
            // `stageIndex`, so they cannot describe different stages. Both are
            // carried for the same reason `progression_creature_advanced`
            // carries both: ladders run 3-7 stages, so the index alone is
            // unnameable and the id alone is not comparable across species -
            // `adult` is index 2 for an octopus and index 4 for a goldfish.
            let creatureProperties: [AnalyticsParameterId: AnalyticsValue] = [
                .tankId: .string(state.currentTank?.id.uuidString ?? ""),
                .speciesId: .string(species?.id ?? ""),
                .creatureStage: .string(
                    species?.growthStage(at: state.stageIndex).id ?? ""
                ),
                .creatureStageIndex: .int(state.stageIndex),
            ]
            switch action {
            // A touch the reader made while the creature was locked did nothing: not reported.
            case .creatureTapped where state.touchesLocked,
                 .creatureDoubleTapped where state.touchesLocked,
                 .creatureLongPressed where state.touchesLocked:
                return []
            case .creatureTapped:
                return [.track(.init(id: .tankCreatureTapped, properties: creatureProperties))]
            case .creatureDoubleTapped:
                return [.track(.init(id: .tankCreatureDoubleTapped, properties: creatureProperties))]
            case .creatureLongPressed:
                return [.track(.init(id: .tankCreatureLongPressed, properties: creatureProperties))]
            case .creatureNameTapped:
                return [.track(.init(id: .tankCreatureNameTapped, properties: creatureProperties))]
            default:
                return []
            }
        }
    }
}
