import Foundation
import UserNotifications

/// Lets notifications appear while Pixfin is on screen.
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
/// `@objc` and nonisolated, so a main-actor class cannot witness them. Nothing
/// here touches main-actor state — the callback only returns options.
public final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {

    /// `UNUserNotificationCenter` holds its delegate weakly, so the instance has
    /// to outlive `install()`.
    private static let shared = NotificationPresenter()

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
}
