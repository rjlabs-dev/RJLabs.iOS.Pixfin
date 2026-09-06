import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import SharedUI
import Testing

@testable import MorphOffer

@MainActor
struct MorphOfferFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

    private static let price = MorphProductInfo(
        displayPrice: "$0.99",
        price: 0.99,
        currencyCode: "USD"
    )

    private static func makeStore(
        service: StubMorphPurchase = StubMorphPurchase(),
        credit: PendingMorph? = nil,
        recorder: RecordingAnalyticsProvider
    ) -> (TestStoreOf<MorphOfferFeature>, Shared<PendingMorph?>) {
        let shared = Shared<PendingMorph?>(value: credit)
        var service = service
        service.credit = shared
        let store = TestStore(
            initialState: MorphOfferFeature.State(
                species: goldfish,
                variant: shubunkin,
                pendingMorph: shared
            )
        ) {
            MorphOfferFeature()
        } withDependencies: {
            $0.morphPurchaseService = service
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        return (store, shared)
    }

    // MARK: - Price

    @Test("onLoad fetches the price and reports the sheet opened")
    func onLoadFetchesPrice() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.productResponse.success) {
            $0.productInfo = Self.price
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .hasCredit: .bool(false),
            ])),
        ])
    }

    @Test("a price that will not load leaves no price and raises no alert")
    func priceFailureIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            recorder: recorder
        )

        await store.send(.onLoad)
        await store.receive(\.productResponse.failure)

        // No alert: someone who came here to name a fish should not be
        // interrupted because StoreKit was slow.
        #expect(store.state.productInfo == nil)
        #expect(store.state.errorAlert.alert == nil)
        await store.finish()
    }

    @Test("an unspent credit skips the price fetch entirely")
    func creditSkipsPriceFetch() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            // A product fetch here would throw and fail the test: a credit in
            // hand needs no price.
            service: StubMorphPurchase(productResult: .failure(StubError.boom)),
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            recorder: recorder
        )

        await store.send(.onLoad)
        #expect(store.state.hasCredit)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.morphOffer),
            .track(.init(id: .morphOfferOpened, properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .hasCredit: .bool(true),
            ])),
        ])
    }

    // MARK: - Purchase

    @Test("a successful purchase writes the credit, dismisses, and reports revenue")
    func purchaseSucceeds() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, credit) = Self.makeStore(recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }

        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.success) {
            $0.isPurchasing = false
            // Written by the service during the effect, not by the reducer -
            // asserted here because TestStore requires shared-state changes to
            // be accounted for wherever they land.
            $0.$pendingMorph.withLock { $0 = PendingMorph(variantID: "shubunkin", transactionID: 42) }
        }
        await store.receive(\.delegate.dismissed)

        await store.finish()
        #expect(credit.wrappedValue?.transactionID == 42)

        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseSucceeded,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .revenue:   .decimal(0.99),
                .currency:  .string("USD"),
            ]
        ))))
    }

    @Test("backing out of Apple's sheet is recorded but raises no alert")
    func purchaseCancelledIsNotAnError() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.cancelled),
            recorder: recorder
        )

        await store.send(.onLoad)
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) { $0.isPurchasing = false }

        #expect(store.state.errorAlert.alert == nil)
        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseCancelled,
            properties: [.speciesId: .string("goldfish"), .variantId: .string("shubunkin")]
        ))))
    }

    /// Ask to Buy. The sheet must not treat this as a failure and must not
    /// block the flow: a morph that arrives after a tank has started is
    /// unusable for that tank's whole life, because mid-tank abandonment is
    /// forbidden - so it waits for the next one and the copy says so.
    @Test("a pending purchase reports its own event and shows the awaiting-approval copy")
    func purchasePendingIsItsOwnState() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.pending),
            recorder: recorder
        )

        await store.send(.onLoad)
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) {
            $0.isPurchasing = false
            $0.isAwaitingApproval = true
        }

        #expect(store.state.errorAlert.alert == nil)
        // And the CTA is now inert, so a second tap cannot double-charge while
        // the first is waiting on a parent.
        #expect(!store.state.canBuy)
        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchasePending,
            properties: [.speciesId: .string("goldfish"), .variantId: .string("shubunkin")]
        ))))
    }

    @Test("any other failure alerts and reports a stable error code")
    func purchaseFailureAlerts() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            service: StubMorphPurchase(purchaseError: SubscriptionError.unknown),
            recorder: recorder
        )

        await store.send(.onLoad)
        await store.receive(\.productResponse.success) { $0.productInfo = Self.price }
        await store.send(.buyTapped) { $0.isPurchasing = true }
        await store.receive(\.purchaseResponse.failure) { $0.isPurchasing = false }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: MorphOfferFeature.errorTitle,
                message: MorphOfferFeature.errorMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphPurchaseFailed,
            properties: [
                .speciesId: .string("goldfish"),
                .variantId: .string("shubunkin"),
                .errorCode: .string(SubscriptionError.analyticsCode(for: SubscriptionError.unknown)),
            ]
        ))))
    }

    /// With a credit in hand the CTA applies it rather than charging again -
    /// the guard that stops a second consumable being bought while the first is
    /// still unspent, which would orphan a paid transaction.
    @Test("buyTapped with a credit in hand dismisses without purchasing")
    func buyWithCreditAppliesRatherThanCharges() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(
            // A purchase attempt here would throw and fail the test.
            service: StubMorphPurchase(purchaseError: StubError.boom),
            credit: PendingMorph(variantID: "shubunkin", transactionID: 42),
            recorder: recorder
        )

        await store.send(.buyTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        // No purchase-tapped event: nothing was bought.
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphPurchaseTapped }
            return false
        })
    }

    // MARK: - Decline

    @Test("keeping the standard look dismisses and is recorded as a decline")
    func keepCanonicalDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let (store, _) = Self.makeStore(recorder: recorder)

        await store.send(.keepCanonicalTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        // The denominator the offer's funnel needs: without this, a sheet that
        // is opened and closed leaves no trace at all.
        #expect(recorded == [.track(.init(
            id: .morphDeclined,
            properties: [.speciesId: .string("goldfish"), .variantId: .string("shubunkin")]
        ))])
    }
}

// MARK: - Morph purchase stub

/// Scriptable stub, at file scope like the other suites' stubs so it is a plain
/// `Sendable` struct rather than inheriting the test type's actor isolation.
///
/// It writes the shared credit on a successful purchase exactly as the live
/// service does, because "did a credit land" is the thing most of these tests
/// are actually about.
private struct StubMorphPurchase: MorphPurchaseService {
    var productResult: Result<MorphProductInfo, any Error & Sendable> = .success(
        MorphProductInfo(displayPrice: "$0.99", price: 0.99, currencyCode: "USD")
    )
    var purchaseError: (any Error & Sendable)?
    /// The same slice the store holds, so a successful purchase lands the credit
    /// exactly where the live service would put it.
    var credit: Shared<PendingMorph?>?

    func product() async throws -> MorphProductInfo { try productResult.get() }

    func purchase(variantID: String) async throws {
        if let purchaseError { throw purchaseError }
        credit?.withLock { $0 = PendingMorph(variantID: variantID, transactionID: 42) }
    }

    func commitSpentMorph(transactionID: UInt64) async {}
    func reconcileUnfinished() async {}
}
