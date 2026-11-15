import Dependencies
import Foundation
import Models
import os
import Sharing
import StoreKit

public protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement

    /// The purchasable plans with their StoreKit-resolved, storefront-localized
    /// display prices. Drives the paywall's price lines so a buyer always sees
    /// their real currency (e.g. "5,99 €") rather than a hardcoded figure.
    func products() async throws -> [SubscriptionProductInfo]

    /// Resolve and publish the launch-time entitlement, tolerating the
    /// fresh-install / new-Apple-ID window where StoreKit hasn't synced the
    /// account's purchases yet. Fire-and-forget — it publishes to the shared
    /// slice rather than returning a value the caller must act on.
    func reconcileAtLaunch() async

    /// Where the account stands with a free trial - the yearly plan's 14 days, or the
    /// special offer's three: in one and set to renew into the paid year, or not.
    /// Read at launch, for the trial reminder, which is taken down once there is
    /// nothing left for it to warn about.
    func freeTrialRenewal() async -> FreeTrialRenewal

    /// Re-reads whether the running subscription will lapse rather than renew, and publishes the
    /// answer to `@Shared(.subscriptionEnding)`, which the tank's resubscribe banner draws.
    ///
    /// Turning auto-renewal off makes no transaction, so nothing else in the app hears about it:
    /// the service reads it at launch, after a purchase or a restore and whenever StoreKit reports
    /// a status change, and `AppFeature` asks again on every return to the foreground, since a
    /// cancellation is usually made in iOS Settings with the app in the background. Fire-and-forget,
    /// like `reconcileAtLaunch()`: an answer StoreKit cannot give leaves the slice as it was.
    func refreshSubscriptionEnding() async
}

/// Whether a free trial will turn into a charge - the one thing the trial reminder
/// exists to warn about.
public enum FreeTrialRenewal: Sendable, Equatable {
    /// In a free trial, and set to renew into the paid year when it ends.
    case willRenew
    /// Not in a free trial, or in one that will not renew: cancelled, refunded,
    /// already over. Nothing is coming that a reminder could warn about.
    case wontRenew
    /// StoreKit could not say - offline, or a record that did not verify. Never
    /// read as a "no": taking a promised reminder down on no answer would break the
    /// promise for the reader who still needs it.
    case unknown
}

extension SubscriptionService {
    /// Default: a single refresh. Mocks — and any service whose entitlement
    /// source is synchronous and deterministic — have no sync lag to wait out;
    /// `SubscriptionServiceImpl` overrides this with a re-reading backoff.
    public func reconcileAtLaunch() async {
        _ = try? await refreshEntitlements()
        markEntitlementResolved()
    }

    /// Default: no answer, which leaves a queued trial reminder where it is. The
    /// mocks have no StoreKit record to read; `SubscriptionServiceImpl` reads the
    /// real one.
    public func freeTrialRenewal() async -> FreeTrialRenewal {
        .unknown
    }

    /// Default: nothing. The mocks have no renewal record to read, so the slice stays at its
    /// `nil` default and no banner is drawn; `SubscriptionServiceImpl` reads the real one.
    public func refreshSubscriptionEnding() async {}

    /// Fixture prices for the mock / preview / test conformers, so they don't
    /// each re-declare this. The live `SubscriptionServiceImpl` overrides it
    /// with StoreKit's localized `Product.displayPrice`, so production never
    /// reaches this default.
    public func products() async throws -> [SubscriptionProductInfo] {
        SubscriptionProductInfo.mocks
    }
}

/// Single write-point for the app-wide `@Shared(.iapEntitlements)` slice.
/// Every `SubscriptionService` implementation — live and mock — routes the
/// entitlement it hands back through this, so features gating on the slice
/// always agree with what the service most recently resolved. Features only
/// ever read the slice.
@discardableResult
private func published(_ entitlement: Entitlement) -> Entitlement {
    @Shared(.iapEntitlements) var shared: Entitlement
    $shared.withLock { $0 = entitlement }
    return entitlement
}

/// Marks `@Shared(.entitlementResolved)` true — the launch reconcile now has a
/// definitive answer for this install, so Settings stops showing the neutral
/// "Checking…" placeholder. File-backed like the entitlement slice, so it writes
/// the same way regardless of dependency context.
private func markEntitlementResolved() {
    @Shared(.entitlementResolved) var resolved: Bool
    $resolved.withLock { $0 = true }
}

/// Single write-point for `@Shared(.subscriptionEnding)`, on the same rule as `published(_:)`:
/// services write it, features only read it.
private func publishedEnding(_ ending: SubscriptionEnding?) {
    @Shared(.subscriptionEnding) var shared: SubscriptionEnding?
    $shared.withLock { $0 = ending }
}

public final class SubscriptionServiceImpl: SubscriptionService {

    // Last entitlement proven by a verified transaction handled in this
    // process — a completed purchase, or a renewal/revocation delivered
    // through `Transaction.updates`. `Transaction.currentEntitlements` can
    // return empty well after a successful purchase (chronic in the
    // simulator's local StoreKit test environment), and downgrading a user
    // we just watched pay is the worse failure mode — so reads fall back to
    // this while it's inside its own validity window (`isStillValid`).
    private let lastVerifiedEntitlement: OSAllocatedUnfairLock<Entitlement?>

    // Finishes verified transactions that arrive outside a direct
    // `purchase(plan:)` call — subscription renewals, Ask to Buy approvals,
    // purchases made on another device, and anything a previous launch left
    // unfinished (StoreKit replays unfinished transactions here on every
    // launch until `finish()` is called), so it must run for the app's
    // lifetime.
    private let transactionUpdates: Task<Void, Never>

