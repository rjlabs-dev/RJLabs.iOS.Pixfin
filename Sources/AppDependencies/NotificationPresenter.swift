import Foundation
import UserNotifications

/// Owns Pixfin's `UNUserNotificationCenterDelegate` — two jobs, both of which
/// iOS simply does not perform without a delegate installed: presenting a
/// notification that comes due while the app is on screen, and reporting that
/// one was tapped.
///
/// Without a `UNUserNotificationCenterDelegate`, iOS silently drops any
/// notification that fires while the app is active — so a walk reminder due at
/// 14:00 simply never appears if the user happens to have Pixfin open, and
/// nothing surfaces the miss. Installing this delegate opts delivered
/// notifications into a banner regardless of app state.
///
/// Not `@MainActor`: `UNUserNotificationCenterDelegate`'s requirements are
/// `@objc` and nonisolated, so a main-actor class cannot witness them. Neither
/// callback touches main-actor state — one returns presentation options, the
/// other yields into an `AsyncStream`, which is safe from any isolation.
public final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {

    /// `UNUserNotificationCenter` holds its delegate weakly, so the instance has
    /// to outlive `install()`.
    private static let shared = NotificationPresenter()

    /// Taps, in arrival order, as the kind of notification that was opened.
    ///
    /// Created eagerly at type-load rather than when a consumer attaches, and
    /// buffered, because the ordering is genuinely against us: tapping a
    /// notification is often what LAUNCHES the app, so iOS delivers the tap
    /// during startup — before the feature tree exists to subscribe. A stream
    /// built on demand would drop precisely the taps most worth counting.
    private static let taps = AsyncStream<PushNotificationKind>.makeStream(
        bufferingPolicy: .bufferingNewest(8)
    )

    /// Single-consumer (`AppFeature`, once per process at launch).
    public static var openedNotifications: AsyncStream<PushNotificationKind> { taps.stream }

    /// Call once at launch, before any notification can come due.
    public static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // `.list` keeps it in Notification Centre after the banner auto-dismisses,
        // so a reminder isn't lost if the user looks away.
        completionHandler([.banner, .sound, .list])
    }

    /// The user tapped a notification (or acted on it). Without this callback
    /// iOS tells nobody, which left the whole re-engagement loop half-measured:
    /// the app knew it had scheduled a push and never whether one worked.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        Self.taps.continuation.yield(PushNotificationKind(identifier: identifier))
        completionHandler()
    }
}

/// Which of Pixfin's notifications a tap came from, derived from the request
/// identifier the scheduler stamped it with.
///
/// Pixfin schedules two kinds: the walk reminders the user sets, and the one trial reminder a
/// free trial's purchase queues for the day the paywall's reminder page offered. Historical
/// water-reminder taps retain their kind.
public enum PushNotificationKind: String, Sendable, Hashable, CaseIterable {
    case walkReminder = "walk_reminder"
    /// A water reminder, which walk reminders replaced. Nothing schedules one any
    /// more - the first launch after the update clears them - but one already
    /// delivered can still sit in Notification Centre and be tapped days later,
    /// and it should be counted as what it was rather than as a walk reminder or
    /// as `other`. Older rows carry this value and mean exactly this.
    case waterReminder = "water_reminder"
    /// The reminder a free trial's purchase queues for two or three days before the charge, the
    /// day the reader picked on the paywall's reminder page. A tap on it opens the tank, like a
    /// walk reminder's: the subscription it mentions is managed in Apple's own settings, not on
    /// any screen in the app. Rows from before 2026-10-25 carry it too, for the free week's
    /// reminder that came two days before its end.
    ///
    /// TODO: Remove with `TrialReminder`: nothing queues a trial reminder since the paywall's
    /// reminder page went (2026-11-20), and this only counts the ones older builds queued.
    case trialReminder = "trial_reminder"
    /// Something scheduled outside the known prefixes. Should not occur today;
    /// exists so an unrecognised identifier is visible as its own bucket rather
    /// than silently counted as a reminder.
    case other

    public init(identifier: String) {
        if identifier.hasPrefix(NotificationsServiceImpl.reminderIdentifierPrefix) {
            self = .walkReminder
        } else if NotificationsServiceImpl.legacyReminderIdentifierPrefixes.contains(where: {
            identifier.hasPrefix($0)
        }) {
            self = .waterReminder
        } else if identifier.hasPrefix(NotificationsServiceImpl.trialReminderIdentifierPrefix) {
            self = .trialReminder
        } else {
            self = .other
        }
    }
}
