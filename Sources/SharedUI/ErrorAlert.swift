import ComposableArchitecture
import Foundation
import SwiftUI

/// Reusable error-alert reducer. Embed as a child to surface failures from
/// `Result.failure` paths without hand-rolling `Binding(get:set:)` plumbing.
///
/// Usage:
/// ```swift
/// // In State:
/// var errorAlert = ErrorAlert.State()
///
/// // In Action:
/// case errorAlert(ErrorAlert.Action)
///
/// // In body:
/// Scope(state: \.errorAlert, action: \.errorAlert) { ErrorAlert() }
///
/// // From a failure case:
/// return .send(.errorAlert(.show(title: "Oops", message: "...")))
///
/// // In the view:
/// .alert($store.scope(state: \.errorAlert.alert, action: \.errorAlert.alert))
/// ```
@Reducer
public struct ErrorAlert {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        @Presents public var alert: AlertState<Action.Alert>?

        public init() {}
    }

    public enum Action: Equatable, Sendable {
        case show(title: String, message: String)
        case alert(PresentationAction<Alert>)

        @CasePathable
        public enum Alert: Equatable, Sendable {
            case ok
        }
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case let .show(title, message):
                state.alert = AlertState {
                    TextState(title)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(Self.okTitle)
                    }
                } message: {
                    TextState(message)
                }
                return .none

            case .alert(.presented(.ok)), .alert(.dismiss):
                state.alert = nil
                return .none

            case .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }

    public static let okTitle = String(
        localized: "Common.Alert.OK",
        bundle: .module
    )
}
