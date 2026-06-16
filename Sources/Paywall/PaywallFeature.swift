import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

@Reducer
public struct PaywallFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        var selectedPlan: SubscriptionPlan
        var isLoading: Bool
        var isRestoring: Bool
        var errorMessage: String?
        var restoreMessage: String?
        var entitlement: Entitlement
        /// The legal screen pushed on the paywall's own navigation stack, or
        /// `nil`. The footer Terms / Privacy buttons push the same native
        /// `LegalDocumentView` from `SharedUI` that Settings uses; the system
        /// back chevron clears this through the `navigationDestination(item:)`
        /// binding.
        var legalDocument: LegalDocument?

        public init() {
            self.selectedPlan = .yearly
            self.isLoading = false
            self.isRestoring = false
            self.errorMessage = nil
            self.restoreMessage = nil
            self.entitlement = .notSubscribed
            self.legalDocument = nil
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case entitlementResolved(Entitlement)
        case planSelected(SubscriptionPlan)
        case subscribeTapped
        case restoreTapped
        case termsTapped
        case privacyTapped
        case closeTapped
        case purchaseComplete(Result<Entitlement, Error>)
        case restoreComplete(Result<Entitlement, Error>)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case subscribed(Entitlement)
        case dismissed
    }

    @Dependency(\.subscriptionService) var subscriptionService

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .run { [subscriptionService] send in
                    let entitlement = await subscriptionService.currentEntitlement()
                    await send(.entitlementResolved(entitlement))
                }

            case .entitlementResolved(let entitlement):
                state.entitlement = entitlement
                return .none

            case .planSelected(let plan):
                state.selectedPlan = plan
                return .none

            case .subscribeTapped:
                guard !state.isLoading, !state.isRestoring else { return .none }
                state.isLoading = true
                state.errorMessage = nil
                state.restoreMessage = nil
                let plan = state.selectedPlan
                return .run { [subscriptionService] send in
                    await send(.purchaseComplete(Result {
                        try await subscriptionService.purchase(plan: plan)
                    }))
                }

            case .restoreTapped:
                guard !state.isLoading, !state.isRestoring else { return .none }
                state.isRestoring = true
                state.errorMessage = nil
                state.restoreMessage = nil
                return .run { [subscriptionService] send in
                    await send(.restoreComplete(Result {
                        try await subscriptionService.restorePurchases()
                    }))
                }

            case .termsTapped:
                state.legalDocument = .terms
                return .none

            case .privacyTapped:
                state.legalDocument = .privacy
                return .none

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .purchaseComplete(.success(let entitlement)):
                state.isLoading = false
                state.entitlement = entitlement
                if entitlement.isPremium {
                    return .send(.delegate(.subscribed(entitlement)))
                }
                return .none

            case .purchaseComplete(.failure(let error)):
                state.isLoading = false
                // A deferred purchase (Ask to Buy / SCA) isn't a failure and
                // isn't actionable on the paywall — the request is in flight
                // and resolves later through the service's `Transaction.updates`
                // listener (which publishes premium app-wide on approval).
                // Approval is asynchronous (a parent may approve minutes or
                // days later), so close the paywall rather than stranding the
                // user on it; the system Ask-to-Buy sheet already confirmed the
                // request was sent.
                if (error as? SubscriptionError) == .pending {
                    return .send(.delegate(.dismissed))
                }
                state.errorMessage = Self.errorMessage(for: error, isRestore: false)
                return .none

            case .restoreComplete(.success(let entitlement)):
                state.isRestoring = false
                state.entitlement = entitlement
                if entitlement.isPremium {
                    return .send(.delegate(.subscribed(entitlement)))
                }
                state.restoreMessage = Self.restoreNothingToRestoreMessage
                return .none

            case .restoreComplete(.failure(let error)):
                state.isRestoring = false
                state.errorMessage = Self.errorMessage(for: error, isRestore: true)
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.paywall)]

            case let .planSelected(plan):
                return [.track(.init(
                    id: .paywallPlanSelected,
                    properties: [.plan: .string(plan.rawValue)]
                ))]

            case .subscribeTapped:
                guard !state.isLoading, !state.isRestoring else { return [] }
                return [.track(.init(
                    id: .paywallSubscribeTapped,
                    properties: [.plan: .string(state.selectedPlan.rawValue)]
                ))]

            case let .purchaseComplete(.success(entitlement)):
                return [.track(.init(
                    id: .paywallPurchaseSucceeded,
                    properties: [
                        .plan:      .string(state.selectedPlan.rawValue),
                        .isPremium: .bool(entitlement.isPremium),
                    ]
                ))]

            case let .purchaseComplete(.failure(error)):
                // Pending (deferred) is neither a failure nor a cancellation —
                // keep the funnel honest with its own event.
                let id: AnalyticsEventId
                switch error as? SubscriptionError {
                case .cancelled: id = .paywallPurchaseCancelled
                case .pending:   id = .paywallPurchasePending
                default:         id = .paywallPurchaseFailed
                }
                return [.track(.init(
                    id: id,
                    properties: [.plan: .string(state.selectedPlan.rawValue)]
                ))]

            case .restoreTapped:
                guard !state.isLoading, !state.isRestoring else { return [] }
                return [.track(.init(id: .paywallRestoreTapped))]

            case let .restoreComplete(.success(entitlement)):
                return [.track(.init(
                    id: entitlement.isPremium ? .paywallRestoreSucceeded : .paywallRestoreEmpty
                ))]

            case .restoreComplete(.failure):
                return [.track(.init(id: .paywallRestoreFailed))]

            case .termsTapped:
                return [.track(.init(id: .paywallTermsTapped))]

            case .privacyTapped:
                return [.track(.init(id: .paywallPrivacyTapped))]

            case .closeTapped:
                return [.track(.init(id: .paywallDismissed))]

            default:
                return []
            }
        }
    }
}

