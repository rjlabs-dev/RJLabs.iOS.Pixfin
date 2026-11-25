import Analytics
import AppDependencies
import AudioServices
import Foundation
import Models
import SharedUI
import Testing

// MARK: - Unimplemented dependency stubs
//
// Every method calls `Issue.record(_:)` to fail the active test if invoked.
// Use as a `withDependencies:` override when a code path should NOT touch
// a particular dependency — gives a clear diagnostic naming the offending
// method instead of silently passing through.

public struct UnimplementedHealthKitService: HealthKitService {
    public init() {}
    public func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        Issue.record("HealthKitService.requestStatusForAuthorization should not be called in this test")
        return .unknown
    }
    public func requestAuthorization() async throws -> Bool {
        Issue.record("HealthKitService.requestAuthorization should not be called in this test")
        return false
    }
    public func stepsReadAccess() async -> StepsReadAccess {
        Issue.record("HealthKitService.stepsReadAccess should not be called in this test")
        return .notReadable
    }
    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        Issue.record("HealthKitService.cumulativeSteps should not be called in this test")
        return 0
    }
    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        Issue.record("HealthKitService.dailySteps should not be called in this test")
        return []
    }
    public func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        Issue.record("HealthKitService.dailySteps(since:to:) should not be called in this test")
        return []
    }
    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        Issue.record("HealthKitService.stepUpdates should not be called in this test")
        return AsyncStream { _ in }
    }
}

public struct UnimplementedCloudSyncService: CloudSyncService {
    public init() {}
    public func accountStatus() async -> CloudAccountStatus {
        Issue.record("CloudSyncService.accountStatus should not be called in this test")
        return .noAccount
    }
    public func upsert(recordName: String, data: Data) async {
        Issue.record("CloudSyncService.upsert should not be called in this test")
    }
    public func fetch(recordName: String) async -> Data? {
        Issue.record("CloudSyncService.fetch should not be called in this test")
        return nil
    }
    public func upsertElements(collection: String, elements: [CloudElement]) async -> Bool {
        Issue.record("CloudSyncService.upsertElements should not be called in this test")
        return false
    }
    public func deleteElements(recordNames: [String]) async -> Bool {
        Issue.record("CloudSyncService.deleteElements should not be called in this test")
        return false
    }
    public func fetchElements(collection: String) async -> [CloudElement]? {
        Issue.record("CloudSyncService.fetchElements should not be called in this test")
        return nil
    }
}

public struct UnimplementedLocationService: LocationService {
    public init() {}
    public func approximateLocation() async throws -> ApproximateLocation {
        Issue.record("LocationService.approximateLocation should not be called in this test")
        throw LocationServiceError.unavailable
    }

    /// Answers `.denied`, the answer whose caller does least afterwards: a stub that has
    /// been called has already failed the test.
    public func authorizationStatus() async -> LocationAuthorization {
        Issue.record("LocationService.authorizationStatus should not be called in this test")
        return .denied
    }
    public func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        Issue.record("LocationService.requestWhenInUseAuthorization should not be called in this test")
        return .denied
    }
}

public struct UnimplementedNotificationsService: NotificationsService {
    public init() {}
    public func requestAuthorization() async throws -> Bool {
        Issue.record("NotificationsService.requestAuthorization should not be called in this test")
        return false
    }
    public func isAuthorized() async -> Bool {
        Issue.record("NotificationsService.isAuthorized should not be called in this test")
        return false
    }
    /// Explicit rather than left to the protocol's `isAuthorized()`-derived
    /// default, so the recorded issue names the call that was actually made.
    /// Answers `.denied` because a stub that has been called has already failed
    /// the test, and that is the answer whose caller does least afterwards.
    public func authorizationStatus() async -> NotificationAuthorization {
        Issue.record("NotificationsService.authorizationStatus should not be called in this test")
        return .denied
    }
    public func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        Issue.record("NotificationsService.scheduleReminders should not be called in this test")
    }
    public func cancelAllReminders() async {
        Issue.record("NotificationsService.cancelAllReminders should not be called in this test")
    }
    public func hasPendingTrialReminder() async -> Bool {
        Issue.record("NotificationsService.hasPendingTrialReminder should not be called in this test")
        return false
    }
    public func cancelTrialReminder() async {
        Issue.record("NotificationsService.cancelTrialReminder should not be called in this test")
    }
}

public struct UnimplementedReviewPromptService: ReviewPromptService {
    public init() {}
    public func requestReview() async {
        Issue.record("ReviewPromptService.requestReview should not be called in this test")
    }
}

public struct UnimplementedHapticsService: HapticsService {
    public init() {}
    public func celebrate() async {
        Issue.record("HapticsService.celebrate should not be called in this test")
    }
    public func stageAdvanced() async {
        Issue.record("HapticsService.stageAdvanced should not be called in this test")
    }
    public func dailyWalkMet() async {
        Issue.record("HapticsService.dailyWalkMet should not be called in this test")
    }
}

