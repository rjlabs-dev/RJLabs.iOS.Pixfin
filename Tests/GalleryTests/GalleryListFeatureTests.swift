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
                    .freeCapApplies:   .bool(false),
                    .isPremium:        .bool(false),
                ]
            )),
        ])
    }

    /// The reason the report moved off `.onLoad`: that closure runs before the base reducer,
    /// so it described the roster the *previous* load left behind - zero on a cold open, for
    /// every user, whatever their gallery held. A device log caught it plainly, with
    /// `records_count: 0, free_cap_applies: false` two events before a
    /// `gallery_species_tapped { raised_count: 6 }`. `free_cap_applies` is a conversion
    /// flag, so it read false for every capped free user on the impression that opens their
    /// session.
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
                    // Four archived creatures on a free tier: the cap is biting, and this is
                    // the flag that used to say otherwise on every launch.
                    .freeCapApplies:   .bool(true),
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
                    .freeCapApplies:   .bool(false),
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

    @Test("a premium user reaches a single creature past the free tier's cap normally")
    func speciesTappedCappedSingleRecordUnlockedForPremium() async {
        let goldfish = Self.species("goldfish")
        let betta = Self.species("betta")
        let bettaRecord = Self.record(species: betta, index: 0)
        let records = (0..<4).map { Self.record(species: goldfish, index: $0 + 1) } + [bettaRecord]
        let store = Self.makeStore(records: records, entitlement: .lifetime, recorder: nil)

        await store.send(.speciesTapped(betta))
        // The roster, with its one row unveiled - the cap does not apply to a
        // subscriber, so the creature behind it is reachable in one more tap.
        await store.receive(\.delegate.openSpeciesRoster, betta)
        #expect(store.state.lockedRecordIDs.isEmpty)
    }

    // MARK: - Regression: a free-biome cell must never jump to the paywall

    @Test("speciesTapped → a collected Freshwater species past the cap opens its roster, not the paywall")
    func speciesTappedCappedFreshwaterCellOpensRoster() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let guppy = Self.species("guppy")
        // The state from the bug report: a free user well past the 3-creature
        // cap whose Guppy cell holds exactly one aged-out creature. Freshwater
        // is the free theme, so the cell draws bright and carries no lock badge
        // - indistinguishable from the Goldfish cell beside it, which opens a
        // roster - and yet tapping it used to land on the paywall.
        let guppyRecord = Self.record(species: guppy, index: 0)
        let records = [guppyRecord] + (1...5).map { Self.record(species: goldfish, index: $0) }
        let store = Self.makeStore(records: records, recorder: recorder)

        // Preconditions: the cap really is biting, and it really is this record
        // that aged out. Without them the assertions below could pass for the
        // wrong reason.
        #expect(store.state.freeCapApplies)
        #expect(store.state.lockedRecordIDs.contains(guppyRecord.id))

        await store.send(.speciesTapped(guppy))
        // The roster, not the entry and not the paywall: the cap stays enforced
        // (the row arrives veiled) and stays visible, while the cell behaves
        // like every other collected cell in an unlocked biome.
        await store.receive(\.delegate.openSpeciesRoster, guppy)

        await store.finish()
        // And it reports as a species tap, because it reached a species screen.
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

    @Test("no collected species in an unlocked biome routes a cell tap to the paywall")
    func noCollectedCellInAnUnlockedBiomeRoutesToPaywall() {
        var state = GalleryListFeature.State()
        state.catalog = Self.catalog
        state.$entitlement.withLock { $0 = .notSubscribed }

        // Three goldfish take every kept slot, leaving the Betta and Guppy cells
        // holding exactly one aged-out record each - the shape the bug report is
        // a single frame of. All three species stay collected, so all three must
        // open a screen.
        let betta = Self.species("betta")
        let guppy = Self.species("guppy")
        let goldfish = Self.species("goldfish")
        let capped = [Self.record(species: betta, index: 0), Self.record(species: guppy, index: 1)]
        state.records = capped + (2...4).map { Self.record(species: goldfish, index: $0) }

        #expect(state.lockedRecordIDs == Set(capped.map(\.id)))

        for species in [goldfish, betta, guppy] {
            #expect(
                state.route(for: species) == .roster,
                "\(species.id) is collected in an unlocked biome and must open a screen"
            )
        }
    }

    @Test("the cap keeps three creatures the user can open, not three it has already locked by biome")
    func capKeepsReachableCreaturesRatherThanStackingWithTheBiomeGate() {
        var state = GalleryListFeature.State()
        state.catalog = Self.catalog
        state.$entitlement.withLock { $0 = .notSubscribed }

        // The dev roster's shape, and any lapsed subscriber's: the three newest
        // creatures are all in premium biomes. Taking the newest three of the
        // whole roster spent every kept slot on creatures the biome gate was
        // already withholding, so the banner promised three kept while every
        // reachable row came out veiled - nothing readable anywhere.
        let goldfish = Self.species("goldfish")
        let betta = Self.species("betta")
        let jellyfish = Self.species("jellyfish")
        let reachable = (0..<2).map { Self.record(species: goldfish, index: $0) }
            + [Self.record(species: betta, index: 2)]
        state.records = reachable + (3..<6).map { Self.record(species: jellyfish, index: $0) }

        // The cap withholds on its own account only: it takes the newest three
        // creatures the user can actually open, so it never doubles up with a
        // gate that has already withheld one.
        #expect(state.lockedRecordIDs.isDisjoint(with: Set(reachable.map(\.id))))
        #expect(state.capStatus == GalleryCapStatus(kept: 3, total: 6))
        // And the free tier really can read them: Betta holds one unlocked
        // record, Goldfish two - both reached through their roster, and neither
        // veiled once there.
        #expect(state.route(for: betta) == .roster)
        #expect(state.route(for: goldfish) == .roster)
        // The premium biome is still gated - by its own gate, which is correct.
        #expect(state.route(for: jellyfish) == .lockedBiome)
    }

    @Test("capStatus reports what it actually kept when fewer than three creatures are reachable")
    func capStatusCountsKeptRatherThanAssumingTheLimit() {
        var state = GalleryListFeature.State()
        state.catalog = Self.catalog
        state.$entitlement.withLock { $0 = .notSubscribed }

        // One Freshwater creature behind five premium-biome ones: the roster
        // keeps one, so a banner claiming three would overstate it.
        let goldfish = Self.species("goldfish")
        let jellyfish = Self.species("jellyfish")
        state.records = [Self.record(species: goldfish, index: 0)]
            + (1..<6).map { Self.record(species: jellyfish, index: $0) }

        #expect(state.capStatus == GalleryCapStatus(kept: 1, total: 6))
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
        // Case only: `requestPaywall` carries an entry point AND the gating
        // species now, and a two-value case path yields a tuple, which is not
        // `Equatable`. What it carries is pinned in
        // `GalleryListNavigationStackFeatureTests`, which sends this delegate
        // and asserts the paywall state built from it - and the species and its
        // theme are asserted below on `gallery_locked_biome_tapped` besides.
        await store.receive(\.delegate.requestPaywall)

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
        // Case only, per the note on the locked-biome test above. Which entry
        // point the cap banner asks for is pinned in
        // `GalleryListNavigationStackFeatureTests`.
        await store.receive(\.delegate.requestPaywall)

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
        // Freshwater, so all five are reachable and the cap is the only thing
        // deciding which three the card draws.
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

    // MARK: - Purchased morphs and the free cap

    /// A purchased colour morph gets **first claim on a kept slot**, never a
    /// fourth one. Veiling a creature someone paid $0.99 to commission is a
    /// rug-pull that would land weeks after the purchase, so the morph is
    /// preferred over a canonical creature - but the gallery still keeps
    /// exactly three, because an exemption turned a stream of consumables into
    /// unlimited gallery: the headline benefit of a $29.99/yr subscription, had
    /// for a third of the price.
    ///
    /// The visible consequence, asserted below, is that the newest creature is
    /// no longer always kept.
    @Test("a purchased morph wins a kept slot rather than adding one")
    func purchasedMorphWinsAKeptSlot() {
        var state = GalleryListFeature.State()
        var roster = Self.roster(count: 5)
        // The oldest record, so under the plain newest-three rule it would be
        // among the first to be veiled.
        roster[0] = Self.purchased(roster[0], variantID: "shubunkin")
        state.records = roster
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(!state.lockedRecordIDs.contains(roster[0].id))
        // And it cost a slot: only the two newest canonical creatures are kept
        // beside it, so the third-newest is veiled in the morph's favour.
        let canonical = state.sortedRecords.filter { $0.variantID == nil }
        #expect(canonical.prefix(2).allSatisfy { !state.lockedRecordIDs.contains($0.id) })
        #expect(state.lockedRecordIDs.contains(canonical[2].id))
        #expect(state.lockedRecordIDs.count == 2)
    }

    /// The claim follows the money, not the colour. A morph can be taken back
    /// off mid-tank, so a creature can be archived canonical by someone who
    /// paid $0.99 for it - and passing that over for a newer creature is the
    /// same rug-pull, one change of mind further along.
    @Test("a morph bought and then taken back off still wins a kept slot")
    func revertedMorphStillWinsAKeptSlot() {
        var state = GalleryListFeature.State()
        var roster = Self.roster(count: 5)
        roster[0] = Self.purchased(roster[0], variantID: nil)
        state.records = roster
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(roster[0].variantID == nil, "it archived wearing nothing")
        #expect(!state.lockedRecordIDs.contains(roster[0].id))
        #expect(state.lockedRecordIDs.count == 2, "and it spent a slot like any other kept creature")
    }

    /// The same rule from the other side: $0.99 buys a place in the three, not
    /// a fourth place. Four creatures still keep three however many of them
    /// were paid for, and the banner still says so.
    @Test("a purchased morph does not enlarge the free gallery")
    func purchasedMorphDoesNotEnlargeTheFreeGallery() {
        var state = GalleryListFeature.State()
        var roster = Self.roster(count: 4)
        roster[0] = Self.purchased(roster[0], variantID: "shubunkin")
        state.records = roster
        state.$entitlement.withLock { $0 = .notSubscribed }

        // The morph is kept, and the oldest canonical creature is what pays for
        // it - not the morph's own owner, and not nobody.
        #expect(!state.lockedRecordIDs.contains(roster[0].id))
        #expect(state.lockedRecordIDs == [roster[1].id])
        #expect(state.freeCapApplies)
        #expect(state.capStatus == GalleryCapStatus(kept: 3, total: 4))
    }

    @Test("a lapsed subscriber under the limit still sees no cap banner")
    func capBannerHiddenWhenOnlyTheBiomeGateWithholds() {
        var state = GalleryListFeature.State()
        state.catalog = BundledSpeciesRepository().allSpecies()
        state.records = [
            Self.record(species: Self.species("jellyfish"), index: 0),
            Self.record(species: Self.species("octopus"), index: 1),
        ]
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(state.lockedRecordIDs.count == 2, "both are premium-biome creatures")
        #expect(!state.freeCapApplies, "two creatures is under the cap; the biome gate did this")
    }

    /// A morph's claim is on a **cap** slot, and buys nothing at all against the
    /// **biome gate**. The two withhold independently and must keep doing so -
    /// paying $0.99 for a Deep Sea creature does not open Deep Sea.
    @Test("a purchased morph in a locked biome stays locked")
    func purchasedMorphStillObeysTheBiomeGate() {
        var state = GalleryListFeature.State()
        state.catalog = BundledSpeciesRepository().allSpecies()
        let premium = Self.purchased(
            Self.record(species: Self.species("jellyfish"), index: 0),
            variantID: "shubunkin"
        )
        state.records = [premium]
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(state.lockedRecordIDs.contains(premium.id))
    }

    /// The roster share card draws whatever the cap kept, so a bought morph
    /// belongs on it - it is the flex the buyer paid for.
    @Test("a purchased morph appears on the shareable roster")
    func purchasedMorphIsShareable() {
        var state = GalleryListFeature.State()
        var roster = Self.roster(count: 5)
        roster[0] = Self.purchased(roster[0], variantID: "shubunkin")
        state.records = roster
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(state.shareableRoster.contains { $0.id == roster[0].id })
    }

    // MARK: - State helpers

    @Test("lockedRecordIDs: free tier locks everything past the newest three")
    func lockedRecordIDsFreeTier() {
        var state = GalleryListFeature.State()
        state.records = Self.roster(count: 5)
        state.$entitlement.withLock { $0 = .notSubscribed }
        // `catalog` is deliberately left empty: with no theme information the
        // reachability filter stands down and the cap takes the newest three of
        // the whole roster, which is the plain rule this asserts.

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

    /// The same record, with a colour morph frozen onto it. A nil `variantID`
    /// is a morph that was bought and then taken back off before the tank
    /// completed - still paid for, and archived with the purchase on it.
    fileprivate static func purchased(_ record: GalleryRecord, variantID: String?) -> GalleryRecord {
        GalleryRecord(
            id: record.id,
            tankID: record.tankID,
            tankOrdinal: record.tankOrdinal,
            creatureName: record.creatureName,
            species: record.species,
            theme: record.theme,
            journeyID: record.journeyID,
            waterSegmentsPerBar: record.waterSegmentsPerBar,
            stepsSegmentsPerBar: record.stepsSegmentsPerBar,
            startedAt: record.startedAt,
            completedAt: record.completedAt,
            daysToComplete: record.daysToComplete,
            totalSteps: record.totalSteps,
            totalWaterLogs: record.totalWaterLogs,
            decorPlacements: record.decorPlacements,
            seed: record.seed,
            dailyEffort: record.dailyEffort,
            variantID: variantID,
            purchasedMorphs: ["shubunkin": 42]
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
