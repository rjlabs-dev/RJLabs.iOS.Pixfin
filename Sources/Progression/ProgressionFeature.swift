import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing

/// The metric → growth rules layer.
///
/// Non-UI leaf reducer. Reads the active `Tank` and the user's lifetime step
/// count from `@Shared`, derives per-bar segments and the creature's growth
/// stage, and emits delegate actions on threshold crossings:
///
///  - `creatureAdvanced(stage, index:)` — fires once per stage transition.
///     Multiple delegates may fire from a single water log if the log
///     crosses more than one segment (rare; possible on tank #2 fractional
///     thresholds, more likely on a high-stage-count species like
///     jellyfish).
///  - `tankCompleted` — fires when both bars reach their tank-specific
///     terminal segment (`tank.waterSegmentsPerBar` and
///     `tank.stepsSegmentsPerBar`). One-shot per tank. After firing,
///     surplus water logs are dropped.
///  - `stepsBarFilled` — fires when the steps bar reaches its terminal
///     segment. One-shot per tank; motivational only, doesn't gate
///     completion on its own.
///
/// `TankFeature` will compose this reducer via `Scope` and forward
/// `WaterLogFeature.delegate(.logged(entry))` and
/// `HealthSyncFeature.delegate(.stepsUpdated)` as `.waterLogged` /
/// `.stepsChanged` actions.
@Reducer
public struct ProgressionFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        @Shared public var tank: Tank?
        @Shared public var lifetimeSteps: Int
        /// Lifetime hydration log — the single source of truth for water logs.
        /// The per-tank count (and thus the water bar + creature stage) derives
        /// from the entries logged at or after `tank.startedAt`; this reducer
        /// never mutates the log (the `HydrationRepository` owns every write —
        /// the repo append runs before `.waterLogged` is dispatched, and the
        /// repo delete before `.waterLogRemoved`).
        @Shared public var hydrationLog: [HydrationEntry]

        public var lastWaterSegment: Int
        /// Index into the active tank's species's growth-stage array. Used
        /// to detect cross-stage transitions across reducer cycles. Reset
        /// to 0 on `.tankStarted`. Always read with `species.growthStages`
        /// in mind — a stale index from a previous tank would point into
        /// the wrong species's stage list, which is why `.tankStarted`
        /// zeros it.
        public var lastStageIndex: Int
        public var hasFiredTankCompleted: Bool
        public var hasFiredStepsBarFilled: Bool

        /// Production callers omit `tank` / `lifetimeSteps` and get the
        /// App Group file-backed and AppStorage backings automatically.
        /// Tests inject in-memory `Shared(value:)` so each `TestStore` gets
        /// isolated state and TCA's expected-state diff captures values
        /// without cross-test contamination.
        public init(
            tank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            hydrationLog: Shared<[HydrationEntry]> = Shared(wrappedValue: [], .hydrationLog),
            lastWaterSegment: Int = 0,
            lastStageIndex: Int = 0,
            hasFiredTankCompleted: Bool = false,
            hasFiredStepsBarFilled: Bool = false
        ) {
            self._tank = tank
            self._lifetimeSteps = lifetimeSteps
            self._hydrationLog = hydrationLog
            self.lastWaterSegment = lastWaterSegment
            self.lastStageIndex = lastStageIndex
            self.hasFiredTankCompleted = hasFiredTankCompleted
            self.hasFiredStepsBarFilled = hasFiredStepsBarFilled
        }
    }

    public enum Action: Sendable {
        case start
        case waterLogged(HydrationEntry)
        case waterLogRemoved(UUID)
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
        /// whose bars were already both terminal yet never archived — e.g. a
        /// tank that finished while the app was closed. The parent archives it
        /// the same way but suppresses the completion push: the user is opening
        /// the app to the completed scene, not being notified of it remotely.
        case tankCompletedOnLaunch
        case stepsBarFilled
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

            case .start:
                state.syncFromCurrent()
                // Reconcile a tank whose bars are both already at their terminal
                // segment but which was never archived — completion happened
                // while the app was closed, or a step delivery that filled the
                // last bar never reached the live completion check. Emit a
                // launch-completion so the parent archives it and shows the
                // completed scene. Guarded on `!isCompleted` so an
                // already-archived tank can't re-fire on a later launch;
                // `syncFromCurrent` already set the crossing flags, so the live
                // `.waterLogged` / `.stepsChanged` checks stay one-shot.
                guard let tank = state.tank else { return .none }
                let bothBarsTerminal = state.computedWaterSegment == tank.waterSegmentsPerBar
                    && state.computedStepsSegment == tank.stepsSegmentsPerBar
                if bothBarsTerminal && !tank.isCompleted {
                    return .send(.delegate(.tankCompletedOnLaunch))
                }
                return .none

            case .waterLogged:
                guard let tank = state.tank else { return .none }
                guard !state.hasFiredTankCompleted else { return .none }

                // The repository already appended the entry to `hydrationLog`
                // before this action was dispatched, so the derived count is
                // current — this reducer only reacts to the crossing, it never
                // writes the log.
                let waterSegments = tank.waterSegmentsPerBar
                let stepsSegments = tank.stepsSegmentsPerBar
                let species = tank.companionSpecies

                let newSegment = state.computedWaterSegment
                // The floored stage, so a log that only re-crosses a threshold a deletion
                // uncrossed advances nothing: the creature never left. Without it a
                // delete-and-relog re-fired `creature_advanced`, and one device session
                // emitted three advances to `sub-adult` on a tank whose whole ladder allows
                // four.
                let newStageIdx = state.computedStageIndex
                state.raiseStageFloor(to: newStageIdx)

                var effects: [Effect<Action>] = []

                // Stage advance(s) first. Multi-stage crossing emits one
                // delegate per intermediate stage so analytics counts every
                // stage the user actually reached.
                let oldStageIdx = state.lastStageIndex
                if newStageIdx > oldStageIdx {
                    for idx in (oldStageIdx + 1)...newStageIdx {
                        let stage = species.growthStage(forWaterSegment: idx)
                        let advance = CreatureStageAdvance(stage: stage, index: idx)
                        effects.append(.send(.delegate(.creatureAdvanced(advance))))
                    }
                    state.lastStageIndex = newStageIdx
                }

                // Tank completion is AND-gated: both water and steps must
                // be at their respective terminal segments. Whichever bar
                // lands second triggers the delegate. Here we check after
                // a water log; the steps side checks symmetrically in
                // `.stepsChanged`.
                if newSegment == waterSegments
                    && state.computedStepsSegment == stepsSegments
                    && !state.hasFiredTankCompleted {
                    state.hasFiredTankCompleted = true
                    effects.append(.send(.delegate(.tankCompleted)))
                }

                state.lastWaterSegment = newSegment

                return effects.isEmpty ? .none : .concatenate(effects)

            case .waterLogRemoved:
                // The repository already removed the entry from `hydrationLog`, so the derived
                // count is lower and the BAR follows it down. The creature does not:
                // `syncFromCurrent()` re-baselines crossing memory off the floored stage, so
                // the stage index it lands on is the one the creature is still drawn at.
                //
                // That is what makes this no longer a symmetric inverse of `.waterLogged`, and
                // deliberately so. Re-baselining off the raw segment re-armed an advance the
                // creature had already made, so a delete-and-relog fired `creatureAdvanced` a
                // second time for one transition. Growth events stay forward-only and there is
                // still no regress delegate - there is now nothing to regress.
                //
                // Guarded on `!hasFiredTankCompleted` (mirrors `.waterLogged`) so a
                // completed/terminal tank is never re-baselined by a late delete.
                guard state.tank != nil else { return .none }
                guard !state.hasFiredTankCompleted else { return .none }
                // The stage the creature held before this deletion, recorded as its floor.
                // Crossing memory still carries it at this point, which is what covers a tank
                // that was already in flight when the floor shipped: such a tank has no
                // recorded floor and will never get one from an advance it already made, so
                // the deletion itself is the last moment the old stage is still knowable.
                state.raiseStageFloor(to: state.lastStageIndex)
                state.syncFromCurrent()
                return .none

            case .stepsChanged:
                guard let tank = state.tank else { return .none }

                let waterSegments = tank.waterSegmentsPerBar
                let stepsSegments = tank.stepsSegmentsPerBar

                let newStepsSegment = state.computedStepsSegment

                var effects: [Effect<Action>] = []

                // First-time-fill of the steps bar fires the motivational
                // milestone delegate. Independent of completion gating —
                // the user can hit terminal steps before water and still see
                // the celebration even though the tank waits on water.
                if newStepsSegment == stepsSegments
                    && !state.hasFiredStepsBarFilled {
                    state.hasFiredStepsBarFilled = true
                    effects.append(.send(.delegate(.stepsBarFilled)))
                }

                // Tank completion symmetric check: if steps just landed at
                // their terminal segment and water is already at its
                // terminal segment, this is the second-bar completion that
                // triggers archival.
                if newStepsSegment == stepsSegments
                    && state.computedWaterSegment == waterSegments
                    && !state.hasFiredTankCompleted {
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
            // tank's arc — advanced, advanced, steps filled, completed — reads
            // as one sequence instead of three unrelated counters. Empty when
            // no tank is mounted, matching the `?? 0` ordinal beside it.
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
            case .delegate(.tankCompleted), .delegate(.tankCompletedOnLaunch):
                return [.track(.init(
                    id: .progressionTankCompleted,
                    properties: [
                        .tankId:        tankID,
                        .speciesId:     speciesID,
                        .tankOrdinal:   .int(state.tank?.tankOrdinal ?? 0),
                        .waterLogCount: .int(state.computedWaterLogCount),
                    ]
                ))]

            // The one progression beat that carries the journey, because it is
            // the one the journey has anything to do with: the steps bar's
            // segment count comes from the journey, and the scene shifting as
            // you walk is what the steps bar is FOR. The stage events above
            // leave it off - stage advances are water-driven, and the journey
            // has no bearing on the water budget - and completion reports it
            // already, on the canonical `tank_archived_to_gallery`.
            //
            // It deliberately carries NO step count. It used to send the raw
            // per-tank delta, which was HealthKit-derived data reaching a third
            // party - forbidden by Apple's HealthKit terms outright, special
            // category under GDPR Article 9, and contradicting this app's own
            // stated position that Health data never leaves for analytics. It
            // was also nearly information-free: the event only fires at a full
            // bar, so the delta is always at or above the budget and the only
            // thing it added was the overshoot - which for the imported-history
            // user is their entire lifetime step count in one property.
            // `tank_ordinal` gives the budget and the event itself says the bar
            // filled. Do not add a step count back; a bucket is the only shape
            // that could ever return here.
            case .delegate(.stepsBarFilled):
                return [.track(.init(
                    id: .progressionStepsBarFilled,
                    properties: [
                        .tankId:      tankID,
                        .speciesId:   speciesID,
                        .journeyId:   .string(state.tank?.journeyID ?? ""),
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
    /// The steps counterpart of `computedCreditedWaterLogCount`, and the same
    /// split for the same reason: this is what every display surface reads, so
    /// the bar can never print a numerator past its own denominator, while
    /// `stepDelta` above stays raw for the analytics that report how far the
    /// user actually walked. `computedStepsSegment` is indifferent - it clamps
    /// its own output either way.
    public var creditedStepDelta: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.creditedStepDelta(
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal
        )
    }

    /// Per-tank cumulative water-log count - every entry in the lifetime
    /// hydration log logged at or after the active tank's `startedAt`, with no
    /// daily cap applied. The lifetime log is the single source of truth, and
    /// this reducer never writes to it. Returns 0 when there's no active tank.
    ///
    /// This is what the user actually *did*, so it is the number the archived
    /// `GalleryRecord.totalWaterLogs` freezes and the `water_log_count`
    /// analytics property reports. It is deliberately **not** what the water bar
    /// or the creature's stage read - see `computedCreditedWaterLogCount`.
    public var computedWaterLogCount: Int {
        guard let tank else { return 0 }
        let start = tank.startedAt
        return hydrationLog.filter { $0.loggedAt >= start }.count
    }

    /// Per-tank water-log count *credited toward progression* - the same
    /// entries as `computedWaterLogCount`, but at most `tank.dailyWaterLogCap`
    /// per calendar day. Equal to the raw count on an uncapped tank (one
    /// created before the cap shipped) and on any capped tank whose owner never
    /// logs a fifth glass in a day.
    ///
    /// Also clamped to the tank's water budget, so the bar's printed ratio can
    /// never run past its own denominator - see `creditedWaterLogCount`, which
    /// owns both bounds.
    ///
    /// This is the number the water bar renders and the creature's growth stage
    /// derives from. A companion to the raw count rather than a replacement for
    /// it: the two answer different questions, and capping the one that reports
    /// behaviour would under-report it.
    public var computedCreditedWaterLogCount: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.creditedWaterLogCount(
            hydrationLog: hydrationLog,
            since: tank.startedAt,
            dailyCap: tank.dailyWaterLogCap,
            tankOrdinal: tank.tankOrdinal
        )
    }

    /// Number of water-bar thresholds crossed for the active tank,
    /// `0…tank.waterSegmentsPerBar`. Returns 0 when there's no active tank.
    ///
    /// Derives from the **credited** count, so a day's fifth log moves neither
    /// the bar nor the creature. That is the whole mechanism: everything
    /// downstream of this property (the stage, the AND-gated completion check,
    /// the SpriteKit scene's targets) inherits the cap without knowing about it.
    public var computedWaterSegment: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.waterSegment(
            logCount: computedCreditedWaterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
    }

    /// The stage index the creature is DRAWN at: `computedWaterSegment` floored by the
    /// furthest stage this tank has reached.
    ///
    /// Deliberately diverges from the segment on the way DOWN and only there. Water is derived
    /// from the lifetime hydration log, so a deletion lowers the bar - and the bar should move,
    /// since the user just edited that log and a correction that changes nothing on screen
    /// reads as a broken button. The creature is the other way round: it is the thing the user
    /// is attached to, and taking its growth back over a fixed typo is the punishment this app
    /// is defined against.
    ///
    /// Everything stage-shaped reads this and everything bar-shaped reads
    /// `computedWaterSegment`, which is what keeps the two from being confused for one another.
    public var computedStageIndex: Int {
        guard let tank else { return 0 }
        return tank.displayedStageIndex(forWaterSegment: computedWaterSegment)
    }

    /// Records `index` as the furthest stage this tank has reached, so it floors the drawn
    /// stage from here on.
    ///
    /// Written on a water log, where the creature reaches a stage, and again on a deletion,
    /// where crossing memory still carries the stage it is about to lose. That second call is
    /// what covers a tank already in flight when the floor shipped: it has no recorded floor
    /// and will never get one from an advance it already made, so the deletion is the last
    /// moment the old stage is still knowable.
    ///
    /// Deliberately NOT written from `syncFromCurrent`, which also runs on `.start`. Arming
    /// crossing memory at launch should not write persisted state, and having it do so would
    /// make every launch a tank mutation for no gain.
    fileprivate mutating func raiseStageFloor(to index: Int) {
        guard let tank, index > tank.highestStageIndexReached else { return }
        $tank.withLock { tank in
            _ = tank?.raiseStageFloor(to: index)
        }
    }

    /// Today's credited water logs for the active tank, the cap they are
    /// measured against, and whether the day's allowance is spent.
    ///
    /// `nil` when there is no tank or the tank is uncapped: both are "there is
    /// nothing to say here", which is what the notice under the water bar keys
    /// off. `now` is a parameter rather than a dependency read so the pill, the
    /// notice and the tests all see one clock.
    public func todayWaterCapState(
        now: Date,
        calendar: Calendar = .current
    ) -> ProgressionBudgets.DailyWaterCapState? {
        guard let tank else { return nil }
        return ProgressionBudgets.todayWaterCapState(
            hydrationLog: hydrationLog,
            since: tank.startedAt,
            dailyCap: tank.dailyWaterLogCap,
            now: now,
            calendar: calendar
        )
    }

    /// Number of steps-bar thresholds crossed for the active tank,
    /// `0…tank.stepsSegmentsPerBar`. Returns 0 when there's no active tank.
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
        let waterSeg = computedWaterSegment
        let stepsSeg = computedStepsSegment
        self.lastWaterSegment = waterSeg
        if tank != nil {
            // Floored. Baselining off the raw segment is what let a delete re-arm an advance
            // the creature had already made, since `.waterLogRemoved` re-baselines through
            // here. Reads the floor and deliberately does not write one: this also runs from
            // `.start`, which should arm crossing memory and not touch persisted state.
            self.lastStageIndex = computedStageIndex
        } else {
            self.lastStageIndex = 0
        }
        // Tank completion is AND-gated on both bars, so the "already fired"
        // flag is only true when both bars are at their tank-specific
        // terminal segment. A water-only-full tank at app launch still has
        // `tankCompleted` ready to fire when steps eventually catch up;
        // mirror for steps-only-full.
        if let tank {
            self.hasFiredTankCompleted = (waterSeg == tank.waterSegmentsPerBar
                && stepsSeg == tank.stepsSegmentsPerBar)
            self.hasFiredStepsBarFilled = (stepsSeg == tank.stepsSegmentsPerBar)
        } else {
            self.hasFiredTankCompleted = false
            self.hasFiredStepsBarFilled = false
        }
    }

    /// Resets crossing memory to the start-of-tank defaults. Called from
    /// `.tankStarted` so the new tank starts fresh regardless of the prior
    /// tank's terminal state.
    fileprivate mutating func resetCrossingMemory() {
        self.lastWaterSegment = 0
        self.lastStageIndex = 0
        self.hasFiredTankCompleted = false
        self.hasFiredStepsBarFilled = false
    }
}
