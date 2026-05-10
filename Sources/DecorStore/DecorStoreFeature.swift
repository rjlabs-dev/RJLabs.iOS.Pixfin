import ComposableArchitecture
import Models
import SwiftUI

/// Placeholder for the decor catalog sheet.
///
/// Tank presents this when the user taps the decor button on the home tab.
/// Real content (catalog of decor items grouped by theme, drag-to-place into
/// the live tank scene, premium-gated items, monthly seasonal drops) lands
/// later. For v1 this is a minimal sheet showing a TODO message plus a close
/// affordance.
///
/// TODO: real catalog UI arrives with the full decor implementation.
@Reducer
public struct DecorStoreFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme

        public init(theme: SpeciesTheme) {
            self.theme = theme
        }
    }

    public enum Action: Sendable {
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    public var body: some ReducerOf<Self> {
        Reduce { _, action in
            switch action {
            case .closeTapped:
                return .send(.delegate(.dismissed))
            case .delegate:
                return .none
            }
        }
    }
}

public struct DecorStoreView: View {

    let store: StoreOf<DecorStoreFeature>

    public init(store: StoreOf<DecorStoreFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "square.grid.3x1.below.line.grid.1x2")
                    .font(.system(size: 64, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                Text("DecorStore.Placeholder.Title", bundle: .module)
                    .font(.title2.bold())
                Text("DecorStore.Placeholder.Subtitle", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .padding(.top, 40)
            .frame(maxWidth: .infinity)
            .background(.background)
            .navigationTitle(Text("DecorStore.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                }
            }
        }
    }
}
