import Foundation

public enum AnalyticsValue: Hashable, Sendable {
    case string(String)
    case int(Int)
    case decimal(Decimal)
    case bool(Bool)
}

// Empty until features add cases. Once cases are added, restore the
// `: String` raw type to keep stable, snake_case identifiers for providers.
public enum AnalyticsEventId: Hashable, Sendable {
}

public enum AnalyticsParameterId: Hashable, Sendable {
}

public enum AnalyticsScreen: Hashable, Sendable {
}

public struct AnalyticsEvent: Identifiable, Hashable, Sendable {
    public let id: AnalyticsEventId
    public let properties: [AnalyticsParameterId: AnalyticsValue]

    public init(
        id: AnalyticsEventId,
        properties: [AnalyticsParameterId: AnalyticsValue] = [:]
    ) {
        self.id = id
        self.properties = properties
    }
}

public enum AnalyticsCommand: Hashable, Sendable {
    case track(AnalyticsEvent)
    case screen(AnalyticsScreen)
    case identify(userId: String, traits: [String: AnalyticsValue] = [:])
    case reset
}
