import Analytics
import AppDependencies
import ComposableArchitecture
import Models
// For `PaywallEntryPoint` — this feature never builds a paywall itself, but it
// is the one that knows WHICH locked card the user tapped, so it names the
// entry point when asking Tank to present.
import Paywall
import SwiftUI
import ThemePicker

/// Owns the Home tab's navigation stack. The path hosts the new-tank flow as
/// four separate pushed destinations — `ThemePickerFeature`,
/// `JourneyPickerFeature`, `SpeciesPickerFeature`, `CreatureNamingFeature` —
/// so the system back chevron handles step-to-step navigation between them
/// naturally. Other Tank surfaces (water log management, creature detail,
/// paywall) stay as sheet presentations on the root `TankFeature`.
@Reducer
public struct TankNavigationStackFeature {

    @Reducer
    public enum Path {
        case themePicker(ThemePickerFeature)
        case journeyPicker(JourneyPickerFeature)
        case speciesPicker(SpeciesPickerFeature)
        case creatureNaming(CreatureNamingFeature)
    }

    @ObservableState
    public struct State: Equatable {
        public var path = StackState<Path.State>()
        public var tank = TankFeature.State()

        /// A species the user asked to raise from outside this tab (the
        /// "raise this one next" CTA on a Gallery species detail).
        ///
        /// Held here - on the feature that owns the flow - rather than threaded
        /// through the theme and journey steps' delegate payloads: neither step
        /// renders a species, so both would grow a parameter that means nothing
        /// in their own vocabulary, and `ThemePicker` is a target Settings also
        /// mounts. Consumed when the species step is appended; cleared when the
        /// committed theme stops matching it, when the flow is confirmed, and
        /// when the flow is abandoned.
        var pendingPreferredSpecies: Species?

        public init() {}

        /// Opens - or restarts - the new-tank flow at its theme step.
        ///
        /// With no `preferredSpecies` the theme step opens on the first
        /// non-premium theme so Continue is reachable in one tap; free themes
        /// are usable on every entitlement, so that is always a valid default.
        /// With one, the theme step opens on that species' theme and the
        /// species step will open with it already selected.
        ///
        /// Shared by all three entries into the flow: the empty-state CTA, the
        /// completed-scene "Start a new tank" CTA (both arriving as
        /// `TankFeature.Delegate.openNewTankFlow`), and the cross-tab hop.
        public mutating func openNewTankFlow(preferredSpecies: Species? = nil) {
            // Pixfin forbids mid-tank abandonment. Guarded here rather than only
            // at the call sites because the naming step's confirm writes
            // `@Shared(.currentTank)` unconditionally - a flow opened over a
            // live tank would end by silently destroying it.
            guard Tank.allowsNewTank(currentTank: tank.currentTank) else { return }

            // A premium species can only be preselected for an entitled user;
            // otherwise the seed would hand a free user a lit Continue button
            // into a theme the picker itself would have refused. Defensive in
            // v1 - the Gallery's locked cells open the paywall and the
            // Encyclopedia hides premium sections, so a free user cannot reach
            // a premium species' detail at all - but the guard is one line and
            // the failure it prevents is a dead end mid-flow.
            let preferred = preferredSpecies.flatMap {
                ($0.theme.isPremium && !tank.entitlement.isPremium) ? nil : $0
            }
            let defaultTheme = SpeciesTheme.allCases.first { !$0.isPremium } ?? .freshwater

            pendingPreferredSpecies = preferred
            // Restart rather than append: the flow may already be part-way open
            // (left mid-way, re-entered from the Gallery), and a second theme
            // step pushed onto a live flow would corrupt the stack. A no-op for
            // the two Tank CTAs, which can only fire from the root screen.
            path = StackState()
            path.append(.themePicker(ThemePickerFeature.State(
                selectedTheme: preferred?.theme ?? defaultTheme
            )))
        }
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case tank(TankFeature.Action)
    }

