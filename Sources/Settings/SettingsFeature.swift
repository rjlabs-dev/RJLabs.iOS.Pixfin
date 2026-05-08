import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Onboarding
import Paywall
import SharedUI
import SwiftUI
import ThemePicker
#if canImport(UIKit)
import UIKit
#endif

@Reducer
public struct SettingsFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.preferredTheme) var preferredTheme: SpeciesTheme?
        var entitlement: Entitlement
        var healthKitAuthorized: Bool
        var notificationsAuthorized: Bool
        var isRestoring: Bool
        var restoreMessage: String?
        @Presents var paywall: PaywallFeature.State?
        @Presents var themePicker: ThemePickerFeature.State?
        @Presents var onboarding: OnboardingFeature.State?
        var widgetGuidePresented: Bool

        public init() {
            self.entitlement = .notSubscribed
            self.healthKitAuthorized = false
            self.notificationsAuthorized = false
            self.isRestoring = false
            self.restoreMessage = nil
            self.paywall = nil
            self.themePicker = nil
            self.onboarding = nil
            self.widgetGuidePresented = false
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case statusResolved(entitlement: Entitlement, healthKit: Bool, notifications: Bool)

        case subscriptionRowTapped
        case restoreTapped
        case restoreComplete(Result<Entitlement, Error>)

        case healthKitRowTapped
        case notificationsRowTapped

        case themePickerRowTapped
        case widgetGuideRowTapped
        case replayOnboardingRowTapped

        case privacyTapped
        case termsTapped

        case paywall(PresentationAction<PaywallFeature.Action>)
        case themePicker(PresentationAction<ThemePickerFeature.Action>)
        case onboarding(PresentationAction<OnboardingFeature.Action>)
    }

    @Dependency(\.subscriptionService)  var subscriptionService
    @Dependency(\.healthKitService)     var healthKitService
    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.openURL)              var openURL

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .run { [subscriptionService, healthKitService, notificationsService] send in
                    async let entitlement = subscriptionService.currentEntitlement()
                    async let healthKit = healthKitService.isAuthorized()
                    async let notifications = notificationsService.isAuthorized()
                    await send(.statusResolved(
                        entitlement: entitlement,
                        healthKit: healthKit,
                        notifications: notifications
                    ))
                }

            case let .statusResolved(entitlement, healthKit, notifications):
                state.entitlement = entitlement
                state.healthKitAuthorized = healthKit
                state.notificationsAuthorized = notifications
                return .none

            case .subscriptionRowTapped:
                state.paywall = PaywallFeature.State()
                return .none

            case .restoreTapped:
                guard !state.isRestoring else { return .none }
                state.isRestoring = true
                state.restoreMessage = nil
                return .run { [subscriptionService] send in
                    await send(.restoreComplete(Result {
                        try await subscriptionService.restorePurchases()
                    }))
                }

            case let .restoreComplete(.success(entitlement)):
                state.isRestoring = false
                state.entitlement = entitlement
                if !entitlement.isPremium {
                    state.restoreMessage = Self.restoreEmptyMessage
                }
                return .none

            case .restoreComplete(.failure):
                state.isRestoring = false
                state.restoreMessage = Self.restoreFailedMessage
                return .none

            case .healthKitRowTapped:
                return .run { [openURL] _ in
                    guard let url = URL(string: "x-apple-health://") else { return }
                    _ = await openURL(url)
                }

            case .notificationsRowTapped:
                return .run { [openURL] _ in
                    guard let url = URL(string: Self.systemSettingsURLString) else { return }
                    _ = await openURL(url)
                }

            case .themePickerRowTapped:
                state.themePicker = ThemePickerFeature.State(selectedTheme: state.preferredTheme)
                return .none

            case .widgetGuideRowTapped:
                state.widgetGuidePresented = true
                return .none

            case .replayOnboardingRowTapped:
                state.onboarding = OnboardingFeature.State()
                return .none

            case .privacyTapped:
                return .run { [openURL] _ in
                    guard let url = URL(string: "https://example.com/privacy") else { return }
                    _ = await openURL(url)
                }

            case .termsTapped:
                return .run { [openURL] _ in
                    guard let url = URL(string: "https://example.com/terms") else { return }
                    _ = await openURL(url)
                }

            case let .paywall(.presented(.delegate(.subscribed(entitlement)))):
                state.entitlement = entitlement
                state.paywall = nil
                return .none

            case .paywall(.presented(.delegate(.dismissed))):
                state.paywall = nil
                return .none

            case .paywall:
                return .none

            case let .themePicker(.presented(.delegate(.themeSelected(theme)))):
                state.$preferredTheme.withLock { $0 = theme }
                state.themePicker = nil
                return .none

            case .themePicker(.presented(.delegate(.subscribePromptTapped))):
                state.themePicker = nil
                state.paywall = PaywallFeature.State()
                return .none

            case .themePicker(.presented(.delegate(.dismissed))):
                state.themePicker = nil
                return .none

            case .themePicker:
                return .none

            case .onboarding(.presented(.delegate(.completed))):
                state.onboarding = nil
                return .none

            case .onboarding:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        .ifLet(\.$themePicker, action: \.themePicker) { ThemePickerFeature() }
        .ifLet(\.$onboarding, action: \.onboarding) { OnboardingFeature() }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.settings),
                    .track(.init(
                        id: .settingsViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case .subscriptionRowTapped:
                return [.track(.init(id: .settingsSubscriptionTapped))]

            case .restoreTapped:
                guard !state.isRestoring else { return [] }
                return [.track(.init(id: .settingsRestoreTapped))]

            case let .restoreComplete(.success(entitlement)):
                return [.track(.init(
                    id: entitlement.isPremium ? .settingsRestoreSucceeded : .settingsRestoreEmpty
                ))]

            case .restoreComplete(.failure):
                return [.track(.init(id: .settingsRestoreFailed))]

            case .healthKitRowTapped:
                return [.track(.init(
                    id: .settingsHealthKitTapped,
                    properties: [.granted: .bool(state.healthKitAuthorized)]
                ))]

            case .notificationsRowTapped:
                return [.track(.init(
                    id: .settingsNotificationsTapped,
                    properties: [.granted: .bool(state.notificationsAuthorized)]
                ))]

            case .themePickerRowTapped:
                return [.track(.init(id: .settingsThemePickerTapped))]

            case .widgetGuideRowTapped:
                return [.track(.init(id: .settingsWidgetGuideTapped))]

            case .replayOnboardingRowTapped:
                return [.track(.init(id: .settingsReplayOnboardingTapped))]

            case .privacyTapped:
                return [.track(.init(id: .settingsPrivacyTapped))]

            case .termsTapped:
                return [.track(.init(id: .settingsTermsTapped))]

            default:
                return []
            }
        }
    }
}

