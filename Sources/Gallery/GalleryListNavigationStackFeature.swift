import ComposableArchitecture
import Encyclopedia
import Models
import Paywall
import SwiftUI

/// Wraps `GalleryListFeature` in a `NavigationStack`. The stack pushes the
/// entry detail for tapped records, `EncyclopediaView` for "Browse all
/// species", and — from a tapped encyclopedia row — the `SpeciesDetailView`
/// (a list → detail push, not a modal sheet). Paywall stays as a sheet at this
/// layer so it can render over both the root list and any pushed child.
///
/// Pushing Encyclopedia and the species detail onto the stack is only safe
/// because both views drop any self-wrapping `NavigationStack` — nesting two
/// NavigationStacks trips SwiftUI's `AnyNavigationPath.Error.comparisonTypeMismatch`
/// at runtime.
@Reducer
public struct GalleryListNavigationStackFeature {

    public init() {}

    @Reducer
    public enum Path {
        case entryDetails(GalleryEntryFeature)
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
    }

    public var body: some ReducerOf<Self> {
        Scope(\.gallery, action: \.gallery, GalleryListFeature.init)

        Reduce { state, action in
            switch action {

            case let .gallery(.delegate(.openEntry(record))):
                state.path.append(.entryDetails(GalleryEntryFeature.State(record: record)))
                return .none

            case .gallery(.delegate(.openEncyclopedia)):
                state.path.append(.encyclopedia(EncyclopediaFeature.State()))
                return .none

            case let .path(.element(_, action: .encyclopedia(.delegate(.speciesSelected(species))))):
                // A pushed Encyclopedia row was tapped → push the species
                // detail onto the same stack (list → detail), so it gets the
                // system back chevron instead of a modal sheet.
                state.path.append(.speciesDetail(SpeciesDetailFeature.State(species: species)))
                return .none

            case .gallery(.delegate(.requestPaywall)):
                state.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
                return .none

            case .gallery:
                return .none

            case let .path(.element(id, action: .entryDetails(.delegate(.dismissed)))):
                state.path.pop(from: id)
                return .none

            case .path(.element(_, action: .encyclopedia(.delegate(.subscribePromptTapped)))):
                // A pushed Encyclopedia hits a locked theme → present the
                // paywall sheet on top of the whole stack. The encyclopedia
                // page stays visible underneath; the user resumes browsing
                // when the sheet dismisses.
                state.paywall = PaywallFeature.State(entryPoint: .encyclopediaLocked)
                return .none

            case .path:
                return .none

            case .paywall(.presented(.delegate(.subscribed))):
                // The service already published the fresh entitlement to the
                // shared slice the gallery cap + encyclopedia gate on — just
                // dismiss the sheet.
                state.paywall = nil
                return .none

            case .paywall(.presented(.delegate(.dismissed))), .paywall(.dismiss):
                state.paywall = nil
                return .none

            case .paywall:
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
