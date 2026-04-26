// TODO: move to AppDependencies target once it is fleshed out (TCA.md §9 / STACK.md §2.4).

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

    public var healthKitService: any HealthKitService {
        get { self[HealthKitServiceKey.self] }
        set { self[HealthKitServiceKey.self] = newValue }
    }

    public enum HealthKitServiceKey: DependencyKey {
        public static let liveValue: any HealthKitService = MockHealthKitService.shared
    }
}
