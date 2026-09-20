import Dependencies
import Foundation
import Models
import Sharing
import StoreKit

/// Buying and redeeming the colour-morph consumable.
///
/// Separate from `SubscriptionService` because every method there returns an
/// `Entitlement`, and a morph grants none - it is a per-tank cosmetic, not
/// access. Keeping them apart is also what lets `SubscriptionService` state its
/// half as plain ownership ("do not finish transactions you do not own")
/// instead of carrying a hardcoded morph product id.
public protocol MorphPurchaseService: Sendable {

    /// Localized price metadata for the offer, or a throw when the product
    /// cannot be fetched.
    func product() async throws -> MorphProductInfo

    /// Buy one morph. On success the credit is persisted to
    /// `@Shared(.pendingMorph)` and the StoreKit transaction is left
    /// **unfinished** until a tank spends it.
    func purchase(variantID: String) async throws

    /// Finish the transaction a tank has just consumed and clear the credit.
    /// Called after the tank is written, never before.
    func commitSpentMorph(transactionID: UInt64) async

    /// Pick up morph transactions that are unfinished - an Ask-to-Buy approval,
    /// a purchase interrupted before its credit was written, one replayed after
    /// a reinstall - and credit them, unless the artifact they already paid for
    /// exists.
    func reconcileUnfinished() async
}

// MARK: - Shared-slice access

/// Writes the credit. A free function for the same reason `SubscriptionService`
/// keeps `published(_:)` as one: several code paths must write this slice and
/// exactly one of them should know how.
private func publishCredit(_ credit: PendingMorph?) {
    @Shared(.pendingMorph) var pending: PendingMorph?
    $pending.withLock { $0 = credit }
}

private func currentCredit() -> PendingMorph? {
    @Shared(.pendingMorph) var pending: PendingMorph?
    return pending
}

/// Whether some tank or archived record was already produced by this
/// transaction.
///
/// This is what makes the launch reconcile exact rather than a guess. The morph
/// transaction is deliberately left unfinished until a tank spends it, so a
/// delete + reinstall replays it - and in RELEASE CloudKit has by then restored
/// the tank with its morph already on it. Without this check that replay reads
/// as an unspent credit and hands out a second morph free.
private func isAlreadySpent(transactionID: UInt64) -> Bool {
    @Shared(.currentTank) var currentTank: Tank?
    @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
    if currentTank?.purchasedMorphs.values.contains(transactionID) == true { return true }
    return galleryRecords.contains { $0.purchasedMorphs.values.contains(transactionID) }
}

// MARK: - Live

public struct MorphPurchaseServiceImpl: MorphPurchaseService {

    public init() {}

    public func product() async throws -> MorphProductInfo {
        guard let product = try await Product.products(for: [MorphProduct.id]).first else {
            throw SubscriptionError.productNotFound
        }
        return MorphProductInfo(
            displayPrice: product.displayPrice,
            price: product.price,
            currencyCode: product.priceFormatStyle.currencyCode
        )
    }

