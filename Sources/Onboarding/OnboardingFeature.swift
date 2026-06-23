import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import SharedUI
import SwiftUI

@Reducer
public struct OnboardingFeature {

    public init() {}

    public enum Step: Int, Hashable, CaseIterable, Sendable {
        case concept, surface, depth, healthKit, notifications
    }

    public struct OnboardingResult: Hashable, Sendable {
        public let healthKitGranted: Bool
        public let notificationsGranted: Bool

        public init(healthKitGranted: Bool, notificationsGranted: Bool) {
            self.healthKitGranted = healthKitGranted
            self.notificationsGranted = notificationsGranted
        }
    }

    @ObservableState
    public struct State: Hashable {
        var step: Step
        var healthKitConnected: Bool
        var notificationsAllowed: Bool
        var isRequestingPermission: Bool
        var errorAlert: ErrorAlert.State
        /// Shows a close button so the user can dismiss the tour without completing it. True only
        /// in the Settings → Replay context; false on first launch, where onboarding gates app
        /// entry and must be run through (there's deliberately no escape hatch).
        let showsCloseButton: Bool

        public init(showsCloseButton: Bool = false) {
            self.step = .concept
            self.healthKitConnected = false
            self.notificationsAllowed = false
            self.isRequestingPermission = false
            self.errorAlert = ErrorAlert.State()
            self.showsCloseButton = showsCloseButton
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case nextTapped
        case skipTapped
        case closeTapped
        case connectHealthTapped
        case healthAuthResponse(Result<Bool, Error>)
        case allowNotificationsTapped
        case notificationsAuthResponse(Result<Bool, Error>)
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case completed(OnboardingResult)
        /// The user closed a replayed tour without completing it (only reachable when
        /// `showsCloseButton` is true). The parent dismisses; no result is produced.
        case dismissed
    }

    @Dependency(\.healthKitService)     var healthKitService
    @Dependency(\.notificationsService) var notificationsService

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .none

            case .nextTapped:
                switch state.step {
                case .concept, .surface, .depth:
                    state.advanceStep()
                case .healthKit, .notifications:
                    break
                }
                return .none

            case .skipTapped:
                switch state.step {
                case .healthKit:
                    state.step = .notifications
                    return .none
                case .notifications:
                    return .send(.delegate(.completed(state.makeResult())))
                default:
                    return .none
                }

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .connectHealthTapped:
                guard !state.isRequestingPermission else { return .none }
                state.isRequestingPermission = true
                return .run { [healthKitService] send in
                    await send(.healthAuthResponse(Result {
                        // Present/refresh the system sheet (may throw), then report
                        // "connected" from whether STEPS are actually readable —
                        // the core-mechanic permission. Water-write is an
                        // independent toggle and is NOT the connection signal: a
                        // user can grant Steps, deny Water, and Health is still
                        // usable. This mirrors how HealthSyncFeature arms the step
                        // observer and how SettingsFeature resolves the Health row —
                        // each permission resolved separately, never water as a
                        // proxy for steps.
                        _ = try await healthKitService.requestAuthorization()
                        return await healthKitService.hasReadableSteps()
                    }))
                }

            case .healthAuthResponse(.success(let granted)):
                state.isRequestingPermission = false
                state.healthKitConnected = granted
                state.step = .notifications
                return .none

            case .healthAuthResponse(.failure):
                state.isRequestingPermission = false
                return .send(.errorAlert(.show(
                    title: OnboardingFeature.errorTitle,
                    message: OnboardingFeature.healthKitErrorMessage
                )))

            case .allowNotificationsTapped:
                guard !state.isRequestingPermission else { return .none }
                state.isRequestingPermission = true
                return .run { [notificationsService] send in
                    await send(.notificationsAuthResponse(Result {
                        try await notificationsService.requestAuthorization()
                    }))
                }

            case .notificationsAuthResponse(.success(let granted)):
                state.isRequestingPermission = false
                state.notificationsAllowed = granted
                return .send(.delegate(.completed(state.makeResult())))