    // Re-reads whether the subscription will lapse whenever StoreKit reports a status change.
    // Turning auto-renewal off makes no transaction, so `transactionUpdates` above never hears
    // about it; this is the stream that does, while the app is running.
    private let statusUpdates: Task<Void, Never>

    public init() {
        // The task captures the lock, not `self` — `self` isn't fully
        // initialized until this assignment completes. Copies of the lock
        // share one underlying allocation, so both see the same state.
        let lastVerified = OSAllocatedUnfairLock<Entitlement?>(initialState: nil)
        lastVerifiedEntitlement = lastVerified
        transactionUpdates = Task {
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                // Only touch transactions this service owns.
                //
                // `finish()` below used to run unconditionally, which meant any
                // product outside `SubscriptionPlan` - the morph consumable, an
                // Ask-to-Buy approval for one, one replayed unfinished from a
                // previous launch - was finished here having granted nothing.
                // A paid purchase, silently dropped.
                //
                // Stated as ownership rather than as a morph branch on purpose:
                // a service should not finish transactions it does not own, and
                // writing it that way keeps this file free of any dependency on
                // the morph domain. That domain has since gone - the colour
                // morph is free and sells nothing - so nothing picks a skipped
                // transaction up any more; the guard stays because the rule
                // does, and because a future non-subscription product would
                // otherwise be silently swallowed here again.
                guard SubscriptionPlan.allCases.contains(where: {
                    $0.productID == transaction.productID
                }) else { continue }
                lastVerified.withLock { cached in
                    if let status = Self.entitlementStatus(for: transaction) {
                        cached = Entitlement(status: status)
                    } else if transaction.revocationDate != nil {
                        // Refund / revocation — stop vouching immediately.
                        cached = nil
                    }
                }
                await transaction.finish()
                // A renewal / revocation changes what the user owns —
                // re-derive and publish so on-screen gating updates live,
                // without any feature having to issue a new read.
                published(await Self.deriveEntitlement(lastVerified: lastVerified))
                // An offer code redeemed anywhere - Apple's sheet in the app, the
                // App Store, a redemption link - lands here and nowhere else, so
                // this is the one place that can report it. It reads the
                // transaction this loop already holds rather than opening a second
                // `Transaction.updates` iterator, which the app deliberately has
                // only one of.
                if let redemption = OfferCodeRedemption(transaction: transaction) {
                    OfferCodeRedemption.report(redemption)
                }
                // A renewal or a refund can change what is ending, and when.
                await Self.publishSubscriptionEnding()
            }
        }
        statusUpdates = Task {
            for await _ in Product.SubscriptionInfo.Status.updates {
                await Self.publishSubscriptionEnding()
            }
        }
    }

    deinit {
        transactionUpdates.cancel()
        statusUpdates.cancel()
    }

    public func currentEntitlement() async -> Entitlement {
        await publishedEntitlement()
    }

    public func refreshEntitlements() async throws -> Entitlement {
        // A single re-read of `Transaction.currentEntitlements`, published to
        // the shared slice — enough once StoreKit holds the account's
        // transactions (the steady state). The *launch* path uses
        // `reconcileAtLaunch()` instead, which additionally waits out the
        // fresh-install sync lag. The throwing surface is kept for callers'
        // semantics (and for test stubs that script failures).
        await publishedEntitlement()
    }

    public func reconcileAtLaunch() async {
        // Only the entitlement gates the app. RootFeature refreshes renewal
        // status independently, so a slow product/status request cannot keep
        // the launch completion signal (and a held paywall) waiting.
        // Capture the lock (not `self`) so the read stays a small Sendable unit.
        let lastVerified = lastVerifiedEntitlement
        await Self.runLaunchReconcile(
            derive: { await Self.deriveEntitlement(lastVerified: lastVerified) },
            publish: { published($0) },
            backoff: Self.launchReconcileBackoff,
            sleep: { try? await Task.sleep(for: $0) }
        )
        // runLaunchReconcile returns at the resolution point (premium found, or
        // backoff exhausted) — mark resolved so Settings drops "Checking…".
        markEntitlementResolved()
    }

    // Re-read cadence after the first `Transaction.currentEntitlements` read,
    // walked only while non-premium (the loop stops the instant a read is
    // premium). There is no StoreKit "sync finished" event, and the APIs that
    // force a sync — `AppStore.sync()`, `AppTransaction.shared` — can show a
    // sign-in prompt, so we never force it on launch; we re-read on a schedule
    // and let the background sync land.
    #if DEBUG
    // Debug resolves products through the local StoreKit Configuration — there is
    // no network sync to wait out, so the first read is already authoritative.
    // These two quick re-reads only cover the simulator's known post-purchase
    // empty-`currentEntitlements` flakiness; a free dev build settles in ~1.5s
    // instead of polling for premium that will never arrive.
    static let launchReconcileBackoff: [Duration] = [.milliseconds(500), .seconds(1)]
    #else
    // Real StoreKit: a fresh install's purchases sync a beat after launch. Tight
    // ~1s cadence so a lifetime owner resolves within ~1s of the sync landing;
    // the ~12s bound only fully elapses for a genuinely free user (silent, and a
    // returning install skips it entirely via the persisted resolved flag).
    static let launchReconcileBackoff: [Duration] = [Duration](repeating: .seconds(1), count: 12)
    #endif

    /// Pure orchestration for `reconcileAtLaunch()`, split out so its retry
    /// behaviour is unit-testable without a live StoreKit: reads via `derive`,
    /// emits via `publish`, waits via `sleep`. Publishes premium the instant a
    /// read finds it (fast path for an already-synced install); otherwise
    /// re-reads across `backoff` and, only once the budget is spent, commits the
    /// non-premium result (a genuinely free user, or a lapse discovered at
    /// launch). It never publishes a non-premium read mid-backoff, so a synced
    /// premium user is never briefly flashed down to Free.
    static func runLaunchReconcile(
        derive: @Sendable () async -> Entitlement,
        publish: @Sendable (Entitlement) -> Void,
        backoff: [Duration],
        sleep: @Sendable (Duration) async -> Void
    ) async {
        var entitlement = await derive()
        if entitlement.isPremium { publish(entitlement); return }
        for step in backoff {
            await sleep(step)
            entitlement = await derive()
            if entitlement.isPremium { publish(entitlement); return }
        }
        publish(entitlement)
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        let products: [Product]
        do {
            products = try await Product.products(for: [plan.productID])
        } catch {
            throw Self.classified(error)
        }
        guard let product = products.first else {
            throw SubscriptionError.productNotFound
        }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchaseConfirmingInActiveScene()
        } catch StoreKitError.userCancelled {
            // NOT `.cancelled`. A *thrown* `userCancelled` is StoreKit refusing the
            // request, where the `.userCancelled` *result* below is the buyer
            // tapping Cancel on a sheet they actually saw. Collapsing the two hid a
            // live defect for three weeks: every App Store attempt reported a
            // "cancel" arriving 51 to 685 ms after the tap, faster than the sheet
            // can appear, and nothing in the funnel could say so.
            throw SubscriptionError.storeKitCancelled
        } catch {
            throw Self.classified(error)
        }

        switch result {
        case .success(let verification):
            // Failed Apple's on-device cryptographic check — treat as not
            // purchased rather than granting unverifiable premium.
            guard case .verified(let transaction) = verification else {
                throw SubscriptionError.storeKitFailed(.unverifiedTransaction)
            }
            await transaction.finish()
            // A purchase made from the resubscribe banner switches renewal back on, and the
            // banner should go with the sheet rather than on the next status update.
            await Self.publishSubscriptionEnding()
            // Derive from the transaction in hand, not a re-read of
            // `currentEntitlements` — that read can lag a just-finished
            // purchase (seen in the local StoreKit test environment), which
            // surfaced as a silent no-op: not-premium entitlement, so the
            // paywall never emitted `subscribed` and never dismissed.
            if let status = Self.entitlementStatus(for: transaction) {
                let entitlement = Entitlement(status: status)
                lastVerifiedEntitlement.withLock { $0 = entitlement }
                return published(entitlement)
            }
            return await publishedEntitlement()

        case .userCancelled:
            throw SubscriptionError.cancelled

        case .pending:
            // Ask to Buy / deferred approval — if it's eventually approved
            // the transaction lands in `Transaction.updates`, and the next
            // entitlement read picks it up.
            throw SubscriptionError.pending

        @unknown default:
            throw SubscriptionError.unknown
        }
    }

    /// A StoreKit error as `SubscriptionError.storeKitFailed`, so analytics records
    /// which refusal it was; anything else passes through and reports `unknown`.
    ///
    /// The paywall only ever matches `.cancelled` and `.pending`, so wrapping
    /// changes nothing the buyer sees: every one of these still takes the generic
    /// failure message.
    ///
    /// A thrown `StoreKitError.userCancelled` becomes `storeKitCancelled`, the
    /// purchase path's name for StoreKit refusing the request. That path catches
    /// it first anyway; this is for any StoreKit call that doesn't, so a sheet
    /// that never opened still reads as `storekit_cancelled` rather than hiding in
    /// `storekit_unknown`. Restore turns it into `.cancelled` before calling this,
    /// on purpose, and is unaffected.
    static func classified(_ error: any Error) -> any Error {
        if let storeKitError = error as? StoreKitError, case .userCancelled = storeKitError {
            return SubscriptionError.storeKitCancelled
        }
        return StoreKitFailure(error).map { SubscriptionError.storeKitFailed($0) } ?? error
    }

    public func restorePurchases() async throws -> Entitlement {
        // Explicit user-initiated re-sync with the App Store (may prompt for
        // sign-in). `currentEntitlements` alone usually suffices, but this is
        // the path behind the "Restore Purchases" button, where the user is
        // telling us our local state is wrong.
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            // Stays `.cancelled`, unlike the purchase path above, and the asymmetry
            // is deliberate: `AppStore.sync()` has no result type, so a thrown
            // `userCancelled` is the only signal it ever gives for the buyer
            // dismissing the App Store sign-in sheet. There is nothing here to
            // split it against, so splitting it would only lose the meaning.
            throw SubscriptionError.cancelled
        } catch {
            // AppStore.sync() is flaky in sandbox/TestFlight (e.g. "Unable to
            // Complete Request") and can blip in production. Don't fail outright —
            // the transaction may already be synced to this device. Fall back to
            // currentEntitlements and only surface the error if nothing is owned.
            let entitlement = await publishedEntitlement()
            await Self.publishSubscriptionEnding()
            if entitlement.isPremium { return entitlement }
            throw Self.classified(error)
        }
        await Self.publishSubscriptionEnding()
        return await publishedEntitlement()
    }

    public func products() async throws -> [SubscriptionProductInfo] {
        // `Product.displayPrice` is already formatted for the buyer's
        // storefront currency + locale — pass it straight through, never
        // reconstruct it. compactMap tolerates a plan whose product hasn't
        // loaded yet (e.g. not yet approved in App Store Connect): the paywall
        // just shows a placeholder for that one row rather than failing.
        let products = try await Product.products(for: SubscriptionPlan.allCases.map(\.productID))
        // A loop rather than `compactMap`: the eligibility read below is async,
        // and a closure cannot await it.
        var infos: [SubscriptionProductInfo] = []
        for plan in SubscriptionPlan.allCases {
            guard let product = products.first(where: { $0.id == plan.productID }) else { continue }
            infos.append(SubscriptionProductInfo(
                plan: plan,
                displayPrice: product.displayPrice,
                // The numeric pair, for analytics — see the field docs. Taken
                // from StoreKit rather than parsed back out of `displayPrice`.
                price: product.price,
                currencyCode: product.priceFormatStyle.currencyCode,
                freeTrialDuration: await Self.freeTrialDuration(for: product),
                // StoreKit's own style, so a figure the paywall composes itself
                // (the yearly row's struck monthly-equivalent) is formatted by the
                // storefront's locale rather than the device's - same separator,
                // same symbol, same placement as `displayPrice` beside it.
                priceFormatStyle: product.priceFormatStyle
            ))
        }
        return infos
    }

    /// Reads the subscription group's status rather than `Transaction.currentEntitlements`,
    /// because the question is about what happens *next*, and only the renewal info says
    /// that: a free trial cancelled in Settings is still a current entitlement until it
    /// ends, with `willAutoRenew` false. It is also the record that still has something
    /// to say about a refund, which `currentEntitlements` simply drops - and an empty
    /// read there is exactly what this service's own cache exists to distrust.
    ///
    /// Renewing means a status that is still subscribed, whose latest transaction is the
    /// free trial and whose renewal info says it renews. A crossgrade to monthly counts:
    /// the free trial still ends in a charge, only a different one.
    public func freeTrialRenewal() async -> FreeTrialRenewal {
        // Any plan's product reads the one group, and the group holds both free trials:
        // the yearly plan's 14 days and the special offer's three.
        guard
            let product = try? await Product.products(for: [SubscriptionPlan.yearly.productID]).first,
            let statuses = try? await product.subscription?.status
        else { return .unknown }
        return Self.freeTrialRenewal(of: statuses.map { TrialRenewalRecord($0) })
    }

    public func refreshSubscriptionEnding() async {
        await Self.publishSubscriptionEnding()
    }

    /// Reads the group's status records and publishes what is ending, if anything. Static so the
    /// init-time update listeners can call it without capturing `self`. An answer StoreKit cannot
    /// give - offline, a record that does not verify - publishes nothing, so a banner already up
    /// stays up rather than flickering away on a bad read.
    private static func publishSubscriptionEnding() async {
        guard let records = await subscriptionGroupRecords() else { return }
        switch subscriptionEnding(of: records, now: Date()) {
        case .ending(let ending): publishedEnding(ending)
        case .notEnding:          publishedEnding(nil)
        case .unknown:            break
        }
    }

    /// The subscription group's status records, or `nil` when StoreKit cannot give them: offline,
    /// or the product not loading. Any recurring plan's product reads the group.
    private static func subscriptionGroupRecords() async -> [TrialRenewalRecord]? {
        guard
            let product = try? await Product.products(for: [SubscriptionPlan.yearly.productID]).first,
            let statuses = try? await product.subscription?.status
        else { return nil }
        return statuses.map { TrialRenewalRecord($0) }
    }

    /// What `subscriptionEnding(of:now:)` found.
    enum SubscriptionEndingAnswer: Equatable, Sendable {
        /// A subscription is running and will not renew.
        case ending(SubscriptionEnding)
        /// Nothing is ending: a subscription renews, or none is running.
        case notEnding
        /// A record that could have been the running subscription did not verify.
        case unknown
    }

    /// The rule `publishSubscriptionEnding()` applies to the group's status records, on their
    /// fields - the same records `freeTrialRenewal(of:)` reads, and for the same reason: `Status`
    /// has no public initializer, so this is what the tests drive.
    ///
    /// Ending means a record that is still subscribed, whose renewal info says it will not renew,
    /// and whose period has not run out. **Any record that renews means nothing is ending**: a
    /// reader who switched renewal back on, or bought another plan in the group, is staying, and
    /// a banner asking them to resubscribe would be asking them to do what they have done. A
    /// refunded record is skipped, as it grants nothing. One that is still subscribed but does
    /// not verify could be either, so it is no answer. Of several ending, the one that lasts
    /// longest is the one the reader keeps until.
    static func subscriptionEnding(of records: [TrialRenewalRecord], now: Date) -> SubscriptionEndingAnswer {
        var latest: SubscriptionEnding?
        var isUnknown = false
        for record in records where record.state == .subscribed {
            guard let transaction = record.transaction, let willAutoRenew = record.willAutoRenew else {
                isUnknown = true
                continue
            }
            guard !transaction.isRevoked else { continue }
            if willAutoRenew { return .notEnding }
            guard let endsAt = transaction.expirationDate, endsAt > now else { continue }
            if let latest, latest.endsAt >= endsAt { continue }
            latest = SubscriptionEnding(
                endsAt: endsAt,
                isFreeTrial: transaction.offerPaymentMode == .freeTrial,
                plan: transaction.productID.flatMap { id in
                    SubscriptionPlan.allCases.first { $0.productID == id }
                }
            )
        }
        if isUnknown { return .unknown }
        return latest.map(SubscriptionEndingAnswer.ending) ?? .notEnding
    }

    /// The rule `freeTrialRenewal()` applies to the group's status records, on their fields:
    /// `Product.SubscriptionInfo.Status` has no public initializer, so this is what the tests
    /// drive. Its "no" is the one thing that takes a queued trial reminder down, and nothing
    /// queues that reminder again.
    static func freeTrialRenewal(of records: [TrialRenewalRecord]) -> FreeTrialRenewal {
        // "No" only when every record that could be the free trial has said so. One that
        // is still subscribed but does not verify could be it, and is no answer.
        var answer = FreeTrialRenewal.wontRenew
        for record in records where record.state == .subscribed {
            guard let transaction = record.transaction else {
                answer = .unknown
                continue
            }
            guard
                !transaction.isRevoked,
                transaction.offerPaymentMode == .freeTrial
            else { continue }
            guard let willAutoRenew = record.willAutoRenew else {
                answer = .unknown
                continue
            }
            if willAutoRenew { return .willRenew }
        }
        return answer
    }

    /// One record of the subscription group's status, cut down to the fields the free-trial
    /// and subscription-ending questions read. A half that did not verify is `nil`: it could be
    /// the free trial, so it is no answer rather than a "no".
    struct TrialRenewalRecord: Sendable {

        /// The record's latest transaction: how its period was paid for, whether it was taken
        /// back, what it was for and when its period ends.
        struct LatestTransaction: Sendable {
            var offerPaymentMode: Transaction.Offer.PaymentMode?
            var isRevoked: Bool
            var productID: String? = nil
            var expirationDate: Date? = nil
        }

        var state: Product.SubscriptionInfo.RenewalState
        var transaction: LatestTransaction?
        var willAutoRenew: Bool?
    }

    /// A trial is available only when both halves hold: the product is
    /// configured with a free-trial introductory offer, and StoreKit says this
    /// Apple ID is still eligible for one. Eligibility is per subscription
    /// group and consumed once, so a lapsed subscriber gets the same product
    /// back with the same offer attached and `nil` here - the case the
    /// paywall's copy has to stop promising a trial for. The offer check comes
    /// first because `isEligibleForIntroOffer` answers "could this account take
    /// an intro offer", not "is one configured"; a product with no offer can
    /// still report an eligible account.
    private static func freeTrialDuration(for product: Product) async -> DateComponents? {
        guard
            let subscription = product.subscription,
            let offer = subscription.introductoryOffer,
            offer.paymentMode == .freeTrial,
            await subscription.isEligibleForIntroOffer
        else { return nil }

        // Present two weeks as 14 days. Months and years retain their calendar units.
        let period = offer.period
        switch period.unit {
        case .day: return DateComponents(day: period.value)
        case .week: return DateComponents(day: period.value * 7)
        case .month: return DateComponents(month: period.value)
        case .year: return DateComponents(year: period.value)
        @unknown default: return nil
        }
    }

    /// Derives the current entitlement and publishes it to the app-wide
    /// `@Shared(.iapEntitlements)` slice that features gate on.
    private func publishedEntitlement() async -> Entitlement {
        published(await Self.deriveEntitlement(lastVerified: lastVerifiedEntitlement))
    }

    /// Derives the app's single `Entitlement` from StoreKit's record of what
    /// the user currently owns. Lifetime (non-consumable) beats any
    /// subscription state. A non-premium store read falls back to the last
    /// in-process verified entitlement while that's still inside its own
    /// period (see `lastVerifiedEntitlement`). Static so the init-time
    /// updates listener can call it without capturing `self`.
    private static func deriveEntitlement(
        lastVerified: OSAllocatedUnfairLock<Entitlement?>
    ) async -> Entitlement {
        var subscriptionStatus: Entitlement.Status?

        for await result in Transaction.currentEntitlements {
            guard
                case .verified(let transaction) = result,
                let status = Self.entitlementStatus(for: transaction)
            else { continue }

            if status == .lifetime { return .lifetime }
            // One subscription entry at most: entitlements are per
            // subscription group, and both plans share the one Pixfin
            // Premium group.
            subscriptionStatus = status
        }

        let storeDerived = Entitlement(status: subscriptionStatus ?? .notSubscribed)
        guard !storeDerived.isPremium else { return storeDerived }
        if let vouched = lastVerified.withLock({ $0 }), Self.isStillValid(vouched) {
            return vouched
        }
        guard let status = await Self.statusFromSubscriptionGroup() else { return storeDerived }
        // Vouched for from here on, so a read landing inside the cooldown below cannot write
        // "not subscribed" straight over the answer this one just found.
        let entitlement = Entitlement(status: status)
        lastVerified.withLock { $0 = entitlement }
        return entitlement
    }

    /// What the subscription group's status says the reader has, for when the entitlement APIs
    /// came back empty. They were seen empty for a live subscription, on a device under Xcode's
    /// StoreKit testing: `Transaction.all` held the transaction and `status` said "Currently
    /// subscribed", while `currentEntitlements` and `currentEntitlement(for:)` returned nothing,
    /// so a paying reader was written down as not subscribed and met the paywall at their next
    /// launch.
    ///
    /// A reader who does not pay reaches this on every read, and the launch reconcile re-reads
    /// about once a second for a dozen seconds, so it asks at most once per
    /// `statusFallbackCooldown`. A read inside that window, like one StoreKit cannot answer, is
    /// no answer rather than a "no".
    private static func statusFromSubscriptionGroup() async -> Entitlement.Status? {
        let now = Date()
        let mayAsk = lastStatusFallback.withLock { last in
            if let last, now.timeIntervalSince(last) < statusFallbackCooldown { return false }
            last = now
            return true
        }
        guard mayAsk, let records = await subscriptionGroupRecords() else { return nil }
        return activeStatus(of: records, now: now)
    }

    private static let statusFallbackCooldown: TimeInterval = 5
    private static let lastStatusFallback = OSAllocatedUnfairLock<Date?>(initialState: nil)

    /// The rule `statusFromSubscriptionGroup()` applies to the group's status records, on their
    /// fields: `Status` has no public initializer, so this is what the tests drive.
    ///
    /// **Active means `.subscribed` inside its period, or `.inGracePeriod`.** Billing retry, a
    /// lapse and a revocation all grant nothing, nor does a record that did not verify or a
    /// product this version does not know. A grace period runs past the transaction's own
    /// expiry, so it is held as a subscription with no date. Of several active records, as a
    /// family-shared plan can add, the one that lasts longest wins.
    static func activeStatus(of records: [TrialRenewalRecord], now: Date) -> Entitlement.Status? {
        var best: (status: Entitlement.Status, endsAt: Date)?
        for record in records {
            guard
                let transaction = record.transaction,
                let productID = transaction.productID,
                let status = entitlementStatus(
                    productID: productID,
                    expirationDate: transaction.expirationDate,
                    offerPaymentMode: transaction.offerPaymentMode,
                    isRevoked: transaction.isRevoked
                )
            else { continue }
            if record.state == .inGracePeriod {
                return .subscribed(renewsOn: nil)
            }
            guard record.state == .subscribed else { continue }
            let endsAt = transaction.expirationDate ?? .distantFuture
            guard endsAt > now else { continue }
            if let best, best.endsAt >= endsAt { continue }
            best = (status, endsAt)
        }
        return best?.status
    }

    /// Whether a cached entitlement can still vouch for premium on its own:
    /// lifetime always; period-based states only until their date passes, so
    /// a lapsed subscription can't hide behind the cache once its period
    /// (real, or compressed by Xcode's renewal-rate acceleration) ends.
    private static func isStillValid(_ entitlement: Entitlement) -> Bool {
        switch entitlement.status {
        case .lifetime:                 return true
        case .trialActive(let until):   return until > Date()
        case .subscribed(let renewsOn): return renewsOn.map { $0 > Date() } ?? true
        case .notSubscribed:            return false
        }
    }

    /// Maps one verified transaction to the entitlement status it proves, or
    /// `nil` for transactions that grant nothing (revoked, or a product this
    /// app version doesn't know). A subscription period bought through a
    /// free intro offer reads as the trial.
    private static func entitlementStatus(for transaction: Transaction) -> Entitlement.Status? {
        entitlementStatus(
            productID: transaction.productID,
            expirationDate: transaction.expirationDate,
            offerPaymentMode: transaction.offer?.paymentMode,
            isRevoked: transaction.revocationDate != nil
        )
    }

    /// The rule `entitlementStatus(for:)` applies, on the transaction's fields: `Transaction`
    /// has no public initializer, so this is what the tests drive. It is the one place that
    /// decides whether a purchase started a free trial, and the trial reminder is queued on
    /// nothing else: a purchase read here as paid gets no reminder at all.
    static func entitlementStatus(
        productID: String,
        expirationDate: Date?,
        offerPaymentMode: Transaction.Offer.PaymentMode?,
        isRevoked: Bool
    ) -> Entitlement.Status? {
        guard
            !isRevoked,
            let plan = SubscriptionPlan.allCases.first(where: { $0.productID == productID })
        else { return nil }

        switch plan {
        case .lifetime:
            return .lifetime

        case .monthly, .yearly, .yearlyDiscount:
            guard let expiry = expirationDate else {
                return .subscribed(renewsOn: nil)
            }
            return offerPaymentMode == .freeTrial
                ? .trialActive(until: expiry)
                : .subscribed(renewsOn: expiry)
        }
    }
}