    public func purchase(variantID: String) async throws {
        // One unspent credit at a time. Consumables are repeatable and StoreKit
        // raises no error for buying a second while the first is unfinished -
        // it just hands back another transaction with a new id. The single-slot
        // credit would clobber the first, orphaning a paid transaction that
        // then replays at every launch until it grants a morph at some
        // unrelated future date.
        guard currentCredit() == nil else { return }

        guard let product = try await Product.products(for: [MorphProduct.id]).first else {
            throw SubscriptionError.productNotFound
        }

        // Xcode's StoreKit analyzer warns on the call below that purchasing
        // without a `Transaction.updates` listener risks missing successful
        // purchases. Do not take its fix. The app has exactly one such
        // listener, armed for the process lifetime in
        // `SubscriptionServiceImpl.init()`; the analyzer's check is narrower
        // than the module, so neither that nor the `Transaction.unfinished`
        // loop below satisfies it. A second iterator would put both of them on
        // this transaction and whichever won would decide whether the user gets
        // what they paid for - the race the ownership guard in that listener
        // exists to remove. What the warning is really about, a purchase whose
        // result never reaches the line after it, is covered by
        // `reconcileUnfinished()` instead.
        let result: Product.PurchaseResult
        do {
            result = try await product.purchaseConfirmingInActiveScene()
        } catch StoreKitError.userCancelled {
            // Same split as the subscription path: thrown means StoreKit refused
            // the request, the `.userCancelled` result below means the buyer said
            // no. This path has never run in production - nobody has reached Buy -
            // so it is instrumented before it ever has to be diagnosed.
            throw SubscriptionError.storeKitCancelled
        }

        switch result {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                throw SubscriptionError.unknown
            }
            // Credit first, finish later. The transaction stays unfinished
            // until the tank that spends it exists, so a user who pays and then
            // deletes the app before starting the tank still gets their morph:
            // the App Group container dies with the install but StoreKit's
            // queue does not, and the replay is what restores them. The cost is
            // the double-grant hazard `isAlreadySpent` closes.
            publishCredit(PendingMorph(variantID: variantID, transactionID: transaction.id))

        case .userCancelled:
            throw SubscriptionError.cancelled

        case .pending:
            // Ask to Buy. Approval arrives later through the unfinished queue,
            // so the caller proceeds canonical and the reconcile applies it to
            // the next tank. Blocking the flow here would be the bug: mid-tank
            // abandonment is forbidden, so a morph that lands after a tank has
            // started would be unusable for that tank's whole life.
            throw SubscriptionError.pending

        @unknown default:
            throw SubscriptionError.unknown
        }
    }

    public func commitSpentMorph(transactionID: UInt64) async {
        for await result in Transaction.unfinished {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.id == transactionID else { continue }
            await transaction.finish()
            break
        }
        // Cleared whether or not the transaction was found. A credit whose
        // transaction has already gone is spent either way, and leaving it
        // would hand out a second free morph on the next tank.
        publishCredit(nil)
    }

    public func reconcileUnfinished() async {
        for await result in Transaction.unfinished {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.productID == MorphProduct.id else { continue }

            // A refund of something never spent is not credited. One already
            // rendered into a tank or an archived record is deliberately left
            // alone: un-drawing a creature the user named is the rug-pull this
            // app does not do.
            if transaction.revocationDate != nil {
                await transaction.finish()
                continue
            }

            if isAlreadySpent(transactionID: transaction.id) {
                await transaction.finish()
                continue
            }

            // Absent, so it can be honoured with no variant - the naming step
            // reads a credit as "one unspent morph" and offers the current
            // species' morph free, which is the right answer for an approval
            // that lands days later or a replay after a reinstall.
            //
            // An existing credit for a different transaction is left standing
            // rather than clobbered: it may already know its variant, and the
            // orphan will be picked up once it has been spent.
            guard currentCredit() == nil else { continue }
            publishCredit(PendingMorph(variantID: nil, transactionID: transaction.id))
        }
    }
}

// MARK: - Dependency

extension DependencyValues {

    public var morphPurchaseService: any MorphPurchaseService & Sendable {
        get { self[MorphPurchaseServiceKey.self] }
        set { self[MorphPurchaseServiceKey.self] = newValue }
    }

    public enum MorphPurchaseServiceKey: DependencyKey {
        public static let liveValue: any MorphPurchaseService & Sendable = MorphPurchaseServiceImpl()
        public static let previewValue: any MorphPurchaseService & Sendable = MockMorphPurchaseService()
        /// Explicit, because swift-dependencies otherwise emits a missing
        /// testValue warning and TCA's `TestStore` treats that as a failure.
        /// The no-op stub rather than the live one: a test that reaches StoreKit
        /// by accident should do nothing, not buy something.
        public static let testValue: any MorphPurchaseService & Sendable = MockMorphPurchaseService()
    }
}

// MARK: - Mocks

/// Grants the morph immediately with no StoreKit round trip, for previews and
/// for the simulator flows that exercise the offer without a payment sheet.
public struct MockMorphPurchaseService: MorphPurchaseService {

    private let productInfo: MorphProductInfo
    private let error: (any Error & Sendable)?

    public init(
        productInfo: MorphProductInfo = MorphProductInfo(
            displayPrice: "$0.99",
            price: 0.99,
            currencyCode: "USD"
        ),
        error: (any Error & Sendable)? = nil
    ) {
        self.productInfo = productInfo
        self.error = error
    }

    public func product() async throws -> MorphProductInfo {
        if let error { throw error }
        return productInfo
    }

    public func purchase(variantID: String) async throws {
        if let error { throw error }
        guard currentCredit() == nil else { return }
        publishCredit(PendingMorph(variantID: variantID, transactionID: 0))
    }

    public func commitSpentMorph(transactionID: UInt64) async {
        publishCredit(nil)
    }

    public func reconcileUnfinished() async {}
}
