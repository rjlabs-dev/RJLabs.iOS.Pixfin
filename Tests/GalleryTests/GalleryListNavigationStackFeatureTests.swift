import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Encyclopedia
import Foundation
import Models
import Testing

@testable import Gallery

@MainActor
struct GalleryListNavigationStackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let record = MockGalleryRepository.seedRecord(speciesID: "jellyfish") // Bubbles

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let octopus = BundledSpeciesRepository().species(id: "octopus")!
    private static let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

    private static func makeStore(
        _ initial: GalleryListNavigationStackFeature.State = .init(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<GalleryListNavigationStackFeature> {
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.journeyRepository = UnimplementedJourneyRepository()
            // Empty-provider impl rather than Inert so the `.analytics` `.run` completes
            // immediately; Inert suspends forever and would leave effects in flight.
            $0.analyticsService = AnalyticsServiceImpl(
                providers: [recorder].compactMap { $0 }
            )
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        return store
    }

    /// One archived creature of `species`, dated by `index` so a roster has a
    /// deterministic order.
    private static func record(species: Species, index: Int) -> GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "CCCC0000-0000-0000-0000-\(String(format: "%012d", index))")!,
            tankID: UUID(),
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

    // MARK: - Grid taps

    @Test("gallery .openSpeciesRoster → pushes that species' records plus the cap the root resolved")
    func openSpeciesRosterAppendsRoster() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.gallery.catalog = BundledSpeciesRepository().allSpecies()
        // Four goldfish on the free tier: the oldest is past the 3-creature cap.
        let records = (0..<4).map { Self.record(species: Self.goldfish, index: $0) }
        initial.gallery.records = records
        initial.gallery.$entitlement.withLock { $0 = .notSubscribed }

        let store = Self.makeStore(initial)
        let lockedIDs = store.state.gallery.lockedRecordIDs
        #expect(lockedIDs.count == 1)

        await store.send(.gallery(.delegate(.openSpeciesRoster(Self.goldfish)))) {
            $0.path.append(.speciesRoster(SpeciesRosterFeature.State(
                species: Self.goldfish,
                records: records.sorted { $0.completedAt > $1.completedAt },
                // The root owns the whole roster's ordering, so it is the only
                // place the cap can be resolved; the roster renders the answer.
                lockedRecordIDs: lockedIDs
            )))
        }
    }

    @Test("gallery .openSpeciesRoster → a lone capped creature is pushed veiled, not left readable")
    func openSpeciesRosterForASingleCappedRecordCarriesTheVeil() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.gallery.catalog = BundledSpeciesRepository().allSpecies()
        // The bug-report shape: one goldfish, older than three creatures of
        // another species, so its own cell holds exactly one aged-out record.
        // Routing that cell to the roster is only correct if the roster it lands
        // on actually draws the lock - otherwise the fix would have handed the
        // user a creature the cap withholds.
        //
        // The three newer creatures have to be Freshwater ones. Premium-biome
        // creatures no longer spend kept slots, so filling those slots with them
        // would leave the goldfish kept rather than capped.
        let goldfishRecord = Self.record(species: Self.goldfish, index: 0)
        let betta = BundledSpeciesRepository().species(id: "betta")!
        initial.gallery.records = [goldfishRecord]
            + (1...3).map { Self.record(species: betta, index: $0) }
        initial.gallery.$entitlement.withLock { $0 = .notSubscribed }

        let store = Self.makeStore(initial)
        let lockedIDs = store.state.gallery.lockedRecordIDs
        #expect(lockedIDs == [goldfishRecord.id])

        await store.send(.gallery(.delegate(.openSpeciesRoster(Self.goldfish)))) {
            $0.path.append(.speciesRoster(SpeciesRosterFeature.State(
                species: Self.goldfish,
                records: [goldfishRecord],
                lockedRecordIDs: lockedIDs
            )))
        }
    }

    @Test("gallery .openSpeciesPreview → pushes the species detail")
    func openSpeciesPreviewPushesDetail() async {
        let store = Self.makeStore()

        await store.send(.gallery(.delegate(.openSpeciesPreview(Self.goldfish)))) {
            $0.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        }
    }

    @Test("gallery .openEncyclopedia → path appends encyclopedia")
    func openEncyclopediaAppendsToPath() async {
        let store = Self.makeStore()

        await store.send(.gallery(.delegate(.openEncyclopedia))) {
            $0.path.append(.encyclopedia(EncyclopediaFeature.State()))
        }
    }

    /// The species entry announces a screen of its own, so popping it has to restore the one
    /// it displaced.
    ///
    /// It did not always. While the entry was screenless `$screen_name` read `encyclopedia`
    /// for the whole time one was open - which was the bug, since the entry is the Gallery's
    /// most-visited destination and every event fired there was attributed to the list that
    /// pushed it. The silent-pop rule this used to exercise still holds and is asserted
    /// directly below; what changed is that no destination is screenless any more.
    @Test("popping the species entry announces the list underneath it")
    func poppingTheSpeciesDetailAnnouncesWhatItReveals() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        let store = Self.makeStore(initial, recorder: recorder)
        let detailID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: detailID)))

        await store.finish()
        // Screen from the stack, view event from the destination. The stack is the only
        // thing that can see what the pop revealed, and the payload belongs to the
        // encyclopedia - so it is told to re-report rather than having its event rebuilt
        // here. Without the second command the two stop counting the same thing: a device
        // log browsing three entries recorded four `screen: encyclopedia` against one view
        // event, because only the fresh push reported one.
        #expect(await recorder.commands == [
            .screen(.encyclopedia),
            .track(.init(
                id: .encyclopediaCatalogViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    /// Another destination that can be revealed rather than freshly pushed: an archived
    /// entry sits above a species roster, so tapping back uncovers the roster.
    @Test("popping an archived entry re-reports the roster it reveals")
    func poppingAnEntryReReportsTheRoster() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [],
            lockedRecordIDs: []
        )))
        initial.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.record)))
        let store = Self.makeStore(initial, recorder: recorder)
        let entryID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: entryID)))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.gallerySpeciesRoster)))
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .gallerySpeciesRosterViewed }
                return false
            },
            "the roster was revealed, so its view event must follow the screen"
        )
    }

    /// The reveal the colour-morph entry introduced, and the one that went unnoticed: a
    /// morph entry is pushed from the Varieties list a species entry draws, so tapping back
    /// uncovers the species entry.
    ///
    /// It shipped in the no-report bucket, which a device log then caught - nine
    /// `screen: species_detail` against five `species_detail_viewed`, the difference being
    /// exactly the four morph entries opened and backed out of. The switch being exhaustive
    /// did not help: `morphDetail` had to be placed, and placing it beside the destinations
    /// it now sits above compiled perfectly well.
    @Test("popping a morph entry re-reports the species entry it reveals")
    func poppingAMorphEntryReReportsTheSpeciesDetail() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        initial.path.append(.morphDetail(MorphDetailFeature.State(
            species: Self.goldfish,
            variant: Self.shubunkin
        )))
        let store = Self.makeStore(initial, recorder: recorder)
        let morphID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: morphID)))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.speciesDetail)))
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .speciesDetailViewed }
                return false
            },
            "the species entry was revealed, so its view event must follow the screen"
        )
    }

    /// The same reveal from the other Varieties list. Both entries draw the identical rows,
    /// so a morph entry pops back onto either - which is why fixing one without the other
    /// would have left half the defect standing.
    @Test("popping a morph entry re-reports the archived entry it reveals")
    func poppingAMorphEntryReReportsTheGalleryEntry() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.record)))
        initial.path.append(.morphDetail(MorphDetailFeature.State(
            species: Self.goldfish,
            variant: Self.shubunkin
        )))
        let store = Self.makeStore(initial, recorder: recorder)
        let morphID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: morphID)))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.galleryEntry)))
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .galleryEntryViewed }
                return false
            },
            "the archived entry was revealed, so its view event must follow the screen"
        )
    }

    /// The reveal a morph entry really was missing, and the one its no-report bucket was
    /// reasoned to be safe from.
    ///
    /// The reasoning was "nothing can be pushed above it", which is true about pops and
    /// false about reveals: `AppFeature` announces `currentScreen` on a tab return and that
    /// walks to the DEEPEST destination, so parking on a morph entry and coming back to the
    /// tab announced `screen(morph_detail)` with no impression behind it. A device log has
    /// two of those against one `morph_detail_viewed`, which reads the browse-to-wear rate
    /// high, since this event is that rate's denominator.
    ///
    /// No `.screen` here on purpose: `AppFeature` has already announced it for the tab, and
    /// announcing again would double count the very thing this fixes.
    @Test("returning to the tab on a morph entry re-reports it, and announces no second screen")
    func tabReturnOnAMorphEntryReReportsIt() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.record)))
        initial.path.append(.morphDetail(MorphDetailFeature.State(
            species: Self.goldfish,
            variant: Self.shubunkin
        )))
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tabReappeared)

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .morphDetailViewed }
                return false
            },
            "the tab came back on a morph entry, so that entry owes an impression"
        )
        #expect(
            !recorded.contains { command in
                if case .screen = command { return true }
                return false
            },
            "AppFeature announced the screen for the tab; a second one double counts it"
        )
    }

    /// Why the pop path still compares the screen before against the screen after, when no
    /// destination is screenless any more.
    ///
    /// `analyticsScreen` returns an Optional and `revealedScreen` walks down past a `nil`
    /// rather than reading the top - machinery that is currently unexercised, because all
    /// five destinations announce one. It stays because the cost of a future destination
    /// forgetting is a silent misattribution rather than a failure, and because the guard is
    /// what kept browsing the encyclopedia from double-counting when the species entry was
    /// the one that did forget. This test pins the premise: the moment a case returns `nil`
    /// it fails, which is the prompt to check the pop behaviour rather than a bug in itself.
    @Test("every pushed destination announces a screen, so the silent-pop branch is unreachable today")
    func everyDestinationAnnouncesAScreen() {
        let destinations: [GalleryListNavigationStackFeature.Path.State] = [
            .entryDetails(GalleryEntryFeature.State(record: Self.record)),
            .speciesRoster(SpeciesRosterFeature.State(
                species: Self.goldfish,
                records: [],
                lockedRecordIDs: []
            )),
            .encyclopedia(EncyclopediaFeature.State()),
            .speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)),
            .morphDetail(MorphDetailFeature.State(species: Self.goldfish, variant: Self.shubunkin)),
        ]
        for destination in destinations {
            #expect(
                destination.analyticsScreen != nil,
                "a destination with no screen leaves `$screen_name` reading whatever pushed it"
            )
        }
    }

    /// The other half of the same rule: a pop that *does* change the screen still announces.
    /// Without this the test above would pass just as well if pops went silent entirely.
    @Test("popping the encyclopedia itself still announces the gallery underneath")
    func poppingAScreenBearingDestinationStillAnnounces() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        let store = Self.makeStore(initial, recorder: recorder)
        // Popping the encyclopedia takes the species detail above it with it.
        let encyclopediaID = store.state.path.ids[0]

        await store.send(.path(.popFrom(id: encyclopediaID)))

        await store.finish()
        // The grid IS the tab root, so unlike the pop above this one owes its view event
        // too. Built from the helper rather than restated: what is asserted here is that the
        // pair travels together, and the payload's contents are the `.onLoad` test's to own.
        #expect(await recorder.commands == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: GalleryListFeature.viewedProperties(state: store.state.gallery)
            )),
        ])
    }

    /// Tapping back is the navigation-axis half of the same defect: without this, every
    /// later grid event stayed stamped `gallery_species_roster`.
    @Test("popping the roster announces the gallery grid it reveals")
    func popAnnouncesTheRevealedScreen() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [],
            lockedRecordIDs: []
        )))
        let store = Self.makeStore(initial, recorder: recorder)
        let id = store.state.path.ids[0]

        await store.send(.path(.popFrom(id: id)))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.gallery)))
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .galleryViewed }
                return false
            },
            "the grid is the tab root, so revealing it owes a view event as well as a screen"
        )
    }



    // MARK: - Pushed screens

    @Test("roster .openEntry → pushes the creature's entry on top of the roster")
    func rosterOpenEntryPushesEntry() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [Self.record]
        )))
        let store = Self.makeStore(initial)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .speciesRoster(.delegate(.openEntry(Self.record)))))) {
            $0.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.record)))
        }
    }



    @Test("path encyclopedia .speciesSelected → pushes the species detail onto the stack")
    func encyclopediaSpeciesSelectedPushesDetail() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        let store = Self.makeStore(initial)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .encyclopedia(.delegate(.speciesSelected(Self.goldfish)))))) {
            $0.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        }
    }

    // MARK: - Morph entry

    /// Both screens that draw a Varieties list push the *same* destination.
    /// They draw identical rows, so a tap on one has to land in the same place
    /// as a tap on the other - the alternative is two cells that look the same
    /// and behave differently, which is the unpredictability this app keeps
    /// getting caught by.
    @Test("speciesDetail .varietySelected → pushes the morph entry")
    func speciesDetailVarietySelectedPushesMorphEntry() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        let store = Self.makeStore(initial)

        let detailID = store.state.path.ids[0]
        await store.send(.path(.element(id: detailID, action: .speciesDetail(.delegate(
            .varietySelected(species: Self.goldfish, variant: Self.shubunkin)
        ))))) {
            $0.path.append(.morphDetail(MorphDetailFeature.State(
                species: Self.goldfish,
                variant: Self.shubunkin
            )))
        }

        // Nothing is popped, unlike the raise hand-off below: coming back to a
        // variety entry is not a dead end - it re-reads the tank live, so it
        // simply says something different once the morph is on.
        #expect(store.state.path.count == 2)
    }

    @Test("entryDetails .varietySelected → pushes the same morph entry")
    func galleryEntryVarietySelectedPushesMorphEntry() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.entryDetails(GalleryEntryFeature.State(
            record: Self.record(species: Self.goldfish, index: 0)
        )))
        let store = Self.makeStore(initial)

        let entryID = store.state.path.ids[0]
        await store.send(.path(.element(id: entryID, action: .entryDetails(.delegate(
            .varietySelected(species: Self.goldfish, variant: Self.shubunkin)
        ))))) {
            $0.path.append(.morphDetail(MorphDetailFeature.State(
                species: Self.goldfish,
                variant: Self.shubunkin
            )))
        }
    }

    /// The Gallery cannot apply a morph: the offer sheet is owned by Tank, so a
    /// purchase outlives the screen that started it. So this rides up to
    /// `AppFeature`, which owns cross-tab routing - and the entry is left
    /// standing, because the sheet it opens can be dismissed without buying and
    /// popping would have destroyed the page for nothing.
    @Test("morphDetail .wearRequested → delegates upward without popping")
    func wearRequestedDelegatesUpward() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        initial.path.append(.morphDetail(MorphDetailFeature.State(
            species: Self.goldfish,
            variant: Self.shubunkin
        )))
        let store = Self.makeStore(initial)

        let morphID = store.state.path.ids[1]
        await store.send(.path(.element(id: morphID, action: .morphDetail(.delegate(
            .wearRequested(species: Self.goldfish, variantID: "shubunkin")
        )))))
        await store.receive(\.delegate.wearMorphRequested)

        #expect(store.state.path.count == 2)
    }

    // MARK: - Raise-next hand-off

    @Test("speciesDetail .raiseNextRequested → pops only the detail and delegates upward")
    func raiseNextPopsDetailAndDelegates() async {
        var initial = GalleryListNavigationStackFeature.State()
        // Pushed from the encyclopedia catalog, which must survive the tab jump.
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.octopus)))
        let store = Self.makeStore(initial)

        let detailID = store.state.path.ids[1]
        await store.send(
            .path(.element(id: detailID, action: .speciesDetail(.delegate(.raiseNextRequested(Self.octopus)))))
        ) {
            $0.path.pop(from: detailID)
        }
        await store.receive(\.delegate.raiseSpeciesRequested, Self.octopus)

        // The browse position below the detail is deliberately left intact -
        // only the screen the action made stale is dismissed.
        #expect(store.state.path.count == 1)
    }
}

