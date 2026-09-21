import Dependencies
import Foundation
import Models
import UserNotifications

/// The app-facing notification authorization state, collapsed to the three cases
/// the water-reminders card needs to pick a CTA: prompt (`.notDetermined`), route the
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
        _ reminders: [WaterReminder],
        title: String,
        body: String
    ) async throws
    func cancelAllReminders() async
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
}

public struct NotificationsServiceImpl: NotificationsService {

    /// Prefix used on every water-reminder request identifier so we only clear
    /// our own pending requests on re-schedule, never anything else the app
    /// might queue up later.
    public static let reminderIdentifierPrefix = "pixfin.water-reminder."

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
        _ reminders: [WaterReminder],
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
        let ids = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.reminderIdentifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

// MARK: - Mock (in-memory, no UNUserNotificationCenter / no system prompt)

/// In-memory `NotificationsService` for development and UI tests. Never touches
/// `UNUserNotificationCenter`, so `requestAuthorization()` returns `true`
/// immediately with no system permission dialog, and scheduling is a no-op.
/// Used as the DEBUG `liveValue` (mirroring `MockHealthKitService`) so the
/// water-reminders permission flow is deterministic in dev + UI tests - the real
/// dialog's outcome otherwise depends on system TCC state that `clearState`
/// can't reset. Release compiles the real `UNUserNotificationCenter`-backed impl.
public struct MockNotificationsService: NotificationsService {

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool {
        await authorizationStatus() == .authorized
    }

    /// Three-state for UI tests. `.denied` when the `denyPermissions` flag is set (the
    /// Settings "Disabled" row and the water-reminders "Open Settings" card);
    /// `.notDetermined` when the `notificationsNotDetermined` flag is set (the
    /// water-reminders "Allow" prompt path); `.authorized` by default (dev + the
    /// Settings "Enabled" row). Raw keys mirror `UITestLaunchArgument` (this target
    /// can't import `SharedUI`), so keep the strings in sync.
    ///
    /// The water-reminders schedule is the only surface that still requests this
    /// permission: onboarding's notifications page went with the tank-completion push.
    public func authorizationStatus() async -> NotificationAuthorization {
        if UserDefaults.standard.bool(forKey: "uitest-deny-permissions") { return .denied }
        if UserDefaults.standard.bool(forKey: "uitest-notifications-not-determined") { return .notDetermined }
        return .authorized
    }

    public func scheduleReminders(
        _ reminders: [WaterReminder],
        title: String,
        body: String
    ) async throws {}

    public func cancelAllReminders() async {}
}

extension DependencyValues {

    public var notificationsService: any NotificationsService & Sendable {
        get { self[NotificationsServiceKey.self] }
        set { self[NotificationsServiceKey.self] = newValue }
    }

    public enum NotificationsServiceKey: DependencyKey {
        #if DEBUG
        // Dev: fully in-memory, no UNUserNotificationCenter, no system permission
        // dialog. Mirrors the HealthKit mock so the water-reminders permission flow is
        // deterministic in dev + UI tests. Release builds compile the real impl.
        public static let liveValue: any NotificationsService & Sendable = MockNotificationsService()
        #else
        public static let liveValue: any NotificationsService & Sendable = NotificationsServiceImpl()
        #endif
    }
}
