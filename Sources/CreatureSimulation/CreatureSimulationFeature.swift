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
            self.stepsFraction = 0
            self.waterFraction = 0
            self.stageIndex = 0
            self.activeKeyframe = nil
            self.motionArchetype = .fish
            // Seed exactly what `recomputeTargets()` deterministically
            // produces for this default input set (no tank → .fish, steps
            // fraction 0, motion on). Tank pushes inputs via `reduce(...)`
            // on every action, so a divergent placeholder here makes the
            // simulation "settle" on the first action and trips every
            // exhaustive parent test. `.ambient` is the Reduce-Motion
            // clamp baseline, not the motion-on resting pose.
            self.swimParams = SwimParams.interpolated(
                fraction: 0,
                archetype: .fish,
                reduceMotion: false
            )
            self.activeReaction = nil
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

            self.swimParams = SwimParams.interpolated(
                fraction: stepsFraction,
                archetype: motionArchetype,
                reduceMotion: reduceMotion
            )
        }
    }

    // MARK: Action

    public enum Action: Sendable {
        /// Dispatched by the SKScene's touch handler when the user taps the
        /// creature node. Sets `activeReaction` and runs the duration timer.
        case creatureTapped

        /// Dispatched by the SKScene's `UILongPressGestureRecognizer` when
        /// the user long-presses the creature. Presents `CreatureDetailFeature`.
        case creatureLongPressed

        /// Internal — dispatched after `reaction.duration` has elapsed to
        /// clear `activeReaction` so the next tap can fire.
        case reactionFinished

        /// Sheet plumbing for the long-press detail.
        case creatureDetail(PresentationAction<CreatureDetailFeature.Action>)
    }

    // MARK: Dependencies

    @Dependency(\.continuousClock) var clock

    // MARK: Body

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .creatureTapped:
                // Drop taps while a reaction is already playing — the scene
                // hasn't finished the SKAction yet, so re-firing would
                // restart the animation mid-flight and look glitchy.
                guard state.activeReaction == nil else { return .none }
                let reaction = Reaction.random(forArchetype: state.motionArchetype)
                state.activeReaction = reaction
                return .run { [duration = reaction.duration, clock] send in
                    try? await clock.sleep(for: duration)
                    await send(.reactionFinished)
                }

            case .reactionFinished:
                state.activeReaction = nil
                return .none

            case .creatureLongPressed:
                // Defensive: long-press without an active tank shouldn't be
                // possible (the scene only attaches the recognizer after
                // `currentTank` is non-nil), but guard anyway so a stray
                // gesture during state transitions can't crash.
                guard let tank = state.currentTank else { return .none }
                state.creatureDetail = CreatureDetailFeature.State(tank: tank)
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
        .analytics { _, action in
            switch action {
            case .creatureTapped:
                return [.track(.init(id: .tankCreatureTapped))]
            case .creatureLongPressed:
                return [.track(.init(id: .tankCreatureLongPressed))]
            default:
                return []
            }
        }
    }
}
