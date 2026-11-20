import AppDependencies
import Foundation

/// What is left of the free trial's reminder: taking down one that an older build queued.
///
/// Builds up to 3.5.0 asked on the paywall's reminder page how long before the yearly plan's free
/// trial ends the reader wanted reminding - two or three days - and the purchase that started the
/// trial queued that reminder as a scheduled local notification under
/// `NotificationsServiceImpl.trialReminderIdentifierPrefix`. The page went with the tour's paywall
/// on 2026-11-20 and nothing queues one any more. A reminder already queued survives the update -
/// the notification daemon owns it, with its words baked in - so a reader part-way through their
/// trial still gets it, and this keeps the launch check that takes it down once the trial will not
/// renew.
///
/// TODO: Remove once every trial started on a build that queued the reminder is over (its 14 days
/// from the last such build's release, plus the time stragglers take to update): this file, its
/// call in `AppLaunch`, `NotificationsService`'s `hasPendingTrialReminder()` /
/// `cancelTrialReminder()`, and `TrialReminderTests`. Keep the `pixfin.trial-reminder.` prefix's
/// tap classification (`PushNotificationKind.trialReminder`) until then too.
public enum TrialReminder {

    /// Takes the queued reminder down when there is nothing left for it to warn about: the free
    /// trial was cancelled, refunded or is over. Run on every launch.
    ///
    /// **Only a definite "no" takes it down.** The reminder was promised on a page the reader
    /// saw, so an answer StoreKit could not give - offline, or a record that did not verify -
    /// leaves it where it is: a reminder about a trial the reader has already cancelled costs a
    /// moment's reading, and one missing from a trial they have not costs the charge.
    ///
    /// Asks StoreKit only when a reminder is queued, which on almost every launch it is not.
    public static func withdrawIfObsolete(
        notificationsService: any NotificationsService,
        subscriptionService: any SubscriptionService
    ) async {
        guard await notificationsService.hasPendingTrialReminder() else { return }
        guard await subscriptionService.freeTrialRenewal() == .wontRenew else { return }
        await notificationsService.cancelTrialReminder()
    }
}
