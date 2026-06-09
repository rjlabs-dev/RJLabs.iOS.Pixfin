import Foundation
import Testing

@testable import Analytics

struct TelemetryDeckAnalyticsProviderTests {

    @Test("parameters(from:) maps ids to raw keys and renders every value kind")
    func parametersMapsKeysAndValues() {
        let mapped = TelemetryDeckAnalyticsProvider.parameters(from: [
            .plan: .string("yearly"),
            .todayCount: .int(3),
            .isPremium: .bool(true),
            .granted: .bool(false),
            .daysToComplete: .decimal(Decimal(string: "5.5")!),
        ])

        #expect(mapped == [
            "plan": "yearly",
            "today_count": "3",
            "is_premium": "true",
            "granted": "false",
            "days_to_complete": "5.5",
        ])
    }

    @Test("parameters(from:) yields an empty dictionary for no properties")
    func parametersEmptyForNoProperties() {
        #expect(TelemetryDeckAnalyticsProvider.parameters(from: [:]) == [:])
    }
}
