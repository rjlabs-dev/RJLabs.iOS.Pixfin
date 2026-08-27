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

            case let .gallery(.delegate(.openEntry(record))):
                state.path.append(.entryDetails(GalleryEntryFeature.State(record: record)))
                return .none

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
