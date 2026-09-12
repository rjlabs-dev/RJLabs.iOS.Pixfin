import Analytics
import AppDependencies
import AudioServices
import Foundation
import Models
import SharedUI

// MARK: - Inert dependency stubs
//
// All async methods suspend forever. Used as defense-in-depth in snapshot
// tests so that an accidental `.task` / `.onAppear` hook can't dispatch
// async work that mutates state mid-render — the suspended call never
// completes, so the rendered view stays exactly as the test set it up.

public struct InertHealthKitService: HealthKitService {
    public init() {}
    public func requestAuthorization() async throws -> Bool {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Bool, Error>) in }
    }
    public func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        await withCheckedContinuation { (_: CheckedContinuation<HealthAuthorizationRequestStatus, Never>) in }
    }
    public func isWaterWriteAuthorized() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func stepsReadAccess() async -> StepsReadAccess {
        await withCheckedContinuation { (_: CheckedContinuation<StepsReadAccess, Never>) in }
    }
    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Int, Error>) in }
    }
    public func writeWater(on date: Date) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[DayCount], Error>) in }
    }
    public func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[MonthAverage], Error>) in }
    }
    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        AsyncStream { _ in }
    }
}

public struct InertCloudSyncService: CloudSyncService {
    public init() {}
    public func accountStatus() async -> CloudAccountStatus {
        await withCheckedContinuation { (_: CheckedContinuation<CloudAccountStatus, Never>) in }
    }
    public func upsert(recordName: String, data: Data) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func fetch(recordName: String) async -> Data? {
        await withCheckedContinuation { (_: CheckedContinuation<Data?, Never>) in }
    }
    public func upsertElements(collection: String, elements: [CloudElement]) async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func deleteElements(recordNames: [String]) async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func fetchElements(collection: String) async -> [CloudElement]? {
        await withCheckedContinuation { (_: CheckedContinuation<[CloudElement]?, Never>) in }
    }
}

public struct InertNotificationsService: NotificationsService {
    public init() {}
    public func requestAuthorization() async throws -> Bool {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Bool, Error>) in }
    }
    public func isAuthorized() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
    public func cancelAllReminders() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
}

public struct InertReviewPromptService: ReviewPromptService {
    public init() {}
    public func requestReview() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertHapticsService: HapticsService {
    public init() {}
    public func celebrate() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func stageAdvanced() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func waterLogged() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func cooldownFinished() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertMorphPurchaseService: MorphPurchaseService {
    public init() {}
    public func product() async throws -> MorphProductInfo {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<MorphProductInfo, Error>) in }
    }
    public func purchase(variantID: String) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
    public func commitSpentMorph(transactionID: UInt64) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func reconcileUnfinished() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertSubscriptionService: SubscriptionService {
    public init() {}
    public func currentEntitlement() async -> Entitlement {
        await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in }
    }
    public func refreshEntitlements() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }
    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }
    public func restorePurchases() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }
    public func products() async throws -> [SubscriptionProductInfo] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[SubscriptionProductInfo], Error>) in }
    }
}

public struct InertHydrationRepository: HydrationRepository {
    public init() {}
    public func entries(on date: Date) async throws -> [HydrationEntry] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[HydrationEntry], Error>) in }
    }
    public func add(on date: Date) async throws -> HydrationEntry {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<HydrationEntry, Error>) in }
    }
    public func delete(id: UUID) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[DayCount], Error>) in }
    }
}

public struct InertAnalyticsService: AnalyticsService {
    public init() {}
    /// Recording is synchronous everywhere, so this one cannot suspend the way the rest do.
    /// Dropping is the right inert behaviour anyway: nothing here delivers.
    public func enqueue(_ commands: [AnalyticsCommand]) {}
    public func flush() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func track(_ event: AnalyticsEvent) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func screen(_ screen: AnalyticsScreen) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func identify(userId: String, traits: [String: AnalyticsValue]) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func reset() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertGalleryRepository: GalleryRepository {
    public init() {}
    public func records() async -> [GalleryRecord] {
        await withCheckedContinuation { (_: CheckedContinuation<[GalleryRecord], Never>) in }
    }
}

public struct InertGalleryStatsRepository: GalleryStatsRepository {
    public init() {}
    public func loadStats() async -> GalleryStats {
        await withCheckedContinuation { (_: CheckedContinuation<GalleryStats, Never>) in }
    }
}

public struct InertSharingService: SharingService {
    public init() {}
    public func share(_ content: ShareContent) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func shareURL(_ url: URL) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertAmbientAudioService: AmbientAudioService {
    public init() {}
    public func play(journeyID: String, sequence: Int) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func stop(sequence: Int) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertSoundEffectService: SoundEffectService {
    public init() {}
    public func play(_ name: String) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
}

public struct InertWatchSyncService: WatchSyncService {
    public init() {}
    public func activate() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func pushSnapshot(_ snapshot: WatchTankSnapshot) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func pushSprite(_ pngData: Data, key: String) async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func requestSprite(key: String) async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }
    public func sendLogWater() async -> WatchLogDelivery {
        await withCheckedContinuation { (_: CheckedContinuation<WatchLogDelivery, Never>) in }
    }
    // Never-finishing stream: a consuming `for await` suspends forever, so no
    // inbound event can mutate state mid-render.
    public func events() -> AsyncStream<WatchSyncEvent> { AsyncStream { _ in } }
}

public struct InertWidgetInfoService: WidgetInfoService {
    public init() {}
    public func installedFamilies() async -> [WidgetFamilyKind] {
        await withCheckedContinuation { (_: CheckedContinuation<[WidgetFamilyKind], Never>) in }
    }
}

public struct InertMailComposeService: MailComposeService {
    public init() {}
    public func canSendMail() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
    public func compose(_ message: MailMessage) async -> MailComposeResult {
        await withCheckedContinuation { (_: CheckedContinuation<MailComposeResult, Never>) in }
    }
}

public struct InertApplicationStateService: ApplicationStateService {
    public init() {}
    public func isBackground() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
}

public struct InertProtectedDataService: ProtectedDataService {
    public init() {}
    // Never yields and never finishes: the device is never unlocked, so a reducer waiting on
    // it stays waiting rather than re-probing mid-render.
    public func becameAvailable() -> AsyncStream<Void> { AsyncStream { _ in } }
}
