import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Species-selection step in the new-tank flow.
///
/// Pushed onto the parent `NavigationStack` after `JourneyPickerFeature`
/// emits `.delegate(.journeySelected)`. The system back chevron handles
/// popping back to the journey step. On Continue this feature emits
/// `.delegate(.speciesSelected(theme:journey:species:))` carrying the theme
/// and journey through so the parent can construct the next step
/// (`CreatureNamingFeature`) without walking the path back to find them.
@Reducer
public struct SpeciesPickerFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme
        public let journey: Journey
        var availableSpecies: [Species]
        var selectedSpecies: Species?

        public init(theme: SpeciesTheme, journey: Journey) {
            self.theme = theme
            self.journey = journey
            self.availableSpecies = []
            self.selectedSpecies = nil
        }

        var canContinue: Bool { selectedSpecies != nil }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case speciesLoaded([Species])
        case speciesTapped(Species)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case speciesSelected(theme: SpeciesTheme, journey: Journey, species: Species)
    }

    @Dependency(\.speciesRepository) var speciesRepository

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                let species = speciesRepository.species(in: state.theme)
                return .send(.speciesLoaded(species))

            case let .speciesLoaded(species):
                state.availableSpecies = species
                // Preselect the first available creature so Continue is
                // reachable in one tap, matching the journey step (which the
                // parent seeds with the theme's default). Guarded so a
                // selection made before the list resolves isn't clobbered.
                if state.selectedSpecies == nil {
                    state.selectedSpecies = species.first
                }
                return .none

            case let .speciesTapped(species):
                state.selectedSpecies = species
                return .none

            case .continueTapped:
                guard let species = state.selectedSpecies else { return .none }
                return .send(.delegate(.speciesSelected(
                    theme: state.theme,
                    journey: state.journey,
                    species: species
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.themePickerSpecies),
                    .track(.init(
                        id: .themePickerSpeciesViewed,
                        properties: [.theme: .string(state.theme.analyticsName)]
                    )),
                ]

            case let .speciesTapped(species):
                return [.track(.init(
                    id: .themePickerSpeciesSelected,
                    properties: [.speciesId: .string(species.id)]
                ))]

            case .continueTapped:
                guard let species = state.selectedSpecies else { return [] }
                return [.track(.init(
                    id: .themePickerSpeciesContinued,
                    properties: [.speciesId: .string(species.id)]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct SpeciesPickerView: View {

    @Bindable var store: StoreOf<SpeciesPickerFeature>

    public init(store: StoreOf<SpeciesPickerFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            SpeciesPickerScreenContent(store: store)
        }
        .background(.background)
        .navigationTitle(Text("ThemePicker.Step.Species.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.large)
        .onLoad { store.send(.onLoad) }
    }
}

struct SpeciesPickerScreenContent: View {

    @Bindable var store: StoreOf<SpeciesPickerFeature>

    var body: some View {
        VStack(spacing: 28) {
            header
            speciesList
            continueButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        Text("ThemePicker.Step.Species.Subtitle", bundle: .module)
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var speciesList: some View {
        VStack(spacing: 12) {
            ForEach(store.availableSpecies, id: \.id) { species in
                SpeciesCell(
                    species: species,
                    isSelected: store.selectedSpecies?.id == species.id,
                    onTap: { store.send(.speciesTapped(species)) }
                )
            }
        }
    }

    private var continueButton: some View {
        Button {
            store.send(.continueTapped)
        } label: {
            Text("ThemePicker.CTA.SpeciesContinue", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .glassProminentButtonStyle()
        .controlSize(.large)
        .disabled(!store.canContinue)
        .accessibilityIdentifier(AccessibilityID.CreateTank.speciesContinue)
    }
}

// MARK: - Species cell

private struct SpeciesCell: View {

    let species: Species
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                creatureThumbnail
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: species.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(species.scientificName)
                        .font(.subheadline.italic())
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Radio lives in the outer HStack (not the title row) so it's
                // vertically centered against the whole card. The scientific-name
                // line's `maxWidth: .infinity` keeps the text column filling the
                // width, pushing this to the trailing edge; the HStack's default
                // `.center` alignment centers it.
                Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Liquid Glass card (iOS 26) — the selection stroke overlay below
            // still marks the chosen species.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected ? 2 : 0.5
                    )
            }
            // Full-card hit region — the glass fill (unlike the old opaque
            // material background) isn't hit-testable across the empty part of
            // the full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.CreateTank.species(species.id))
    }

    @ViewBuilder
    private var creatureThumbnail: some View {
        Group {
            if let art = species.image(.hero) {
                art
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 56, height: 56)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.tertiary)
        }
    }
}