extension SettingsFeature {

    static let restoreEmptyMessage = String(
        localized: "Settings.Subscription.Restore.Empty",
        bundle: .module
    )
    static let restoreFailedMessage = String(
        localized: "Settings.Subscription.Restore.Failed",
        bundle: .module
    )

    static var systemSettingsURLString: String {
        #if canImport(UIKit)
        return UIApplication.openSettingsURLString
        #else
        return "app-settings:"
        #endif
    }
}

// MARK: - View

public struct SettingsView: View {

    @Bindable var store: StoreOf<SettingsFeature>

    public init(store: StoreOf<SettingsFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                SettingsScreenContent(store: store)
            }
            .background(.background)
            .navigationTitle(Text("Settings.Title", bundle: .module))
        }
        .onLoad { store.send(.onLoad) }
        .sheet(item: $store.scope(state: \.paywall, action: \.paywall)) { childStore in
            PaywallView(store: childStore)
        }
        .sheet(item: $store.scope(state: \.themePicker, action: \.themePicker)) { childStore in
            ThemePickerView(store: childStore)
        }
        .sheet(item: $store.scope(state: \.onboarding, action: \.onboarding)) { childStore in
            OnboardingView(store: childStore)
        }
        .sheet(isPresented: $store.widgetGuidePresented) {
            WidgetGuideSheet()
        }
    }
}

struct SettingsScreenContent: View {

    let store: StoreOf<SettingsFeature>

