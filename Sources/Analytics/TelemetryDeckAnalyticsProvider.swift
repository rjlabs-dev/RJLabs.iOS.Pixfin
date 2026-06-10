import Foundation
import TelemetryDeck

/// `AnalyticsProvider` that forwards analytics commands to TelemetryDeck.
///
/// The SDK is initialized on construction with the supplied app id, so the
/// provider's lifetime is the SDK's configured lifetime. It is only added to
/// the live `AnalyticsService` in Release builds (Debug logs to the console
/// instead), which keeps dev and simulator runs from emitting production
/// signals.
public struct TelemetryDeckAnalyticsProvider: AnalyticsProvider {

    /// Single signal that every screen view funnels through; the screen
    /// identifier rides as the `screen` parameter so views stay queryable as
    /// one breakdown rather than scattering across many signal names.
    static let screenViewSignalName = "screen_view"
    static let screenParameterKey = "screen"

    public init(appID: String) {
        var config = TelemetryManagerConfiguration(appID: appID)
        config.testMode = true  // TODO: Remove when releasing
        TelemetryDeck.initialize(config: config)
    }

    public func handle(_ command: AnalyticsCommand) async {
        switch command {
        case .track(let event):
            TelemetryDeck.signal(
                event.id.rawValue,
                parameters: Self.parameters(from: event.properties)
            )

        case .screen(let screen):
            TelemetryDeck.signal(
                Self.screenViewSignalName,
                parameters: [Self.screenParameterKey: screen.rawValue]
            )

        case .identify(let userId, _):
            // TelemetryDeck hashes the identifier on-device and never sends it
            // raw. There is no per-user "traits" equivalent, and Pixfin
            // collects no PII, so traits are intentionally dropped.
            TelemetryDeck.updateDefaultUserID(to: userId)

        case .reset:
            // Forget the current user and start a fresh session.
            TelemetryDeck.updateDefaultUserID(to: nil)
            TelemetryDeck.generateNewSession()
        }
    }

    /// Flattens typed analytics properties into TelemetryDeck's `[String: String]`
    /// parameter shape: keys are the parameter ids verbatim, values render
    /// losslessly per `AnalyticsValue`. Internal so the mapping is unit-tested.
    static func parameters(
        from properties: [AnalyticsParameterId: AnalyticsValue]
    ) -> [String: String] {
        var result = [String: String](minimumCapacity: properties.count)
        for (key, value) in properties {
            result[key.rawValue] = value.signalStringValue
        }
        return result
    }
}

private extension AnalyticsValue {
    /// String rendering for a single TelemetryDeck signal parameter.
    var signalStringValue: String {
        switch self {
        case .string(let value):  return value
        case .int(let value):     return String(value)
        case .decimal(let value): return value.description
        case .bool(let value):    return value ? "true" : "false"
        }
    }
}