extension SubscriptionServiceImpl.TrialRenewalRecord {

    /// The fields of one status record StoreKit returned. A half that did not verify reads
    /// as `nil`, which the rule takes as no answer.
    init(_ status: Product.SubscriptionInfo.Status) {
        state = status.state
        if case .verified(let latest) = status.transaction {
            transaction = LatestTransaction(
                offerPaymentMode: latest.offer?.paymentMode,
                isRevoked: latest.revocationDate != nil,
                productID: latest.productID,
                expirationDate: latest.expirationDate
            )
        } else {
            transaction = nil
        }
        if case .verified(let renewal) = status.renewalInfo {
            willAutoRenew = renewal.willAutoRenew
        } else {
            willAutoRenew = nil
        }
    }
}

extension DependencyValues {

    public var subscriptionService: any SubscriptionService & Sendable {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }

    public enum SubscriptionServiceKey: DependencyKey {
        // Real StoreKit in every build configuration. Debug/simulator runs
        // resolve products through the scheme's StoreKit Configuration
        // (App/Pixfin.storekit); flip tiers there via purchases and
        // Xcode's Debug > StoreKit > Manage Transactions.
        public static let liveValue: any SubscriptionService & Sendable = SubscriptionServiceImpl()

        // SwiftUI previews stay off StoreKit — no .storekit configuration is
        // attached to a preview, so the real impl would just show empty/failed
        // product loads. Free tier is the state the paywall is designed
        // against.
        public static let previewValue: any SubscriptionService & Sendable = MockSubscriptionServiceFreeTier()
    }
}

