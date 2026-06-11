import ComposableArchitecture
import Encyclopedia
import Models
import Paywall
import SwiftUI

/// Wraps `GalleryListFeature` in a `NavigationStack`. The stack pushes both
/// the entry-detail placeholder for tapped records and `EncyclopediaView`
/// for "Browse all species". Paywall stays as a sheet at this layer so it
/// can render over both the root list and any pushed child.
///
/// Pushing Encyclopedia onto the stack is only safe because
/// `EncyclopediaView` was refactored to drop its self-wrapping
/// `NavigationStack` — nesting two NavigationStacks trips SwiftUI's
/// `AnyNavigationPath.Error.comparisonTypeMismatch` at runtime.
@Reducer
public struct GalleryListNavigationStackFeature {

    public init() {}

    @Reducer
    public enum Path {
        case entryDetails(GalleryEntryFeature)
        case encyclopedia(EncyclopediaFeature)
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
        Scope(state: \.gallery, action: \.gallery, child: GalleryListFeature.init)

        Reduce { state, action in
            switch action {

            case let .gallery(.delegate(.openEntry(record))):
                state.path.append(.entryDetails(GalleryEntryFeature.State(record: record)))
                return .none

            case .gallery(.delegate(.openEncyclopedia)):
                state.path.append(.encyclopedia(EncyclopediaFeature.State()))
                return .none

            case .gallery(.delegate(.requestPaywall)):
                state.paywall = PaywallFeature.State()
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
                state.paywall = PaywallFeature.State()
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
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            GalleryListView(store: store.scope(state: \.gallery, action: \.gallery))
        } destination: { store in
            switch store.case {
            case let .entryDetails(entryStore):
                GalleryEntryView(store: entryStore)
            case let .encyclopedia(encyclopediaStore):
                EncyclopediaView(store: encyclopediaStore)
            }
        }
        .sheet(item: $store.scope(state: \.paywall, action: \.paywall)) { paywallStore in
            PaywallView(store: paywallStore)
        }
    }
}
