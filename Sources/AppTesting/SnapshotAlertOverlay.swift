#if os(iOS)
import ComposableArchitecture
import SharedUI
import SwiftUI

/// Renders an approximation of the iOS system alert card over a dimmed
/// backdrop, for use in snapshot tests of features that present errors via
/// `.alert(_:)`.
///
/// Why this exists: `.alert(_:)` renders via UIKit's `UIAlertController` in
/// a separate `UIWindow`, so `UIHostingController.snapshotView` can't
/// capture it — the system alert is invisible in the resulting image. This
/// modifier draws a synthetic stand-in inside the host view's render tree
/// so error-state snapshots actually show the alert that the user would see.
///
/// Example:
/// ```swift
/// let host = UIHostingController(
///     rootView: WaterRemindersContent(store: store)
///         .modifier(SnapshotAlertOverlay(
///             showing: variant == .errorAlert,
///             title: WaterRemindersFeature.errorTitle,
///             message: WaterRemindersFeature.scheduleFailedMessage
///         ))
///         .preferredColorScheme(theme.colorScheme)
/// )
/// ```
public struct SnapshotAlertOverlay: ViewModifier {

    public let showing: Bool
    public let title: TextState
    public let message: TextState
    public let okTitle: TextState

    public init(
        showing: Bool,
        title: TextState,
        message: TextState,
        okTitle: TextState = ErrorAlert.okTitle
    ) {
        self.showing = showing
        self.title = title
        self.message = message
        self.okTitle = okTitle
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        ZStack {
            content
            if showing {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                alertCard
            }
        }
    }

    private var alertCard: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)

            Divider()

            Text(okTitle)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
        }
        .frame(width: 270)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}
#endif
