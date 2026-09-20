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
///         title: WaterRemindersFeature.errorTitle,
///         message: WaterRemindersFeature.scheduleFailedMessage
///     )
/// }
/// ```
public func expectedErrorAlert(
    title: TextState,
    message: TextState
) -> AlertState<ErrorAlert.Action.Alert> {
    AlertState {
        title
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            ErrorAlert.okTitle
        }
    } message: {
        message
    }
}
