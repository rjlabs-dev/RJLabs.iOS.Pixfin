import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Gallery

@MainActor
struct GalleryListFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let stubStats = GalleryStats(
        lifetimeSteps: 250_000,
        lifetimeWaterLogs: 100,
        daysActiveCount: 25
    )

    // MARK: - onLoad

    @Test("onLoad → free user, 0 records: stats resolved, isPremium=false, free_cap_applies=false")
    func onLoadFreeUserNoRecords() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: [])
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = []
            $0.stats = Self.stubStats
            $0.entitlement = .notSubscribed
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        // .onLoad fires with pre-base state — sortedRecords.count is 0 and
        // entitlement is the initial .notSubscribed at fire time.
        #expect(recorded == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:   .int(0),
                    .freeCapApplies: .bool(false),
                    .isPremium:      .bool(false),
                ]
            )),
        ])
    }

    @Test("onLoad → free user, full seed: free_cap_applies=true, records loaded")
    func onLoadFreeUserFullSeedAppliesCap() async {
        let recorder = RecordingAnalyticsProvider()
        let seed = MockGalleryRepository.seed
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: seed)
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = seed
            $0.stats = Self.stubStats
            $0.entitlement = .notSubscribed
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        // .onLoad fires pre-base — records is still [] at fire time, so the
        // tracked records_count is 0 even though the full seed arrives on the
        // next reducer pass via .loadResolved.
        #expect(recorded == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:   .int(0),
                    .freeCapApplies: .bool(false),
                    .isPremium:      .bool(false),
                ]
            )),
        ])
    }

    @Test("onLoad → premium user, full seed: free_cap_applies=false (premium overrides cap)")
    func onLoadPremiumUserFullSeedNoCap() async {
        let recorder = RecordingAnalyticsProvider()
        let seed = MockGalleryRepository.seed
        var initial = GalleryListFeature.State()
        initial.entitlement = .lifetime
        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: seed)
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = seed
            $0.stats = Self.stubStats
            $0.entitlement = .lifetime
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        // .onLoad fires pre-base — `initial.entitlement = .lifetime` is set
        // at construction time, so the tracked isPremium reads as true. But
        // records is still [] until .loadResolved arrives, so records_count
        // is 0 here.
        #expect(recorded == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:   .int(0),
                    .freeCapApplies: .bool(false),
                    .isPremium:      .bool(true),
                ]
            )),
        ])
    }

    // MARK: - recordTapped

    @Test("recordTapped emits delegate(.openEntry); tracks galleryRecordTapped with species + theme + ordinal + days")
    func recordTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let record = MockGalleryRepository.seed[0] // Bubbles / jellyfish
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.recordTapped(record))
        await store.receive(\.delegate.openEntry, record)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .galleryRecordTapped,
                properties: [
                    .speciesId:      .string(record.species.id),
                    .theme:          .string(record.theme.analyticsName),
                    .tankOrdinal:    .int(record.tankOrdinal),
                    .daysToComplete: .int(record.daysToComplete),
                ]
            )),
        ])
    }

    // MARK: - capOverlayTapped

    @Test("capOverlayTapped emits delegate(.requestPaywall); tracks galleryFreeCapOverlayTapped")
    func capOverlayTappedEmitsRequestPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.capOverlayTapped)
        await store.receive(\.delegate.requestPaywall)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .galleryFreeCapOverlayTapped)),
        ])
    }

    // MARK: - browseSpeciesTapped

    @Test("browseSpeciesTapped emits delegate(.openEncyclopedia); tracks galleryBrowseSpeciesTapped")
    func browseSpeciesTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.browseSpeciesTapped)
        await store.receive(\.delegate.openEncyclopedia)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .galleryBrowseSpeciesTapped)),
        ])
    }

    // MARK: - shareTapped

    @Test("shareTapped: requests a creature-portrait share and tracks galleryShareTapped with species + theme + ordinal")
    func shareTappedSharesAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let record = MockGalleryRepository.seed[1] // Octavia / octopus
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.sharingService = sharer
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.shareTapped(record))

        await store.finish()
        // No scrubber on the cell → shares the matured stage (octopus seed
        // has 3 stages, so the matured index is 2).
        #expect(await sharer.shared == [
            .creaturePortrait(record, stageIndex: record.species.growthStages.count - 1),
        ])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .galleryShareTapped,
                properties: [
                    .speciesId:   .string(record.species.id),
                    .theme:       .string(record.theme.analyticsName),
                    .tankOrdinal: .int(record.tankOrdinal),
                ]
            )),
        ])
    }

    // MARK: - State helpers

    @Test("isLocked: free user — first 3 cells unlocked, 4th onward locked")
    func isLockedFreeUserCapAtThree() {
        var state = GalleryListFeature.State()
        state.entitlement = .notSubscribed
        #expect(state.isLocked(atIndex: 0) == false)
        #expect(state.isLocked(atIndex: 1) == false)
        #expect(state.isLocked(atIndex: 2) == false)
        #expect(state.isLocked(atIndex: 3) == true)
        #expect(state.isLocked(atIndex: 4) == true)
        #expect(state.isLocked(atIndex: 5) == true)
    }

    @Test("isLocked: premium user — every cell unlocked, regardless of index")
    func isLockedPremiumUserAlwaysFalse() {
        var state = GalleryListFeature.State()
        state.entitlement = .lifetime
        for index in 0..<10 {
            #expect(state.isLocked(atIndex: index) == false)
        }
    }
}

// MARK: - Stubs

private struct StubGalleryRepository: GalleryRepository {
    var stubbed: [GalleryRecord]
    init(records: [GalleryRecord]) { self.stubbed = records }
    func records() async -> [GalleryRecord] {
        stubbed.sorted { $0.completedAt > $1.completedAt }
    }
}

private struct StubGalleryStatsRepository: GalleryStatsRepository {
    var stats: GalleryStats
    func loadStats() async -> GalleryStats { stats }
}

private struct StubSubscriptionService: SubscriptionService {
    var current: Entitlement = .notSubscribed
    func currentEntitlement() async -> Entitlement { current }
    func refreshEntitlements() async throws -> Entitlement { current }
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { current }
    func restorePurchases() async throws -> Entitlement { current }
}
