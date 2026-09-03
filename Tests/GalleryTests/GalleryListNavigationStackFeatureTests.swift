import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Encyclopedia
import Foundation
import Models
import Paywall
import Testing

@testable import Gallery

@MainActor
struct GalleryListNavigationStackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let record = MockGalleryRepository.seedRecord(speciesID: "jellyfish") // Bubbles

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let octopus = BundledSpeciesRepository().species(id: "octopus")!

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
            totalWaterLogs: 15,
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
        // Routing that cell here instead of at the paywall is only correct if
        // the roster it lands on actually draws the lock - otherwise the fix
        // would have handed the user a creature the cap withholds.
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

    // MARK: - Paywall entry points

    /// FAILING ON PURPOSE - this documents a live bug and is expected to stay red until the
    /// screen attribution is fixed. Do not delete it or weaken the assertion to get green.
    ///
    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// every event that follows. Gallery announces itself from `.onLoad` only, so once the
    /// paywall sheet has announced its own screen, nothing re-announces Gallery when that
    /// sheet closes and every later Gallery event is attributed to the sheet.
    ///
    /// Observed in production on the Settings → paywall pair during the App Review session on
    /// 2026-08-30, where `settings_restore_tapped`, `settings_appearance_changed` and
    /// `settings_language_tapped` all arrived carrying `screen: paywall` minutes after the
    /// paywall had gone. The same gap exists here; it is the same defect, not a similar one.
    ///
    /// Both dismissal routes are covered because they arrive as different actions and a fix
    /// that handles only one leaves the bug in place: the sheet's close button reaches the
    /// parent as a child delegate, while an interactive swipe-down nils the presentation
    /// without the child emitting anything at all. Swipe-down is the commoner gesture and the
    /// easier one to miss.
    ///
    /// Note this feature announces nothing today: `.screen(.gallery)` is emitted by
    /// `GalleryListFeature` while the paywall is presented by this navigation-stack feature,
    /// so the fix has to add an analytics closure here rather than extend an existing one.
    @Test("dismissing the paywall re-announces the Gallery screen, so later events stop reading `screen: paywall`",
          arguments: GalleryPaywallDismissal.allCases)
    func paywallDismissalRestoresScreenAttribution(dismissal: GalleryPaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.journeyRepository = UnimplementedJourneyRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            $0.paywall = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // `contains` rather than an exact list: the point is that the screen is announced
        // again, not that nothing else may be recorded alongside it.
        #expect(
            recorded.contains(.screen(.gallery)),
            "Gallery must re-announce its screen when the sheet closes (\(dismissal)); without it every later Gallery event is misattributed to the sheet"
        )
    }

    /// The revealed screen is not always the grid, which is why the fix computes it rather
    /// than naming it. A capped row opens the paywall from *inside* a pushed species roster,
    /// so dismissing it returns the user to the roster - announcing `.gallery` there would be
    /// wrong in exactly the way the original bug was.
    @Test("dismissing the paywall over a pushed roster announces the roster, not the grid",
          arguments: GalleryPaywallDismissal.allCases)
    func paywallOverPushedRosterAnnouncesTheRoster(dismissal: GalleryPaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [],
            lockedRecordIDs: []
        )))
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(dismissal.action) {
            $0.paywall = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.contains(.screen(.gallerySpeciesRoster)),
            "the paywall overlays the pushed roster, so dismissing it reveals the roster (\(dismissal))"
        )
        #expect(
            !recorded.contains(.screen(.gallery)),
            "announcing the grid would be wrong: it is still underneath the roster"
        )
    }

    /// Popping a destination that never announced a screen must stay silent.
    ///
    /// `speciesDetail` has no screen of its own, so `$screen_name` still read `encyclopedia`
    /// the whole time it was open - nothing was displaced, and re-announcing on the way back
    /// only double counts. The DEBUG log for one browsing session showed exactly that: three
    /// species opened, three redundant `screen(encyclopedia)` events, on a surface whose
    /// whole purpose is browsing.
    @Test("popping a screenless destination announces nothing")
    func poppingAScreenlessDestinationIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        initial.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        let store = Self.makeStore(initial, recorder: recorder)
        let detailID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: detailID)))

        await store.finish()
        #expect(await recorder.commands == [])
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
        #expect(await recorder.commands == [.screen(.gallery)])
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
    }

    @Test("gallery .requestPaywall carries its own entry point: the free cap")
    func requestPaywallFreeCap() async {
        let store = Self.makeStore()

        await store.send(.gallery(.delegate(.requestPaywall(.galleryFreeCap)))) {
            $0.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        }
    }

    @Test("gallery .requestPaywall carries its own entry point: a locked biome")
    func requestPaywallLockedBiome() async {
        let store = Self.makeStore()

        // The stack must not assume one reason - the Gallery opens the paywall
        // for two, and conflating them would hide which of them converts.
        await store.send(.gallery(.delegate(.requestPaywall(.galleryLockedBiome)))) {
            $0.paywall = PaywallFeature.State(entryPoint: .galleryLockedBiome)
        }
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

    @Test("roster .requestPaywall → presents the sheet over the roster, which stays on the stack")
    func rosterRequestPaywallPresentsSheet() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [Self.record]
        )))
        let store = Self.makeStore(initial)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .speciesRoster(.delegate(.requestPaywall(.galleryFreeCap)))))) {
            $0.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        }
        #expect(store.state.path.count == 1)
    }

    @Test("path encyclopedia .subscribePromptTapped → presents paywall over the stack (encyclopedia stays)")
    func encyclopediaSubscribePromptPresentsPaywall() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        let store = Self.makeStore(initial)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .encyclopedia(.delegate(.subscribePromptTapped(.tropicalReef)))))) {
            $0.paywall = PaywallFeature.State(entryPoint: .encyclopediaLocked)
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

    // MARK: - Paywall lifecycle

    @Test("paywall delegate(.subscribed(.lifetime)) → dismisses sheet (entitlement arrives via the shared slice)")
    func paywallSubscribedDismissesSheet() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = Self.makeStore(initial)

        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
        }
    }

    @Test("paywall delegate(.dismissed) → clears sheet")
    func paywallDismissedClearsSheet() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = Self.makeStore(initial)

        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
    }
}

/// The two ways the paywall sheet can close, which reach the parent as different actions.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum GalleryPaywallDismissal: CaseIterable, Sendable {
    /// The sheet's close button, which the child reports as a delegate.
    case closeButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route.
    case swipeDown
    /// Subscribing closes the sheet too, so it owes the same re-announcement.
    case subscribed

    var action: GalleryListNavigationStackFeature.Action {
        switch self {
        case .closeButton: return .paywall(.presented(.delegate(.dismissed)))
        case .swipeDown:   return .paywall(.dismiss)
        case .subscribed:  return .paywall(.presented(.delegate(.subscribed(.lifetime))))
        }
    }
}
