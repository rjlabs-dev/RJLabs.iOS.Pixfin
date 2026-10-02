import Foundation
import os

/// `AnalyticsProvider` that logs every analytics command. Debug only:
/// `AnalyticsServiceKey` wires it in under `DEBUG` and nowhere else.
///
/// Logs through `os.Logger` rather than `print`, so the lines reach the unified
/// log as well as Xcode's console, and a run can be followed without Xcode
/// attached (`log stream` / `log show` filtered on subsystem `app.rjlabs.pixfin`,
/// category `analytics`). At `.notice` so they persist for an after-the-fact
/// `log show`; `.debug` and `.info` don't. The command is `.public` because the
/// unified log otherwise redacts it to `<private>`, which is safe only because
/// this provider never runs in Release.
public struct ConsoleAnalyticsProvider: AnalyticsProvider {
    private static let logger = Logger(subsystem: "app.rjlabs.pixfin", category: "analytics")

    public init() {}

    public func handle(_ command: AnalyticsCommand) async {
        Self.logger.notice("Analytics: \(String(describing: command), privacy: .public)")
    }
}