public struct MockSubscriptionServiceFreeTier: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return published(.lifetime)
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return published(Entitlement(status: .trialActive(until: trialEnd)))
        case .yearlyDiscount:
            return published(specialOfferTrial())
        }
    }

    public func restorePurchases() async throws -> Entitlement { published(.notSubscribed) }
}

/// The special offer's free trial, from now: what a mock hands back for a purchase of
/// the discounted yearly plan.
private func specialOfferTrial() -> Entitlement {
    Entitlement(status: .trialActive(until: Date().addingTimeInterval(14 * 24 * 60 * 60)))
}

public struct MockSubscriptionServicePaidLifetimeTier: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.lifetime) }

    public func refreshEntitlements() async throws -> Entitlement { published(.lifetime) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // User is already paid — purchase short-circuits to the existing
        // entitlement after a brief delay so the paywall flow still
        // animates plausibly during dev.
        try await Task.sleep(for: .seconds(1))
        return published(.lifetime)
    }

    public func restorePurchases() async throws -> Entitlement { published(.lifetime) }
}

public struct MockSubscriptionServicePaidYearlyTier: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        published(Self.yearlyEntitlement())
    }

    public func refreshEntitlements() async throws -> Entitlement {
        published(Self.yearlyEntitlement())
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade — purchasing a different tier swaps
        // the entitlement in place after the usual dev-animation delay.
        // (Real StoreKit would also handle proration; mock doesn't need to.)
        try await Task.sleep(for: .seconds(1))
        return published(Self.entitlement(for: plan))
    }

    public func restorePurchases() async throws -> Entitlement {
        published(Self.yearlyEntitlement())
    }

    /// Yearly subscription with a renewal date ~365 days out — fresh each
    /// call so the Settings row's "Renews [date]" copy always reads as a
    /// future date during long dev sessions.
    private static func yearlyEntitlement() -> Entitlement {
        let renewsOn = Date().addingTimeInterval(365 * 24 * 60 * 60)
        return Entitlement(status: .subscribed(renewsOn: renewsOn))
    }

    private static func entitlement(for plan: SubscriptionPlan) -> Entitlement {
        switch plan {
        case .lifetime:                return .lifetime
        case .yearly, .yearlyDiscount: return yearlyEntitlement()
        case .monthly:
            let renewsOn = Date().addingTimeInterval(30 * 24 * 60 * 60)
            return Entitlement(status: .subscribed(renewsOn: renewsOn))
        }
    }
}

