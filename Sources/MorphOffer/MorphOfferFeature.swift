import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// The colour-morph purchase sheet.
///
/// **Owned by `TankFeature`, not by the naming step that opens it**, and that
/// placement is the whole reason this is its own target. The naming step lives
/// in a `NavigationStack` path element, and confirming a tank collapses that
/// path - which cancels the in-flight effects of every element removed. A
/// purchase still running at that moment would be cancelled mid-flight: StoreKit
/// charges, the credit write never happens, and the user sees nothing until the
/// next launch's reconcile. The paywall already solved this exact shape by
/// living on Tank and overlaying the pushed picker, so this follows it.
///
/// The result travels back through `@Shared(.pendingMorph)` rather than a
/// delegate, the same way a completed purchase reaches the pickers through
/// `@Shared(.iapEntitlements)`: the credit *is* the channel, so nothing has to
/// be fanned out to a screen that may have been rebuilt in the meantime.
@Reducer
public struct MorphOfferFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        public let species: Species
        public let variant: CreatureVariant

        /// An unspent credit makes this morph free - the offer becomes a
        /// redemption. Read live rather than captured so a credit that lands
        /// from the launch reconcile while the sheet is open is picked up.
        @Shared public var pendingMorph: PendingMorph?

        var productInfo: MorphProductInfo?
        var isPurchasing: Bool
        var errorAlert = ErrorAlert.State()

        /// Set when the purchase came back `.pending` (Ask to Buy). The sheet
        /// then says the morph is waiting rather than pretending it failed.
        var isAwaitingApproval: Bool

        public init(
            species: Species,
            variant: CreatureVariant,
            // Injectable like the naming step's and Tank's, so a test gets an
            // isolated credit rather than whatever the on-disk slice holds.
            pendingMorph: Shared<PendingMorph?> = Shared(wrappedValue: nil, .pendingMorph)
        ) {
            self.species = species
            self.variant = variant
            self._pendingMorph = pendingMorph
            self.productInfo = nil
            self.isPurchasing = false
            self.isAwaitingApproval = false
        }

        /// Whether a credit is already in hand, so the CTA applies it rather
        /// than charging again.
        public var hasCredit: Bool { pendingMorph != nil }

        /// The creature as it will actually look at the end of the tank. The
        /// terminal stage rather than the hero, because that is the promise
        /// being made: the buyer sees the exact sprite before paying.
        public var terminalStage: GrowthStage? { species.growthStages.last }

        var canBuy: Bool { !isPurchasing && !isAwaitingApproval }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        // `Error`, not `any Error`: the explicit-existential spelling blocks
        // CasePaths from inferring `\.productResponse.success`, which is how
        // every test asserts these.
        case productResponse(Result<MorphProductInfo, Error>)
        case buyTapped
        case purchaseResponse(Result<Void, Error>)
        case keepCanonicalTapped
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The sheet is finished. Whether a morph was bought is not carried
        /// here - the credit in `@Shared(.pendingMorph)` is the answer, and a
        /// second channel saying the same thing is a second channel that can
        /// disagree.
        case dismissed
    }

    @Dependency(\.morphPurchaseService) var morphPurchaseService

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .onLoad:
                // A credit already in hand needs no price - the CTA applies it.
                guard !state.hasCredit else { return .none }
                return .run { send in
                    await send(.productResponse(Result { try await morphPurchaseService.product() }))
                }

            case let .productResponse(.success(info)):
                state.productInfo = info
                return .none

            case .productResponse(.failure):
                // No alert. A price that will not load is a reason to hide the
                // offer, not to interrupt someone who came here to name a fish.
                state.productInfo = nil
                return .none

            case .buyTapped:
                guard state.canBuy else { return .none }
                // A credit in hand is applied rather than bought again.
                guard !state.hasCredit else {
                    return .send(.delegate(.dismissed))
                }
                state.isPurchasing = true
                let variantID = state.variant.id
                return .run { send in
                    await send(.purchaseResponse(Result {
                        try await morphPurchaseService.purchase(variantID: variantID)
                    }))
                }

            case .purchaseResponse(.success):
                state.isPurchasing = false
                return .send(.delegate(.dismissed))

            case let .purchaseResponse(.failure(error)):
                state.isPurchasing = false
                switch error as? SubscriptionError {
                case .cancelled:
                    // Backing out of Apple's sheet is not an error to report.
                    return .none
                case .pending:
                    state.isAwaitingApproval = true
                    return .none
                default:
                    return .send(.errorAlert(.show(
                        title: Self.errorTitle,
                        message: Self.errorMessage
                    )))
                }

            case .keepCanonicalTapped:
                return .send(.delegate(.dismissed))

            case .binding, .errorAlert, .delegate:
                return .none
            }
        }
        .analytics { state, action in
            let base: [AnalyticsParameterId: AnalyticsValue] = [
                .speciesId: .string(state.species.id),
                .variantId: .string(state.variant.id),
            ]
            switch action {
            case .onLoad:
                return [
                    .screen(.morphOffer),
                    .track(.init(
                        id: .morphOfferOpened,
                        properties: base.merging([.hasCredit: .bool(state.hasCredit)]) { a, _ in a }
                    )),
                ]

            case .buyTapped:
                guard state.canBuy, !state.hasCredit else { return [] }
                return [.track(.init(id: .morphPurchaseTapped, properties: base))]

            case .purchaseResponse(.success):
                var props = base
                // Omitted when the price fetch failed: the purchase re-reads the
                // product itself, so it can genuinely succeed without these, and
                // an absent property beats a zero that drags every average down.
                if let info = state.productInfo {
                    props[.revenue] = .decimal(info.price)
                    props[.currency] = .string(info.currencyCode)
                }
                return [.track(.init(id: .morphPurchaseSucceeded, properties: props))]

            case let .purchaseResponse(.failure(error)):
                switch error as? SubscriptionError {
                case .cancelled:
                    return [.track(.init(id: .morphPurchaseCancelled, properties: base))]
                case .pending:
                    return [.track(.init(id: .morphPurchasePending, properties: base))]
                default:
                    // A stable closed set, never `localizedDescription`: that is
                    // localized, so one failure would arrive as one string per
                    // shipped language and never aggregate.
                    return [.track(.init(
                        id: .morphPurchaseFailed,
                        properties: base.merging([
                            .errorCode: .string(SubscriptionError.analyticsCode(for: error)),
                        ]) { a, _ in a }
                    ))]
                }

            case .keepCanonicalTapped:
                return [.track(.init(id: .morphDeclined, properties: base))]

            default:
                return []
            }
        }
    }
}

