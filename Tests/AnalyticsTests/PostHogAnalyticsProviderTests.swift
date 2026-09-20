import Foundation
import PostHog
import Testing

@testable import Analytics

struct PostHogAnalyticsProviderTests {

    // MARK: Property mapping

    @Test("properties(from:) maps ids to raw keys and keeps every value kind native")
    func propertiesMapsKeysAndValues() {
        let mapped = PostHogAnalyticsProvider.properties(from: [
            .plan: .string("yearly"),
            .tankOrdinal: .int(3),
            .isPremium: .bool(true),
            .granted: .bool(false),
            .daysToComplete: .decimal(Decimal(string: "5.5")!),
        ])

        // Numbers and booleans stay numbers and booleans — PostHog takes typed
        // properties, so they aggregate in queries instead of arriving as strings.
        #expect(mapped == [
            "plan": "yearly",
            "tank_ordinal": 3,
            "is_premium": true,
            "granted": false,
            "days_to_complete": 5.5,
        ])
    }

    @Test("properties(from:) yields an empty dictionary for no properties")
    func propertiesEmptyForNoProperties() {
        #expect(PostHogAnalyticsProvider.properties(from: [:]) == [:])
    }

    // MARK: Privacy posture
    //
    // These lock the configuration down. An SDK upgrade that flips a default,
    // or someone re-enabling a capture switch, fails here rather than quietly
    // shipping data collection Pixfin's privacy stance forbids.

    @Test("configure(_:) disables person profiles so every event stays anonymous")
    func configureDisablesPersonProfiles() {
        let config = PostHogConfig(projectToken: "phc_test")
        PostHogAnalyticsProvider.configure(config)

        #expect(config.personProfiles == .never)
    }

    @Test("configure(_:) disables every autocapture switch")
    func configureDisablesAutocapture() {
        let config = PostHogConfig(projectToken: "phc_test")
        PostHogAnalyticsProvider.configure(config)

        #expect(config.enableSwizzling == false)
        #expect(config.captureScreenViews == false)

        #if os(iOS) || os(macOS)
            #expect(config.capturePushNotificationSubscriptions == false)
            #expect(config.capturePushNotificationOpened == false)
        #endif

        #if os(iOS) || targetEnvironment(macCatalyst)
            #expect(config.captureElementInteractions == false)
            #expect(config.rageClickConfig.enabled == false)
        #endif

        #if os(iOS)
            #expect(config.sessionReplay == false)
            #expect(config.surveys == false)
        #endif
    }

    @Test("configure(_:) DOES capture app lifecycle events — the retention anchor")
    func configureCapturesLifecycleEvents() {
        let config = PostHogConfig(projectToken: "phc_test")
        PostHogAnalyticsProvider.configure(config)

        // The one capture switch left on, and asserted separately from the
        // autocapture sweep above so the exception reads as deliberate rather
        // than as a line someone forgot to turn off. These are
        // notification-driven, not swizzled, so they observe nothing about the
        // UI — but without them there is no install count, no version-adoption
        // read, and nothing honest to anchor retention on.
        #expect(config.captureApplicationLifecycleEvents == true)
    }

    @Test("configure(_:) disables feature flags, so setup does no launch-time network work")
    func configureDisablesFeatureFlags() {
        let config = PostHogConfig(projectToken: "phc_test")
        PostHogAnalyticsProvider.configure(config)

        #expect(config.preloadFeatureFlags == false)
        #expect(config.sendFeatureFlagEvent == false)
        #expect(config.setDefaultPersonProperties == false)
    }

    @Test("configure(_:) leaves crash autocapture off — Sentry owns crash reporting")
    func configureLeavesCrashAutocaptureOff() {
        let config = PostHogConfig(projectToken: "phc_test")
        PostHogAnalyticsProvider.configure(config)

        #if !os(watchOS)
            #expect(config.errorTrackingConfig.autoCapture == false)
        #endif
    }

    // MARK: Region

    @Test("the ingestion host is PostHog's EU region, so user data stays in the EU")
    func hostIsEURegion() {
        #expect(PostHogAnalyticsProvider.euHost == "https://eu.i.posthog.com")

        let config = PostHogConfig(projectToken: "phc_test", host: PostHogAnalyticsProvider.euHost)
        #expect(config.host.absoluteString == "https://eu.i.posthog.com")
    }
}
