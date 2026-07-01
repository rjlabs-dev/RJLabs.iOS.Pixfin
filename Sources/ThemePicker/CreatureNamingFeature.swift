import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Creature-naming step in the new-tank flow.
///
/// Pushed onto the parent `NavigationStack` after `SpeciesPickerFeature`
/// emits `.delegate(.speciesSelected)`. The system back chevron handles
/// popping back to the species step. On Confirm this feature emits
/// `.delegate(.confirmed(theme:journey:species:name:))` — the parent
/// collapses the entire new-tank flow off the path and commits the new
/// tank.
///
/// The creature name defaults to the species display name (capitalized, e.g.
/// "Giant Squid") so the Confirm button is reachable in one tap. The user is
/// free to edit before tapping.
///
/// `journey` is threaded through state (not currently rendered on the
/// screen) so a future scene-preview header can read it without re-wiring.
@Reducer
public struct CreatureNamingFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme
        public let journey: Journey
        public let species: Species
        var creatureName: String

        public init(theme: SpeciesTheme, journey: Journey, species: Species) {
            self.theme = theme
            self.journey = journey
            self.species = species
            // The canonical display name is already title-cased ("Goldfish",
            // "Giant Squid"), so use it verbatim — the prefilled name starts
            // with a capital letter.
            self.creatureName = species.displayName
        }

        var canConfirm: Bool {
            !creatureName.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case confirmTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case confirmed(theme: SpeciesTheme, journey: Journey, species: Species, name: String)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                return .none

            case .confirmTapped:
                guard state.canConfirm else { return .none }
                let trimmed = state.creatureName.trimmingCharacters(in: .whitespaces)
                return .send(.delegate(.confirmed(
                    theme: state.theme,
                    journey: state.journey,
                    species: state.species,
                    name: trimmed
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.themePickerNaming),
                    .track(.init(
                        id: .themePickerNamingViewed,
                        properties: [.speciesId: .string(state.species.id)]
                    )),
                ]

            case .confirmTapped:
                guard state.canConfirm else { return [] }
                return [.track(.init(
                    id: .themePickerConfirmed,
                    properties: [
                        .theme:     .string(state.theme.analyticsName),
                        .speciesId: .string(state.species.id),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct CreatureNamingView: View {

    @Bindable var store: StoreOf<CreatureNamingFeature>

    public init(store: StoreOf<CreatureNamingFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            CreatureNamingScreenContent(store: store)
        }
        .background(.background)
        .navigationTitle(Text("ThemePicker.Step.Naming.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.large)
        .onLoad { store.send(.onLoad) }
    }
}

struct CreatureNamingScreenContent: View {

    @Bindable var store: StoreOf<CreatureNamingFeature>

    /// Auto-focuses the name field so the keyboard is up the moment the step opens.
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(spacing: 28) {
            header
            nameField
            confirmButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .onAppear {
            #if DEBUG
            // Screenshot capture ("meet your fish" frame): skip the auto-focus so no keyboard
            // covers the Confirm CTA — the captured shot shows the full hero + name + CTA.
            if UITestLaunchArgument.screenshotMeet.isEnabled { return }
            #endif
            // Focus a beat after the push so the keyboard reliably animates in — setting
            // @FocusState mid-transition is dropped by SwiftUI on a freshly pushed screen.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                isNameFocused = true
            }
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            creatureImage
            Text(store.species.scientificName)
                .font(.subheadline.italic())
                .foregroundStyle(.secondary)
            Text("ThemePicker.Step.Naming.Subtitle", bundle: .module)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var creatureImage: some View {
        Group {
            if let art = store.species.image(.hero) {
                art
                    .resizable()
                    .scaledToFit()
                    .padding(12)
            } else {
                Image(systemName: store.species.symbolPlaceholder)
                    .font(.system(size: 64, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 120, height: 120)
        .background {
            Circle().fill(.tertiary)
        }
        .accessibilityHidden(true)
    }

    private var nameField: some View {
        TextField(
            String(localized: "ThemePicker.Naming.Placeholder", bundle: .module),
            text: $store.creatureName
        )
        .textFieldStyle(.roundedBorder)
        .font(.title3)
        .multilineTextAlignment(.center)
        .submitLabel(.done)
        .focused($isNameFocused)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameField)
    }

    private var confirmButton: some View {
        Button {
            store.send(.confirmTapped)
        } label: {
            Text("ThemePicker.CTA.Confirm", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!store.canConfirm)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameConfirm)
    }
}
