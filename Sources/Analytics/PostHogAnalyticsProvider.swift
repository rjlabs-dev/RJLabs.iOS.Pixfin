import Foundation
import PostHog

/// `AnalyticsProvider` that forwards analytics commands to PostHog.
///
/// The SDK is configured on construction with the supplied project token, so the
/// provider's lifetime is the SDK's configured lifetime. It is only added to the
/// live `AnalyticsService` in Release builds (Debug logs to the console
/// instead), which keeps dev and simulator runs from emitting production events.
///
/// Every autocapture the SDK enables by default is turned off here — see
/// `configure(_:)`. Pixfin emits an explicit, reviewed event registry and
/// nothing else.
public struct PostHogAnalyticsProvider: AnalyticsProvider {

    /// EU Cloud ingestion host (Frankfurt). Hardcoded rather than bridged from a
    /// build setting: it never varies by configuration and is not a secret.
    /// Pointing this at the US host would move user data out of the EU, so it is
    /// deliberately not configurable.
    static let euHost = "https://eu.i.posthog.com"

    public init(projectToken: String) {
        let config = PostHogConfig(projectToken: projectToken, host: Self.euHost)
        Self.configure(config)
        PostHogSDK.shared.setup(config)
    }

    /// Applies Pixfin's privacy and autocapture posture to a fresh config.
    ///
    /// The SDK ships with most capture switches ON, so nearly every line here
    /// turns something off. Grouped by why:
    ///
    /// - **No person profiles.** Every event is anonymous and no user identity is
    ///   ever built server-side. Pixfin has no accounts to identify.
    /// - **No autocapture.** `enableSwizzling = false` is the master switch (it
    ///   also kills screen views, element interactions, rage clicks, session
    ///   replay and surveys); the individual flags are set anyway so the intent
    ///   survives someone re-enabling swizzling later.
    /// - **Lifecycle events ARE captured** — the one deliberate exception to the
    ///   line above, and not really an exception at all: they are
    ///   notification-driven rather than swizzled, so they capture nothing about
    ///   what is on screen. They are `Application installed / opened / updated /
    ///   backgrounded`, and without them the app has no anchor event for
    ///   retention, no install count, and no version-adoption read — every
    ///   longitudinal question would have to lean on a product event as a proxy
    ///   for "the user came back", which no product event honestly is. They
    ///   carry no PII, so the privacy stance below is unaffected.
    /// - **No feature flags.** Unused, and `preloadFeatureFlags` left on fires a
    ///   network request from `setup(_:)` — launch-window work is exactly what
    ///   has stalled this app's startup before.
    ///
    /// Crash autocapture (`errorTrackingConfig.autoCapture`) is left at its `false`
    /// default: Sentry owns crash reporting, and the property is unavailable on
    /// watchOS anyway.
    ///
    /// Internal so the posture is unit-testable without starting the SDK.
    static func configure(_ config: PostHogConfig) {
        config.personProfiles = .never

        config.enableSwizzling = false
        config.captureScreenViews = false
        config.captureApplicationLifecycleEvents = true

        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.setDefaultPersonProperties = false

        #if os(iOS) || os(macOS)
            config.capturePushNotificationSubscriptions = false
            config.capturePushNotificationOpened = false
        #endif

        #if os(iOS) || targetEnvironment(macCatalyst)
            config.captureElementInteractions = false
            config.rageClickConfig.enabled = false
        #endif

        #if os(iOS)
            config.sessionReplay = false
            config.surveys = false
        #endif
    }

    public func handle(_ command: AnalyticsCommand) async {
        switch command {
        case .track(let event):
            PostHogSDK.shared.capture(
                event.id.rawValue,
                properties: Self.properties(from: event.properties)
            )

        case .screen(let screen):
            // PostHog's native `$screen` event, so screens land in its built-in
            // screen analytics rather than a hand-rolled event name. Explicit
            // calls don't need swizzling — only autocapture does.
            PostHogSDK.shared.screen(screen.rawValue)

        case .identify:
            // Intentionally dropped. `personProfiles = .never` means PostHog
            // builds no person profile, and Pixfin has no accounts to identify —
            // forwarding this would only set a local distinct id that contradicts
            // the anonymous posture. Nothing in the app sends this command.
            break

        case .reset:
            // Clears the stored anonymous id, super properties and session.
            PostHogSDK.shared.reset()
        }
    }

    /// Flattens typed analytics properties into PostHog's property dictionary:
    /// keys are the parameter ids verbatim, values keep their native type so
    /// numbers arrive as numbers and aggregate in queries rather than needing a
    /// cast from string. Typed as `[String: AnyHashable]` rather than the SDK's
    /// `[String: Any]` so the mapping stays equatable and unit-testable; it
    /// converts implicitly at the call site.
    static func properties(
        from properties: [AnalyticsParameterId: AnalyticsValue]
    ) -> [String: AnyHashable] {
        var result = [String: AnyHashable](minimumCapacity: properties.count)
        for (key, value) in properties {
            result[key.rawValue] = value.propertyValue
        }
        return result
    }
}

private extension AnalyticsValue {
    /// Native-typed rendering for a single PostHog event property. `Decimal` goes
    /// to `Double` because that is what survives the SDK's JSON encoding as a
    /// number; the values Pixfin sends (day counts, completion times) are far
    /// inside `Double`'s exact range.
    var propertyValue: AnyHashable {
        switch self {
        case .string(let value):  return value
        case .int(let value):     return value
        case .bool(let value):    return value
        case .decimal(let value): return NSDecimalNumber(decimal: value).doubleValue
        }
    }
}
