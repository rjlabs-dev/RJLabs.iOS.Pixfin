import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Theme-selection step.
///
/// Two consumers, both push this onto an enclosing `NavigationStack` so the
/// system back chevron handles dismissal at the root. The view supplies *no*
/// custom back button:
///  - **Settings → Appearance row** pushes via `.navigationDestination(item:)`
///    and consumes `.delegate(.themeSelected(theme))` by writing
///    `@Shared(.preferredTheme)` and clearing its presentation slot.
///  - **Tank's new-tank flow** pushes via `TankNavigationStackFeature`'s
///    `Path` and consumes the same delegate by appending the next step
///    (`SpeciesPickerFeature`) onto the path. Each step is its own pushed
///    destination so `NavigationStack` provides the back chevron between them.
@Reducer
public struct ThemePickerFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        var selectedTheme: SpeciesTheme?
        var entitlement: Entitlement

        public init(selectedTheme: SpeciesTheme? = nil) {
            self.selectedTheme = selectedTheme
            self.entitlement = .notSubscribed
        }

        var canContinue: Bool { selectedTheme != nil }

        /// Public surface for the parent (TankNavigationStack) to push a
        /// fresh entitlement down after a successful paywall purchase, so
        /// previously-locked themes immediately render unlocked without the
        /// user having to leave and re-enter the picker.
        public mutating func reduce(entitlement: Entitlement) {
            self.entitlement = entitlement
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case entitlementResolved(Entitlement)
        case themeTapped(SpeciesTheme)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case themeSelected(SpeciesTheme)
        case subscribePromptTapped(SpeciesTheme)
    }

    @Dependency(\.subscriptionService) var subscriptionService

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                return .run { [subscriptionService] send in
                    let entitlement = await subscriptionService.currentEntitlement()
                    await send(.entitlementResolved(entitlement))
                }

            case let .entitlementResolved(entitlement):
                state.entitlement = entitlement
                return .none

            case let .themeTapped(theme):
                if theme.isPremium && !state.entitlement.isPremium {
                    return .send(.delegate(.subscribePromptTapped(theme)))
                }
                state.selectedTheme = theme
                return .none

            case .continueTapped:
                guard let theme = state.selectedTheme else { return .none }
                return .send(.delegate(.themeSelected(theme)))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.themePicker),
                    .track(.init(
                        id: .themePickerViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case let .themeTapped(theme):
                if theme.isPremium && !state.entitlement.isPremium {
                    return [.track(.init(
                        id: .themePickerLocked,
                        properties: [.theme: .string(theme.analyticsName)]
                    ))]
                }
                return [.track(.init(
                    id: .themePickerSelected,
                    properties: [
                        .theme:     .string(theme.analyticsName),
                        .isPremium: .bool(state.entitlement.isPremium),
                    ]
                ))]

            case .continueTapped:
                guard let theme = state.selectedTheme else { return [] }
                return [.track(.init(
                    id: .themePickerContinued,
                    properties: [.theme: .string(theme.analyticsName)]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct ThemePickerView: View {

    @Bindable var store: StoreOf<ThemePickerFeature>

    public init(store: StoreOf<ThemePickerFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            ThemePickerScreenContent(store: store)
        }
        .background(.background)
        .navigationTitle(Text("ThemePicker.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.large)
        .onLoad { store.send(.onLoad) }
    }
}

struct ThemePickerScreenContent: View {

    @Bindable var store: StoreOf<ThemePickerFeature>

    var body: some View {
        VStack(spacing: 28) {
            header
            themeList
            continueButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        Text("ThemePicker.Subtitle", bundle: .module)
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var themeList: some View {
        VStack(spacing: 12) {
            ForEach(SpeciesTheme.allCases, id: \.self) { theme in
                ThemeCell(
                    theme: theme,
                    isSelected: store.selectedTheme == theme,
                    isLocked: theme.isPremium && !store.entitlement.isPremium,
                    onTap: { store.send(.themeTapped(theme)) }
                )
            }
        }
    }

    private var continueButton: some View {
        Button {
            store.send(.continueTapped)
        } label: {
            Text("ThemePicker.CTA.Continue", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!store.canContinue)
    }
}

// MARK: - Theme cell

private struct ThemeCell: View {

    let theme: SpeciesTheme
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                themeIcon
                    .frame(width: 56, height: 56)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.tertiary)
                    }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(nameKey, bundle: .module)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        trailingIndicator
                    }
                    Text(subtitleKey, bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isLocked {
                        Text("ThemePicker.Locked.Subtitle", bundle: .module)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.top, 2)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            }
        }
        .buttonStyle(.plain)
    }

    private var themeIcon: some View {
        Image(systemName: symbolName)
            .font(.system(size: 28, weight: .regular))
            .foregroundStyle(.tint)
            .symbolRenderingMode(.hierarchical)
            .opacity(isLocked ? 0.6 : 1.0)
    }

    @ViewBuilder
    private var trailingIndicator: some View {
        if isLocked {
            Image(systemName: "lock.fill")
                .font(.title3)
                .foregroundStyle(.tint)
        } else {
            Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
        }
    }

    private var strokeColor: Color {
        if isSelected { return .accentColor }
        if isLocked   { return .accentColor.opacity(0.5) }
        return .secondary.opacity(0.2)
    }

    private var strokeWidth: CGFloat {
        isSelected ? 2 : (isLocked ? 1 : 0.5)
    }

    private var symbolName: String {
        switch theme {
        case .freshwater:   return "fish.fill"
        case .tropicalReef: return "circle.hexagongrid.fill"
        case .deepSea:      return "circle.dotted"
        }
    }

    private var nameKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Name"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Name"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Name"
        }
    }

    private var subtitleKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Subtitle"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Subtitle"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Subtitle"
        }
    }
}

#Preview("ThemePicker") {
    NavigationStack {
        ThemePickerView(
            store: Store(initialState: ThemePickerFeature.State()) {
                ThemePickerFeature()
            }
        )
    }
}
