import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Paywall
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
        // Fires against pre-base state, so every count is still the initial
        // zero - including `species_collected`, which reads an empty catalog.
        #expect(recorded == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: [
                    .recordsCount:     .int(0),
                    .speciesCollected: .int(0),
                    .freeCapApplies:   .bool(false),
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
        #expect(store.state.collection.closestSection(unlockedOnly: false) == nil)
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

    @Test("speciesTapped → exactly one creature: skips the roster, opens the entry")
    func speciesTappedSingleRecordOpensEntry() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let record = Self.record(species: goldfish, index: 0)
        let store = Self.makeStore(records: [record], recorder: recorder)

        await store.send(.speciesTapped(goldfish))
        // A roster of one exists only to be tapped through, so it is skipped.
        await store.receive(\.delegate.openEntry, record)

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

    @Test("speciesTapped → a single creature past the free cap opens the paywall, not the entry")
    func speciesTappedCappedSingleRecordOpensPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let betta = Self.species("betta")
        // Four goldfish are newer than the lone betta, so on the free tier the
        // betta is the one past the 3-creature cap - and its cell holds exactly
        // one record, so there is no roster to veil it in.
        let records = (0..<4).map { Self.record(species: goldfish, index: $0 + 1) }
            + [Self.record(species: betta, index: 0)]
        let store = Self.makeStore(records: records, recorder: recorder)

        await store.send(.speciesTapped(betta))
        await store.receive(\.delegate.requestPaywall, .galleryFreeCap)

        await store.finish()
        // Reported as the cap, matching a capped roster row - not as a species
        // view, which never happened.
        #expect(await recorder.commands == [
            .track(.init(id: .galleryFreeCapOverlayTapped)),
        ])
    }

    @Test("a premium user reaches that same single creature normally")
    func speciesTappedCappedSingleRecordUnlockedForPremium() async {
        let goldfish = Self.species("goldfish")
        let betta = Self.species("betta")
        let bettaRecord = Self.record(species: betta, index: 0)
        let records = (0..<4).map { Self.record(species: goldfish, index: $0 + 1) } + [bettaRecord]
        let store = Self.makeStore(records: records, entitlement: .lifetime, recorder: nil)

        await store.send(.speciesTapped(betta))
        await store.receive(\.delegate.openEntry, bettaRecord)
    }

    @Test("speciesTapped → two or more creatures: opens the species roster")
    func speciesTappedMultipleRecordsOpensRoster() async {
        let goldfish = Self.species("goldfish")
        let records = (0..<3).map { Self.record(species: goldfish, index: $0) }
        let store = Self.makeStore(records: records)

        await store.send(.speciesTapped(goldfish))
        await store.receive(\.delegate.openSpeciesRoster, goldfish)
    }

    @Test("speciesTapped → locked biome on the free tier: opens the paywall, not a species screen")
    func speciesTappedLockedBiomeOpensPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let octopus = Self.species("octopus")
        let store = Self.makeStore(records: [], entitlement: .notSubscribed, recorder: recorder)

        await store.send(.speciesTapped(octopus))
        await store.receive(\.delegate.requestPaywall, .galleryLockedBiome)

        await store.finish()
        let recorded = await recorder.commands
        // A locked tap reports itself as a locked tap: folding it into
        // `gallery_species_tapped` would make the browse funnel count taps that
        // never reached a species.
        #expect(recorded == [
            .track(.init(
                id: .galleryLockedBiomeTapped,
                properties: [
                    .theme:     .string("tropical-reef"),
                    .speciesId: .string("octopus"),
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

    // MARK: - Cap banner

    @Test("capBannerTapped emits the free-cap paywall entry point")
    func capBannerTappedRequestsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(records: Self.roster(count: 5), recorder: recorder)

        await store.send(.capBannerTapped)
        await store.receive(\.delegate.requestPaywall, .galleryFreeCap)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .galleryCapBannerTapped))])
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

    @Test("shareRosterTapped → free tier shares exactly the three kept creatures")
    func shareRosterFreeSharesThree() async {
        let sharing = RecordingSharingService()
        let store = Self.makeStore(
            records: Self.roster(count: 5),
            entitlement: .notSubscribed,
            sharingService: sharing
        )

        await store.send(.shareRosterTapped)
        await store.finish()

        let shared = await sharing.shared
        if case let .creatureRoster(creatures, total) = shared.first {
            // A creature the app has locked must not leak into a shared image
            // either, so the card's own total is the visible count.
            #expect(creatures.count == 3)
            #expect(total == 3)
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

    // MARK: - State helpers

    @Test("lockedRecordIDs: free tier locks everything past the newest three")
    func lockedRecordIDsFreeTier() {
        var state = GalleryListFeature.State()
        state.records = Self.roster(count: 5)
        state.$entitlement.withLock { $0 = .notSubscribed }

        let kept = state.sortedRecords.prefix(3).map(\.id)
        let locked = state.sortedRecords.dropFirst(3).map(\.id)

        #expect(state.lockedRecordIDs == Set(locked))
        #expect(kept.allSatisfy { !state.lockedRecordIDs.contains($0) })
        #expect(state.freeCapApplies)
        #expect(state.capStatus == GalleryCapStatus(kept: 3, total: 5))
    }

    @Test("lockedRecordIDs: premium locks nothing and shows no cap banner")
    func lockedRecordIDsPremium() {
        var state = GalleryListFeature.State()
        state.records = Self.roster(count: 12)
        state.$entitlement.withLock { $0 = .lifetime }

        #expect(state.lockedRecordIDs.isEmpty)
        #expect(state.freeCapApplies == false)
        #expect(state.capStatus == nil)
    }

    @Test("capStatus is nil at or below the cap, so the banner never appears early")
    func capStatusNilAtOrBelowLimit() {
        var state = GalleryListFeature.State()
        state.$entitlement.withLock { $0 = .notSubscribed }
        for count in 0...3 {
            state.records = Self.roster(count: count)
            #expect(state.capStatus == nil)
            #expect(state.lockedRecordIDs.isEmpty)
        }
    }

    @Test("isUnlocked: only Freshwater is reachable on the free tier; all biomes on premium")
    func isUnlockedPerTheme() {
        let state = GalleryListFeature.State()
        state.$entitlement.withLock { $0 = .notSubscribed }
        #expect(state.isUnlocked(.freshwater))
        #expect(state.isUnlocked(.tropicalReef) == false)
        #expect(state.isUnlocked(.amazon) == false)

        state.$entitlement.withLock { $0 = .lifetime }
        #expect(SpeciesTheme.allCases.allSatisfy { state.isUnlocked($0) })
    }

    @Test("a collected species stays collected once the cap bites")
    func cappedRecordsStillFillTheirCell() {
        var state = GalleryListFeature.State()
        state.catalog = Self.catalog
        state.$entitlement.withLock { $0 = .notSubscribed }
        // Four goldfish: the oldest is past the cap.
        let goldfish = Self.species("goldfish")
        state.records = (0..<4).map { Self.record(species: goldfish, index: $0) }

        #expect(state.lockedRecordIDs.count == 1)
        // The cap is on creatures, never on slots - taking a filled cell back
        // would undo something the user had already earned.
        let entry = state.collection.entry(forSpeciesID: "goldfish")
        #expect(entry?.isCollected == true)
        #expect(entry?.raisedCount == 4)
        #expect(state.collection.speciesCollected == 1)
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
            totalWaterLogs: 15,
            seed: 0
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