    @Dependency(\.journeyRepository) var journeyRepository

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(\.tank, action: \.tank, TankFeature.init)
        Reduce { state, action in
            switch action {

            // Tank requested the new-tank flow be opened - push the theme
            // step (see `State.openNewTankFlow` for the preselection and
            // mid-tank rules).
            case .tank(.delegate(.openNewTankFlow)):
                state.openNewTankFlow()
                return .none

            // Theme step Continue → push the journey step. The journey picker
            // is seeded with the theme's canonical default so the Continue
            // button is reachable in one tap; the user can override before
            // confirming.
            case let .path(.element(_, action: .themePicker(.delegate(.themeSelected(theme))))):
                // A pre-seeded species survives only while the committed theme
                // still matches it: the species step lists `species(in: theme)`,
                // so a species from another theme could never be among the rows
                // it would preselect. This is the moment the theme choice is
                // *committed* - tapping a theme cell emits no delegate - so it
                // is the only place the mismatch can be detected.
                if state.pendingPreferredSpecies?.theme != theme {
                    state.pendingPreferredSpecies = nil
                }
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
                state.tank.presentPaywall(entryPoint: .themeLocked)
                return .none

            // Journey step Continue → push the species step. Theme and
            // journey are threaded through so the species step can pass them
            // forward to naming without walking the path back.
            case let .path(.element(_, action: .journeyPicker(.delegate(.journeySelected(theme, journey))))):
                state.path.append(.speciesPicker(SpeciesPickerFeature.State(
                    theme: theme,
                    journey: journey,
                    // Deliberately not cleared on consumption: the species list
                    // depends on the theme alone, so backing out to change the
                    // journey and coming forward again should land on the same
                    // preselection.
                    preselectedSpecies: state.pendingPreferredSpecies
                )))
                return .none

            // Locked-journey tap → same paywall flow as locked-theme. v1
            // never exercises this (free users only reach the journey step
            // via Freshwater, where both journeys are free) but kept for
            // forward-compat with v1.1+ premium journeys under free themes.
            case .path(.element(_, action: .journeyPicker(.delegate(.subscribePromptTapped)))):
                state.tank.presentPaywall(entryPoint: .journeyLocked)
                return .none

            // (A successful paywall purchase needs no fan-out here: the
            // pickers gate on @Shared(.iapEntitlements), which the
            // subscription service publishes — they unlock in place.)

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
                // The seed dies with the flow it seeded - otherwise a later
                // "Start a new tank" from the completed scene would silently
                // re-seed a stale species.
                state.pendingPreferredSpecies = nil
                return state.tank
                    .confirmNewTank(theme: theme, journey: journey, species: species, name: name)
                    .map(Action.tank)

            // Abandoning the flow drops the pre-seed with it. The theme step is
            // always the flow's root (every other Tank surface is a sheet), so
            // popping it collapses everything. `forEach` pops *after* the base
            // reducer runs, so the element is still in the stack to identify
            // here - checking `path.isEmpty` afterwards would never be true.
            case let .path(.popFrom(id)):
                if state.path[id: id, case: \.themePicker] != nil {
                    state.pendingPreferredSpecies = nil
                }
                return .none

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .analytics { state, action in
            switch action {

            // Tapping back reveals whatever is under the popped screen. Pushes need no
            // equivalent: a freshly pushed destination announces itself on its own load.
            case let .path(.popFrom(id)):
                // Announce only when the pop actually changes the screen. Popping a
                // destination that never announced one displaces nothing, so re-announcing
                // the screen already showing just double counts it - which is what browsing
                // the encyclopedia did, once per species opened.
                let surviving = Self.idsSurviving(popFrom: id, in: state.path)
                let before = Self.revealedScreen(surviving: state.path.ids, in: state.path)
                let after = Self.revealedScreen(surviving: surviving, in: state.path)
                return before == after ? [] : [.screen(after)]

            // Confirming a name collapses the whole flow and reveals the tank underneath.
            case .path(.element(_, action: .creatureNaming(.delegate(.confirmed)))):
                return [.screen(.tank)]

            // The paywall is this feature's to announce rather than Tank's. Both places
            // that open it do so *without popping*, so it always sits over a pushed
            // picker and dismissing it returns the user there - which only the stack can
            // see. Tank still owns its own two sheets, which are reachable only when
            // nothing is pushed.
            case .tank(.paywall(.presented(.delegate(.dismissed)))),
                 .tank(.paywall(.presented(.delegate(.subscribed)))),
                 .tank(.paywall(.dismiss)):
                return [.screen(Self.revealedScreen(surviving: state.path.ids, in: state.path))]

            default:
                return []
            }
        }
    }
}

extension TankNavigationStackFeature {

    /// The screen a user is looking at once the stack settles to `ids`.
    ///
    /// Walks *down* from the top rather than reading it, because not every destination
    /// announces a screen. One that does not never displaced `$screen_name`, so the screen
    /// on show is the nearest one below it that did - and the root if none did.
    ///
    /// The walk is what makes `nil` unnecessary: the root always has a screen, so there is
    /// always an answer. An earlier cut returned the top's own screen and `nil` when it had
    /// none, which was wrong in both directions - it announced nothing when a paywall
    /// dismissed over a screenless destination (leaving `$screen_name` reading `paywall`),
    /// and it made every caller handle an optional that could not usefully be handled.
    static func revealedScreen(surviving ids: some Sequence<StackElementID>,
                               in path: StackState<Path.State>) -> AnalyticsScreen {
        for id in Array(ids).reversed() {
            if let screen = path[id: id]?.analyticsScreen { return screen }
        }
        return .tank
    }

    /// The ids left after `id` and everything pushed on top of it are popped.
    ///
    /// Reads the *pre-base* path on purpose: `forEach` pops after the base reducer runs,
    /// so at the moment this is computed the element being popped is still in the stack.
    /// That is the only reason the surviving prefix is knowable at all.
    static func idsSurviving(popFrom id: StackElementID,
                             in path: StackState<Path.State>) -> [StackElementID] {
        let ids = Array(path.ids)
        guard let index = ids.firstIndex(of: id) else { return ids }
        return Array(ids[..<index])
    }
}

extension TankNavigationStackFeature.State {

    /// The screen this tab is currently showing: the top of its navigation stack, or the
    /// root when nothing is pushed.
    ///
    /// Exposed for the tab bar. Switching tabs reveals a screen exactly as a pop does, and
    /// a tab keeps its stack while it is away - so coming back to a tab mid-flow reveals
    /// the pushed screen, not the root. `AppFeature` cannot work that out for itself, and
    /// guessing the root is wrong in precisely the case the user was in the middle of
    /// something.
    public var currentScreen: AnalyticsScreen {
        TankNavigationStackFeature.revealedScreen(surviving: path.ids, in: path)
    }
}

extension TankNavigationStackFeature.Path.State {

    /// The screen this destination announces for itself when pushed, so a pop back to it
    /// can announce the same one. `nil` for a destination that announces none.
    var analyticsScreen: AnalyticsScreen? {
        switch self {
        case .themePicker:    return .themePicker
        case .journeyPicker:  return .themePickerJourney
        case .speciesPicker:  return .themePickerSpecies
        case .creatureNaming: return .themePickerNaming
        }
    }
}


extension TankNavigationStackFeature.Path.State: Hashable {}

public struct TankNavigationStack: View {

    @Bindable var store: StoreOf<TankNavigationStackFeature>

    public init(store: StoreOf<TankNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(\.path, action: \.path)) {
            TankView(store: store.scope(\.tank, action: \.tank))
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
            }
        }
    }
}
