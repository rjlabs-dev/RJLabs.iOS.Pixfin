import Dependencies
import Foundation

public protocol HealthKitService: Sendable {
    func requestAuthorization() async throws -> Bool
    func isAuthorized() async -> Bool
}

public struct MockHealthKitService: HealthKitService {

    public static let shared = MockHealthKitService()

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func isAuthorized() async -> Bool { false }
}

extension DependencyValues {

    public var healthKitService: any HealthKitService & Sendable {
        get { self[HealthKitServiceKey.self] }
        set { self[HealthKitServiceKey.self] = newValue }
    }

    public enum HealthKitServiceKey: DependencyKey {
        public static let liveValue: any HealthKitService & Sendable = MockHealthKitService.shared
    }
}