extension MorphOfferFeature {
    static let errorTitle = TextState("MorphOffer.Error.Title", bundle: .module)
    static let errorMessage = TextState("MorphOffer.Error.Body", bundle: .module)
}

// MARK: - View

public struct MorphOfferView: View {

    @Bindable var store: StoreOf<MorphOfferFeature>

    public init(store: StoreOf<MorphOfferFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                MorphOfferScreenContent(store: store)
            }
            .background(.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { store.send(.keepCanonicalTapped) }
                }
            }
        }
        .accessibilityIdentifier(AccessibilityID.MorphOffer.root)
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .onLoad { store.send(.onLoad) }
    }
}

/// The sheet's content, split out so snapshot tests can render it at its
/// natural height instead of clipping to a viewport.
struct MorphOfferScreenContent: View {

    @Bindable var store: StoreOf<MorphOfferFeature>

    var body: some View {
        VStack(spacing: 24) {
            creature
            copy
            cta
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    /// The creature at its **terminal** stage, in the morph. This is the promise
    /// the purchase makes - what the tank ends on - so it is shown before any
    /// money moves rather than being left to a reveal.
    private var creature: some View {
        CreatureHeroArt(
            species: store.species,
            stage: store.terminalStage,
            variantID: store.variant.id,
            metrics: .heroCard
        )
    }

    private var copy: some View {
        VStack(spacing: 8) {
            Text(LocalizedStringKey(store.variant.displayNameKey), bundle: .sharedUI)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Text(LocalizedStringKey(store.variant.blurbKey), bundle: .sharedUI)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if store.isAwaitingApproval {
                // Ask to Buy. Said plainly rather than dressed as a failure:
                // nothing went wrong, and the morph really will be waiting -
                // but not for this tank, because a tank once started must be
                // run to completion.
                Text("MorphOffer.Pending", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var cta: some View {
        VStack(spacing: 12) {
            if store.hasCredit {
                Button {
                    store.send(.buyTapped)
                } label: {
                    Text("MorphOffer.CTA.Apply", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .glassProminentButtonStyle()
                .accessibilityIdentifier(AccessibilityID.MorphOffer.buy)
            } else if let price = store.productInfo?.displayPrice {
                Button {
                    store.send(.buyTapped)
                } label: {
                    // A stable name through every state: swapping the label for
                    // a spinner leaves the button nameless to VoiceOver and
                    // unreachable to the UI tests.
                    Text("MorphOffer.CTA.Buy \(price)", bundle: .module)
                        .frame(maxWidth: .infinity)
                        .opacity(store.isPurchasing ? 0 : 1)
                        .overlay { if store.isPurchasing { ProgressView() } }
                }
                .glassProminentButtonStyle()
                .disabled(!store.canBuy)
                .accessibilityLabel(Text("MorphOffer.CTA.Buy \(price)", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.MorphOffer.buy)
            }

            Button {
                store.send(.keepCanonicalTapped)
            } label: {
                Text("MorphOffer.CTA.KeepCanonical", bundle: .module)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier(AccessibilityID.MorphOffer.keepCanonical)
        }
    }
}
