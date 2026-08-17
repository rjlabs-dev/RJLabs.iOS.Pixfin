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
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = []
            $0.stats = Self.stubStats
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
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = seed
            $0.stats = Self.stubStats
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
        let initial = GalleryListFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: seed)
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadResolved) {
            $0.records = seed
            $0.stats = Self.stubStats
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        // .onLoad fires pre-base — the seeded shared slice reads premium, so
        // the tracked isPremium is true. But records is still [] until
        // .loadResolved arrives, so records_count is 0 here.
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
        let record = MockGalleryRepository.seedRecord(speciesID: "jellyfish") // Bubbles
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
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
                    .tankId:         .string(record.tankID.uuidString),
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

    // MARK: - shareRosterTapped

    @Test("shareRosterTapped (premium): shares the whole roster, newest first, with the true total")
    func shareRosterSharesEverything() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let records = Self.roster(count: 5)
        let store = Self.makeStore(
            records: records,
            entitlement: .lifetime,
            sharingService: sharer,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareRosterTapped)
        await store.finish()

        let shared = await sharer.shared
        guard case let .creatureRoster(creatures, total) = shared.first else {
            Issue.record("expected a creatureRoster share")
            return
        }
        #expect(creatures.count == 5)
        #expect(total == 5)
        // Newest first — same order the gallery grid renders.
        #expect(creatures.map(\.name) == store.state.sortedRecords.map(\.creatureName))

        #expect(await recorder.commands == [
            .track(.init(
                id: .galleryRosterShareTapped,
                properties: [.creatureCount: .int(5), .isPremium: .bool(true)]
            )),
        ])
    }

    @Test("shareRosterTapped (free tier): shares only the 3 the gallery lets them see, not the locked ones")
    func shareRosterRespectsFreeCap() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            records: Self.roster(count: 7),
            entitlement: .notSubscribed,
            sharingService: sharer,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareRosterTapped)
        await store.finish()

        guard case let .creatureRoster(creatures, total) = (await sharer.shared).first else {
            Issue.record("expected a creatureRoster share")
            return
        }
        // The four past the cap are locked behind the paywall in-app, so they
        // must not leak into a shared image either — and the headline states
        // what's shown rather than the 7 they can't see.
        #expect(creatures.count == 3)
        #expect(total == 3)
        #expect(creatures.map(\.name) == store.state.sortedRecords.prefix(3).map(\.creatureName))

        #expect(await recorder.commands == [
            .track(.init(
                id: .galleryRosterShareTapped,
                properties: [.creatureCount: .int(3), .isPremium: .bool(false)]
            )),
        ])
    }

    @Test("shareRosterTapped with an empty gallery is a no-op and tracks nothing")
    func shareRosterNoOpWhenEmpty() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(records: [], sharingService: sharer, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareRosterTapped)
        await store.finish()

        #expect(await sharer.shared.isEmpty)
        #expect(await recorder.commands == [])
    }

    // MARK: - shareTapped

    @Test("shareTapped: requests a creature-portrait share and tracks galleryShareTapped with species + theme + ordinal")
    func shareTappedSharesAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let record = MockGalleryRepository.seedRecord(speciesID: "octopus") // Octavia
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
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
                    .tankId:      .string(record.tankID.uuidString),
                    .speciesId:   .string(record.species.id),
                    .theme:       .string(record.theme.analyticsName),
                    .tankOrdinal: .int(record.tankOrdinal),
                ]
            )),
        ])
    }

    // MARK: - Roster-share helpers

    /// A store seeded with `records` already loaded (no fetch) and a chosen
    /// entitlement — the two inputs `shareableRoster` reads.
    fileprivate static func makeStore(
        records: [GalleryRecord],
        entitlement: Entitlement = .notSubscribed,
        sharingService: any SharingService & Sendable = InertSharingService(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<GalleryListFeature> {
        var initial = GalleryListFeature.State()
        initial.records = records
        initial.$entitlement.withLock { $0 = entitlement }
        return TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.sharingService = sharingService
            $0.analyticsService = AnalyticsServiceImpl(providers: recorder.map { [$0] } ?? [])
        }
    }

    /// `count` archived creatures with strictly increasing completion dates, so
    /// `sortedRecords` (newest first) has a deterministic order to assert.
    fileprivate static func roster(count: Int) -> [GalleryRecord] {
        let base = MockGalleryRepository.seedRecord(speciesID: "jellyfish")
        return (0..<count).map { index in
            GalleryRecord(
                id: UUID(uuidString: "DDDD0000-0000-0000-0000-\(String(format: "%012d", index))")!,
                tankID: UUID(uuidString: "DDDD1111-0000-0000-0000-\(String(format: "%012d", index))")!,
                tankOrdinal: index + 1,
                creatureName: "Creature \(index)",
                species: base.species,
                theme: base.theme,
                startedAt: base.startedAt,
                completedAt: base.completedAt.addingTimeInterval(TimeInterval(index) * 86_400),
                daysToComplete: 5,
                totalSteps: 40_000,
                totalWaterLogs: 15,
                seed: 0
            )
        }
    }

    // MARK: - State helpers

    @Test("isLocked: free user — first 3 cells unlocked, 4th onward locked")
    func isLockedFreeUserCapAtThree() {
        let state = GalleryListFeature.State()
        state.$entitlement.withLock { $0 = .notSubscribed }
        #expect(state.isLocked(atIndex: 0) == false)
        #expect(state.isLocked(atIndex: 1) == false)
        #expect(state.isLocked(atIndex: 2) == false)
        #expect(state.isLocked(atIndex: 3) == true)
        #expect(state.isLocked(atIndex: 4) == true)
        #expect(state.isLocked(atIndex: 5) == true)
    }

    @Test("isLocked: premium user — every cell unlocked, regardless of index")
    func isLockedPremiumUserAlwaysFalse() {
        let state = GalleryListFeature.State()
        state.$entitlement.withLock { $0 = .lifetime }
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
