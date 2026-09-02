import Analytics
import ComposableArchitecture
import Encyclopedia
import Foundation
import Models
import Paywall
import SwiftUI

/// Navigation host for the Gallery tab: the collection grid at the root, with
/// the species roster, the archived-creature entry, the encyclopedia and the
/// species detail pushed on top, and the paywall presented as a sheet.
///
/// Nothing below the root builds its own `NavigationStack` - nesting two trips
/// `AnyNavigationPath.Error.comparisonTypeMismatch` at runtime - so every
/// pushed screen relies on the system back chevron this stack draws.
@Reducer
public struct GalleryListNavigationStackFeature {

    public init() {}

    @Reducer
    public enum Path {
        case entryDetails(GalleryEntryFeature)
        case speciesRoster(SpeciesRosterFeature)
        case encyclopedia(EncyclopediaFeature)
        case speciesDetail(SpeciesDetailFeature)
    }

    @ObservableState
    public struct State: Equatable {
        var path = StackState<Path.State>()
        var gallery = GalleryListFeature.State()
        @Presents var paywall: PaywallFeature.State?

        public init() {}
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case gallery(GalleryListFeature.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// A pushed species detail asked for this species to star the user's
        /// next tank. The Gallery cannot start a tank - the new-tank flow lives
        /// on another tab - so this rides up to `AppFeature`, which owns
        /// cross-tab routing.
        case raiseSpeciesRequested(Species)
    }

