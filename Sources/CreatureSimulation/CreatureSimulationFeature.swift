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
/// presentation slot for the long-press detail sheet.
///
/// Per-frame transforms (sine/cos position math, per-tick rotation) live in
/// the `TankScene` SKScene subclass; this reducer owns *targets only*. Targets
/// recompute when `Tank` updates its inputs via `mutating reduce(tank:waterSegment:
/// stepsSegment:journey:reduceMotion:)` — Tank's core reducer pushes after every
/// action so the scene always renders the latest derived values.
///
/// Touch dispatch flows the other way: the SKScene receives touch events and
/// dispatches `.creatureTapped` / `.creatureLongPressed` to a weak `Store`
/// reference. Tap fires a reaction effect that holds the flag for the
/// reaction's duration and then clears it; long-press presents
/// `CreatureDetailFeature` as a sheet directly from this feature.
@Reducer
public struct CreatureSimulationFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        // MARK: Inputs (set by Tank via `reduce(...)`)

        public var currentTank: Tank?
        public var waterSegment: Int
        public var stepsSegment: Int
        public var journey: Journey?
        public var reduceMotion: Bool

        /// Vertical offset (points, up-positive) applied to the creature's
        /// resting/swim center so it sits centered in the visible water band
        /// between the top pills and the bottom progress bars — not at the
        /// full-bleed scene's center. Measured + pushed by the Tank view via
        /// `setCreatureVerticalOffset`; 0 until the view reports the band
        /// geometry, and reset to 0 on the completed screen (which frames the
        /// scene as a centered card).
        public var creatureVerticalOffset: CGFloat

        // MARK: Derived targets (recomputed in `recomputeTargets()`)

        /// Steps progress on `[0, 1]`. Drives keyframe interpolation + swim
        /// parameter interpolation.
        public var stepsFraction: Double

        /// Water progress on `[0, 1]`. Provided for parity with steps; the
        /// scene does not read it for sizing — the creature renders at a
        /// fixed size for every stage (no size growth by design).
        public var waterFraction: Double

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
        /// the parent forwards `ProgressionFeature`'s `creatureAdvanced`
        /// into `.stageAdvanced`; the scene observes the non-nil edge and
        /// plays the glow + sprite cross-fade once (keyed by `stage.id`),
        /// freezing swim motion meanwhile. Cleared via
        /// `.stageTransitionFinished` after `StageTransition.duration`.
        public var activeStageTransition: StageTransition?

        // MARK: Detail sheet presentation

        /// Long-press on the creature presents this. Owned here (not on Tank)
        /// so the simulation feature is self-contained — a SwiftUI `.sheet`
        /// modifier on the simulation view scopes through this presentation
        /// state directly.
        @Presents public var creatureDetail: CreatureDetailFeature.State?

        public init() {
            self.currentTank = nil
            self.waterSegment = 0
            self.stepsSegment = 0
            self.journey = nil
            self.reduceMotion = false
            self.creatureVerticalOffset = 0
            self.stepsFraction = 0
            self.waterFraction = 0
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
            waterSegment: Int,
            stepsSegment: Int,
            journey: Journey?,
            reduceMotion: Bool
        ) {
            self.currentTank = tank
            self.waterSegment = waterSegment
            self.stepsSegment = stepsSegment
            self.journey = journey
            self.reduceMotion = reduceMotion
            self.recomputeTargets()
        }

        mutating func recomputeTargets() {
            let waterTotal = max(1, currentTank?.waterSegmentsPerBar ?? 1)
            let stepsTotal = max(1, currentTank?.stepsSegmentsPerBar ?? 1)

            self.waterFraction = max(0, min(1, Double(waterSegment) / Double(waterTotal)))
            self.stepsFraction = max(0, min(1, Double(stepsSegment) / Double(stepsTotal)))

            let stageCount = currentTank?.companionSpecies.stageCount ?? 1
            self.stageIndex = max(0, min(max(0, stageCount - 1), waterSegment))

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

        /// Internal — dispatched after `reaction.duration` has elapsed to
        /// clear `activeReaction` so the next tap can fire.
        case reactionFinished

        /// Forwarded by the parent from `ProgressionFeature`'s authoritative
        /// `creatureAdvanced` delegate when a water-bar segment crossing
        /// advances the creature one growth stage. Starts the stage-transition
        /// flourish. `stage` / `index` come straight from the progression
        /// payload (Models types — no cross-feature dependency).
        case stageAdvanced(stage: GrowthStage, index: Int)

        /// Internal — dispatched after `StageTransition.duration` has elapsed
        /// to clear `activeStageTransition` (resumes swim motion, allows the
        /// next advance to animate).
        case stageTransitionFinished

        /// Forwarded by the parent when the tank completes (both bars at
        /// their terminal segment). Replays the stage-transition glow +
        /// bubble flourish at the creature's terminal stage. Needed for the
        /// steps-bar-lands-second case (creature already mature, no fresh
        /// stage advance fires at the completion instant); the
        /// water-bar-lands-second case already played the final stage
        /// transition, and the `activeStageTransition == nil` guard means
        /// completion never double-fires the flourish.
        case completionBloom

        /// Internal — fired on a repeating cadence while the tank is
        /// completed (started by `.completionBloom`). Plays a gentle joyful
        /// reaction so the creature periodically celebrates instead of only
        /// idling. Self-cancels once the tank is no longer completed or
        /// Reduce Motion is enabled.
        case celebrationBeat

        /// Pushed by the Tank view when the on-screen water band (the gap
        /// between the top pills and the bottom progress bars) changes, so the
        /// creature centers within it instead of at the full-bleed scene's
        /// center. Payload is the vertical offset in points (up-positive).
        case setCreatureVerticalOffset(CGFloat)

        /// Sheet plumbing for the long-press detail.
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
                // Drop a new advance while one is already animating. The
                // scene swaps to the correct terminal texture from
                // `waterSegment` regardless, so a multi-segment jump still
                // reads as one clean transformation rather than restarting
                // mid-flight (mirrors the tap-reaction drop-while-active
                // rule).
                guard state.activeStageTransition == nil else { return .none }
                state.activeStageTransition = StageTransition(stage: stage, index: index)
                return .run { [duration = StageTransition.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.stageTransitionFinished)
                }

            case .stageTransitionFinished:
                state.activeStageTransition = nil
                return .none

            case .completionBloom:
                guard let species = state.currentTank?.companionSpecies else {
                    return .none
                }

                var effects: [Effect<Action>] = []

                // One-shot bloom: reuse the stage-transition vocabulary at
                // the terminal stage. Skipped if a transition is already in
                // flight (the water bar landed its final segment second, so
                // the mature cross-fade is still playing — that path already
                // blooms). Otherwise (steps bar landed second; creature
                // already mature) cross-fading to the already-current
                // terminal sprite reads as a glow/bubble pulse.
                if state.activeStageTransition == nil {
                    let terminalIndex = max(0, species.stageCount - 1)
                    let stage = species.growthStage(forWaterSegment: terminalIndex)
                    state.activeStageTransition = StageTransition(
                        stage: stage,
                        index: terminalIndex
                    )
                    effects.append(.run { [duration = StageTransition.duration, clock] send in
                        try? await clock.sleep(for: duration)
                        await send(.stageTransitionFinished)
                    })
                }

                // Sustained periodic "joyful beat" so the creature keeps
                // celebrating, not just at the completion instant. Started
                // independently of the bloom guard above (the water-bar-
                // second case still needs the beat). Suppressed under Reduce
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

            case let .setCreatureVerticalOffset(offset):
                // View-measured layout value — just store it for the scene to
                // read on its next tick. No effect.
                state.creatureVerticalOffset = offset
                return .none

            case .creatureLongPressed:
                // Defensive: long-press without an active tank shouldn't be
                // possible (the scene only attaches the recognizer after
                // `currentTank` is non-nil), but guard anyway so a stray
                // gesture during state transitions can't crash.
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
            let creatureProperties: [AnalyticsParameterId: AnalyticsValue] = [
                .speciesId: .string(species?.id ?? ""),
                .creatureStage: .string(
                    species?.growthStage(forWaterSegment: state.stageIndex).id ?? ""
                ),
            ]
            switch action {
            case .creatureTapped:
                return [.track(.init(id: .tankCreatureTapped, properties: creatureProperties))]
            case .creatureDoubleTapped:
                return [.track(.init(id: .tankCreatureDoubleTapped, properties: creatureProperties))]
            case .creatureLongPressed:
                return [.track(.init(id: .tankCreatureLongPressed, properties: creatureProperties))]
            default:
                return []
            }
        }
    }
}
