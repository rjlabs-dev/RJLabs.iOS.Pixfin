import ComposableArchitecture
import Models
import SwiftUI

/// Placeholder for the per-tank creature detail sheet.
///
/// Tank presents this on long-press of the central creature. The real content
/// (encyclopedia "did you know" facts, editable creature name, share affordance,
/// per-tank stats) lands later — for v1 this is a minimal sheet showing the
/// creature symbol + name + species + a TODO message, with a single close
/// affordance.
///
/// TODO: real content arrives with the long-press flow's full implementation.
@Reducer
public struct CreatureDetailFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let tank: Tank

        public init(tank: Tank) {
            self.tank = tank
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

public struct CreatureDetailView: View {

    let store: StoreOf<CreatureDetailFeature>

    public init(store: StoreOf<CreatureDetailFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: store.tank.companionSpecies.symbolPlaceholder)
                    .font(.system(size: 96, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                Text(store.tank.companionName)
                    .font(.title.bold())
                Text(store.tank.companionSpecies.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
                Text("CreatureDetail.Placeholder", bundle: .module)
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
            .navigationTitle(Text("CreatureDetail.Title", bundle: .module))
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