public struct UnimplementedDiverVoiceService: DiverVoiceService {
    public init() {}
    public func speak(_ text: String, locale: Locale) async -> Bool {
        Issue.record("DiverVoiceService.speak should not be called in this test")
        return false
    }
}

public struct UnimplementedSubscriptionService: SubscriptionService {
    public init() {}
    public func currentEntitlement() async -> Entitlement {
        Issue.record("SubscriptionService.currentEntitlement should not be called in this test")
        return .notSubscribed
    }
    public func refreshEntitlements() async throws -> Entitlement {
        Issue.record("SubscriptionService.refreshEntitlements should not be called in this test")
        return .notSubscribed
    }
    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        Issue.record("SubscriptionService.purchase should not be called in this test")
        return .notSubscribed
    }
    public func restorePurchases() async throws -> Entitlement {
        Issue.record("SubscriptionService.restorePurchases should not be called in this test")
        return .notSubscribed
    }
    public func products() async throws -> [SubscriptionProductInfo] {
        Issue.record("SubscriptionService.products should not be called in this test")
        return []
    }
    public func freeTrialRenewal() async -> FreeTrialRenewal {
        Issue.record("SubscriptionService.freeTrialRenewal should not be called in this test")
        return .unknown
    }}

public struct UnimplementedVariantRepository: VariantRepository {
    public init() {}
    public func allVariants() -> [CreatureVariant] {
        Issue.record("VariantRepository.allVariants should not be called in this test")
        return []
    }
    public func variants(forSpeciesID id: String) -> [CreatureVariant] {
        Issue.record("VariantRepository.variants(forSpeciesID:) should not be called in this test")
        return []
    }
}

public struct UnimplementedSpeciesRepository: SpeciesRepository {
    public init() {}
    public func allSpecies() -> [Species] {
        Issue.record("SpeciesRepository.allSpecies should not be called in this test")
        return []
    }
    public func species(in theme: SpeciesTheme) -> [Species] {
        Issue.record("SpeciesRepository.species(in:) should not be called in this test")
        return []
    }
    public func species(id: Species.ID) -> Species? {
        Issue.record("SpeciesRepository.species(id:) should not be called in this test")
        return nil
    }
}

/// Synchronous repo, so there's no Inert variant — Inert is for async work
/// that should suspend forever. Tests that need a working journey lookup
/// override with `BundledJourneyRepository()` (the live impl); tests
/// that should NOT touch the catalog use this Unimplemented variant to fail
/// loudly if any rendering code accidentally asks for journey data.
///
/// `defaultJourney(for:)` is non-Optional so it must return a Journey even
/// after calling `Issue.record`. The fallback Journey here has no
/// keyframes — any renderer that uses it gets `Keyframe.placeholder` from
/// `Journey.keyframe(at:)`, so the Issue is recorded but the test doesn't
/// also crash on a force-unwrap downstream.
public struct UnimplementedJourneyRepository: JourneyRepository {
    public init() {}
    public func allJourneys() -> [Journey] {
        Issue.record("JourneyRepository.allJourneys should not be called in this test")
        return []
    }
    public func journeys(in theme: SpeciesTheme) -> [Journey] {
        Issue.record("JourneyRepository.journeys(in:) should not be called in this test")
        return []
    }
    public func journey(id: Journey.ID) -> Journey? {
        Issue.record("JourneyRepository.journey(id:) should not be called in this test")
        return nil
    }
    public func defaultJourney(for theme: SpeciesTheme) -> Journey {
        Issue.record("JourneyRepository.defaultJourney(for:) should not be called in this test")
        return Journey(
            id: "",
            theme: theme,
            keyframes: [],
            displayNameKey: "",
            descriptionKey: ""
        )
    }
}

public struct UnimplementedAnalyticsService: AnalyticsService {
    public init() {}
    /// The one that actually fires when a tracked action slips through: `AnalyticsReducer`
    /// records synchronously and only then returns the flush, so this is what fails first.
    public func enqueue(_ commands: [AnalyticsCommand]) {
        Issue.record("AnalyticsService.enqueue should not be called in this test (\(commands.count) command(s))")
    }
    public func flush() async {
        Issue.record("AnalyticsService.flush should not be called in this test")
    }
    public func track(_ event: AnalyticsEvent) async {
        Issue.record("AnalyticsService.track should not be called in this test")
    }
    public func screen(_ screen: AnalyticsScreen) async {
        Issue.record("AnalyticsService.screen should not be called in this test (screen: \(screen.rawValue))")
    }
    public func identify(userId: String, traits: [String: AnalyticsValue]) async {
        Issue.record("AnalyticsService.identify should not be called in this test")
    }
    public func reset() async {
        Issue.record("AnalyticsService.reset should not be called in this test")
    }
}