extension PaywallFeature {

    static let purchaseFailedMessage = String(
        localized: "Paywall.Error.PurchaseFailed",
        bundle: .module
    )
    static let restoreFailedMessage = String(
        localized: "Paywall.Error.RestoreFailed",
        bundle: .module
    )
    static let purchaseCancelledMessage = String(
        localized: "Paywall.Error.Cancelled",
        bundle: .module
    )
    static let restoreNothingToRestoreMessage = String(
        localized: "Paywall.Restore.NothingToRestore",
        bundle: .module
    )

    static func errorMessage(for error: Error, isRestore: Bool) -> String {
        if let subscriptionError = error as? SubscriptionError, subscriptionError == .cancelled {
            return purchaseCancelledMessage
        }
        return isRestore ? restoreFailedMessage : purchaseFailedMessage
    }
}

// MARK: - View

public struct PaywallView: View {

    @Bindable var store: StoreOf<PaywallFeature>

    public init(store: StoreOf<PaywallFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                PaywallScreenContent(store: store)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Paywall.root)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Paywall.close)
                }
            }
            .overlay {
                if store.isLoading || store.isRestoring {
                    ProgressView()
                        .controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            // Footer Terms / Privacy push the shared native legal screens onto
            // the paywall's own stack (no web view — Pixfin hosts no legal URLs).
            .navigationDestination(item: $store.legalDocument) { document in
                LegalDocumentView(document: document)
            }
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical stack of paywall sections — extracted from `PaywallView` so
/// snapshot tests can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic content size. Marked `internal` so `@testable
/// import Paywall` exposes it to tests.
struct PaywallScreenContent: View {

    @Bindable var store: StoreOf<PaywallFeature>

    var body: some View {
        VStack(spacing: 28) {
            hero
            comparisonCards
            galleryStrip
            subscriptionPlanCards
            oneTimePurchaseSection
            feedbackArea
            primaryAction
            restoreButton
            disclosure
            legalLinks
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Text("Paywall.Title", bundle: .module)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text("Paywall.Subtitle", bundle: .module)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var comparisonCards: some View {
        VStack(spacing: 12) {
            Text("Paywall.Comparison.Header", bundle: .module)
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            ComparisonCard(
                titleKey: "Paywall.Comparison.Free.Title",
                featuresKey: "Paywall.Comparison.Free.Features",
                badgeKey: nil,
                trialKey: nil,
                isHighlighted: false
            )
            ComparisonCard(
                titleKey: "Paywall.Comparison.Monthly.Title",
                featuresKey: "Paywall.Comparison.Monthly.Features",
                badgeKey: nil,
                trialKey: nil,
                isHighlighted: false
            )
            ComparisonCard(
                titleKey: "Paywall.Comparison.Yearly.Title",
                featuresKey: "Paywall.Comparison.Yearly.Features",
                badgeKey: "Paywall.Comparison.Yearly.Badge",
                trialKey: "Paywall.Comparison.Yearly.TrialCallout",
                isHighlighted: true
            )
        }
    }

    private var galleryStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paywall.Gallery.Header", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(galleryTiles, id: \.icon) { tile in
                        PaywallGalleryTile(icon: tile.icon, titleKey: tile.titleKey)
                    }
                }
            }
        }
    }

    private var galleryTiles: [PaywallGalleryTileSpec] {
        [
            .init(icon: "paintpalette", titleKey: "Paywall.Gallery.Themes"),
            .init(icon: "map.fill",     titleKey: "Paywall.Gallery.Journeys"),
            .init(icon: "fish.fill",    titleKey: "Paywall.Gallery.Species"),
        ]
    }

    private var subscriptionPlanCards: some View {
        VStack(spacing: 10) {
            ForEach([SubscriptionPlan.yearly, .monthly], id: \.self) { plan in
                PlanCard(
                    plan: plan,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }
        }
    }

    private var oneTimePurchaseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paywall.OneTime.Header", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            PlanCard(
                plan: .lifetime,
                isSelected: store.selectedPlan == .lifetime,
                onTap: { store.send(.planSelected(.lifetime)) }
            )
        }
    }

    @ViewBuilder
    private var feedbackArea: some View {
        if let errorMessage = store.errorMessage {
            Text(errorMessage)
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.Paywall.errorMessage)
        }
        if let restoreMessage = store.restoreMessage {
            Text(restoreMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private var primaryAction: some View {
        Button {
            store.send(.subscribeTapped)
        } label: {
            Text(primaryCTAKey, bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)
    }

    private var primaryCTAKey: LocalizedStringKey {
        switch store.selectedPlan {
        case .yearly:   return "Paywall.CTA.Subscribe.Yearly"
        case .monthly:  return "Paywall.CTA.Subscribe.Monthly"
        case .lifetime: return "Paywall.CTA.Subscribe.Lifetime"
        }
    }

    private var restoreButton: some View {
        Button {
            store.send(.restoreTapped)
        } label: {
            Text("Paywall.CTA.Restore", bundle: .module)
                .font(.subheadline)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .disabled(store.isLoading || store.isRestoring)
        .accessibilityIdentifier(AccessibilityID.Paywall.restore)
    }

    private var disclosure: some View {
        Text(disclosureKey, bundle: .module)
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
    }

    private var disclosureKey: LocalizedStringKey {
        store.selectedPlan.isRecurring
            ? "Paywall.Disclosure.AutoRenewal"
            : "Paywall.Disclosure.OneTime"
    }

    private var legalLinks: some View {
        HStack(spacing: 16) {
            Button {
                store.send(.termsTapped)
            } label: {
                Text("Paywall.CTA.Terms", bundle: .module)
                    .font(.footnote)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityIdentifier(AccessibilityID.Paywall.terms)

            Text(verbatim: "·")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)

            Button {
                store.send(.privacyTapped)
            } label: {
                Text("Paywall.CTA.Privacy", bundle: .module)
                    .font(.footnote)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityIdentifier(AccessibilityID.Paywall.privacy)
        }
    }
}

// MARK: - Subviews

private struct PaywallGalleryTileSpec {
    let icon: String
    let titleKey: LocalizedStringKey
}

private struct PaywallGalleryTile: View {

    let icon: String
    let titleKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Spacer()
            Text(titleKey, bundle: .module)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 14)
        }
        .frame(width: 140, height: 180)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.tertiary)
        }
    }
}

