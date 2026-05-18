import AppDependencies
import ComposableArchitecture
import Models
import SwiftUI
import TankCompletion
import ThemePicker

/// Owns the Home tab's navigation stack. The path hosts the new-tank flow as
/// four separate pushed destinations — `ThemePickerFeature`,
/// `JourneyPickerFeature`, `SpeciesPickerFeature`, `CreatureNamingFeature` —
/// so the system back chevron handles step-to-step navigation between them
/// naturally. Other Tank surfaces (water log management, decor catalog,
/// creature detail, paywall) stay as sheet presentations on the root
/// `TankFeature`.
@Reducer
public struct TankNavigationStackFeature {

    @Reducer
    public enum Path {
        case themePicker(ThemePickerFeature)
        case journeyPicker(JourneyPickerFeature)
        case speciesPicker(SpeciesPickerFeature)
        case creatureNaming(CreatureNamingFeature)
        case tankCompletion(TankCompletionFeature)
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

    @Dependency(\.journeyRepository) var journeyRepository

    public init() {}

    /// Pushes the new-tank flow's first step (theme), preselected to the
    /// first non-premium theme so Continue is reachable in one tap. Free
    /// themes are usable on every entitlement, so this is always a valid
    /// default regardless of subscription state. Shared by the two entries
    /// into the flow: the empty/active scene's "start a new tank" delegate
    /// and the celebration screen's "Start a new tank" CTA.
    private func appendNewTankFlow(into path: inout StackState<Path.State>) {
        let defaultTheme = SpeciesTheme.allCases.first { !$0.isPremium } ?? .freshwater
        path.append(.themePicker(ThemePickerFeature.State(selectedTheme: defaultTheme)))
    }

    public var body: some ReducerOf<Self> {
        Scope(state: \.tank, action: \.tank, child: TankFeature.init)
        Reduce { state, action in
            switch action {

            // Tank requested the new-tank flow be opened — push the theme
            // step (see `appendNewTankFlow` for the preselection rationale).
            case .tank(.delegate(.openNewTankFlow)):
                appendNewTankFlow(into: &state.path)
                return .none

            // "Celebrate" on the completed tank scene → push the celebration
            // screen for the already-archived record. Archiving happened
            // automatically at the completion instant, so this is pure
            // navigation; the record is resolved on Tank's side and handed
            // up via the delegate.
            case let .tank(.delegate(.openCompletionCelebration(record))):
                state.path.append(.tankCompletion(TankCompletionFeature.State(record: record)))
                return .none

            // Celebration screen "Start a new tank" → collapse the
            // celebration off the path and re-enter the new-tank flow at the
            // theme step (same entry as the completed-scene path).
            case .path(.element(_, action: .tankCompletion(.delegate(.startNewTankRequested)))):
                state.path = StackState()
                appendNewTankFlow(into: &state.path)
                return .none

            // Theme step Continue → push the journey step. The journey picker
            // is seeded with the theme's canonical default so the Continue
            // button is reachable in one tap; the user can override before
            // confirming.
            case let .path(.element(_, action: .themePicker(.delegate(.themeSelected(theme))))):
                let defaultJourney = journeyRepository.defaultJourney(for: theme)
                state.path.append(.journeyPicker(JourneyPickerFeature.State(
                    theme: theme,
                    selectedJourney: defaultJourney
                )))
                return .none

            // Locked-theme tap → present the paywall on Tank without popping
            // the theme picker. Paywall is a sheet on Tank, so it overlays
            // the pushed theme picker; dismissing it returns the user to the
            // picker with their stack position intact.
            case .path(.element(_, action: .themePicker(.delegate(.subscribePromptTapped)))):
                state.tank.presentPaywall()
                return .none

            // Journey step Continue → push the species step. Theme and
            // journey are threaded through so the species step can pass them
            // forward to naming without walking the path back.
            case let .path(.element(_, action: .journeyPicker(.delegate(.journeySelected(theme, journey))))):
                state.path.append(.speciesPicker(SpeciesPickerFeature.State(
                    theme: theme,
                    journey: journey
                )))
                return .none

            // Locked-journey tap → same paywall flow as locked-theme. v1
            // never exercises this (free users only reach the journey step
            // via Freshwater, where both journeys are free) but kept for
            // forward-compat with v1.1+ premium journeys under free themes.
            case .path(.element(_, action: .journeyPicker(.delegate(.subscribePromptTapped)))):
                state.tank.presentPaywall()
                return .none

            // Successful paywall purchase → propagate the fresh entitlement
            // down to any pushed picker on the stack so previously-locked
            // states refresh in place. Tank's own reducer also handles this
            // delegate (sets `state.tank.entitlement`, dismisses the sheet);
            // this case fans the same value into the path's cached copies.
            case let .tank(.paywall(.presented(.delegate(.subscribed(entitlement))))):
                for id in state.path.ids {
                    // Only the picker that's actually at this id is touched —
                    // writing through a case key-path subscript for a case the
                    // element isn't in trips CasePaths' "modify unrelated
                    // case" runtime issue, so switch on the real case first.
                    guard let element = state.path[id: id] else { continue }
                    switch element {
                    case let .themePicker(picker):
                        var updated = picker
                        updated.reduce(entitlement: entitlement)
                        state.path[id: id] = .themePicker(updated)
                    case let .journeyPicker(picker):
                        var updated = picker
                        updated.reduce(entitlement: entitlement)
                        state.path[id: id] = .journeyPicker(updated)
                    default:
                        break
                    }
                }
                return .none

            // Species step Continue → push the naming step.
            case let .path(.element(_, action: .speciesPicker(.delegate(.speciesSelected(theme, journey, species))))):
                state.path.append(.creatureNaming(CreatureNamingFeature.State(
                    theme: theme,
                    journey: journey,
                    species: species
                )))
                return .none

            // Naming step Confirm → collapse the entire flow off the path and
            // hand the values to Tank for commit.
            case let .path(.element(_, action: .creatureNaming(.delegate(.confirmed(theme, journey, species, name))))):
                state.path = StackState()
                return state.tank
                    .confirmNewTank(theme: theme, journey: journey, species: species, name: name)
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
            case let .journeyPicker(journeyPickerStore):
                JourneyPickerView(store: journeyPickerStore)
            case let .speciesPicker(speciesPickerStore):
                SpeciesPickerView(store: speciesPickerStore)
            case let .creatureNaming(creatureNamingStore):
                CreatureNamingView(store: creatureNamingStore)
            case let .tankCompletion(tankCompletionStore):
                TankCompletionView(store: tankCompletionStore)
            }
        }
    }
}
