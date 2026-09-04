import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import SharedUI
import SwiftUI

@Reducer
public struct FeedbackFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        var message: String
        var isSending: Bool
        var errorAlert: ErrorAlert.State

        public init() {
            self.message = ""
            self.isSending = false
            self.errorAlert = ErrorAlert.State()
        }

        /// Send is enabled once there's non-whitespace text and no send is in
        /// flight. Whitespace-only messages aren't worth a support email.
        var canSend: Bool {
            !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case onLoad
        case sendTapped
        case composeFinished(MailComposeResult)
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    @Dependency(\.mailComposeService) var mailComposeService
    @Dependency(\.appInfo)            var appInfo
    @Dependency(\.openURL)            var openURL

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .none

            case .sendTapped:
                guard state.canSend else { return .none }
                state.isSending = true
                // Compose the body here (not in the effect) so it's a pure,
                // deterministic function of state + the injected AppInfo.
                let body = Self.composeBody(message: state.message, appInfo: appInfo)
                return .run { [mailComposeService, openURL] send in
                    if await mailComposeService.canSendMail() {
                        let result = await mailComposeService.compose(MailMessage(
                            recipients: [Self.recipient],
                            subject: Self.subject,
                            body: body
                        ))
                        await send(.composeFinished(result))
                    } else if let url = Self.mailtoURL(subject: Self.subject, body: body),
                              await openURL(url) {
                        // No system composer (no Mail account), but the default
                        // mail app accepted the draft — treat as handed off.
                        await send(.composeFinished(.sent))
                    } else {
                        await send(.composeFinished(.failed))
                    }
                }

            case .composeFinished(.sent), .composeFinished(.saved):
                state.isSending = false
                return .send(.delegate(.dismissed))

            case .composeFinished(.cancelled):
                // User backed out of the composer — stay on the form so they
                // can keep editing or close it themselves.
                state.isSending = false
                return .none

            case .composeFinished(.failed):
                state.isSending = false
                return .send(.errorAlert(.show(
                    title: Self.errorTitle,
                    message: Self.noMailMessage
                )))

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.feedback)]

            case .sendTapped:
                guard state.canSend else { return [] }
                return [.track(.init(
                    id: .feedbackSendTapped,
                    properties: [.feedbackMessageLength: .int(state.message.count)]
                ))]

            case .composeFinished(.sent), .composeFinished(.saved):
                return [.track(.init(id: .feedbackSent))]

            case .composeFinished(.cancelled):
                return [.track(.init(id: .feedbackCancelled))]

            case .composeFinished(.failed):
                return [.track(.init(id: .feedbackFailed))]

            case .closeTapped:
                return [Self.dismissedCommand()]

            default:
                return []
            }
        }
    }
}

extension FeedbackFeature {

    /// The sheet's outcome, shared by the close button and the swipe-down that Settings
    /// intercepts on this feature's behalf. It carries no properties today; the helper
    /// exists so that stays true of BOTH paths the day one is added.
    public static func dismissedCommand() -> AnalyticsCommand {
        .track(.init(id: .feedbackDismissed))
    }

    /// Support inbox — feedback's destination. There is no backend; delivery
    /// rides the user's own mail account via the system composer (or a
    /// `mailto:` fallback).
    static let recipient = "support@rjlabs.app"

    static let subject = String(
        localized: "Feedback.Subject",
        bundle: .module
    )
    static let errorTitle = TextState("Feedback.Error.Title", bundle: .module)
    static let noMailMessage = TextState("Feedback.Error.NoMail", bundle: .module)

    /// The user's message plus a fixed, non-PII diagnostics footer (always
    /// appended) so support can triage without a back-and-forth. Pure function
    /// of its inputs — asserted directly in tests.
    static func composeBody(message: String, appInfo: AppInfo) -> String {
        """
        \(message)


        —
        App: Pixfin \(appInfo.version) (\(appInfo.build))
        iOS: \(appInfo.osVersion)
        Device: \(appInfo.deviceDescription)
        Locale: \(appInfo.locale)
        """
    }

    /// Fallback when the system composer is unavailable: a `mailto:` URL the
    /// default mail app can open. `URLComponents` percent-encodes the subject
    /// and body. Note: long bodies can be truncated by some mail clients on the
    /// `mailto:` path — the primary composer path has no such limit.
    static func mailtoURL(subject: String, body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipient
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }
}

// MARK: - View
//
// iOS-only. Feedback is reachable only from the iOS Settings tab; the chrome
// here (inline navigation title, top-bar toolbar placement) is iOS-only.
#if os(iOS)

public struct FeedbackView: View {

    @Bindable var store: StoreOf<FeedbackFeature>

    public init(store: StoreOf<FeedbackFeature>) {
        self.store = store
    }

    public var body: some View {
        FeedbackContent(store: store)
            .onLoad { store.send(.onLoad) }
            // iPad: full-page card instead of the small default sheet (iPhone unaffected).
            .presentationSizing(.page)
    }
}

/// Inner content view — no `.onLoad`, so snapshot tests can render it against
/// any pre-set State without auto-load work racing the render. `internal` so
/// `@testable import Feedback` exposes it.
struct FeedbackContent: View {

    @Bindable var store: StoreOf<FeedbackFeature>

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    messageField
                    sendButton
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Feedback.root)
            .navigationTitle(Text("Feedback.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Feedback.close)
                }
            }
            .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            Text("Feedback.Subtitle", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var messageField: some View {
        // The placeholder goes through `prompt:`, and the label through the
        // trailing closure, because neither of the simpler routes works here:
        // `TextField(LocalizedStringKey, …)` takes no `bundle:`, so it would
        // search `Bundle.main` and miss this feature's catalog, and resolving
        // eagerly with `String(localized:bundle:)` reads the process language
        // instead of the environment locale. `Text` accepts a bundle and
        // resolves at render time. The label closure also avoids an empty `""`
        // title, which Xcode's extractor would otherwise add to the catalog as
        // a junk key.
        TextField(
            text: $store.message,
            prompt: Text("Feedback.Prompt", bundle: .module),
            axis: .vertical
        ) {
            Text("Feedback.Prompt", bundle: .module)
        }
        .lineLimit(6...14)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        }
        .accessibilityIdentifier(AccessibilityID.Feedback.messageField)
    }

    private var sendButton: some View {
        Button {
            store.send(.sendTapped)
        } label: {
            if store.isSending {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else {
                Text("Feedback.CTA.Send", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
        }
        .glassProminentButtonStyle()
        .controlSize(.large)
        // The label swaps to a spinner while sending, which would leave the button nameless for
        // VoiceOver — pin a stable name; the `.disabled` trait already conveys the busy state.
        .accessibilityLabel(Text("Feedback.CTA.Send", bundle: .module))
        .disabled(!store.canSend)
        .accessibilityIdentifier(AccessibilityID.Feedback.sendButton)
    }
}

#Preview("Feedback") {
    FeedbackView(
        store: Store(initialState: FeedbackFeature.State()) {
            FeedbackFeature()
        }
    )
}

#endif
