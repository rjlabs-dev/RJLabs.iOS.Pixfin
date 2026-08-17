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
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates). Reading the shared slice
        /// means a paywall purchase unlocks this picker in place, with no
        /// parent plumbing and no per-screen StoreKit read.
        @Shared(.iapEntitlements) var entitlement: Entitlement

        public init(selectedTheme: SpeciesTheme? = nil) {
            self.selectedTheme = selectedTheme
        }

        var canContinue: Bool { selectedTheme != nil }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(selectedTheme)
            hasher.combine(entitlement)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case themeTapped(SpeciesTheme)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case themeSelected(SpeciesTheme)
        case subscribePromptTapped(SpeciesTheme)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                // Analytics hook only — entitlement gating reads the
                // app-wide @Shared slice, no per-screen StoreKit read.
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

    /// Observed here and threaded into the water background so its ambient
    /// particle layer honors Reduce Motion. Render-side only — the backdrop is
    /// decorative, so there's no reducer surface for it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<ThemePickerFeature>) {
        self.store = store
    }

    public var body: some View {
        // The theme's chosen scene (Freshwater → freshwater-drift, Tropical Reef
        // → tropical-reef-swim, Deep Sea → deep-sea-descent), resolved once and
        // used for both the backdrop and the over-water text-color decision, so
        // tapping a theme swaps the water AND re-tints the chrome live.
        let journey = NewTankFlowScene.journey(forTheme: store.selectedTheme)
        return ScrollView {
            ThemePickerScreenContent(store: store)
        }
        .background {
            NewTankFlowBackground(journey: journey, reduceMotion: reduceMotion)
        }
        // No nav large title: `toolbarColorScheme` doesn't recolor the large
        // title over the water (it stays black), so the screen title lives in
        // the content below as a `sceneOverlayForegroundStyle` Text. The bar
        // keeps just the back chevron, whose color the nav-style modifier does
        // control.
        .navigationBarTitleDisplayMode(.inline)
        .sceneOverlayNavigationBarStyle()
        // Outside the nav-style modifier so the chevron reads the same backdrop
        // as the content.
        .sceneOverlayBackdrop(journeyID: journey.id)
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
        // Screen title moved out of the nav bar so it runs through
        // `sceneOverlayForegroundStyle` (white over dark scenes, dark over the
        // bright ones) — the large nav title couldn't be recolored over the water.
        VStack(spacing: 12) {
            Text("ThemePicker.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text("ThemePicker.Subtitle", bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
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
        // Translucent clear-glass CTA over the water (the style owns the
        // font / width / padding / white label), matching the tank bars and the
        // completed-tank / onboarding CTAs.
        Button {
            store.send(.continueTapped)
        } label: {
            Text("ThemePicker.CTA.Continue", bundle: .module)
        }
        .glassButtonStyle()
        .disabled(!store.canContinue)
        .accessibilityIdentifier(AccessibilityID.CreateTank.themeContinue)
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
                    Text(nameKey, bundle: .module)
                        .font(.headline)
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitleKey, bundle: .module)
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isLocked {
                        Text("ThemePicker.Locked.Subtitle", bundle: .module)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.top, 2)
                    }
                }

                // Radio / lock lives in the outer HStack (not the title row) so
                // it's vertically centered against the whole card rather than
                // pinned to the title. The subtitle's `maxWidth: .infinity` keeps
                // the text column filling the width, pushing this to the trailing
                // edge; the HStack's default `.center` alignment centers it.
                trailingIndicator
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Translucent clear Liquid Glass (iOS 26) over the water — matches
            // the tank's bars/pills so the scene reads through the card; the
            // selection stroke overlay below still marks the chosen theme.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true, clear: true)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            }
            // Full-card hit region — the glass fill (unlike the old opaque
            // material background) isn't hit-testable across the empty part of
            // the full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.CreateTank.theme(theme))
    }

    private var themeIcon: some View {
        Image(systemName: symbolName)
            .font(.system(size: 28, weight: .regular))
            .foregroundStyle(.tint)
            .symbolRenderingMode(.hierarchical)
            .opacity(isLocked ? 0.6 : 1.0)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var trailingIndicator: some View {
        if isLocked {
            Image(systemName: "lock.fill")
                .font(.title3)
                .foregroundStyle(.tint)
        } else if isSelected {
            Image(systemName: "circle.inset.filled")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
        } else {
            // Unselected radio adapts to the scene like the over-water text —
            // white over the dark scenes, dark over the bright ones.
            Image(systemName: "circle")
                .font(.title2)
                .sceneOverlayForegroundStyle(secondary: true)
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
        // Not another aquatic glyph: Satoyama is the non-ocean theme, and a
        // leaf is the only symbol in the set that says so at a glance.
        case .satoyama:     return "leaf.fill"
        // A tree, not another leaf: Amazon is the second non-ocean theme, so it
        // needs to say "not the sea" the way Satoyama's leaf does *and* stay
        // distinct from it. A flooded forest is the one thing a tree standing in
        // water says on its own.
        case .amazon:       return "tree.fill"
        }
    }

    private var nameKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Name"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Name"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Name"
        case .satoyama:     return "ThemePicker.Theme.Satoyama.Name"
        case .amazon:       return "ThemePicker.Theme.Amazon.Name"
        }
    }

    private var subtitleKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Subtitle"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Subtitle"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Subtitle"
        case .satoyama:     return "ThemePicker.Theme.Satoyama.Subtitle"
        case .amazon:       return "ThemePicker.Theme.Amazon.Subtitle"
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
