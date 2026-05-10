import ComposableArchitecture
import SwiftUI
import ThemePicker

/// Owns the Home tab's navigation stack. The path hosts the new-tank flow as
/// three separate pushed destinations — `ThemePickerFeature`,
/// `SpeciesPickerFeature`, `CreatureNamingFeature` — so the system back
/// chevron handles step-to-step navigation between them naturally. Other
/// Tank surfaces (water log management, decor catalog, creature detail,
/// paywall) stay as sheet presentations on the root `TankFeature`.
@Reducer
public struct TankNavigationStackFeature {

    @Reducer
    public enum Path {
        case themePicker(ThemePickerFeature)
        case speciesPicker(SpeciesPickerFeature)
        case creatureNaming(CreatureNamingFeature)
    }

    @ObservableState
    public struct State: Equatable {
        public var path = StackState<Path.State>()
        public var tank = TankFeature.State()

        public init() {}
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case tank(TankFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(state: \.tank, action: \.tank, child: TankFeature.init)
        Reduce { state, action in
            switch action {

            // Tank requested the new-tank flow be opened — push the theme step.
            case .tank(.delegate(.openNewTankFlow)):
                state.path.append(.themePicker(ThemePickerFeature.State()))
                return .none

            // Theme step Continue → push the species step. System back chevron
            // on the species step pops back to theme; user can change their pick.
            case let .path(.element(_, action: .themePicker(.delegate(.themeSelected(theme))))):
                state.path.append(.speciesPicker(SpeciesPickerFeature.State(theme: theme)))
                return .none

            // Locked-theme tap → present the paywall on Tank without popping
            // the theme picker. Paywall is a sheet on Tank, so it overlays
            // the pushed theme picker; dismissing it returns the user to the
            // picker with their stack position intact.
            case .path(.element(_, action: .themePicker(.delegate(.subscribePromptTapped)))):
                state.tank.presentPaywall()
                return .none

            // Successful paywall purchase → propagate the fresh entitlement
            // down to any pushed theme picker on the stack so its locked-theme
            // states refresh in place. Tank's own reducer also handles this
            // delegate (sets `state.tank.entitlement`, dismisses the sheet);
            // this case fans the same value into the path's cached copies.
            case let .tank(.paywall(.presented(.delegate(.subscribed(entitlement))))):
                for id in state.path.ids {
                    state.path[id: id, case: \.themePicker]?.reduce(entitlement: entitlement)
                }
                return .none

            // Species step Continue → push the naming step.
            case let .path(.element(_, action: .speciesPicker(.delegate(.speciesSelected(theme, species))))):
                state.path.append(.creatureNaming(CreatureNamingFeature.State(
                    theme: theme,
                    species: species
                )))
                return .none

            // Naming step Confirm → collapse the entire flow off the path and
            // hand the values to Tank for commit.
            case let .path(.element(_, action: .creatureNaming(.delegate(.confirmed(theme, species, name))))):
                state.path = StackState()
                return state.tank
                    .confirmNewTank(theme: theme, species: species, name: name)
                    .map(Action.tank)

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}

extension TankNavigationStackFeature.Path.State: Hashable {}

public struct TankNavigationStack: View {

    @Bindable var store: StoreOf<TankNavigationStackFeature>

    public init(store: StoreOf<TankNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            TankView(store: store.scope(state: \.tank, action: \.tank))
        } destination: { childStore in
            switch childStore.case {
            case let .themePicker(themePickerStore):
                ThemePickerView(store: themePickerStore)
            case let .speciesPicker(speciesPickerStore):
                SpeciesPickerView(store: speciesPickerStore)
            case let .creatureNaming(creatureNamingStore):
                CreatureNamingView(store: creatureNamingStore)
            }
        }
    }
}