public struct MockSubscriptionServicePaidMonthlyTier: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        published(Self.monthlyEntitlement())
    }

    public func refreshEntitlements() async throws -> Entitlement {
        published(Self.monthlyEntitlement())
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade path — monthly → yearly is the most
        // valuable conversion the live paywall would route through here.
        try await Task.sleep(for: .seconds(1))
        return published(Self.entitlement(for: plan))
    }

    public func restorePurchases() async throws -> Entitlement {
        published(Self.monthlyEntitlement())
    }

    /// Monthly subscription with a renewal date ~30 days out — fresh each
    /// call so the Settings row's "Renews [date]" copy reads as a future
    /// date during long dev sessions.
    private static func monthlyEntitlement() -> Entitlement {
        let renewsOn = Date().addingTimeInterval(30 * 24 * 60 * 60)
        return Entitlement(status: .subscribed(renewsOn: renewsOn))
    }

    private static func entitlement(for plan: SubscriptionPlan) -> Entitlement {
        switch plan {
        case .lifetime: return .lifetime
        case .monthly:  return monthlyEntitlement()
        case .yearly, .yearlyDiscount:
            let renewsOn = Date().addingTimeInterval(365 * 24 * 60 * 60)
            return Entitlement(status: .subscribed(renewsOn: renewsOn))
        }
    }
}