    var body: some View {
        VStack(spacing: 24) {
            subscriptionSection
            permissionsSection
            customizationSection
            helpSection
            aboutSection
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    // MARK: Subscription

    private var subscriptionSection: some View {
        SettingsSection(headerKey: "Settings.Section.Subscription") {
            SettingsRow(
                icon: "crown.fill",
                titleKey: "Settings.Subscription.Row.Title",
                onTap: { store.send(.subscriptionRowTapped) }
            ) {
                Text(subscriptionStatusKey, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            SettingsRow(
                icon: "arrow.clockwise",
                titleKey: "Settings.Subscription.Restore.Title",
                onTap: { store.send(.restoreTapped) }
            ) {
                if store.isRestoring {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let restoreMessage = store.restoreMessage {
                Text(restoreMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var subscriptionStatusKey: LocalizedStringKey {
        switch store.entitlement.status {
        case .notSubscribed:    return "Settings.Subscription.Status.Free"
        case .trialActive:      return "Settings.Subscription.Status.Trial"
        case .subscribed:       return "Settings.Subscription.Status.Subscribed"
        case .lifetime:         return "Settings.Subscription.Status.Lifetime"
        }
    }

    // MARK: Permissions

    private var permissionsSection: some View {
        SettingsSection(headerKey: "Settings.Section.Permissions") {
            SettingsRow(
                icon: "heart.fill",
                titleKey: "Settings.Permissions.HealthKit.Title",
                onTap: { store.send(.healthKitRowTapped) }
            ) {
                Text(
                    store.healthKitAuthorized
                        ? "Settings.Permissions.HealthKit.Connected"
                        : "Settings.Permissions.HealthKit.NotConnected",
                    bundle: .module
                )
                .font(.subheadline)
                .foregroundStyle(store.healthKitAuthorized ? .green : .secondary)
            }

            SettingsRow(
                icon: "bell.fill",
                titleKey: "Settings.Permissions.Notifications.Title",
                onTap: { store.send(.notificationsRowTapped) }
            ) {
                Text(
                    store.notificationsAuthorized
                        ? "Settings.Permissions.Notifications.Enabled"
                        : "Settings.Permissions.Notifications.Disabled",
                    bundle: .module
                )
                .font(.subheadline)
                .foregroundStyle(store.notificationsAuthorized ? .green : .secondary)
            }
        }
    }

    // MARK: Customization

    private var customizationSection: some View {
        SettingsSection(headerKey: "Settings.Section.Customization") {
            SettingsRow(
                icon: "paintpalette.fill",
                titleKey: "Settings.Customization.Theme.Title",
                onTap: { store.send(.themePickerRowTapped) }
            ) {
                Text(themeValueKey, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var themeValueKey: LocalizedStringKey {
        guard let theme = store.preferredTheme else {
            return "Settings.Customization.Theme.NotSet"
        }
        switch theme {
        case .freshwater:   return "Settings.Customization.Theme.Freshwater"
        case .tropicalReef: return "Settings.Customization.Theme.TropicalReef"
        case .deepSea:      return "Settings.Customization.Theme.DeepSea"
        }
    }

    // MARK: Help

    private var helpSection: some View {
        SettingsSection(headerKey: "Settings.Section.Help") {
            SettingsRow(
                icon: "square.grid.2x2.fill",
                titleKey: "Settings.Help.WidgetGuide.Row",
                onTap: { store.send(.widgetGuideRowTapped) }
            )
            SettingsRow(
                icon: "play.circle.fill",
                titleKey: "Settings.Help.Onboarding.Row",
                onTap: { store.send(.replayOnboardingRowTapped) }
            )
        }
    }

    // MARK: About

    private var aboutSection: some View {
        SettingsSection(headerKey: "Settings.Section.About") {
            SettingsRow(
                icon: "hand.raised.fill",
                titleKey: "Settings.About.Privacy",
                onTap: { store.send(.privacyTapped) }
            )
            SettingsRow(
                icon: "doc.text.fill",
                titleKey: "Settings.About.Terms",
                onTap: { store.send(.termsTapped) }
            )
            HStack(spacing: 16) {
                Image(systemName: "info.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                Text("Settings.About.Version", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                Text(verbatim: appVersion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return short ?? "—"
    }
}

// MARK: - Section + Row primitives

struct SettingsSection<Content: View>: View {

    let headerKey: LocalizedStringKey
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(headerKey, bundle: .module)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 16)

            VStack(spacing: 0) {
                content()
            }
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
    }
}

struct SettingsRow<Trailing: View>: View {

    let icon: String
    let titleKey: LocalizedStringKey
    let onTap: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    init(
        icon: String,
        titleKey: LocalizedStringKey,
        onTap: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.titleKey = titleKey
        self.onTap = onTap
        self.trailing = trailing
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                Text(titleKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                trailing()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(
        icon: String,
        titleKey: LocalizedStringKey,
        onTap: @escaping () -> Void
    ) {
        self.init(icon: icon, titleKey: titleKey, onTap: onTap) { EmptyView() }
    }
}

// MARK: - Widget guide sheet

struct WidgetGuideSheet: View {

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    WidgetGuideStep(
                        number: 1,
                        icon: "hand.tap",
                        textKey: "Settings.WidgetGuide.Step1"
                    )
                    WidgetGuideStep(
                        number: 2,
                        icon: "pencil",
                        textKey: "Settings.WidgetGuide.Step2"
                    )
                    WidgetGuideStep(
                        number: 3,
                        icon: "plus.app",
                        textKey: "Settings.WidgetGuide.Step3"
                    )
                }
                .padding(20)
            }
            .background(.background)
            .navigationTitle(Text("Settings.WidgetGuide.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel(Text("Settings.WidgetGuide.Close", bundle: .module))
                }
            }
        }
    }
}

private struct WidgetGuideStep: View {

    let number: Int
    let icon: String
    let textKey: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.15))
                    .frame(width: 40, height: 40)
                Text(verbatim: "\(number)")
                    .font(.headline)
                    .foregroundStyle(.tint)
            }

            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                Text(textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview("Settings") {
    SettingsView(
        store: Store(initialState: SettingsFeature.State()) {
            SettingsFeature()
        }
    )
}
