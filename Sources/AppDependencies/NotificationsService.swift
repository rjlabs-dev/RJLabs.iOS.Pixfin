import Dependencies
import Foundation
import Models
import UserNotifications

/// The app-facing notification authorization state, collapsed to the three cases
/// onboarding needs to pick a CTA: prompt (`.notDetermined`), route the user to iOS
/// Settings (`.denied` — the system silently no-ops `requestAuthorization()` once
/// denied), or confirm already-on (`.authorized`).
public enum NotificationAuthorization: Sendable, Hashable {
    case notDetermined
    case denied
    case authorized
}

public extension NotificationAuthorization {
    /// Stable, closed-set wire value for analytics, on the `analyticsCode`
    /// precedent: never a `description` or a localized string, because a PostHog
    /// property name is global across events and an unbounded or per-locale value
    /// makes the column unaggregatable.
    ///
    /// The three cases are kept apart rather than collapsed to a Bool because they
    /// are different products: `.notDetermined` is a user who swiped past
    /// onboarding's notifications page and has never been asked, so the app could
    /// still ask; `.denied` needs a trip to iOS Settings.
    var analyticsValue: String {
        switch self {
        case .notDetermined: return "not_determined"
        case .denied:        return "denied"
        case .authorized:    return "authorized"
        }
    }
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

    /// Schedules a one-shot milestone notification (tank completion, streak
    /// alert, etc.) to fire after `delay` seconds. Distinct identifier prefix
    /// from the reminders system so `cancelAllReminders` doesn't sweep these.
    func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws
}

public extension NotificationsService {
    /// Default for conformances that only model a yes/no (most test stubs): treats
    /// authorized as `.authorized` and everything else as `.notDetermined`. The live
    /// impl and the DEBUG mock override this to surface the real `.denied` state —
    /// the case that makes onboarding route to iOS Settings instead of a no-op prompt.
    func authorizationStatus() async -> NotificationAuthorization {
        await isAuthorized() ? .authorized : .notDetermined
    }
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

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool {
        await authorizationStatus() == .authorized
    }

    /// Three-state for UI tests. `.denied` when the `denyPermissions` flag is set (the
    /// Settings "Disabled" row + onboarding's "Open Settings" CTA); `.notDetermined`
    /// when the `notificationsNotDetermined` flag is set (onboarding's "Allow" prompt
    /// path); `.authorized` by default (dev + the Settings "Enabled" row). Raw keys
    /// mirror `UITestLaunchArgument` (this target can't import `SharedUI`), so keep
    /// the strings in sync.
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
        public static let liveValue: any NotificationsService & Sendable = MockNotificationsService()
        #else
        public static let liveValue: any NotificationsService & Sendable = NotificationsServiceImpl()
        #endif
    }
}