/// Starts free, but "Restore Purchases" recovers a premium (lifetime) entitlement in-process —
/// models a prior purchase made on another device. Drives the paywall restore-success path
/// (a premium restore publishes the entitlement → the paywall dismisses). `currentEntitlement`
/// resolves to free so the run begins un-entitled. XCUITest-only (the `restorePremiumSubscriptionMock`
/// launch flag); `purchase` also grants premium so the mock stays internally consistent.
public struct MockSubscriptionServiceRestoreToPremium: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return published(.lifetime)
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return published(Entitlement(status: .trialActive(until: trialEnd)))
        case .yearlyDiscount:
            return published(specialOfferTrial())
        }
    }

    public func restorePurchases() async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        return published(.lifetime)
    }
}

/// `purchase` and `restorePurchases` always throw a generic failure — drives the paywall
/// purchase-failure path (the error message renders and the sheet stays presented). `.unknown`
/// (not `.cancelled` / `.pending`) routes to the generic "purchase failed" copy and does NOT
/// dismiss. XCUITest-only (the `failingPurchaseSubscriptionMock` launch flag).
public struct MockSubscriptionServiceFailingPurchase: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        throw SubscriptionError.unknown
    }

    public func restorePurchases() async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        throw SubscriptionError.unknown
    }
}

