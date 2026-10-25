import ComposableArchitecture

public struct AnalyticsReducer<Base: Reducer>: Reducer {
    public typealias State = Base.State
    public typealias Action = Base.Action

    let base: Base
    let map: @Sendable (State, Action) -> [AnalyticsCommand]

    @Dependency(\.analyticsService) var analyticsService

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            let commands = map(state, action)

            guard !commands.isEmpty else {
                return .none
            }

            let analyticsService = self.analyticsService
            // ORDERING: guaranteed, and this line is where it is established.
            //
            // The commands are handed over SYNCHRONOUSLY, from a reducer body that runs one
            // action at a time, so the queue's order is the action order. The effect below
            // only drains that queue; nothing past this point can reorder anything, and the
            // guarantee now covers events from different actions as well as within one.
            //
            // It used to dispatch the whole send into the detached effect, which put two
            // actions' events in a race. Not theoretical: a device log on 2026-09-04 recorded
            // `onboarding_step_viewed(health_kit)` ahead of the `onboarding_next_tapped(depth)`
            // that caused it, three of seven causal pairs inverted in one tour - while
            // sixteen consecutive swipe arrivals, a human gesture apart and so never
            // contending, came out in order. It also cost a test the ability to assert an
            // ordering the product depends on, since PostHog stamps `$screen_name` from the
            // most recent screen onto everything after it.
            analyticsService.enqueue(commands)
            return .run { _ in
                await analyticsService.flush()
            }
        }
        base
    }
}

extension Reducer {

    public func analytics(
        _ map: @escaping @Sendable (State, Action) -> [AnalyticsCommand]
    ) -> AnalyticsReducer<Self> {
        AnalyticsReducer(base: self, map: map)
    }

    /// Records decisions after reduction, comparing value snapshots so repeated
    /// evaluations with the same outcome emit nothing. Commands are still
    /// enqueued synchronously before any returned effect can run.
    /// Shared references remain shared; compare stored decision values rather
    /// than expecting a copy to preserve an earlier shared value.
    public func analyticsTransitions(
        _ map: @escaping @Sendable (State, State, Action) -> [AnalyticsCommand]
    ) -> AnalyticsTransitionReducer<Self> {
        AnalyticsTransitionReducer(base: self, map: map)
    }
}

public struct AnalyticsTransitionReducer<Base: Reducer>: Reducer {
    public typealias State = Base.State
    public typealias Action = Base.Action

    let base: Base
    let map: @Sendable (Base.State, Base.State, Base.Action) -> [AnalyticsCommand]

    @Dependency(\.analyticsService) var analyticsService

    public func _reduce(into state: inout Base.State, action: Base.Action) -> Effect<Base.Action> {
        let previous = state
        let effect = base._reduce(into: &state, action: action)
        let commands = map(previous, state, action)
        guard !commands.isEmpty else { return effect }
        analyticsService.enqueue(commands)
        let analyticsService = self.analyticsService
        return .merge(effect, .run { _ in await analyticsService.flush() })
    }
}
