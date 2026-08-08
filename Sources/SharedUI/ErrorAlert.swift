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
/// Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }
///
/// // From a failure case:
/// return .send(.errorAlert(.show(
///     title: TextState("Feature.Error.Title", bundle: .module),
///     message: TextState("Feature.Error.Body", bundle: .module)
/// )))
///
/// // In the view:
/// .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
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
        case show(title: TextState, message: TextState)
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
                    title
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        Self.okTitle
                    }
                } message: {
                    message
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

    /// A `TextState`, not a resolved `String`: it stores the key and bundle and
    /// resolves when the alert renders, so the copy follows the environment
    /// locale. A `String(localized:)` constant would resolve once per process,
    /// in the process language, and stay that way.
    public static let okTitle = TextState("Common.Alert.OK", bundle: .module)
}