private struct ComparisonCard: View {

    let titleKey: LocalizedStringKey
    let featuresKey: LocalizedStringKey
    let badgeKey: LocalizedStringKey?
    let trialKey: LocalizedStringKey?
    let isHighlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(titleKey, bundle: .module)
                    .font(.headline)
                Spacer()
                if let badgeKey {
                    Text(badgeKey, bundle: .module)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.tint, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            if let trialKey {
                Text(trialKey, bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.tint)
            }
            Text(featuresKey, bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 2)
        }
    }
}

private struct PlanCard: View {

    let plan: SubscriptionPlan
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(titleKey, bundle: .module)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        if let badgeKey {
                            Text(badgeKey, bundle: .module)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.tint, in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    Text(subtitleKey, bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected ? 2 : 0.5
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Paywall.plan(plan))
        // Announce selection as a trait (VoiceOver: "…, selected") rather than reading the
        // decorative circle glyph, which is hidden above.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var titleKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Title"
        case .yearly:   return "Paywall.Plan.Yearly.Title"
        case .lifetime: return "Paywall.Plan.Lifetime.Title"
        }
    }

    private var subtitleKey: LocalizedStringKey {
        switch plan {
        case .monthly:  return "Paywall.Plan.Monthly.Subtitle"
        case .yearly:   return "Paywall.Plan.Yearly.Subtitle"
        case .lifetime: return "Paywall.Plan.Lifetime.Subtitle"
        }
    }

    private var badgeKey: LocalizedStringKey? {
        switch plan {
        case .monthly:  return nil
        case .yearly:   return "Paywall.Plan.Yearly.Badge"
        case .lifetime: return nil
        }
    }
}

#Preview {
    PaywallView(
        store: Store(initialState: PaywallFeature.State()) {
            PaywallFeature()
        }
    )
}
