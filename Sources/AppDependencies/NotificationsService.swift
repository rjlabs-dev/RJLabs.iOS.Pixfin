import Dependencies
import Foundation
import Models
import UserNotifications

/// The app-facing notification authorization state, collapsed to the three cases
/// the walk-reminders card needs to pick a CTA: prompt (`.notDetermined`), route the
/// user to iOS Settings (`.denied` - the system silently no-ops `requestAuthorization()`
/// once denied), or get out of the way (`.authorized`).
public enum NotificationAuthorization: Sendable, Hashable {
    case notDetermined
    case denied
    case authorized
}

public protocol NotificationsService: Sendable {
    func requestAuthorization() async throws -> Bool
    func isAuthorized() async -> Bool
    /// The current authorization state, three-valued. `isAuthorized()` only answers
    /// yes/no; this distinguishes "never asked" (can still prompt) from "denied"
    /// (must send the user to iOS Settings — `requestAuthorization()` would no-op).
    func authorizationStatus() async -> NotificationAuthorization
    func scheduleReminders(
        _ reminders: [WalkReminder],
        title: String,
        body: String
    ) async throws
    func cancelAllReminders() async

    /// Queues the trial reminder, the one push a free week's reader is promised before the
    /// charge: a single notification at `date`, never repeating, replacing any trial reminder
    /// already queued.
    ///
    /// **Its own identifier prefix, kept apart from the walk reminders'**
    /// (`NotificationsServiceImpl.trialReminderIdentifierPrefix`), because a walk-reminder
    /// re-schedule cancels everything stamped with theirs - and launch, the tank and the
    /// reminders sheet all re-schedule. A trial reminder under that prefix would be removed
    /// the first time any of them ran, days before it was due.
    func scheduleTrialReminder(at date: Date, title: String, body: String) async throws
    /// Whether a trial reminder is queued and still to come.
    func hasPendingTrialReminder() async -> Bool
    /// Takes the queued trial reminder down, if there is one.
    func cancelTrialReminder() async
}

public extension NotificationsService {
    /// Default for conformances that only model a yes/no (most test stubs): treats
    /// authorized as `.authorized` and everything else as `.notDetermined`. The live
    /// impl and the DEBUG mock override this to surface the real `.denied` state —
    /// the case that makes the reminders card route to iOS Settings instead of a
    /// no-op prompt.
    func authorizationStatus() async -> NotificationAuthorization {
        await isAuthorized() ? .authorized : .notDetermined
    }

    /// Defaults for the conformances that model walk reminders only - the test stubs of every
    /// feature but the paywall, which is the one thing that queues a trial reminder. The live
    /// impl, the DEBUG mock and `AppTesting`'s stubs implement all three.
    func scheduleTrialReminder(at date: Date, title: String, body: String) async throws {}
    func hasPendingTrialReminder() async -> Bool { false }
    func cancelTrialReminder() async {}
}

public struct NotificationsServiceImpl: NotificationsService {

    /// Prefix used on every walk-reminder request identifier so we only clear
    /// our own pending requests on re-schedule, never anything else the app
    /// might queue up later.
    ///
    /// New with walk reminders rather than inherited from the water reminders they
    /// replaced, because the prefix is also how a tap is classified
    /// (`PushNotificationKind`): a walk reminder stamped with the water prefix would be
    /// reported as a water reminder being opened.
    public static let reminderIdentifierPrefix = "pixfin.walk-reminder."

    /// Prefixes this app has stamped reminders with before, which a re-schedule still
    /// clears. A water reminder queued by an older build repeats forever on its own
    /// calendar trigger, so without this the first launch after the update would add the
    /// walk reminder beside it and the user would get both, at the same minute, for as
    /// long as the app is installed.
    public static let legacyReminderIdentifierPrefixes = ["pixfin.water-reminder."]

    /// Prefix on the trial reminder's request identifier - see `scheduleTrialReminder`.
    ///
    /// **Never listed with the walk reminders' prefixes**, in `legacyReminderIdentifierPrefixes`
    /// or anywhere else `cancelAllReminders()` reads, and never one that starts with theirs:
    /// a walk-reminder re-schedule runs on every launch that has reminders set, so a trial
    /// reminder it could match would never survive to fire. The prefix is also how a tap on
    /// it is classified (`PushNotificationKind.trialReminder`).
    public static let trialReminderIdentifierPrefix = "pixfin.trial-reminder."

    /// The trial reminder's whole identifier. Fixed rather than unique, so queueing one
    /// replaces whatever the same identifier already held: there is only ever one free week
    /// to warn about.
    static let trialReminderIdentifier = trialReminderIdentifierPrefix + "yearly"

    public init() {}

    public func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    public func isAuthorized() async -> Bool {
        await authorizationStatus() == .authorized
    }

