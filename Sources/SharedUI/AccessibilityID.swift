/// Stable accessibility identifiers consumed by the Maestro e2e UI tests in `.maestro/`.
///
/// This registry mirrors the central analytics-id pattern: identifiers live in one place,
/// namespaced per feature, rather than being declared ad-hoc inside feature targets. The
/// **raw string values are the contract with the Maestro flow YAML** — flows reference
/// these exact strings, so changing a shipped value breaks the flow that depends on it
/// (treat them as frozen, same rule as analytics ids and `Species.id`).
///
/// Identifiers are invisible to users and to snapshot tests — an `accessibilityIdentifier`
/// changes nothing visual; it only surfaces to the accessibility / automation layer.
/// Apply them in views via `.accessibilityIdentifier(_:)` on the target control.
public enum AccessibilityID {

    /// `OnboardingFeature` — the five-screen first-run pager.
    public enum Onboarding {
        /// Root pager container; assert visible to confirm onboarding is showing.
        public static let root = "onboarding"

        /// "Next" CTAs on the three pitch screens. Distinct ids on purpose — a paged
        /// `TabView` can keep off-screen pages in the hierarchy, so a shared id would be
        /// ambiguous.
        public static let conceptNext = "onboarding.concept.next"
        public static let surfaceNext = "onboarding.surface.next"
        public static let depthNext = "onboarding.depth.next"

        /// HealthKit permission screen.
        public static let healthKitConnect = "onboarding.health-kit.connect"
        public static let healthKitSkip = "onboarding.health-kit.skip"

        /// Notifications permission screen.
        public static let notificationsAllow = "onboarding.notifications.allow"
        public static let notificationsSkip = "onboarding.notifications.skip"
    }
}
