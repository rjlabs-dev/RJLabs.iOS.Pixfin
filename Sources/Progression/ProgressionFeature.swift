import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing

/// The metric → growth rules layer.
///
/// Non-UI leaf reducer. Reads the active `Tank` and the user's lifetime step
/// count from `@Shared`, derives per-bar segments and the creature's stage,
/// and emits delegate actions on threshold crossings:
///
///  - `creatureAdvanced(.stageN)` — fires once per stage transition. Multiple
///     delegates may fire from a single water log if the log crosses more
///     than one segment (rare; possible on tank #2 fractional thresholds).
///  - `tankCompleted` — fires when the water bar reaches 5/5. One-shot per
///     tank. After firing, surplus water logs are dropped.
///  - `stepsBarFilled` — fires when the steps bar reaches 5/5. One-shot per
///     tank; motivational only, doesn't gate completion.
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

        public var lastWaterSegment: Int
        public var lastCreatureStage: CreatureStage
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
            lastWaterSegment: Int = 0,
            lastCreatureStage: CreatureStage = .stage1,
            hasFiredTankCompleted: Bool = false,
            hasFiredStepsBarFilled: Bool = false
        ) {
            self._tank = tank
            self._lifetimeSteps = lifetimeSteps
            self.lastWaterSegment = lastWaterSegment
            self.lastCreatureStage = lastCreatureStage
            self.hasFiredTankCompleted = hasFiredTankCompleted
            self.hasFiredStepsBarFilled = hasFiredStepsBarFilled
        }
    }

    public enum Action: Sendable {
        case start
        case waterLogged(HydrationEntry)
        case stepsChanged
        case tankStarted(Tank)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case creatureAdvanced(CreatureStage)
        case tankCompleted
        case stepsBarFilled
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                state.syncFromCurrent()
                return .none

            case .waterLogged(let entry):
                guard state.tank != nil else { return .none }
                guard !state.hasFiredTankCompleted else { return .none }

                state.$tank.withLock { $0?.waterLogs.append(entry) }

                let newSegment = state.computedWaterSegment
                let newStage = ProgressionBudgets.creatureStage(forWaterSegment: newSegment)

                var effects: [Effect<Action>] = []

                // Stage advance(s) first. Multi-stage crossing emits one
                // delegate per intermediate stage so analytics counts every
                // stage the user actually reached.
                let oldStage = state.lastCreatureStage
                let allStages = CreatureStage.allCases
                if let oldIdx = allStages.firstIndex(of: oldStage),
                   let newIdx = allStages.firstIndex(of: newStage),
                   newIdx > oldIdx {
                    for stage in allStages[(oldIdx + 1)...newIdx] {
                        effects.append(.send(.delegate(.creatureAdvanced(stage))))
                    }
                    state.lastCreatureStage = newStage
                }

                // Tank completion fires after stage advances so analytics
                // sees maturation before lock when the 15th log lands.
                if newSegment == ProgressionBudgets.segmentsPerBar
                    && !state.hasFiredTankCompleted {
                    state.hasFiredTankCompleted = true
                    effects.append(.send(.delegate(.tankCompleted)))
                }

                state.lastWaterSegment = newSegment

                return effects.isEmpty ? .none : .concatenate(effects)

            case .stepsChanged:
                guard state.tank != nil else { return .none }
                guard !state.hasFiredStepsBarFilled else { return .none }

                let newStepsSegment = state.computedStepsSegment
                guard newStepsSegment == ProgressionBudgets.segmentsPerBar else {
                    return .none
                }

                state.hasFiredStepsBarFilled = true
                return .send(.delegate(.stepsBarFilled))

            case .tankStarted(let newTank):
                state.$tank.withLock { $0 = newTank }
                state.resetCrossingMemory()
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case let .delegate(.creatureAdvanced(stage)):
                return [.track(.init(
                    id: .progressionCreatureAdvanced,
                    properties: [
                        .creatureStage: .string(stage.rawValue),
                        .tankOrdinal:   .int(state.tank?.tankOrdinal ?? 0),
                    ]
                ))]

            case .delegate(.tankCompleted):
                return [.track(.init(
                    id: .progressionTankCompleted,
                    properties: [
                        .tankOrdinal:   .int(state.tank?.tankOrdinal ?? 0),
                        .waterLogCount: .int(state.tank?.waterLogs.count ?? 0),
                    ]
                ))]

            case .delegate(.stepsBarFilled):
                return [.track(.init(
                    id: .progressionStepsBarFilled,
                    properties: [
                        .tankOrdinal: .int(state.tank?.tankOrdinal ?? 0),
                        .stepDelta:   .int(state.stepDelta),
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

    /// Number of water-bar 1/5 thresholds crossed for the active tank.
    /// Returns 0 when there's no active tank.
    public var computedWaterSegment: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.waterSegment(
            logCount: tank.waterLogs.count,
            tankOrdinal: tank.tankOrdinal
        )
    }

    /// Number of steps-bar 1/5 thresholds crossed for the active tank.
    /// Returns 0 when there's no active tank.
    public var computedStepsSegment: Int {
        guard let tank else { return 0 }
        return ProgressionBudgets.stepsSegment(
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal
        )
    }

    /// Recomputes crossing memory from the current shared state. Called from
    /// `.start` so that re-opening the app mid-tank doesn't replay delegates
    /// for crossings that already happened while the app was closed.
    fileprivate mutating func syncFromCurrent() {
        let waterSeg = computedWaterSegment
        self.lastWaterSegment = waterSeg
        self.lastCreatureStage = ProgressionBudgets.creatureStage(forWaterSegment: waterSeg)
        self.hasFiredTankCompleted = (waterSeg == ProgressionBudgets.segmentsPerBar)
        self.hasFiredStepsBarFilled = (computedStepsSegment == ProgressionBudgets.segmentsPerBar)
    }

    /// Resets crossing memory to the start-of-tank defaults. Called from
    /// `.tankStarted` so the new tank starts fresh regardless of the prior
    /// tank's terminal state.
    fileprivate mutating func resetCrossingMemory() {
        self.lastWaterSegment = 0
        self.lastCreatureStage = .stage1
        self.hasFiredTankCompleted = false
        self.hasFiredStepsBarFilled = false
    }
}
