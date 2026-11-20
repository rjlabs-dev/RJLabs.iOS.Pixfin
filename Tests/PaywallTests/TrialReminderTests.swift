import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Paywall

/// The trial reminder's withdrawal at launch: all that is left of it since the paywall stopped
/// queueing one, for the reminders older builds queued.
///
/// TODO: Remove with `TrialReminder` once no reminder an older build queued can still be pending.
struct TrialReminderTests {

    // MARK: - Taken down at launch

    /// Almost every launch has no reminder queued, and those never ask StoreKit anything: the
    /// unimplemented subscription service fails the test if they do.
    @Test("with no reminder queued, launch asks StoreKit nothing")
    func nothingQueuedAsksNothing() async {
        let notifications = QueuedReminder(pending: false)

        await TrialReminder.withdrawIfObsolete(
            notificationsService: notifications,
            subscriptionService: UnimplementedSubscriptionService()
        )

        #expect(notifications.cancelled.value == 0)
    }

    /// Only a definite "no" takes it down: a trial that will renew still needs its warning, and
    /// an answer StoreKit could not give leaves the promise standing.
    @Test("a queued reminder comes down only when the free trial will not renew",
          arguments: [FreeTrialRenewal.willRenew, .unknown, .wontRenew])
    func queuedReminderFollowsTheRenewal(renewal: FreeTrialRenewal) async {
        let notifications = QueuedReminder(pending: true)
        let subscriptions = RenewalAnswer(renewal: renewal)

        await TrialReminder.withdrawIfObsolete(
            notificationsService: notifications,
            subscriptionService: subscriptions
        )

        #expect(subscriptions.reads.value == 1)
        #expect(notifications.cancelled.value == (renewal == .wontRenew ? 1 : 0))
    }
}

/// Says whether a trial reminder is queued and counts the times it is taken down - the only
/// two calls the launch withdrawal makes.
private struct QueuedReminder: NotificationsService {

    let pending: Bool
    let cancelled = LockIsolated(0)

    func requestAuthorization() async throws -> Bool {
        Issue.record("The launch withdrawal never asks for notifications")
        return false
    }

    func isAuthorized() async -> Bool { true }

    func authorizationStatus() async -> NotificationAuthorization { .authorized }

    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        Issue.record("The launch withdrawal never queues walk reminders")
    }

    func cancelAllReminders() async {
        Issue.record("The launch withdrawal never touches the walk reminders")
    }

    func hasPendingTrialReminder() async -> Bool { pending }

    func cancelTrialReminder() async {
        cancelled.withValue { $0 += 1 }
    }
}

/// Answers whether the free trial will renew, and counts the times it is asked.
private struct RenewalAnswer: SubscriptionService {

    let renewal: FreeTrialRenewal
    let reads = LockIsolated(0)

    func currentEntitlement() async -> Entitlement { .notSubscribed }

    func refreshEntitlements() async throws -> Entitlement { .notSubscribed }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement { .notSubscribed }

    func freeTrialRenewal() async -> FreeTrialRenewal {
        reads.withValue { $0 += 1 }
        return renewal
    }
}
