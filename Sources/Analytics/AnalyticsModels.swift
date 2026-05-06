import Foundation

public enum AnalyticsValue: Hashable, Sendable {
    case string(String)
    case int(Int)
    case decimal(Decimal)
    case bool(Bool)
}

public enum AnalyticsEventId: String, Sendable {
    // MARK: Onboarding
    case onboardingNextTapped              = "onboarding_next_tapped"
    case onboardingHealthKitPrompted       = "onboarding_health_kit_prompted"
    case onboardingHealthKitResolved       = "onboarding_health_kit_resolved"
    case onboardingHealthKitFailed         = "onboarding_health_kit_failed"
    case onboardingHealthKitSkipped        = "onboarding_health_kit_skipped"
    case onboardingNotificationsPrompted   = "onboarding_notifications_prompted"
    case onboardingNotificationsResolved   = "onboarding_notifications_resolved"
    case onboardingNotificationsFailed     = "onboarding_notifications_failed"
    case onboardingNotificationsSkipped    = "onboarding_notifications_skipped"
    case onboardingCompleted               = "onboarding_completed"

    // MARK: Encyclopedia
    case encyclopediaCatalogViewed         = "encyclopedia_catalog_viewed"
    case encyclopediaSpeciesTapped         = "encyclopedia_species_tapped"
    case encyclopediaLockedSectionTapped   = "encyclopedia_locked_section_tapped"

    // MARK: HealthSync
    case healthSyncAuthorizationChanged    = "health_sync_authorization_changed"
    case healthSyncObservationStarted      = "health_sync_observation_started"
    case healthSyncWaterWriteFailed        = "health_sync_water_write_failed"

    // MARK: Paywall
    case paywallPlanSelected               = "paywall_plan_selected"
    case paywallSubscribeTapped            = "paywall_subscribe_tapped"
    case paywallPurchaseSucceeded          = "paywall_purchase_succeeded"
    case paywallPurchaseCancelled          = "paywall_purchase_cancelled"
    case paywallPurchaseFailed             = "paywall_purchase_failed"
    case paywallRestoreTapped              = "paywall_restore_tapped"
    case paywallRestoreSucceeded           = "paywall_restore_succeeded"
    case paywallRestoreEmpty               = "paywall_restore_empty"
    case paywallRestoreFailed              = "paywall_restore_failed"
    case paywallDismissed                  = "paywall_dismissed"
}

public enum AnalyticsParameterId: String, Sendable {
    case step                  = "step"
    case granted               = "granted"
    case healthKitGranted      = "health_kit_granted"
    case notificationsGranted  = "notifications_granted"
    case theme                 = "theme"
    case speciesId             = "species_id"
    case isPremium             = "is_premium"
    case plan                  = "plan"
}

public enum AnalyticsScreen: String, Sendable {
    case onboarding
    case encyclopedia
    case paywall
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