    public var body: some ReducerOf<Self> {
        Scope(\.gallery, action: \.gallery, GalleryListFeature.init)

        Reduce { state, action in
            switch action {

            // MARK: Grid taps

            case let .gallery(.delegate(.openSpeciesRoster(species))):
                let entry = state.gallery.collection.entry(forSpeciesID: species.id)
                state.path.append(.speciesRoster(SpeciesRosterFeature.State(
                    species: species,
                    records: entry?.records ?? [],
                    // The gallery root owns the whole roster's ordering, so it
                    // is the only place the free cap can be resolved; the
                    // species screen just renders the answer.
                    lockedRecordIDs: state.gallery.lockedRecordIDs
                )))
                return .none

            case let .gallery(.delegate(.openSpeciesPreview(species))):
                state.path.append(.speciesDetail(SpeciesDetailFeature.State(species: species)))
                return .none

            case .gallery(.delegate(.openEncyclopedia)):
                state.path.append(.encyclopedia(EncyclopediaFeature.State()))
                return .none

            case let .gallery(.delegate(.requestPaywall(entryPoint))):
                state.paywall = PaywallFeature.State(entryPoint: entryPoint)
                return .none

            case .gallery:
                return .none

            // MARK: Pushed screens

            case let .path(.element(id, action: .entryDetails(.delegate(.dismissed)))):
                state.path.pop(from: id)
                return .none

            case let .path(.element(_, action: .speciesRoster(.delegate(.openEntry(record))))):
                state.path.append(.entryDetails(GalleryEntryFeature.State(record: record)))
                return .none

            case let .path(.element(_, action: .speciesRoster(.delegate(.requestPaywall(entryPoint))))):
                state.paywall = PaywallFeature.State(entryPoint: entryPoint)
                return .none

            case let .path(.element(_, action: .encyclopedia(.delegate(.speciesSelected(species))))):
                state.path.append(.speciesDetail(SpeciesDetailFeature.State(species: species)))
                return .none

            case .path(.element(_, action: .encyclopedia(.delegate(.subscribePromptTapped)))):
                state.paywall = PaywallFeature.State(entryPoint: .encyclopediaLocked)
                return .none

            // The species detail's "raise this one next" CTA. Pop just that
            // element on the way out: the user is done with it, and returning
            // to a CTA that now reads "you have a tank going" is a dead end.
            // Whatever it was pushed from - the encyclopedia catalog, or the
            // grid - stays below, so the browse position survives the tab jump.
            case let .path(.element(id, action: .speciesDetail(.delegate(.raiseNextRequested(species))))):
                state.path.pop(from: id)
                return .send(.delegate(.raiseSpeciesRequested(species)))

            case .path:
                return .none

            // MARK: Paywall

            // A successful purchase needs no fan-out: `SubscriptionService` has
            // already published the new entitlement to `@Shared(.iapEntitlements)`,
            // which every gate on this tab reads, so the grid unlocks in place.
            case .paywall(.presented(.delegate(.subscribed))):
                state.paywall = nil
                return .none

            case .paywall(.presented(.delegate(.dismissed))), .paywall(.dismiss):
                state.paywall = nil
                return .none

            case .paywall:
                return .none

            case .delegate:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        .analytics { state, action in
            switch action {

            // A sheet closing reveals the gallery again, so announce it again.
            //
            // PostHog derives `$screen_name` from the most recent `$screen` event and stamps
            // it onto everything that follows, so without this every event recorded after the
            // paywall closes is attributed to the paywall. That is not theoretical: three
            // `settings_*` events from the App Review session on 2026-08-30 arrived carrying
            // `screen: paywall`, minutes after the paywall had gone.
            //
            // This is the one presenter that needed a closure of its own. `.screen(.gallery)`
            // is announced by `GalleryListFeature`, but the paywall is presented here, so
            // there was nothing on this feature to extend - which is exactly why the gap was
            // easy to miss. The cases mirror the ones the reducer nils the presentation on,
            // plus `.dismiss` for the interactive swipe; keep the two lists in step.
            case .paywall(.presented(.delegate(.dismissed))),
                 .paywall(.presented(.delegate(.subscribed))),
                 .paywall(.dismiss):
                // Not necessarily the grid: the free-cap banner opens this from the root,
                // but a capped row opens it from a pushed species roster, and dismissing
                // returns to whichever was underneath.
                return Self.revealedScreen(surviving: state.path.ids, in: state.path)
                    .map { [.screen($0)] } ?? []

            // Tapping back reveals whatever is under the popped screen. Pushes need no
            // equivalent: a freshly pushed destination announces itself on its own load.
            case let .path(.popFrom(id)):
                let surviving = Self.idsSurviving(popFrom: id, in: state.path)
                return Self.revealedScreen(surviving: surviving, in: state.path)
                    .map { [.screen($0)] } ?? []

            default:
                return []
            }
        }
    }
}

extension GalleryListNavigationStackFeature {

    /// The screen revealed once the stack settles, given the ids that survive - the top
    /// pushed element's own screen, or the root's when nothing is left.
    ///
    /// `nil` means "announce nothing": the surviving top is a destination that has no
    /// screen identity of its own, so there is no honest value to report and leaving the
    /// previous one standing is the least wrong option.
    static func revealedScreen(surviving ids: some Sequence<StackElementID>,
                               in path: StackState<Path.State>) -> AnalyticsScreen? {
        guard let top = Array(ids).last else { return .gallery }
        return path[id: top]?.analyticsScreen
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

extension GalleryListNavigationStackFeature.State {

    /// The screen this tab is currently showing: the top of its navigation stack, or the
    /// root when nothing is pushed.
    ///
    /// Exposed for the tab bar. Switching tabs reveals a screen exactly as a pop does, and
    /// a tab keeps its stack while it is away - so coming back to a tab mid-flow reveals
    /// the pushed screen, not the root. `AppFeature` cannot work that out for itself, and
    /// guessing the root is wrong in precisely the case the user was in the middle of
    /// something.
    public var currentScreen: AnalyticsScreen? {
        GalleryListNavigationStackFeature.revealedScreen(surviving: path.ids, in: path)
    }
}

extension GalleryListNavigationStackFeature.Path.State {

    /// The screen this destination announces for itself when pushed, so a pop back to it
    /// can announce the same one. `nil` for a destination that announces none.
    var analyticsScreen: AnalyticsScreen? {
        switch self {
        case .entryDetails:  return .galleryEntry
        case .speciesRoster: return .gallerySpeciesRoster
        case .encyclopedia:  return .encyclopedia
        // Species detail announces no screen of its own today, so there is nothing to
        // restore when it is revealed. Give it one and this starts working for free.
        case .speciesDetail: return nil
        }
    }
}

extension GalleryListNavigationStackFeature.Path.State: Hashable {}

// MARK: - View

public struct GalleryListNavigationStack: View {

    @Bindable var store: StoreOf<GalleryListNavigationStackFeature>

    public init(store: StoreOf<GalleryListNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(\.path, action: \.path)) {
            GalleryListView(store: store.scope(\.gallery, action: \.gallery))
        } destination: { store in
            switch store.case {
            case let .entryDetails(entryStore):
                GalleryEntryView(store: entryStore)
            case let .speciesRoster(rosterStore):
                SpeciesRosterView(store: rosterStore)
            case let .encyclopedia(encyclopediaStore):
                EncyclopediaView(store: encyclopediaStore)
            case let .speciesDetail(detailStore):
                SpeciesDetailView(store: detailStore)
            }
        }
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { paywallStore in
            PaywallView(store: paywallStore)
        }
    }
}
