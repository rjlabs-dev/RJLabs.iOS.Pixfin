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
            // ORDERING: guaranteed *within* one action, not across two.
            //
            // Every command an action maps to travels in this single list and is delivered
            // in order, which is what lets a `[.screen(x), .track(y)]` pair rely on the
            // screen landing first. But each action dispatches its own detached effect, so
            // two actions a moment apart race: a device log recorded
            // `onboarding_step_viewed(health_kit)` ahead of the `onboarding_next_tapped(depth)`
            // that caused it, while the same tour replayed in the right order.
            //
            // So do not build anything on the relative order of events from *different*
            // actions. Step funnels are safe - consecutive arrivals are a user gesture
            // apart and monotonic in `step` - but a check of the form "tapped, then
            // arrived" is not. Fixing it properly means enqueuing synchronously at map time
            // and draining, which changes the `AnalyticsService` protocol and every stub
            // that conforms to it; deliberately not done for an inversion between two
            // events that carry their own timestamps.
            return .run { _ in
                await analyticsService.send(commands)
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
}
