import Foundation
import Models
import os
import Testing

@testable import AppDependencies

/// `SubscriptionServiceImpl.runLaunchReconcile` — the launch entitlement
/// reconcile that waits out StoreKit's fresh-install sync lag. The live method
/// reads `Transaction.currentEntitlements` (no test seam), so these drive the
/// extracted orchestration directly with a scripted store and an instant clock.
struct SubscriptionServiceLaunchReconcileTests {

    @Test("fresh install: empty reads before sync publish nothing, then Lifetime once StoreKit catches up — no Free flash")
    func waitsOutFreshInstallSyncLag() async {
        // Two empty reads (the pre-sync window), then the synced Lifetime.
        let reads = OSAllocatedUnfairLock<[Entitlement]>(
            initialState: [.notSubscribed, .notSubscribed, .lifetime]
        )
        let published = OSAllocatedUnfairLock<[Entitlement]>(initialState: [])
        let sleeps = OSAllocatedUnfairLock(initialState: 0)

        await SubscriptionServiceImpl.runLaunchReconcile(
            derive: { reads.withLock { $0.isEmpty ? .lifetime : $0.removeFirst() } },
            publish: { ent in published.withLock { $0.append(ent) } },
            backoff: [.zero, .zero, .zero, .zero],
            sleep: { _ in sleeps.withLock { $0 += 1 } }
        )

        // Only Lifetime is published — the two pre-sync empty reads never flash Free.
        #expect(published.withLock { $0 } == [.lifetime])
        // Re-read after the 1st and 2nd empty reads; stopped on the Lifetime read.
        #expect(sleeps.withLock { $0 } == 2)
    }

    @Test("already-synced install: first read is premium, published immediately with no backoff")
    func syncedPremiumResolvesImmediately() async {
        let published = OSAllocatedUnfairLock<[Entitlement]>(initialState: [])
        let sleeps = OSAllocatedUnfairLock(initialState: 0)

        await SubscriptionServiceImpl.runLaunchReconcile(
            derive: { .lifetime },
            publish: { ent in published.withLock { $0.append(ent) } },
            backoff: [.zero, .zero],
            sleep: { _ in sleeps.withLock { $0 += 1 } }
        )

        #expect(published.withLock { $0 } == [.lifetime])
        #expect(sleeps.withLock { $0 } == 0)
    }

    @Test("genuinely free: every read empty — commits notSubscribed once after exhausting the backoff")
    func freeUserExhaustsBackoffThenCommitsFree() async {
        let published = OSAllocatedUnfairLock<[Entitlement]>(initialState: [])
        let sleeps = OSAllocatedUnfairLock(initialState: 0)
        let backoff: [Duration] = [.zero, .zero, .zero]

        await SubscriptionServiceImpl.runLaunchReconcile(
            derive: { .notSubscribed },
            publish: { ent in published.withLock { $0.append(ent) } },
            backoff: backoff,
            sleep: { _ in sleeps.withLock { $0 += 1 } }
        )

        // Published exactly once (the final commit), never mid-backoff.
        #expect(published.withLock { $0 } == [.notSubscribed])
        #expect(sleeps.withLock { $0 } == backoff.count)
    }
}
