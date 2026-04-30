import ComposableArchitecture
import SharedUI

/// Builds the `AlertState` that `ErrorAlert.show(title:message:)` produces —
/// used in reducer tests that assert on `state.errorAlert.alert` after
/// receiving `.errorAlert(.show(...))`.
///
/// Example:
/// ```swift
/// await store.receive(\.errorAlert.show) {
///     $0.errorAlert.alert = expectedErrorAlert(
///         title: WaterLogFeature.errorTitle,
///         message: WaterLogFeature.loadFailedMessage
///     )
/// }
/// ```
public func expectedErrorAlert(
    title: String,
    message: String
) -> AlertState<ErrorAlert.Action.Alert> {
    AlertState {
        TextState(title)
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            TextState(ErrorAlert.okTitle)
        }
    } message: {
        TextState(message)
    }
}
