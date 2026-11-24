import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing

/// The steps → growth rules layer.
///
/// Non-UI leaf reducer. Reads the active `Tank` and the per-tank step count
/// from `@Shared`, derives the steps bar's segments and the creature's growth
/// stage, and emits delegate actions on threshold crossings:
///
///  - `creatureAdvanced(stage, index:)` — fires once per stage transition.
///     A single step delivery can cross more than one segment (a long walk
///     between deliveries, or a history import), in which case one delegate
///     fires per intermediate stage.
///  - `tankCompleted` — fires when the steps bar reaches its terminal segment
///     (`tank.growthSegmentsPerBar`), which is the same moment the creature
///     reaches its terminal stage. One-shot per tank.
///
/// Steps are the only input.
///
/// `TankFeature` composes this reducer via `Scope` and forwards
/// `HealthSyncFeature.delegate(.stepsUpdated)` (by way of `AppFeature`) as
/// `.stepsChanged`.
@Reducer
public struct ProgressionFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        @Shared public var tank: Tank?
        @Shared public var lifetimeSteps: Int

        /// Index into the active tank's species's growth-stage array. Used
        /// to detect cross-stage transitions across reducer cycles. Reset
        /// to 0 on `.tankStarted`. Always read with `species.growthStages`
        /// in mind — a stale index from a previous tank would point into
        /// the wrong species's stage list, which is why `.tankStarted`
        /// zeros it.
        public var lastStageIndex: Int
        public var hasFiredTankCompleted: Bool

        /// Set when a tank is seated from CloudKit, cleared by the next step delivery.
        ///
        /// A restore seats the tank before HealthKit has re-anchored, so the step count is
        /// still this device's - zero on a fresh install. Crossing memory therefore arms at
        /// stage 0, and the re-anchored observer's first delivery would otherwise read as the
        /// creature growing every stage it already had: a flourish, a buzz and a
        /// `progression_creature_advanced` apiece for growth the user watched happen on their
        /// other device. That first delivery is a sync, not a walk, so it re-runs `.start`
        /// instead of being diffed against crossing memory.
        public var awaitingRestoreSync: Bool

        /// Production callers omit `tank` / `lifetimeSteps` and get the
        /// App Group file-backed and AppStorage backings automatically.
        /// Tests inject in-memory `Shared(value:)` so each `TestStore` gets
        /// isolated state and TCA's expected-state diff captures values
        /// without cross-test contamination.
        public init(
            tank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            lastStageIndex: Int = 0,
            hasFiredTankCompleted: Bool = false,
            awaitingRestoreSync: Bool = false
        ) {
            self._tank = tank
            self._lifetimeSteps = lifetimeSteps
            self.lastStageIndex = lastStageIndex
            self.hasFiredTankCompleted = hasFiredTankCompleted
            self.awaitingRestoreSync = awaitingRestoreSync
        }
    }

    public enum Action: Sendable {
        case start
        /// A tank was just seated from CloudKit. Arms crossing memory as `.start` does, and
        /// marks the next step delivery as the restore's sync rather than a walk.
        case restoredFromCloud
        case stepsChanged
        case tankStarted(Tank)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Stage advance event. Carries the species-defined `GrowthStage`
        /// the creature just reached plus its index in
        /// `species.growthStages`. The index is what tests assert against
        /// for stable diffs; the `GrowthStage` value is what UI / analytics
        /// surfaces consume.
        ///
        /// Wrapped in a struct (rather than a `(GrowthStage, Int)` tuple)
        /// so the associated value is `Equatable` / `Hashable` —
        /// `TestStore.receive(_:_:)` requires that for value-match overloads,
        /// and Swift tuples never conform to those protocols even when their
        /// component types do.
        case creatureAdvanced(CreatureStageAdvance)
        case tankCompleted
        /// Like `tankCompleted`, but detected at launch (`.start`) for a tank
        /// whose steps bar was already full yet never archived — e.g. a tank
        /// that finished while the app was closed. The parent archives it the
        /// same way but suppresses the completion push: the user is opening
        /// the app to the completed scene, not being notified of it remotely.
        case tankCompletedOnLaunch
        /// The first step delivery after a CloudKit restore has landed, so the tank and the
        /// steps behind its creature are both in place.
        ///
        /// This is the moment a restore is *settled*, and the only one at which the creature's
        /// stage is knowable: the tank is seated before HealthKit re-anchors, so everything
        /// between the two describes a creature with zero steps behind it. The parent uses it
        /// to re-report `tank_viewed`, whose launch row necessarily carried no creature at all.
        case restoreSyncCompleted
    }

    /// Payload for `.creatureAdvanced` delegates. Public so callers (Tank
    /// reducer's progression handler, snapshot/reducer tests) can construct
    /// it explicitly when asserting expected delegates.
    public struct CreatureStageAdvance: Hashable, Sendable {
        /// The growth stage the creature just reached. Indexed via
        /// `species.growthStages[index]` at emit time.
        public let stage: GrowthStage
        /// Position of `stage` within the species's `growthStages` array.
        /// 0 = newborn-equivalent, `species.stageCount - 1` = mature/terminal.
        public let index: Int

        public init(stage: GrowthStage, index: Int) {
            self.stage = stage
            self.index = index
        }
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .restoredFromCloud:
                state.awaitingRestoreSync = true
                return .send(.start)

            case .start:
                state.syncFromCurrent()
                // Reconcile a tank whose steps bar is already full but which was
                // never archived — completion happened while the app was closed,
                // or a step delivery that filled the bar never reached the live
                // completion check. Emit a launch-completion so the parent
                // archives it and shows the completed scene.
                // Guarded on `!isCompleted` so an already-archived tank can't
                // re-fire on a later launch; `syncFromCurrent` already set the
                // crossing flag, so the live `.stepsChanged` check stays one-shot.
                guard let tank = state.tank else { return .none }
                if state.isStepsBarFull && !tank.isCompleted {
                    return .send(.delegate(.tankCompletedOnLaunch))
                }
                return .none

            case .stepsChanged:
                guard let tank = state.tank, !tank.isCompleted else { return .none }
                // The first delivery after a CloudKit restore is the restore catching up, not
                // the user walking: re-arm from it rather than emitting an advance per stage
                // the creature already had when it was saved.
                if state.awaitingRestoreSync {
                    state.awaitingRestoreSync = false
                    // Concatenated: the re-arm must land before the delegate that announces
                    // the restore is settled, or the parent re-reports against a stage that
                    // has not been recomputed yet.
                    return .concatenate(
                        .send(.start),
                        .send(.delegate(.restoreSyncCompleted))
                    )
                }
                guard !state.hasFiredTankCompleted else { return .none }

                let species = tank.companionSpecies
                let newStageIdx = state.computedStageIndex

                var effects: [Effect<Action>] = []

                // Stage advance(s) first. A multi-stage crossing emits one
                // delegate per intermediate stage so analytics counts every
                // stage the user actually reached.
                let oldStageIdx = state.lastStageIndex
                if newStageIdx > oldStageIdx {
                    for idx in (oldStageIdx + 1)...newStageIdx {
                        let stage = species.growthStage(at: idx)
                        let advance = CreatureStageAdvance(stage: stage, index: idx)
                        effects.append(.send(.delegate(.creatureAdvanced(advance))))
                    }
                    state.lastStageIndex = newStageIdx
                }

                // Completion: the steps bar at its terminal segment, which is the
                // creature's terminal stage by construction - so the advance to
                // it (if this delivery made one) lands first and the bloom
                // follows it.
                if state.isStepsBarFull {
                    state.hasFiredTankCompleted = true
                    effects.append(.send(.delegate(.tankCompleted)))
                }

                return effects.isEmpty ? .none : .concatenate(effects)

            case .tankStarted(let newTank):
                state.$tank.withLock { $0 = newTank }
                state.resetCrossingMemory()
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            // Ties every progression beat to the tank it happened in, so a
            // tank's arc — advanced, advanced, completed — reads as one sequence
            // instead of unrelated counters. Empty when no tank is mounted,
            // matching the `?? 0` ordinal beside it.
            let tankID: AnalyticsValue = .string(state.tank?.id.uuidString ?? "")
            // Species is not decoration on these events — it is what makes the
            // stage fields mean anything. Growth ladders are per-species and
            // range 3–7 stages, so `creature_stage_index: 4` is "mature" for a
            // 5-stage goldfish and mid-life for the 7-stage moray, and stage ids
            // like `elver` exist for only some species. Reading the stage
            // columns without knowing the creature silently averages across
            // ladders that aren't comparable.
            //
            // `theme` is deliberately NOT carried alongside it: a species
            // belongs to exactly one biome in the bundled catalog, so theme is
            // derivable from species at query time and would be pure duplication
            // here.
            let speciesID: AnalyticsValue = .string(state.tank?.companionSpecies.id ?? "")
            switch action {
            case let .delegate(.creatureAdvanced(advance)):
                return [.track(.init(
                    id: .progressionCreatureAdvanced,
                    properties: [
                        .tankId:             tankID,
                        .speciesId:          speciesID,
                        .creatureStage:      .string(advance.stage.id),
                        .creatureStageIndex: .int(advance.index),
                        .tankOrdinal:        .int(state.tank?.tankOrdinal ?? 0),
                    ]
                ))]

            // Fires at the same instant as the parent's
            // `tank_archived_to_gallery`, which is the canonical completion
            // step — build funnels on that one, not this, or completions
            // double-count. This stays as the progression-side beat.
            //
            // It deliberately carries NO step count: a count of the user's
            // steps is HealthKit-derived data and must not reach a third party.
            // `tank_ordinal` gives the budget, and the event itself says the bar
            // filled.
            case .delegate(.tankCompleted), .delegate(.tankCompletedOnLaunch):
                return [.track(.init(
                    id: .progressionTankCompleted,
                    properties: [
                        .tankId:      tankID,
                        .speciesId:   speciesID,
                        .tankOrdinal: .int(state.tank?.tankOrdinal ?? 0),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - State helpers

extension ProgressionFeature.State {

    /// The user's per-tank step delta — lifetime HealthKit count minus the
    /// snapshot captured at tank-creation time. Clamped at zero so the
    /// segment math can't underflow if the snapshot is somehow ahead of the
    /// live counter.
    public var stepDelta: Int {
        guard let tank else { return 0 }
        return max(0, lifetimeSteps - tank.tankStartStepsSnapshot)
    }

    /// The per-tank step delta *credited toward progression* - `stepDelta`
    /// bounded to the tank's steps budget.
    ///
    /// This is what the bar fills to, and what its travel and stage-ups pace
    /// along, so the fill never runs past full. The tank's label prints the
    /// raw `stepDelta` instead once the bar is full (2026-11-25): steps walked
    /// past the budget are real and are shown. The segment math is indifferent -
    /// it clamps its own output either way.
    public var creditedStepDelta: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.creditedStepDelta(
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal
        )
    }

    /// Number of growth segments walked for the active tank,
    /// `0…tank.growthSegmentsPerBar` - the segments the steps bar draws lit,
    /// and the raw stage the creature has earned. Also the bucket `tank_viewed`
    /// reports as `steps_segment`: that property is read against
    /// `creature_stage_index`, and the two only say anything together while
    /// they share a denominator. Returns 0 when there's no active tank.
    public var computedGrowthSegment: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.stepsSegment(
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.growthSegmentsPerBar
        )
    }

    /// The stage index the creature is DRAWN at: `computedGrowthSegment`, clamped to the
    /// species' ladder.
    ///
    /// There is no floor under it - the creature is exactly as grown as the steps behind it,
    /// so a count that comes down (a re-anchored observer's first zero, samples deleted in
    /// Health) draws it at the lower stage until the steps return. Crossing memory is what
    /// keeps that from being counted as growth: `lastStageIndex` only ever rises, so the walk
    /// back up the same stages emits no advance and replays no flourish.
    ///
    /// Everything stage-shaped reads this and everything bar-shaped reads
    /// `computedGrowthSegment`, which is what keeps the two from being confused for one another.
    public var computedStageIndex: Int {
        guard let tank else { return 0 }
        return tank.displayedStageIndex(forGrowthSegment: computedGrowthSegment)
    }

    /// Whether the steps bar - and so the creature's growth - has reached its terminal
    /// segment: the tank's completion condition.
    public var isStepsBarFull: Bool {
        guard let tank else { return false }
        return computedGrowthSegment >= tank.growthSegmentsPerBar
    }

    /// Number of journey segments walked for the active tank,
    /// `0…tank.stepsSegmentsPerBar` - the resolution the journey's scenery and
    /// the creature's position advance at, and nothing else. Returns 0 when
    /// there's no active tank.
    public var computedStepsSegment: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.stepsSegment(
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.stepsSegmentsPerBar
        )
    }

    /// Recomputes crossing memory from the current shared state. Called from
    /// `.start` so that re-opening the app mid-tank doesn't replay delegates
    /// for crossings that already happened while the app was closed.
    fileprivate mutating func syncFromCurrent() {
        // Arms crossing memory at the stage the creature is currently drawn at,
        // which is exactly the steps behind it - so a launch emits no advance
        // for growth that already happened.
        self.lastStageIndex = tank == nil ? 0 : computedStageIndex
        self.hasFiredTankCompleted = isStepsBarFull
    }

    /// Resets crossing memory to the start-of-tank defaults. Called from
    /// `.tankStarted` so the new tank starts fresh regardless of the prior
    /// tank's terminal state.
    fileprivate mutating func resetCrossingMemory() {
        self.lastStageIndex = 0
        self.hasFiredTankCompleted = false
        // A tank the user started themselves supersedes any restore still waiting to sync.
        self.awaitingRestoreSync = false
    }
}