    public func authorizationStatus() async -> NotificationAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    public func scheduleReminders(
        _ reminders: [WalkReminder],
        title: String,
        body: String
    ) async throws {
        let center = UNUserNotificationCenter.current()
        await cancelAllReminders()

        for reminder in reminders where reminder.isEnabled {
            var components = DateComponents()
            components.hour = reminder.hour
            components.minute = reminder.minute

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: components,
                repeats: true
            )

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: Self.reminderIdentifierPrefix + reminder.id.uuidString,
                content: content,
                trigger: trigger
            )
            try await center.add(request)
        }
    }

    public func cancelAllReminders() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let prefixes = [Self.reminderIdentifierPrefix] + Self.legacyReminderIdentifierPrefixes
        let ids = pending
            .map(\.identifier)
            .filter { identifier in prefixes.contains { identifier.hasPrefix($0) } }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Queued whatever the permission, as a walk reminder is: `add` succeeds for an app the
    /// user has declined and the request simply never shows, and one queued before the
    /// permission is granted is shown if it is on by the time the request comes due. The
    /// caller reads the permission for itself where it needs to say which it was.
    ///
    /// A calendar trigger rather than an interval, so the reminder keeps to the reader's walk
    /// time on the day it falls, wherever they are by then.
    public func scheduleTrialReminder(at date: Date, title: String, body: String) async throws {
        await cancelTrialReminder()

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: date
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: Self.trialReminderIdentifier,
            content: content,
            trigger: trigger
        )
        try await UNUserNotificationCenter.current().add(request)
    }

    public func hasPendingTrialReminder() async -> Bool {
        await UNUserNotificationCenter.current().pendingNotificationRequests().contains {
            $0.identifier.hasPrefix(Self.trialReminderIdentifierPrefix)
        }
    }

    public func cancelTrialReminder() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.trialReminderIdentifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

// MARK: - Mock (in-memory, no UNUserNotificationCenter / no system prompt)

/// In-memory `NotificationsService` for development and UI tests. Never touches
/// `UNUserNotificationCenter`, so `requestAuthorization()` returns `true`
/// immediately with no system permission dialog, and scheduling is a no-op.
/// Used as the DEBUG `liveValue` (mirroring `MockHealthKitService`) so the
/// walk-reminders permission flow is deterministic in dev + UI tests - the real
/// dialog's outcome otherwise depends on system TCC state that `clearState`
/// can't reset. Release compiles the real `UNUserNotificationCenter`-backed impl.
public struct MockNotificationsService: NotificationsService {

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool {
        await authorizationStatus() == .authorized
    }

    /// Three-state for UI tests. `.denied` when the `denyPermissions` flag is set (the
    /// Settings "Disabled" row and the walk-reminders "Open Settings" card);
    /// `.notDetermined` when the `notificationsNotDetermined` flag is set (the
    /// walk-reminders "Allow" prompt path); `.authorized` by default (dev + the
    /// Settings "Enabled" row). Raw keys mirror `UITestLaunchArgument` (this target
    /// can't import `SharedUI`), so keep the strings in sync.
    ///
    /// Two surfaces request this permission: the walk-reminders schedule, and onboarding's
    /// reminders page, for the reminder the reader has just set on the page before it.
    public func authorizationStatus() async -> NotificationAuthorization {
        if UserDefaults.standard.bool(forKey: "uitest-deny-permissions") { return .denied }
        if UserDefaults.standard.bool(forKey: "uitest-notifications-not-determined") { return .notDetermined }
        return .authorized
    }

    public func scheduleReminders(
        _ reminders: [WalkReminder],
        title: String,
        body: String
    ) async throws {}

    public func cancelAllReminders() async {}

    /// Queues nothing, as the walk reminders queue nothing, and so reports nothing queued: a
    /// Debug build never shows the trial reminder, and the launch check never finds one to take
    /// down.
    public func scheduleTrialReminder(at date: Date, title: String, body: String) async throws {}

    public func hasPendingTrialReminder() async -> Bool { false }

    public func cancelTrialReminder() async {}
}

extension DependencyValues {

    public var notificationsService: any NotificationsService & Sendable {
        get { self[NotificationsServiceKey.self] }
        set { self[NotificationsServiceKey.self] = newValue }
    }

    public enum NotificationsServiceKey: DependencyKey {
        #if DEBUG
        // Dev: fully in-memory, no UNUserNotificationCenter, no system permission
        // dialog. Mirrors the HealthKit mock so the walk-reminders permission flow is
        // deterministic in dev + UI tests. Release builds compile the real impl.
        public static let liveValue: any NotificationsService & Sendable = MockNotificationsService()
        #else
        public static let liveValue: any NotificationsService & Sendable = NotificationsServiceImpl()
        #endif
    }
}