/// A free trial the reader has cancelled, still running, 55 hours from its end - the state the
/// tank's resubscribe banner is drawn in. Claiming the special offer resubscribes: the
/// subscription renews from then on and nothing is ending. Every other purchase is cancelled.
/// XCUITest-only (the `cancelledTrialSubscriptionMock` launch flag).
public struct MockSubscriptionServiceCancelledTrial: SubscriptionService {

    /// When the cancelled week ends: fixed once per process, so every read agrees.
    public static let trialEnd = Date().addingTimeInterval(55 * 3_600 + 57 * 60 + 2)

    /// Whether the special offer has been claimed in this process.
    private static let resubscribed = OSAllocatedUnfairLock(initialState: false)

    public init() {}

    private var entitlement: Entitlement {
        Self.resubscribed.withLock { $0 }
            ? Entitlement(status: .subscribed(renewsOn: Self.trialEnd))
            : Entitlement(status: .trialActive(until: Self.trialEnd))
    }

    public func currentEntitlement() async -> Entitlement { published(entitlement) }

    public func refreshEntitlements() async throws -> Entitlement { published(entitlement) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        guard plan == .yearlyDiscount else { throw SubscriptionError.cancelled }
        Self.resubscribed.withLock { $0 = true }
        publishedEnding(nil)
        return published(entitlement)
    }

