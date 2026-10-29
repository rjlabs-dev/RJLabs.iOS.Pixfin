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
/// dispatches `.creatureTapped` / `.creatureLongPressed` to a weak `Store`
/// reference. Tap fires a reaction effect that holds the flag for the
/// reaction's duration and then clears it; long-press presents
/// `CreatureDetailFeature` as a sheet directly from this feature.
///
/// That sheet has a second door the scene knows nothing about: the Tank view
/// sends `.creatureNameTapped` when the creature's name on the top row is
/// tapped, which presents exactly the same sheet. Two actions rather than one
/// so analytics can separate a visible, labelled control from a gesture with
/// no affordance.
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
        ///
        /// The morph button floats inside that band rather than bounding it, which
        /// reverses the rule this shipped with. The button used to be the band's
        /// bottom edge wherever it was shown, to keep the creature clear of the
        /// 56pt circle; the cost was that the creature rested ~40pt higher on a
        /// species that offers morphs than on one that does not, for no reason a
        /// user could see. The Tank screen's `pushCreatureBand()` carries the full
        /// argument and what the reversal accepts.
        public var bandCenterY: CGFloat?
        /// The sky layout's measured water limits, in global points. Nil in the original layout.
        public var waterBand: ClosedRange<CGFloat>?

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

        // MARK: Detail sheet presentation

        /// Presented by either door onto the creature - the scene's long-press
        /// or the name button on the tank's top row. Owned here (not on Tank)
        /// so the simulation feature is self-contained — a SwiftUI `.sheet`
        /// modifier on the simulation view scopes through this presentation
        /// state directly.
        @Presents public var creatureDetail: CreatureDetailFeature.State?

        public init() {
            self.currentTank = nil
            self.growthSegment = 0
            self.stepsSegment = 0
            self.journey = nil
            self.reduceMotion = false
            self.creatureVerticalOffset = 0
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
            guard sceneMidY > 0, let bandCenterY, bandCenterY > 0 else {
                creatureVerticalOffset = 0
                return
            }
            // SpriteKit's y grows upward and SwiftUI's downward, so a band centre
            // ABOVE the scene centre (a smaller global y) becomes a positive,
            // upward offset.
            creatureVerticalOffset = sceneMidY - bandCenterY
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
        public mutating func reduce(visible: Bool) {
            isVisible = visible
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
        /// Dispatched by the SKScene's single-tap recognizer. Sets
        /// `activeReaction` to a random reaction from `Reaction.tapReactions`
        /// (the same pool for every creature) and runs the duration timer.
        case creatureTapped

        /// Dispatched by the SKScene's double-tap recognizer. Sets
        /// `activeReaction = .fart` (species-agnostic) and runs the duration
        /// timer — the creature farts a bubble burst.
        case creatureDoubleTapped

        /// Dispatched by the SKScene's `UILongPressGestureRecognizer` when
        /// the user long-presses the creature. Presents `CreatureDetailFeature`.
        case creatureLongPressed

        /// Sent by the Tank view when the creature's NAME on the top row is
        /// tapped. Presents the same `CreatureDetailFeature` the long-press
        /// does - a second, visible door to one sheet, kept as its own action
        /// only so the two can be told apart in analytics.
        ///
        /// It exists because the gesture had no affordance: over 90 days the
        /// long-press fired 8 times from 4 people and all four were developer
        /// devices, while 9 real users tapped the creature ~70 times between
        /// them and got a leap animation. The creature was never hard to find;
        /// the door on it was.
        case creatureNameTapped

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
        /// flourish at the creature's terminal stage. A completion the parent's
        /// bar travelled to has already played the stage-up into that stage and
        /// waited it out, so this follows it rather than landing on top of it;
        /// the `activeStageTransition == nil` guard means it never double-fires
        /// over one still playing. It is the only flourish a completion
        /// reconciled at launch gets, where the creature is already mature and
        /// nothing fresh advanced it.
        case completionBloom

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

        /// Sheet plumbing for the creature detail (long-press or name tap).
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

    // MARK: Body

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .creatureTapped:
                // Drop taps while a reaction OR a stage transition is
                // already playing — the scene's SKAction is still in
                // flight, so re-firing would restart it mid-animation and
                // look glitchy (also keeps the transformation a clean
                // share clip).
                guard state.activeReaction == nil,
                      state.activeStageTransition == nil
                else { return .none }
                // Random reaction from the universal tap pool — the same
                // set for every creature. RNG is injected so reducer tests
                // stay deterministic; the pool never contains `.fart`
                // (double-tap only) and is never empty, so `?? .wiggle`
                // can't actually trigger.
                let reaction = withRandomNumberGenerator {
                    Reaction.tapReactions.randomElement(using: &$0) ?? .wiggle
                }
                state.activeReaction = reaction
                return .run { [duration = reaction.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.reactionFinished)
                }

            case .reactionFinished:
                state.activeReaction = nil
                return .none

            case .creatureDoubleTapped:
                // Same drop-while-busy rule as `.creatureTapped`: don't
                // interrupt an in-flight reaction or a stage transition.
                // The fart is species-agnostic (not the archetype pick),
                // and reuses the reaction lifecycle so the scene gets it
                // through the same `activeReaction` channel.
                guard state.activeReaction == nil,
                      state.activeStageTransition == nil
                else { return .none }
                state.activeReaction = .fart
                return .run { [duration = Reaction.fart.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.reactionFinished)
                }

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
                guard let species = state.currentTank?.companionSpecies else {
                    return .none
                }

                var effects: [Effect<Action>] = []

                // One-shot bloom: reuse the stage-transition vocabulary at
                // the terminal stage. Skipped if a transition is already in
                // flight - the completed screen appearing re-sends this while
                // the archive's own bloom is still playing. Otherwise the
                // creature is already mature (its last stage-up has finished,
                // or it matured before launch), and cross-fading to the
                // already-current terminal sprite reads as a glow/bubble pulse.
                if state.activeStageTransition == nil {
                    let terminalIndex = max(0, species.stageCount - 1)
                    let stage = species.growthStage(at: terminalIndex)
                    state.activeStageTransition = StageTransition(
                        stage: stage,
                        index: terminalIndex
                    )
                    effects.append(beginStageTransitionCountdown(state: &state))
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

            case let .waterBandChanged(top, bottom):
                guard bottom > top else { return .none }
                state.waterBand = top...bottom
                state.bandCenterY = (top + bottom) / 2
                state.recomputeCreatureVerticalOffset()
                return .none

            case let .bandCenterChanged(centerY):
                state.waterBand = nil
                state.bandCenterY = centerY
                state.recomputeCreatureVerticalOffset()
                return .none

            case .creatureLongPressed, .creatureNameTapped:
                // Defensive: neither door should be reachable without an active
                // tank (the scene only attaches the recognizer after
                // `currentTank` is non-nil, and the name button only renders on
                // the active screen), but guard anyway so a stray action during
                // a state transition can't crash.
                guard let tank = state.currentTank else { return .none }
                // Pass the canonical stage index down so the detail sheet's
                // hero sprite matches the scene's. `stageIndex` is recomputed
                // by `recomputeTargets()` on every input change, so it
                // reflects the freshest derivation here.
                state.creatureDetail = CreatureDetailFeature.State(
                    tank: tank,
                    stageIndex: state.stageIndex
                )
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
            case .creatureTapped:
                return [.track(.init(id: .tankCreatureTapped, properties: creatureProperties))]
            case .creatureDoubleTapped:
                return [.track(.init(id: .tankCreatureDoubleTapped, properties: creatureProperties))]
            case .creatureLongPressed:
                return [.track(.init(id: .tankCreatureLongPressed, properties: creatureProperties))]
            case .creatureNameTapped:
                // A separate id, not a `source` on the long-press event: the whole
                // question this door was added to answer is how many visits it
                // produces that the gesture never did, and one merged count cannot
                // report that. Same split as the two Reminders entry points.
                return [.track(.init(id: .tankCreatureNameTapped, properties: creatureProperties))]
            default:
                return []
            }
        }
    }
}
