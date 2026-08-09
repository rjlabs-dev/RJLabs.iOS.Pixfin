import Foundation

/// Typed accessors for the app's Info.plist values, available to every target
/// (this lives in `Models`, the shared base). Service-config values
/// (`sentryDSN`, `postHogProjectToken`) are bridged from build settings that are
/// empty in Debug; bundle-identity values (`appVersion`, `buildNumber`) are
/// always present.
extension Bundle {

    /// Sentry DSN — the `SentryDSN` key, bridged from the `SENTRY_DSN` build
    /// setting. `nil` when missing or empty (the Debug default), so callers can
    /// treat absence and "disabled" identically.
    public var sentryDSN: String? {
        infoPlistString(forKey: "SentryDSN")
    }

    /// PostHog project token — the `PostHogProjectToken` key, bridged from the
    /// `POSTHOG_PROJECT_TOKEN` build setting. `nil` when missing or empty (the
    /// Debug default), so analytics stays console-only there.
    public var postHogProjectToken: String? {
        infoPlistString(forKey: "PostHogProjectToken")
    }

    /// App marketing version — the `CFBundleShortVersionString` key (e.g.
    /// "1.2.0"), from the `MARKETING_VERSION` build setting.
    public var appVersion: String? {
        infoPlistString(forKey: "CFBundleShortVersionString")
    }

    /// App build number — the `CFBundleVersion` key (e.g. "42"), from the
    /// `CURRENT_PROJECT_VERSION` build setting.
    public var buildNumber: String? {
        infoPlistString(forKey: "CFBundleVersion")
    }

    /// A non-empty Info.plist string for `key`, or `nil`. Empty counts as absent
    /// because a `$(SETTING)` bridge resolves to an empty string when the build
    /// setting is unset rather than omitting the key.
    private func infoPlistString(forKey key: String) -> String? {
        guard let value = object(forInfoDictionaryKey: key) as? String, !value.isEmpty
        else { return nil }
        return value
    }
}