public struct UnimplementedGalleryRepository: GalleryRepository {
    public init() {}
    public func records() async -> [GalleryRecord] {
        Issue.record("GalleryRepository.records should not be called in this test")
        return []
    }
}

public struct UnimplementedGalleryStatsRepository: GalleryStatsRepository {
    public init() {}
    public func loadStats() async -> GalleryStats {
        Issue.record("GalleryStatsRepository.loadStats should not be called in this test")
        return .zero
    }
}

public struct UnimplementedSharingService: SharingService {
    public init() {}
    public func share(_ content: ShareContent) async {
        Issue.record("SharingService.share should not be called in this test")
    }
    public func shareURL(_ url: URL) async {
        Issue.record("SharingService.shareURL should not be called in this test")
    }
}

public struct UnimplementedAmbientAudioService: AmbientAudioService {
    public init() {}
    public func play(journeyID: String, sequence: Int) async {
        Issue.record("AmbientAudioService.play should not be called in this test (journeyID: \(journeyID))")
    }
    public func stop(sequence: Int) async {
        Issue.record("AmbientAudioService.stop should not be called in this test")
    }
    public func setWeather(_ loop: String?, sequence: Int) async {
        Issue.record("AmbientAudioService.setWeather should not be called in this test (loop: \(String(describing: loop)))")
    }
}

public struct UnimplementedSoundEffectService: SoundEffectService {
    public init() {}
    public func play(_ name: String) async {
        Issue.record("SoundEffectService.play should not be called in this test (name: \(name))")
    }
}

public struct UnimplementedWatchSyncService: WatchSyncService {
    public init() {}
    public func activate() async {
        Issue.record("WatchSyncService.activate should not be called in this test")
    }
    public func pushSnapshot(_ snapshot: WatchTankSnapshot) async {
        Issue.record("WatchSyncService.pushSnapshot should not be called in this test")
    }
    public func pushSprite(_ pngData: Data, key: String) async -> Bool {
        Issue.record("WatchSyncService.pushSprite should not be called in this test")
        return false
    }
    public func requestSprite(key: String) async {
        Issue.record("WatchSyncService.requestSprite should not be called in this test")
    }
    public func isWatchPaired() async -> Bool {
        Issue.record("WatchSyncService.isWatchPaired should not be called in this test")
        return false
    }
    public func events() -> AsyncStream<WatchSyncEvent> {
        Issue.record("WatchSyncService.events should not be called in this test")
        return AsyncStream { $0.finish() }
    }
}

public struct UnimplementedWidgetInfoService: WidgetInfoService {
    public init() {}
    public func installedFamilies() async -> [WidgetFamilyKind] {
        Issue.record("WidgetInfoService.installedFamilies should not be called in this test")
        return []
    }
}

public struct UnimplementedMailComposeService: MailComposeService {
    public init() {}
    public func canSendMail() async -> Bool {
        Issue.record("MailComposeService.canSendMail should not be called in this test")
        return false
    }
    public func compose(_ message: MailMessage) async -> MailComposeResult {
        Issue.record("MailComposeService.compose should not be called in this test")
        return .failed
    }
}

public struct UnimplementedApplicationStateService: ApplicationStateService {
    public init() {}
    public func isBackground() async -> Bool {
        Issue.record("ApplicationStateService.isBackground should not be called in this test")
        return false
    }
}

public struct UnimplementedProtectedDataService: ProtectedDataService {
    public init() {}
    public func becameAvailable() -> AsyncStream<Void> {
        Issue.record("ProtectedDataService.becameAvailable should not be called in this test")
        return AsyncStream { $0.finish() }
    }
}

public struct UnimplementedMemoryPhotoRepository: MemoryPhotoRepository {
    public init() {}
    public func save(_ photo: CapturedPhoto, id: UUID) async throws {
        Issue.record("MemoryPhotoRepository.save should not be called in this test")
        throw MemoryPhotoError.encodingFailed
    }
    public func loadThumbnail(id: UUID) async throws -> Data {
        Issue.record("MemoryPhotoRepository.loadThumbnail should not be called in this test")
        throw MemoryPhotoError.notFound
    }
    public func loadPhoto(id: UUID) async throws -> Data {
        Issue.record("MemoryPhotoRepository.loadPhoto should not be called in this test")
        throw MemoryPhotoError.notFound
    }
    public func remove(id: UUID) async {
        Issue.record("MemoryPhotoRepository.remove should not be called in this test")
    }
    public func sync(keeping photoIDs: Set<UUID>) async {
        Issue.record("MemoryPhotoRepository.sync should not be called in this test")
    }
}

public struct UnimplementedCameraAccessService: CameraAccessService {
    public init() {}
    public func requestAccess() async -> CameraAccess {
        Issue.record("CameraAccessService.requestAccess should not be called in this test")
        return .unavailable
    }
}
