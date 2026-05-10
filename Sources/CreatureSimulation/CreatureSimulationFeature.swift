import ComposableArchitecture
import Foundation

/// Placeholder for the SpriteKit bridge feature — owns the per-frame
/// simulation state (creature position/velocity, current activity) that the
/// SpriteKit scene reads each render tick.
///
/// The SpriteKit pipeline is deferred to a later iteration. Tank's v1 ships
/// against a static SwiftUI placeholder with no `SpriteView` integration, so
/// this reducer has nothing to do yet. The SPM target exists so the planned
/// dependency graph (Tank → CreatureSimulation) can be wired without a
/// rename when the real implementation lands.
///
/// TODO: real implementation arrives with the SpriteKit scene work.
@Reducer
public struct CreatureSimulationFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable, Sendable {
        public init() {}
    }

    public enum Action: Sendable {
        case noop
    }

    public var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}
