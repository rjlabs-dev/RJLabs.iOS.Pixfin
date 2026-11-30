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
        daysActiveCount: 25
    )

    private static let catalog = BundledSpeciesRepository().allSpecies()

    private static func species(_ id: String) -> Species {
        BundledSpeciesRepository().species(id: id)!
    }

    // MARK: - onLoad

    @Test("onLoad → free user, 0 records: catalog seeded synchronously, stats resolved")
    func onLoadFreeUserNoRecords() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: [])
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
            // The catalog is a bundled in-memory read, so it lands in the same
            // reducer pass rather than through the effect - the grid draws all
            // its slots before the roster resolves.
            $0.catalog = Self.catalog
        }
        await store.receive(\.loadResolved) {
            $0.records = []
            $0.stats = Self.stubStats
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        // The screen on arrival, the counts once the load lands. Reported from `.onLoad` the
        // counts were the pre-base zeros, which for an empty roster happens to be the right
        // answer and for everyone else was simply false - see the settled-report test below.
        #expect(recorded == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:     .int(0),
                    .speciesCollected: .int(0),
                    .isPremium:        .bool(false),
                ]
            )),
        ])
    }

    /// The reason the report moved off `.onLoad`: that closure runs before the base reducer,
    /// so it described the roster the *previous* load left behind - zero on a cold open, for
    /// every user, whatever their gallery held. A device log caught it plainly, with
    /// `records_count: 0` two events before a `gallery_species_tapped { raised_count: 6 }`.
    @Test("the cold-open report describes the roster that loaded, not the one before it")
    func coldOpenReportsTheSettledRoster() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let seed = (0..<4).map { Self.record(species: goldfish, index: $0) }
        let store = TestStore(initialState: GalleryListFeature.State()) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: seed)
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
            $0.catalog = Self.catalog
        }
        await store.receive(\.loadResolved) {
            $0.records = seed.sorted { $0.completedAt > $1.completedAt }
            $0.stats = Self.stubStats
            $0.isLoading = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:     .int(4),
                    .speciesCollected: .int(1),
                    .isPremium:        .bool(false),
                ]
            )),
        ])
    }

    @Test("onLoad → premium user with the full seed: every species collected")
    func onLoadPremiumFullSeed() async {
        let seed = MockGalleryRepository.seed
        let initial = GalleryListFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }

        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: seed)
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = BundledSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
            $0.catalog = Self.catalog
        }
        await store.receive(\.loadResolved) {
            $0.records = seed.sorted { $0.completedAt > $1.completedAt }
            $0.stats = Self.stubStats
            $0.isLoading = false
        }

        // The dev seed is one record per catalog species, so a full seed is a
        // complete collection - the state the grid's "done" framing has to
        // survive.
        #expect(store.state.collection.speciesCollected == Self.catalog.count)
        #expect(store.state.collection.biomesComplete == SpeciesTheme.allCases.count)
        #expect(store.state.collection.closestSection() == nil)
    }

    // MARK: - Refreshing the snapshot

    /// The roster is a snapshot, so something has to invalidate it. Nothing did: a creature
    /// archived mid-session was missing from the grid, and from every count
    /// `gallery_viewed` reported, until the app was relaunched.
    ///
    /// The seeded record stands for a stale load; the stub returns the creature that was
    /// archived after it. The assertion is that the refresh seats the newer one.
    @Test("rosterRefreshRequested reloads the roster, and reports nothing")
    func rosterRefreshReloadsSilently() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let archived = Self.record(species: goldfish, index: 0)
        var initial = GalleryListFeature.State()
        initial.catalog = Self.catalog
        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: [archived])
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.rosterRefreshRequested)
        await store.receive(\.loadResolved) {
            $0.records = [archived]
            $0.stats = Self.stubStats
        }

        await store.finish()
        // Silent: nobody looked at anything, so there is no view to report. Reporting here
        // would put a `gallery_viewed` against a tab the user is not even on - which is what
        // `reportsView` on the resolved load exists to say.
        #expect(await recorder.commands == [])
    }

    /// `isLoading` deliberately stays down through a refresh: the grid already has a roster
    /// to draw, so raising it would flash a spinner over content for the length of an
    /// in-memory read and say nothing the user did not already know.
    @Test("a refresh never raises the loading flag")
    func refreshDoesNotFlashLoading() async {
        var initial = GalleryListFeature.State()
        initial.catalog = Self.catalog
        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: [])
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.rosterRefreshRequested)
        #expect(store.state.isLoading == false)
        await store.receive(\.loadResolved) {
            $0.stats = Self.stubStats
        }
        await store.finish()
    }

    /// The second, self-healing trigger: coming back to the tab reloads as well, so the grid
    /// converges on whatever the slice holds even if some future writer never announces
    /// itself. It still reports its view event from pre-reload state - see the analytics
    /// note on the action - which is accurate because the completion refresh has already
    /// landed by the time anyone can switch tabs.
    @Test("tabReappeared reloads the roster and reports the roster it reloaded")
    func tabReappearedReloads() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let archived = Self.record(species: goldfish, index: 0)
        var initial = GalleryListFeature.State()
        initial.catalog = Self.catalog
        let store = TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = StubGalleryRepository(records: [archived])
            $0.galleryStatsRepository = StubGalleryStatsRepository(stats: Self.stubStats)
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared)
        await store.receive(\.loadResolved) {
            $0.records = [archived]
            $0.stats = Self.stubStats
        }

        await store.finish()
        // The track without a screen - `AppFeature` announces that for the tab - and the
        // counts are the ones the reload just seated, not the ones the tab was carrying
        // when the user arrived.
        #expect(await recorder.commands == [
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:     .int(1),
                    .speciesCollected: .int(1),
                    .isPremium:        .bool(false),
                ]
            )),
        ])
    }

    // MARK: - speciesTapped routing

    @Test("speciesTapped → not yet raised: opens the species preview")
    func speciesTappedUnraisedOpensPreview() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let store = Self.makeStore(records: [], recorder: recorder)

        await store.send(.speciesTapped(goldfish))
        await store.receive(\.delegate.openSpeciesPreview, goldfish)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .gallerySpeciesTapped,
                properties: [
                    .speciesId:   .string("goldfish"),
                    .theme:       .string("freshwater"),
                    .isCollected: .bool(false),
                    .raisedCount: .int(0),
                ]
            )),
        ])
    }

    @Test("speciesTapped → exactly one creature: opens the roster, not that creature's entry")
    func speciesTappedSingleRecordOpensRoster() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let record = Self.record(species: goldfish, index: 0)
        let store = Self.makeStore(records: [record], recorder: recorder)

        await store.send(.speciesTapped(goldfish))
        // Every collected cell lands on the same kind of screen. A roster of one
        // is not a screen to be skipped: it states how many times the species has
        // been raised, which is exactly what a cell holding one creature would
        // otherwise never say.
        await store.receive(\.delegate.openSpeciesRoster, goldfish)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .gallerySpeciesTapped,
                properties: [
                    .speciesId:   .string("goldfish"),
                    .theme:       .string("freshwater"),
                    .isCollected: .bool(true),
                    .raisedCount: .int(1),
                ]
            )),
        ])
    }

    @Test("speciesTapped → two or more creatures: opens the species roster")
    func speciesTappedMultipleRecordsOpensRoster() async {
        let goldfish = Self.species("goldfish")
        let records = (0..<3).map { Self.record(species: goldfish, index: $0) }
        let store = Self.makeStore(records: records)

        await store.send(.speciesTapped(goldfish))
        await store.receive(\.delegate.openSpeciesRoster, goldfish)
    }

    // MARK: - Nothing is locked

    /// The grid used to lock the four paid biomes for a free user and cap their
    /// roster at three creatures. The hard paywall is the only paywall now, so a
    /// non-subscriber who can see this tab - somebody inside their grace, or on a
    /// fresh install before StoreKit has answered - reaches everything a
    /// subscriber does. These pin that, so a lock cannot quietly come back.
    @Test("speciesTapped → a paid biome's species opens normally for a non-subscriber")
    func speciesTappedPaidBiomeOpensForANonSubscriber() async {
        let recorder = RecordingAnalyticsProvider()
        let octopus = Self.species("octopus")
        let store = Self.makeStore(records: [], entitlement: .notSubscribed, recorder: recorder)

        await store.send(.speciesTapped(octopus))
        await store.receive(\.delegate.openSpeciesPreview, octopus)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .gallerySpeciesTapped,
                properties: [
                    .speciesId:   .string("octopus"),
                    .theme:       .string("tropical-reef"),
                    .isCollected: .bool(false),
                    .raisedCount: .int(0),
                ]
            )),
        ])
    }

    @Test("speciesTapped → premium user reaches a paid biome's species normally")
    func speciesTappedPremiumBiomeUnlocked() async {
        let octopus = Self.species("octopus")
        let store = Self.makeStore(records: [], entitlement: .lifetime)

        await store.send(.speciesTapped(octopus))
        await store.receive(\.delegate.openSpeciesPreview, octopus)
    }

    /// The shape of the old cap: a non-subscriber past three creatures, whose
    /// Guppy cell holds one creature the cap used to veil. It opens its roster
    /// like every other collected cell, and nothing on the way is withheld.
    @Test("speciesTapped → a non-subscriber past three creatures still opens every collected species")
    func speciesTappedPastThreeCreaturesOpensRoster() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let guppy = Self.species("guppy")
        let jellyfish = Self.species("jellyfish")
        let records = [Self.record(species: guppy, index: 0)]
            + (1...5).map { Self.record(species: goldfish, index: $0) }
            + [Self.record(species: jellyfish, index: 6)]
        let store = Self.makeStore(records: records, entitlement: .notSubscribed, recorder: recorder)

        for species in [goldfish, guppy, jellyfish] {
            #expect(store.state.route(for: species) == .roster, "\(species.id) must open its roster")
        }

        await store.send(.speciesTapped(guppy))
        await store.receive(\.delegate.openSpeciesRoster, guppy)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .gallerySpeciesTapped,
                properties: [
                    .speciesId:   .string("guppy"),
                    .theme:       .string("freshwater"),
                    .isCollected: .bool(true),
                    .raisedCount: .int(1),
                ]
            )),
        ])
    }

    @Test("browseSpeciesTapped opens the encyclopedia and tracks it")
    func browseSpeciesTapped() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(records: [], recorder: recorder)

        await store.send(.browseSpeciesTapped)
        await store.receive(\.delegate.openEncyclopedia)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .galleryBrowseSpeciesTapped))])
    }

    @Test("addMemoryTapped asks for a memory and tracks nothing")
    func addMemoryTapped() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(records: [], recorder: recorder)

        await store.send(.addMemoryTapped)
        await store.receive(\.delegate.addMemoryRequested)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Roster share

    @Test("shareRosterTapped → premium shares every creature and the true total")
    func shareRosterPremiumSharesAll() async {
        let sharing = RecordingSharingService()
        let store = Self.makeStore(
            records: Self.roster(count: 5),
            entitlement: .lifetime,
            sharingService: sharing
        )

        await store.send(.shareRosterTapped)
        await store.finish()

        let shared = await sharing.shared
        #expect(shared.count == 1)
        if case let .creatureRoster(creatures, total) = shared.first {
            #expect(creatures.count == 5)
            #expect(total == 5)
        } else {
            Issue.record("expected a creatureRoster share")
        }
    }

    /// A free user's card used to draw only the three creatures the cap kept.
    /// Nothing is capped now, so a non-subscriber shares the whole roster too.
    @Test("shareRosterTapped → a non-subscriber shares every creature as well")
    func shareRosterNonSubscriberSharesAll() async {
        let sharing = RecordingSharingService()
        let goldfish = Self.species("goldfish")
        let store = Self.makeStore(
            records: (0..<5).map { Self.record(species: goldfish, index: $0) },
            entitlement: .notSubscribed,
            sharingService: sharing
        )

        await store.send(.shareRosterTapped)
        await store.finish()

        let shared = await sharing.shared
        if case let .creatureRoster(creatures, total) = shared.first {
            #expect(creatures.count == 5)
            #expect(total == 5)
        } else {
            Issue.record("expected a creatureRoster share")
        }
    }

    @Test("shareRosterTapped on an empty roster is a silent no-op")
    func shareRosterEmptyIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let sharing = RecordingSharingService()
        let store = Self.makeStore(records: [], sharingService: sharing, recorder: recorder)

        await store.send(.shareRosterTapped)
        await store.finish()

        #expect(await sharing.shared.isEmpty)
        #expect(await recorder.commands == [])
    }

    /// The roster card draws each creature in the colours it was raised in,
    /// newest first - the oldest included, which the cap used to leave off.
    @Test("the shareable roster draws every creature in its own morph, newest first")
    func shareableRosterDrawsEveryMorph() {
        var state = GalleryListFeature.State()
        let goldfish = Self.species("goldfish")
        var roster = (0..<5).map { Self.record(species: goldfish, index: $0) }
        roster[4] = Self.wearing(roster[4], variantID: "sarasa")
        roster[0] = Self.wearing(roster[0], variantID: "shubunkin")
        state.records = roster
        state.$entitlement.withLock { $0 = .notSubscribed }

        let shared = state.shareableRoster
        #expect(shared.map(\.id) == roster.reversed().map(\.id))
        #expect(shared.first?.variantID == "sarasa")
        #expect(shared.last?.variantID == "shubunkin")
    }

    // MARK: - Helpers

    /// A store seeded with `records` and a catalog already loaded (no fetch),
    /// plus a chosen entitlement - the three inputs the routing rule reads.
    fileprivate static func makeStore(
        records: [GalleryRecord],
        entitlement: Entitlement = .notSubscribed,
        sharingService: any SharingService & Sendable = InertSharingService(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<GalleryListFeature> {
        var initial = GalleryListFeature.State()
        initial.records = records
        initial.catalog = Self.catalog
        initial.$entitlement.withLock { $0 = entitlement }
        return TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.sharingService = sharingService
            $0.analyticsService = AnalyticsServiceImpl(providers: recorder.map { [$0] } ?? [])
        }
    }

    /// One archived creature of `species`, with a completion date that grows
    /// with `index` so `sortedRecords` has a deterministic order to assert.
    fileprivate static func record(species: Species, index: Int) -> GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "DDDD0000-0000-0000-0000-\(String(format: "%012d", index))")!,
            tankID: UUID(uuidString: "DDDD1111-0000-0000-0000-\(String(format: "%012d", index))")!,
            tankOrdinal: index + 1,
            creatureName: "Creature \(index)",
            species: species,
            theme: species.theme,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: TimeInterval(index + 1) * 86_400),
            daysToComplete: 5,
            totalSteps: 40_000,
            seed: 0
        )
    }

    /// The same record, archived wearing a colour morph.
    fileprivate static func wearing(_ record: GalleryRecord, variantID: String) -> GalleryRecord {
        GalleryRecord(
            id: record.id,
            tankID: record.tankID,
            tankOrdinal: record.tankOrdinal,
            creatureName: record.creatureName,
            species: record.species,
            theme: record.theme,
            journeyID: record.journeyID,
            growthSegmentsPerBar: record.growthSegmentsPerBar,
            stepsSegmentsPerBar: record.stepsSegmentsPerBar,
            startedAt: record.startedAt,
            completedAt: record.completedAt,
            daysToComplete: record.daysToComplete,
            totalSteps: record.totalSteps,
            decorPlacements: record.decorPlacements,
            seed: record.seed,
            dailyEffort: record.dailyEffort,
            variantID: variantID
        )
    }

    /// `count` archived creatures of one species, newest last.
    fileprivate static func roster(count: Int) -> [GalleryRecord] {
        let jellyfish = species("jellyfish")
        return (0..<count).map { record(species: jellyfish, index: $0) }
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
