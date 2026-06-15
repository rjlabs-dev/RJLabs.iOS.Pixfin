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

    /// Schedules a one-shot milestone notification (tank completion, streak
    /// alert, etc.) to fire after `delay` seconds. Distinct identifier prefix
    /// from the reminders system so `cancelAllReminders` doesn't sweep these.
    func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws
}

public struct NotificationsServiceImpl: NotificationsService {

    /// Prefix used on every water-reminder request identifier so we only clear
    /// our own pending requests on re-schedule, never anything else the app
    /// might queue up later (milestones, streak alerts, etc.).
    public static let reminderIdentifierPrefix = "pixfin.water-reminder."

    /// Prefix used on milestone request identifiers so they aren't swept by
    /// `cancelAllReminders` (which targets only the reminder prefix above).
    public static let milestoneIdentifierPrefix = "pixfin.milestone."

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

    public func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        // Time-interval triggers must be > 0 — clamp to a small floor so a
        // caller passing 0 still produces a deliverable request.
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(delay, 0.1),
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: Self.milestoneIdentifierPrefix + UUID().uuidString,
            content: content,
            trigger: trigger
        )
        try await UNUserNotificationCenter.current().add(request)
    }
}

// MARK: - Mock (in-memory, no UNUserNotificationCenter / no system prompt)

/// In-memory `NotificationsService` for development and UI tests. Never touches
/// `UNUserNotificationCenter`, so `requestAuthorization()` returns `true`
/// immediately with no system permission dialog, and scheduling is a no-op.
/// Used as the DEBUG `liveValue` (mirroring `MockHealthKitService`) so the
/// onboarding permission flow is deterministic in dev + UI tests — the real
/// dialog's outcome otherwise depends on system TCC state that `clearState`
/// can't reset. Release compiles the real `UNUserNotificationCenter`-backed impl.
public struct MockNotificationsService: NotificationsService {

    public static let shared = MockNotificationsService()

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    /// `true` unless the UI-test `denyPermissions` flag is set, which flips this to `false` so the
    /// Settings "Disabled" row is reachable. Raw key mirrors `UITestLaunchArgument.denyPermissions`
    /// (this target can't import `SharedUI`), so keep the string in sync.
    public func isAuthorized() async -> Bool {
        !UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
    }

    public func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {}

    public func cancelAllReminders() async {}

    public func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {}
}

extension DependencyValues {

    public var notificationsService: any NotificationsService & Sendable {
        get { self[NotificationsServiceKey.self] }
        set { self[NotificationsServiceKey.self] = newValue }
    }

    public enum NotificationsServiceKey: DependencyKey {
        #if DEBUG
        // Dev: fully in-memory, no UNUserNotificationCenter, no system permission
        // dialog. Mirrors the HealthKit mock so the onboarding permission flow is
        // deterministic in dev + UI tests. Release builds compile the real impl.
        public static let liveValue: any NotificationsService & Sendable = MockNotificationsService.shared
        #else
        public static let liveValue: any NotificationsService & Sendable = NotificationsServiceImpl()
        #endif
    }
}
