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
