import Foundation
import UserNotifications

/// Owns Pixfin's `UNUserNotificationCenterDelegate` — two jobs, both of which
/// iOS simply does not perform without a delegate installed: presenting a
/// notification that comes due while the app is on screen, and reporting that
/// one was tapped.
///
/// Without a `UNUserNotificationCenterDelegate`, iOS silently drops any
/// notification that fires while the app is active — so a water reminder due at
/// 14:00 simply never appears if the user happens to have Pixfin open, and
/// nothing surfaces the miss. Installing this delegate opts delivered
/// notifications into a banner regardless of app state.
///
/// **The tank-completion push is unaffected.** That one is gated at *schedule*
/// time on the app being backgrounded, so it is never queued while the app is
/// active — a milestone the user is watching gets the in-scene bloom instead of
/// a banner. This delegate only changes what happens to notifications that were
/// already scheduled and come due, which in practice means water reminders.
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
/// The two kinds answer different questions and must not be pooled: the
/// milestone push is a one-shot celebration the app fires only when it is
/// backgrounded, while reminders are a recurring nudge the user configured.
/// "Do pushes bring people back?" has a different answer for each.
public enum PushNotificationKind: String, Sendable, Hashable, CaseIterable {
    case milestone
    case waterReminder = "water_reminder"
    /// Something scheduled outside the two known prefixes. Should not occur
    /// today; exists so an unrecognised identifier is visible as one bucket
    /// rather than silently counted as a milestone.
    case other

    public init(identifier: String) {
        if identifier.hasPrefix(NotificationsServiceImpl.milestoneIdentifierPrefix) {
            self = .milestone
        } else if identifier.hasPrefix(NotificationsServiceImpl.reminderIdentifierPrefix) {
            self = .waterReminder
        } else {
            self = .other
        }
    }
}
