import Foundation

public struct ConsoleAnalyticsProvider: AnalyticsProvider {
    public init() {}

    public func handle(_ command: AnalyticsCommand) async {
        print("Analytics:", command)
    }
}
