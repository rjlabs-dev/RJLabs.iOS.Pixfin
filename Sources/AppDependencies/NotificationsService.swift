import Dependencies
import Foundation

public protocol NotificationsService: Sendable {
    func requestAuthorization() async throws -> Bool
    func isAuthorized() async -> Bool
}

public struct MockNotificationsService: NotificationsService {

    public static let shared = MockNotificationsService()

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool { false }
}

extension DependencyValues {

    public var notificationsService: any NotificationsService & Sendable {
        get { self[NotificationsServiceKey.self] }
        set { self[NotificationsServiceKey.self] = newValue }
    }

    public enum NotificationsServiceKey: DependencyKey {
        public static let liveValue: any NotificationsService & Sendable = MockNotificationsService.shared
    }
}
