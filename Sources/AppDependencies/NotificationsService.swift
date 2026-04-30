import Dependencies
import Foundation
import Models
import UserNotifications

public protocol NotificationsService: Sendable {
    func requestAuthorization() async throws -> Bool
    func isAuthorized() async -> Bool
    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws
    func cancelAllReminders() async
}

public struct NotificationsServiceIml: NotificationsService {

    /// Prefix used on every water-reminder request identifier so we only clear
    /// our own pending requests on re-schedule, never anything else the app
    /// might queue up later (milestones, streak alerts, etc.).
    public static let reminderIdentifierPrefix = "pixfin.water-reminder."

    public init() {}

    public func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    public func isAuthorized() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied, .notDetermined:
            return false
        @unknown default:
            return false
        }
    }

    public func scheduleReminders(
        _ reminders: [HydrationReminder],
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

public struct MockNotificationsService: NotificationsService {

    public static let shared = MockNotificationsService()

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool { false }

    public func scheduleReminders(
        _ reminders: [HydrationReminder],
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
        public static let liveValue: any NotificationsService & Sendable = NotificationsServiceIml()
    }
}