    public func restorePurchases() async throws -> Entitlement { published(entitlement) }

    public func reconcileAtLaunch() async {
        published(entitlement)
        await refreshSubscriptionEnding()
        markEntitlementResolved()
    }

    public func refreshSubscriptionEnding() async {
        publishedEnding(
            Self.resubscribed.withLock { $0 }
                ? nil
                : SubscriptionEnding(endsAt: Self.trialEnd, isFreeTrial: true, plan: .yearly)
        )
    }
}

/// Cancels purchases without a StoreKit dialog, as a reader backing out of Apple's sheet
/// does - which is what opens the special offer. Optionally completes the offer's own
/// purchase, so UI tests can prove that claiming the offer buys the discounted yearly plan
/// and unlocks premium. Every other plan always cancels.
public struct MockSubscriptionServiceCancelledPurchase: SubscriptionService {

    private let specialOfferPurchaseSucceeds: Bool

    public init(specialOfferPurchaseSucceeds: Bool = false) {
        self.specialOfferPurchaseSucceeds = specialOfferPurchaseSucceeds
    }

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        guard specialOfferPurchaseSucceeds, plan == .yearlyDiscount else {
            throw SubscriptionError.cancelled
        }
        return published(specialOfferTrial())
    }

    public func restorePurchases() async throws -> Entitlement { published(.notSubscribed) }
}

/// Free-tier entitlement, but the StoreKit price fetch ALWAYS fails — drives the paywall
/// price-load failure path: the tap-to-retry control surfaces, and a re-fetch keeps failing, so
/// the control returns and the sheet is never dismissed by a price-load error. XCUITest-only (the
/// `failingProductLoadSubscriptionMock` launch flag).
///
/// Deliberately ALWAYS fails rather than "fails once then succeeds": the paywall's load effect
/// (`.onLoad` → `.task`) can run more than once during sheet presentation, so a one-shot mock can
/// silently recover before the test observes the failure. Recovery on a succeeding re-fetch is
/// covered deterministically by the `PaywallFeature` reducer test instead.
public struct MockSubscriptionServiceFailingProductLoad: SubscriptionService {

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return published(.lifetime)
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return published(Entitlement(status: .trialActive(until: trialEnd)))
        case .yearlyDiscount:
            return published(specialOfferTrial())
        }
    }

    public func restorePurchases() async throws -> Entitlement { published(.notSubscribed) }

    public func products() async throws -> [SubscriptionProductInfo] {
        throw SubscriptionError.productNotFound
    }
}

extension StoreKitFailure {

    /// The failure a StoreKit error stands for, or nil when the error is not
    /// StoreKit's or is a thrown `userCancelled`. Lives here rather than in `Models` because only this target
    /// imports StoreKit. A case StoreKit adds later lands in its type's own
    /// `…Unknown` bucket rather than in the app-wide `unknown`.
    init?(_ error: any Error) {
        if let error = error as? StoreKitError {
            switch error {
            case .networkError:             self = .networkError
            case .systemError:              self = .systemError
            case .notAvailableInStorefront: self = .notAvailableInStorefront
            case .notEntitled:              self = .notEntitled
            case .unsupported:              self = .unsupported
            case .invalidPresentationContext: self = .invalidPresentationContext
            case .unknown:                  self = .storeKitUnknown
            // Not a failure of this kind: it has its own `SubscriptionError`,
            // `storeKitCancelled`, which `classified(_:)` produces.
            case .userCancelled:            return nil
            @unknown default:               self = .storeKitUnknown
            }
            return
        }
        if let error = error as? Product.PurchaseError {
            switch error {
            case .invalidQuantity:          self = .invalidQuantity
            case .productUnavailable:       self = .productUnavailable
            case .purchaseNotAllowed:       self = .purchaseNotAllowed
            case .ineligibleForOffer:       self = .ineligibleForOffer
            case .invalidOfferIdentifier:   self = .invalidOfferIdentifier
            case .invalidOfferPrice:        self = .invalidOfferPrice
            case .invalidOfferSignature:    self = .invalidOfferSignature
            case .missingOfferParameters:   self = .missingOfferParameters
            case .paymentMethodBindingConfigurationRequired:
                self = .paymentMethodBindingConfigurationRequired
            @unknown default:               self = .purchaseUnknown
            }
            return
        }
        return nil
    }
}
