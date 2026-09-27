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
/// **The tank-completion push is unaffected.** That one is gated at *schedule*
/// time on the app being backgrounded, so it is never queued while the app is
/// active — a milestone the user is watching gets the in-scene bloom instead of
/// a banner. This delegate only changes what happens to notifications that were
/// already scheduled and come due, which in practice means walk reminders and the
/// trial reminder.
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
/// Pixfin schedules two kinds: the walk reminders the user sets, and the one
/// trial reminder a free week's purchase queues. The `milestone` case went with
/// the tank-completion push: that push could only ever fire from a backgrounded
/// process, and the case it existed for - a tank finishing while the app is dead
/// - is the one iOS is least willing to relaunch for, so it was removed rather
/// than left promising something it could not deliver. Historical
/// `push_kind: milestone` rows keep their meaning; nothing emits that value now.
public enum PushNotificationKind: String, Sendable, Hashable, CaseIterable {
    case walkReminder = "walk_reminder"
    /// A water reminder, which walk reminders replaced. Nothing schedules one any
    /// more - the first launch after the update clears them - but one already
    /// delivered can still sit in Notification Centre and be tapped days later,
    /// and it should be counted as what it was rather than as a walk reminder or
    /// as `other`. Older rows carry this value and mean exactly this.
    case waterReminder = "water_reminder"
    /// The reminder a free week's purchase queues for two days before the charge.
    /// A tap on it opens the tank, like a walk reminder's: the subscription it
    /// mentions is managed in Apple's own settings, not on any screen in the app.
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