            case .notificationsAuthResponse(.failure):
                state.isRequestingPermission = false
                return .send(.errorAlert(.show(
                    title: OnboardingFeature.errorTitle,
                    message: OnboardingFeature.notificationsErrorMessage
                )))

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.onboarding)]

            case .nextTapped:
                return [.track(.init(
                    id: .onboardingNextTapped,
                    properties: [.step: .string(state.step.analyticsName)]
                ))]

            case .connectHealthTapped:
                return [.track(.init(id: .onboardingHealthKitPrompted))]

            case let .healthAuthResponse(.success(granted)):
                return [.track(.init(
                    id: .onboardingHealthKitResolved,
                    properties: [.granted: .bool(granted)]
                ))]

            case .healthAuthResponse(.failure):
                return [.track(.init(id: .onboardingHealthKitFailed))]

            case .allowNotificationsTapped:
                return [.track(.init(id: .onboardingNotificationsPrompted))]

            case let .notificationsAuthResponse(.success(granted)):
                return [.track(.init(
                    id: .onboardingNotificationsResolved,
                    properties: [.granted: .bool(granted)]
                ))]

            case .notificationsAuthResponse(.failure):
                return [.track(.init(id: .onboardingNotificationsFailed))]

            case .skipTapped:
                switch state.step {
                case .healthKit:     return [.track(.init(id: .onboardingHealthKitSkipped))]
                case .notifications: return [.track(.init(id: .onboardingNotificationsSkipped))]
                default:             return []
                }

            case let .delegate(.completed(result)):
                return [.track(.init(
                    id: .onboardingCompleted,
                    properties: [
                        .healthKitGranted:     .bool(result.healthKitGranted),
                        .notificationsGranted: .bool(result.notificationsGranted),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

extension OnboardingFeature.Step {

    /// Stable, snake_case identifier used as the `step` parameter on
    /// `onboarding_*` analytics events. Keep these strings stable across
    /// releases so funnel queries remain comparable over time.
    var analyticsName: String {
        switch self {
        case .concept:       "concept"
        case .surface:       "surface"
        case .depth:         "depth"
        case .healthKit:     "health_kit"
        case .notifications: "notifications"
        }
    }
}

extension OnboardingFeature {

    static let errorTitle = String(
        localized: "Onboarding.Error.Title",
        bundle: .module
    )
    static let healthKitErrorMessage = String(
        localized: "Onboarding.Error.HealthKit",
        bundle: .module
    )
    static let notificationsErrorMessage = String(
        localized: "Onboarding.Error.Notifications",
        bundle: .module
    )
}

extension OnboardingFeature.State {

    init(startingOn step: OnboardingFeature.Step) {
        self.init()
        self.step = step
    }

    mutating func advanceStep() {
        let allCases = OnboardingFeature.Step.allCases
        guard let currentIndex = allCases.firstIndex(of: step) else { return }
        let nextIndex = allCases.index(after: currentIndex)
        if nextIndex < allCases.endIndex {
            step = allCases[nextIndex]
        }
    }

    func makeResult() -> OnboardingFeature.OnboardingResult {
        OnboardingFeature.OnboardingResult(
            healthKitGranted: healthKitConnected,
            notificationsGranted: notificationsAllowed
        )
    }
}

// MARK: - View

public struct OnboardingView: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Moves VoiceOver focus to the current page's title when the step changes, so
    /// advancing the pager announces the new screen instead of leaving focus behind.
    @AccessibilityFocusState private var focusedStep: OnboardingFeature.Step?

    public init(store: StoreOf<OnboardingFeature>) {
        self.store = store
    }

    public var body: some View {
        // Replayed from Settings → wrap in a NavigationStack so the standard toolbar close (X)
        // renders. First-launch onboarding gates app entry, so it stays a plain full-screen pager
        // with no escape hatch.
        if store.showsCloseButton {
            NavigationStack {
                pager
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                store.send(.closeTapped)
                            }
                            .accessibilityIdentifier(AccessibilityID.Onboarding.close)
                        }
                    }
            }
            // Replay sheet on iPad: full-page card. The first-launch root is a
            // full-screen pager (the `else` branch), where this has no effect.
            .presentationSizing(.page)
        } else {
            pager
        }
    }

    private var pager: some View {
        TabView(selection: $store.step) {
            OnboardingPitchScreen(
                symbol: "drop.halffull",
                titleKey: "Onboarding.Concept.Title",
                subtitleKey: "Onboarding.Concept.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.conceptNext,
                step: .concept,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.concept)

            OnboardingPitchScreen(
                symbol: "iphone.gen3",
                titleKey: "Onboarding.Surface.Title",
                subtitleKey: "Onboarding.Surface.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.surfaceNext,
                step: .surface,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.surface)

            OnboardingPitchScreen(
                symbol: "books.vertical.fill",
                titleKey: "Onboarding.Depth.Title",
                subtitleKey: "Onboarding.Depth.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.depthNext,
                step: .depth,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.depth)

            OnboardingHealthKitScreen(store: store, focusedStep: $focusedStep)
                .tag(OnboardingFeature.Step.healthKit)

            OnboardingNotificationsScreen(store: store, focusedStep: $focusedStep)
                .tag(OnboardingFeature.Step.notifications)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Onboarding.root)
        .onChange(of: store.step) { _, newStep in
            // Move VoiceOver focus to the newly shown screen's title on page change.
            focusedStep = newStep
        }
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .onLoad { store.send(.onLoad) }
    }
}

// MARK: - Step subviews

private struct OnboardingPitchScreen: View {

    let symbol: String
    let titleKey: LocalizedStringKey
    let subtitleKey: LocalizedStringKey
    let primaryKey: LocalizedStringKey
    let primaryID: String
    let step: OnboardingFeature.Step
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let primaryAction: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: symbol)
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text(titleKey, bundle: .module)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: step)

                Text(subtitleKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            Button(action: primaryAction) {
                Text(primaryKey, bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier(primaryID)
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}

private struct OnboardingHealthKitScreen: View {

    @Bindable var store: StoreOf<OnboardingFeature>
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "heart.fill")
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.pink)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Onboarding.HealthKit.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .healthKit)

                Text("Onboarding.HealthKit.Subtitle", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    store.send(.connectHealthTapped)
                } label: {
                    if store.isRequestingPermission {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Onboarding.HealthKit.Connect", bundle: .module)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(store.isRequestingPermission)
                .accessibilityLabel(Text("Onboarding.HealthKit.Connect", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitConnect)

                Button {
                    store.send(.skipTapped)
                } label: {
                    Text("Onboarding.Common.NotNow", bundle: .module)
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitSkip)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}

private struct OnboardingNotificationsScreen: View {

    @Bindable var store: StoreOf<OnboardingFeature>
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "bell.badge.fill")
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.orange)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Onboarding.Notifications.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .notifications)

                Text("Onboarding.Notifications.Subtitle", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    store.send(.allowNotificationsTapped)
                } label: {
                    if store.isRequestingPermission {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Onboarding.Notifications.Allow", bundle: .module)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(store.isRequestingPermission)
                .accessibilityLabel(Text("Onboarding.Notifications.Allow", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsAllow)

                Button {
                    store.send(.skipTapped)
                } label: {
                    Text("Onboarding.Common.NotNow", bundle: .module)
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsSkip)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}
