import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
// The line the tank's diving buddy says when steps cannot be read.
import Diver
import Foundation
import Models
import Paywall
import Testing

@testable import AppRoot
@testable import WhatsNew
// The cross-tab raise-next cases assert on `pendingPreferredSpecies` and the
// seeded theme step; the HealthKit-access case asserts the tank's prompt flag
// and the Settings status row. All are internal to their own targets, so
// without these the tests would pass even if AppFeature stopped forwarding.
@testable import Gallery
@testable import Morph
// The Progress-tab cases assert on its connect prompt's count and access state.
@testable import Progress
@testable import Settings
@testable import Tank
@testable import ThemePicker

/// Covers AppFeature's app-global wiring, including widget analytics, deep-link
/// routing, and lifecycle actions forwarded to the tabs.
///
/// Serialized because the gameplay slices these cases seed (`currentTank` above all)
/// are file-backed and therefore process-global, not per-store: one case nilling the
/// tank while another asserts on the creature it seeded would fail intermittently
/// rather than for a reason.
@MainActor
@Suite(.serialized)
struct AppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func makeStore(
        recorder: RecordingAnalyticsProvider = RecordingAnalyticsProvider(),
        configure: (inout AppFeature.State) -> Void = { _ in },
        // For the cases whose fan-out reaches a child's effects: the permission
        // re-probe runs HealthSync's and Settings' reads, which have no test default.
        dependencies: (inout DependencyValues) -> Void = { _ in }
    ) -> TestStoreOf<AppFeature> {
        // `AppFeature.State` binds the persisted gameplay slices (currentTank,
        // currentLifetimeSteps, …). `.appStorage` isn't auto-isolated in tests
        // the way `.inMemory` was, so build the state + store inside a unique
        // UserDefaults suite to keep these cases hermetic across runs.
        withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: uniqueSuite())!
        } operation: {
            var state = AppFeature.State()
            configure(&state)
            let store = TestStore(initialState: state) {
                AppFeature()
            } withDependencies: {
                $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
                // The tank reads the clock wherever it reports the connect prompt, for its
                // `day_number`, and on every step delivery, to record the active day. Every
                // re-entry path in this suite can report the prompt - a tab switch, a widget
                // tap, a notification tap, a CloudKit restore - so without a date these trip
                // the unimplemented-dependency guard rather than testing anything.
                //
                // Pinned an hour into the seeded tank's own day, so the day number is the
                // tank's first rather than whichever day the test happens to run on.
                $0.date = .constant(Self.now)
                // The widget query runs at the first activation of a fresh state, and
                // nowhere else. The cases that activate one swap in a stub; anything
                // else reaching it fails loudly.
                $0.widgetInfoService = UnimplementedWidgetInfoService()
                // A return to the Gallery tab and a tank completion both reload the roster.
                // The live implementations, because the completion case proves that path
                // against the real `@Shared(.galleryRecords)` slice - but built here rather
                // than left to `liveValue`. That is a process-wide `static let`, so its slices
                // stay bound to the storage of whichever test resolved it first, and a roster
                // seeded by a later test would be invisible to it.
                $0.galleryRepository = GalleryRepositoryImpl()
                $0.galleryStatsRepository = GalleryStatsRepositoryImpl()
                // A return from the background asks whether the subscription will still
                // renew. The inert service answers that with nothing, which is all these
                // cases need; the cases about the banner itself are the tank's.
                $0.subscriptionService = InertSubscriptionService()
                // Settings refreshes location authorization alongside the other permissions.
                $0.locationService = DeniedLocationService()
                // Let the denied location response cancel the weather timeout without firing it.
                $0.continuousClock = TestClock()
                // The diving buddy times each line by its words, read in the app's language.
                $0.locale = Locale(identifier: "en_US")
                dependencies(&$0)
            }
            store.exhaustivity = .off(showSkippedAssertions: false)
            return store
        }
    }

    private static func uniqueSuite() -> String {
        "AppFeatureTests.\(UUID().uuidString)"
    }

    private static let tankStart = Date(timeIntervalSinceReferenceDate: 0)

    /// A tank named in the new-tank flow and stopped at the paywall, which is what a launch
    /// shuts the gate on. Value-backed where it is seated, so no case leaves one on disk.
    private static let keptDraft = NewTankDraft(
        species: BundledSpeciesRepository().species(id: "octopus")!,
        journeyID: BundledJourneyRepository.JourneyID.moonlitReef,
        name: "Inky",
        variantID: nil
    )
    private static let seededTankID = UUID(uuidString: "CCCC0000-0000-0000-0000-000000000001")!

    /// The `*_viewed` id each tab re-reports when it becomes visible again. Payload content
    /// is each feature's own contract and is pinned in that feature's tests; here the point
    /// is only that the event fires, once, after the screen.
    private static func viewedID(for tab: AppFeature.Tab) -> AnalyticsEventId {
        switch tab {
        case .tank:     return .tankViewed
        case .progress: return .progressViewed
        case .gallery:  return .galleryViewed
        case .settings: return .settingsViewed
        }
    }

    /// The tank CloudKit hands back, matching what `seedActiveTank` seats locally.
    private static func restoredTank() -> Tank {
        Tank(
            id: seededTankID,
            startedAt: tankStart,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
            journeyID: "quiet-pond",
            companionName: "Goldie"
        )
    }

    /// Seeds a goldfish tank on `quiet-pond` walked 20,000 steps. Against tank
    /// #1's 40,000-step budget over the 5-segment default bar that is segment 2,
    /// so the creature is a `juvenile` - deliberately mid-ladder, so a re-entry
    /// event reporting a constant stage instead of the live one fails.
    ///
    /// The tank is file-backed, so seeding it explicitly is what keeps these cases
    /// hermetic; the tests that want the tankless payload nil the tank for the same
    /// reason. The step count lives in this store's own `UserDefaults` suite.
    private static func seedActiveTank(_ state: inout AppFeature.State) {
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        state.tank.tank.$currentTank.withLock {
            $0 = Tank(
                id: seededTankID,
                startedAt: tankStart,
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: goldfish,
                journeyID: "quiet-pond",
                companionName: "Goldie"
            )
        }
        state.tank.tank.$lifetimeSteps.withLock { $0 = 20_000 }
    }

    /// The payload both re-entry events share, for the seeded tank above.
    private static var expectedCreatureContext: [AnalyticsParameterId: AnalyticsValue] {
        [
            .tankId:             .string(seededTankID.uuidString),
            .speciesId:          .string("goldfish"),
            .journeyId:          .string("quiet-pond"),
            .creatureStage:      .string("juvenile"),
            .creatureStageIndex: .int(2),
        ]
    }

    // MARK: - Adoption (#1)

    @Test("widgetConfigsLoaded with installed widgets tracks widget_active with count + sorted families")
    func widgetConfigsLoadedTracksAdoption() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.widgetConfigsLoaded([.systemMedium, .systemSmall]))
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetActive,
                properties: [
                    .widgetCount: .int(2),
                    .widgetFamilies: .string("system_medium,system_small"),
                ]
            )),
        ])
    }

    @Test("widgetConfigsLoaded with no widgets tracks nothing")
    func widgetConfigsLoadedEmptyTracksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.widgetConfigsLoaded([]))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    /// The defect: the query ran from the launch cascade, which the app delegate runs for every
    /// launch, so a HealthKit delivery or a watch message relaunching the app in a pocket reported
    /// widget adoption for an app nobody opened - 238 of a fortnight's 299 `widget_active`.
    @Test("a launch nobody opens asks for no widget adoption")
    func backgroundLaunchRecordsNoWidgetAdoption() async {
        let recorder = RecordingAnalyticsProvider()
        // `makeStore`'s unimplemented widget service: a query here fails the test.
        let store = Self.makeStore(recorder: recorder)
        store.exhaustivity = .on

        // The phase a background relaunch builds the view in, and nothing after it.
        await store.send(.scenePhaseChanged(.background)) {
            $0.backgroundedSinceActive = true
        }
        // The tank hears the phase from here, not from its own view.
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
            $0.tank.tank.simulation.isVisible = false
        }
        await store.receive(\.tank.tank.appBackgrounded)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("widget adoption is recorded once, at the first activation, however often the app returns")
    func widgetAdoptionRecordedOncePerProcess() async {
        let recorder = RecordingAnalyticsProvider()
        let widgets = StubWidgetInfoService(families: [.systemMedium, .systemSmall])
        let store = Self.makeStore(recorder: recorder, configure: { state in
            // Tankless, so HealthSync's re-probe on each return arms no observer.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }, dependencies: {
            // Every activation after a background phase is a return, and re-probes.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.widgetInfoService = widgets
        })

        // A background relaunch, opened later: the first activation asks.
        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.receive(\.widgetConfigsLoaded)

        // Two more trips away and back ask nothing more.
        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.finish()
        await store.skipReceivedActions()

        #expect(widgets.queries.value == 1)
        let adoption = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .widgetActive }
            return false
        }
        #expect(adoption == [
            .track(.init(
                id: .widgetActive,
                properties: [
                    .widgetCount: .int(2),
                    .widgetFamilies: .string("system_medium,system_small"),
                ]
            )),
        ])
    }

    // MARK: - Tap-through (#2)

    @Test("widgetOpened surfaces the tank tab and tracks widget_opened with the family AND what was tapped")
    func widgetOpenedSelectsTankAndTracks() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery   // start elsewhere to prove the switch
            Self.seedActiveTank(&state)
        }

        await store.send(.widgetOpened(.systemSmall)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        // The widget draws the creature, its steps bar and a "Day N · stage"
        // caption, so the family alone cannot answer the question this event
        // exists for - whether tap-through rises as the creature nears mature.
        // The payload is the same one `tank_viewed` reports, so the two join.
        var expected = Self.expectedCreatureContext
        expected[.family] = .string("system_small")
        // The screen and the tab's view event both ride along, because the tap switched
        // tabs: the tank view is already loaded and will not re-announce itself, so without
        // these every event after the tap would keep reading `gallery`.
        let recorded = await recorder.commands
        // `try #require` rather than `#expect`: the latter is non-fatal, so a missing
        // `tank_viewed` would fall through to `recorded[2]` and trap, killing the whole
        // serialized suite instead of reporting the one assertion that failed.
        try #require(recorded.count == 3)
        #expect(recorded.first == .track(.init(id: .widgetOpened, properties: expected)))
        #expect(recorded[1] == .screen(.tank))
        if case let .track(event) = recorded[2] { #expect(event.id == .tankViewed) }
        else { Issue.record("expected tank_viewed after the screen") }
    }

    @Test("widgetOpened with no tank mounted reports the family alone, not a blank creature")
    func widgetOpenedWithoutTankTracksFamilyOnly() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.widgetOpened(.systemSmall)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        // Absent rather than blank: a "" species would show up as its own
        // species in a breakdown and a 0 index would read as a hatchling.
        //
        // And no screen event: this store starts on the tank already, so the tap reveals
        // nothing. The guard that produces that is worth pinning - an unguarded announce
        // would double-count every cold launch from a widget tap, where the freshly
        // loaded tank view announces itself anyway.
        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetOpened,
                properties: [.family: .string("system_small")]
            )),
        ])
    }

    // MARK: - Tab switching

    /// The third axis of the screen-attribution defect, and the one production caught last.
    ///
    /// A tab's root announces itself from `.onLoad`, which is `@State`-backed and fires once
    /// per view identity - and `TabView` keeps every tab alive. So only the *first* visit to
    /// a tab ever announced it, and every later visit left `$screen_name` reading the tab the
    /// user came from. On 2.1.1 that showed up as `settings_*` events arriving stamped
    /// `gallery` and `tank`, which is what this closes.
    @Test("switching tabs announces the destination",
          arguments: [AppFeature.Tab.progress, .gallery, .settings, .tank])
    func switchingTabsAnnouncesTheDestination(tab: AppFeature.Tab) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // Start somewhere else whenever the destination is not the default, so every
            // case is a real switch.
            state.selectedTab = tab == .tank ? .settings : .tank
            // A *return* to a tab, which is the case this covers: the destination's root has
            // loaded before, so it will not announce itself again and this is the only
            // announcement. The first visit is the opposite case and has its own test.
            state.loadedTabs = [.tank, .progress, .gallery, .settings]
            Self.seedActiveTank(&state)
        }

        await store.send(.binding(.set(\.selectedTab, tab))) {
            $0.selectedTab = tab
        }
        await store.finish()

        let expected: AnalyticsScreen = switch tab {
        case .tank:     .tank
        case .progress: .progress
        case .gallery:  .gallery
        case .settings: .settings
        }
        // Screen first, then the tab's own view event - so `$screen` and `*_viewed` count
        // the same thing instead of one counting tab visits and the other app launches.
        let recorded = await recorder.commands
        #expect(recorded.count == 2)
        #expect(recorded.first == .screen(expected))
        if case let .track(event) = recorded.last { #expect(event.id == Self.viewedID(for: tab)) }
        else { Issue.record("expected a view event after the screen, got \(String(describing: recorded.last))") }
    }

    /// Returning to a tab mid-flow reveals the pushed screen, not the root - and it owes a
    /// view event exactly as the root does.
    ///
    /// This used to `return .none`, under a comment calling the asymmetry deliberate. The
    /// screen was announced either way, so `screen: gallery_species_roster` outran
    /// `gallery_species_roster_viewed` by exactly the tab switches: a device log recorded ten
    /// of the first against nine of the second, the gap being one return to the tab. It
    /// stopped being defensible once a *pop* onto a pushed destination re-reported - a reveal
    /// is a reveal.
    @Test("returning to a tab mid-flow re-reports the pushed screen, not its root")
    func returningToATabMidFlowReportsThePushedScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .tank
            state.loadedTabs = [.tank, .gallery, .settings]
            state.gallery.path.append(.speciesRoster(SpeciesRosterFeature.State(
                species: goldfish,
                records: []
            )))
            Self.seedActiveTank(&state)
        }

        await store.send(.binding(.set(\.selectedTab, .gallery))) {
            $0.selectedTab = .gallery
        }
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded.first == .screen(.gallerySpeciesRoster))
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .gallerySpeciesRosterViewed }
                return false
            },
            "the revealed roster must report itself, or its view event counts fewer visits than its screen does"
        )
        // And NOT the root's: the grid is not what came back on screen.
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .galleryViewed }
            return false
        })
    }

    /// The first visit to a tab is the one case with two announcers: the tab's root is
    /// loading right now and announces itself from `.onLoad`, so announcing the switch as
    /// well double counts it. That shipped in 2.1.2 as a pair of `$screen` events 1ms apart.
    ///
    /// Asserting silence rather than a value, because the root's own announcement is what
    /// covers this case and it happens in a feature this store does not drive.
    @Test("the first visit to a tab stays silent, because its root announces itself",
          arguments: [AppFeature.Tab.progress, .gallery, .settings])
    func firstVisitToATabDoesNotDoubleAnnounce(tab: AppFeature.Tab) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .tank
            // Launch state: only the tank has been shown, so this really is a first visit.
            state.loadedTabs = [.tank]
            Self.seedActiveTank(&state)
        }

        await store.send(.binding(.set(\.selectedTab, tab))) { $0.selectedTab = tab }
        // The insert happens on the `.tabAppeared` this binding sends, not on the binding
        // itself, so it is asserted on that action. Two shapes that look equivalent are not:
        // declaring it in the closure above asserts it against a state the follow-up has not
        // reached yet, and reading `store.state` after `finish()` fails for a related reason
        // - a non-exhaustive store leaves a received action out of the state it reports until
        // something receives or skips it, and `finish()` waits on effects rather than
        // draining that queue. Receiving the action is what makes the assertion real.
        await store.receive(\.tabAppeared) { $0.loadedTabs.insert(tab) }
        await store.finish()

        #expect(await recorder.commands == [])

        // ...and the *second* visit announces, which is what makes the suppression a
        // first-visit rule rather than a permanent mute.
        await store.send(.binding(.set(\.selectedTab, .tank))) { $0.selectedTab = .tank }
        await store.send(.binding(.set(\.selectedTab, tab))) { $0.selectedTab = tab }
        await store.finish()

        let expected: AnalyticsScreen = switch tab {
        case .progress: .progress
        case .gallery:  .gallery
        default:        .settings
        }
        // Each return contributes a screen and a view event; the first visit contributed
        // neither, which is what makes the suppression a first-visit rule.
        let recorded = await recorder.commands
        #expect(recorded.filter { $0 == .screen(.tank) }.count == 1)
        #expect(recorded.filter { $0 == .screen(expected) }.count == 1)
        #expect(recorded.count == 4)
    }

    /// The Progress tab's half of a return is its own `tabReappeared`, which re-reports the
    /// visit and starts a new one for its connect prompt: a prompt counted on the last visit
    /// is counted again the moment the tab is back in front of someone. The return also asks
    /// Health once, in case the reader fixed it while away.
    @Test("a return to the Progress tab sends it tabReappeared, which counts a prompt still up as a new visit")
    func returnToTheProgressTabStartsANewVisit() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.selectedTab = .tank
            state.loadedTabs = [.tank, .progress]
            Self.seedActiveTank(&state)
            state.progress.$entitlement.withLock { $0 = .notSubscribed }
            // The prompt was up on the last visit, and counted then.
            state.progress.stepsAccess = .denied
            state.progress.connectPromptReported = true
        }, dependencies: {
            // Steps still off in Health.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 0)
        })

        await store.send(.binding(.set(\.selectedTab, .progress))) {
            $0.selectedTab = .progress
        }
        await store.receive(\.progress.tabReappeared)
        await store.receive(\.progress.stepsAccessRefreshed)
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// A tab keeps its navigation stack while it is away, so returning to one mid-flow
    /// reveals the pushed screen rather than the tab's root. Announcing the root here would
    /// be wrong in exactly the case where the user was in the middle of something.
    @Test("returning to a tab mid-flow announces the pushed screen, not the tab root")
    func switchingBackMidFlowAnnouncesThePushedScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .settings
            // The tank was on screen at launch, so returning to it is not a first visit.
            state.loadedTabs = [.tank, .settings]
            // Over a completed tank, the one place a theme step is pushed rather than
            // being the tab's root. With no tank the root is the theme step as well, and
            // this would pass without telling the pushed screen from the root.
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Self.tankStart,
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
                    companionName: "Goldie",
                    completedAt: Self.tankStart.addingTimeInterval(86_400)
                )
            }
            state.tank.path.append(.themePicker(ThemePickerFeature.State()))
        }

        await store.send(.binding(.set(\.selectedTab, .tank))) {
            $0.selectedTab = .tank
        }
        await store.finish()

        // Only the screen: the tab is showing a pushed picker, so reporting `tank_viewed`
        // would claim a screen the user is not looking at. The pushed screen does not
        // re-report itself either, which is the deliberate asymmetry.
        #expect(await recorder.commands == [.screen(.themePicker)])
    }

    /// A tap on the tab already selected writes that same tab back through the `TabView`
    /// binding - measured on the iOS 26.5 and 27.0 simulators - and TCA sends every binding
    /// write. It announced the tab all over again: a Debug log recorded a second
    /// `screen(settings)` and `settings_viewed` 10 s after the first, with nothing changed on
    /// screen. At a root all a re-tap changes is the scroll position.
    ///
    /// Exhaustive, so a `tabAppeared` - or the `tabReappeared` it forwards, which on Progress
    /// starts a new visit and reads Health again - fails here even where it would report
    /// nothing.
    @Test("re-tapping the selected tab reports nothing",
          arguments: [AppFeature.Tab.tank, .progress, .gallery, .settings])
    func reTappingTheSelectedTabReportsNothing(tab: AppFeature.Tab) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = tab
            // Every root has loaded, so anything this sent would announce.
            state.loadedTabs = [.tank, .progress, .gallery, .settings]
            Self.seedActiveTank(&state)
        }
        store.exhaustivity = .on

        await store.send(.binding(.set(\.selectedTab, tab)))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Over a pushed screen a re-tap pops the stack to its root, which really is a reveal, and
    /// the stack reports it the way it reports tapping back. SwiftUI writes the selection first
    /// and the emptied path a few milliseconds later, so announcing the selection as well put
    /// the roster that was leaving on record as revealed, view event and all, ahead of the grid.
    @Test("a re-tap over a pushed Gallery screen reports the grid it pops to, once")
    func reTapOverAPushedGalleryScreenReportsThePopOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            state.loadedTabs = [.tank, .gallery]
            state.gallery.path.append(.speciesRoster(SpeciesRosterFeature.State(
                species: BundledSpeciesRepository().species(id: "goldfish")!,
                records: []
            )))
            Self.seedActiveTank(&state)
        }
        store.exhaustivity = .on
        let rosterID = store.state.gallery.path.ids[0]

        // The two writes a re-tap makes, in the order SwiftUI makes them.
        await store.send(.binding(.set(\.selectedTab, .gallery)))
        await store.send(.gallery(.path(.popFrom(id: rosterID)))) {
            $0.gallery.path = StackState()
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.gallery),
            .track(.init(
                id: .galleryViewed,
                properties: GalleryListFeature.viewedProperties(state: store.state.gallery.gallery)
            )),
        ])
    }

    /// The Tank tab's half of the same rule, over the new-tank flow pushed on a completed tank:
    /// the pop reveals the tank and reports it, the screen and `tank_viewed`. Before, the
    /// picker being popped was announced first.
    @Test("a re-tap over the new-tank flow reports the tank it pops to, once")
    func reTapOverTheNewTankFlowReportsThePopOnce() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .tank
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Self.tankStart,
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
                    companionName: "Goldie",
                    completedAt: Self.tankStart.addingTimeInterval(86_400)
                )
            }
            state.tank.path.append(.themePicker(ThemePickerFeature.State()))
        }
        store.exhaustivity = .on
        let themeStepID = store.state.tank.path.ids[0]

        await store.send(.binding(.set(\.selectedTab, .tank)))
        await store.send(.tank(.path(.popFrom(id: themeStepID)))) {
            $0.tank.path = StackState()
        }

        await store.finish()
        let recorded = await recorder.commands
        try #require(recorded.count == 2)
        #expect(recorded[0] == .screen(.tank))
        if case let .track(event) = recorded[1] { #expect(event.id == .tankViewed) }
        else { Issue.record("expected tank_viewed after the screen, got \(recorded[1])") }
    }

    /// Settings pushes its pages through `navigationDestination` bindings, which a re-tap writes
    /// back a few milliseconds after the selection. The pages announce no screen of their own -
    /// `$screen_name` reads `settings` the whole time one is open - so popping one reports
    /// nothing, by a re-tap as by the back chevron.
    @Test("a re-tap over a pushed Settings page pops it and reports nothing")
    func reTapOverAPushedSettingsPageReportsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .settings
            state.loadedTabs = [.tank, .settings]
            state.settings.whatsNewPresented = true
        }
        store.exhaustivity = .on

        await store.send(.binding(.set(\.selectedTab, .settings)))
        await store.send(.settings(.binding(.set(\.whatsNewPresented, false)))) {
            $0.settings.whatsNewPresented = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Notification tap-through

    /// Every kind, the trial reminder included: the subscription it mentions is managed in
    /// Apple's own settings, so there is no screen in the app to send it to instead.
    @Test(
        "a notification tap surfaces the tank tab and tracks push_opened with its kind",
        arguments: PushNotificationKind.allCases
    )
    func notificationOpenedSelectsTankAndTracks(_ kind: PushNotificationKind) async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .settings   // start elsewhere to prove the switch
            Self.seedActiveTank(&state)
        }

        await store.send(.notificationOpened(kind)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        // The kind stays on the event: `.other` has to stay distinguishable, a water
        // reminder delivered before the update can still be tapped after it, and the
        // trial reminder - the one other kind the app queues - must not pool with the
        // walk reminders. The creature context is the same payload the widget tap and
        // the tank view carry, so all three re-entry paths are comparable.
        var expected = Self.expectedCreatureContext
        expected[.pushKind] = .string(kind.rawValue)
        // As with the widget tap: the switch away from Settings reveals the tank, and both
        // the screen and the tab's view event follow it.
        let recorded = await recorder.commands
        // `try #require` rather than `#expect`: the latter is non-fatal, so a missing
        // `tank_viewed` would fall through to `recorded[2]` and trap, killing the whole
        // serialized suite instead of reporting the one assertion that failed.
        try #require(recorded.count == 3)
        #expect(recorded.first == .track(.init(id: .pushOpened, properties: expected)))
        #expect(recorded[1] == .screen(.tank))
        if case let .track(event) = recorded[2] { #expect(event.id == .tankViewed) }
        else { Issue.record("expected tank_viewed after the screen") }
    }

    @Test("a tapped notification is classified by the prefix its scheduler stamped on it")
    func pushKindDerivesFromIdentifierPrefix() {
        #expect(
            PushNotificationKind(
                identifier: NotificationsServiceImpl.reminderIdentifierPrefix + UUID().uuidString
            ) == .walkReminder
        )
        // A water reminder queued by an older build and tapped after the update is still a
        // water reminder - counted as what it was, not as a walk reminder or as `other`.
        for prefix in NotificationsServiceImpl.legacyReminderIdentifierPrefixes {
            #expect(PushNotificationKind(identifier: prefix + UUID().uuidString) == .waterReminder)
        }
        // The trial reminder has a prefix of its own, which its tap is told apart by.
        #expect(
            PushNotificationKind(
                identifier: NotificationsServiceImpl.trialReminderIdentifierPrefix + "yearly"
            ) == .trialReminder
        )
        // No two prefixes may overlap, or one kind would swallow another - and a trial
        // reminder under a walk-reminder prefix would also be cleared by the next walk
        // reminder re-schedule, days before it was due.
        let prefixes = [
            NotificationsServiceImpl.reminderIdentifierPrefix,
            NotificationsServiceImpl.trialReminderIdentifierPrefix,
        ] + NotificationsServiceImpl.legacyReminderIdentifierPrefixes
        for (index, prefix) in prefixes.enumerated() {
            for other in prefixes[(index + 1)...] {
                #expect(!prefix.hasPrefix(other) && !other.hasPrefix(prefix), "\(prefix) and \(other) overlap")
            }
        }
        // Anything unrecognised gets its own bucket rather than defaulting into
        // one of the real kinds and quietly inflating it.
        #expect(PushNotificationKind(identifier: "something.else") == .other)
    }

    // MARK: - Offer-code redemption

    @Test(
        "an offer-code redemption tracks offer_code_redeemed with its plan and offer name, and changes nothing",
        arguments: SubscriptionPlan.allCases
    )
    func offerCodeRedeemedTracks(_ plan: SubscriptionPlan) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .settings
        }

        // Reported, not acted on: the tab stays where it was, because the listener that
        // reported the code has already published the entitlement it granted.
        await store.send(.offerCodeRedeemed(OfferCodeRedemption(plan: plan, offerID: "creator_maya")))
        await store.finish()

        #expect(store.state.selectedTab == .settings)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .offerCodeRedeemed, properties: [
                .plan:    .string(plan.rawValue),
                .offerId: .string("creator_maya"),
            ])),
        ])
    }

    @Test("a redemption StoreKit named no offer for leaves offer_id absent rather than blank")
    func offerCodeRedeemedWithoutOfferNameOmitsIt() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.offerCodeRedeemed(OfferCodeRedemption(plan: .lifetime, offerID: nil)))
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .offerCodeRedeemed, properties: [.plan: .string("lifetime")])),
        ])
    }

    @Test("openURL with a widget deep link routes to widgetOpened")
    func openURLForwardsWidgetLink() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.openURL(WidgetDeepLink.url(family: .systemLarge)))
        await store.receive(\.widgetOpened)   // tab-switch asserted in the test above
        await store.finish()
    }

    @Test("openURL with an unrelated URL is ignored")
    func openURLIgnoresUnknown() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.openURL(URL(string: "https://example.com")!))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - HealthSync → Tank progression

    @Test("healthSync stepsUpdated re-evaluates tank progression via progression.stepsChanged")
    func healthSyncStepsUpdatedForwardsToProgression() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // No active tank → progression.stepsChanged is a clean no-op, so this
            // asserts only the forward edge without running the completion
            // machinery (which needs the full Tank dependency set).
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.healthSync(.delegate(.stepsUpdated(12_345))))
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.finish()
    }

    @Test("healthSync healthAccessChanged pushes steps access into both the tank prompt and the Settings row")
    func healthSyncAccessChangeReachesTankAndSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        // Tank starts optimistic so the prompt can't flash during the launch
        // probe; Settings starts with no answer at all, so its row says
        // "Checking…" until something provides one. Different defaults, one source.
        #expect(store.state.tank.tank.canReadSteps == true)
        #expect(store.state.settings.stepsAccessible == nil)

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        #expect(store.state.tank.tank.canReadSteps == false)
        #expect(store.state.settings.stepsAccessible == false)

        // Both directions, so neither side can be satisfied by a constant: the
        // user grants access in the Health app and comes back.
        await store.send(.healthSync(.delegate(.healthAccessChanged(true))))
        #expect(store.state.tank.tank.canReadSteps == true)
        #expect(store.state.settings.stepsAccessible == true)

        await store.finish()
        // AppFeature itself tracks nothing here, but the delegate passes through
        // HealthSync's own analytics modifier on the way, so the existing
        // authorization telemetry is part of this edge's contract.
        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(false)])),
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(true)])),
        ])
    }

    /// The access answer is the first moment the tank can read today's walk: nothing reads it
    /// on the optimistic default the answer replaces, so somebody with no access never sees a
    /// "Today 0" line. So the answer has to reach the tank as a read, or the line under the bar
    /// would wait for the first step delivery - which, away from the app, can be an hour.
    @Test("a readable access answer on a running tank reads today's walk")
    func readableAccessAnswerReadsTodaysWalk() async {
        let store = Self.makeStore(configure: { state in
            Self.seedActiveTank(&state)
        }, dependencies: {
            // No days at all: a walk of nothing against the starter goal, which is enough to
            // prove the read happened without a cheer or a re-queue to account for.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
        })
        #expect(store.state.tank.tank.dailyWalk == nil)

        await store.send(.healthSync(.delegate(.healthAccessChanged(true))))
        await store.receive(\.tank.tank.stepsAccessAnswered)
        await store.receive(\.tank.tank.refreshDailyWalk)
        await store.receive(\.tank.tank.dailyWalkLoaded)
        await store.finish()

        #expect(store.state.tank.tank.dailyWalk?.steps == 0)
        #expect(store.state.tank.tank.dailyWalk?.isMet == false)
    }

    /// And a denial reads nothing: the connect prompt is what that tank shows instead.
    @Test("a denied access answer reads no walk")
    func deniedAccessAnswerReadsNoWalk() async {
        let store = Self.makeStore(configure: { state in
            Self.seedActiveTank(&state)
        }, dependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
        })

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        await store.finish()
        #expect(store.state.tank.tank.dailyWalk == nil)
    }

    /// The connect prompt's payload for the seeded tank: tank #1, on its first day, because the
    /// suite's clock is pinned an hour after the tank started.
    private static var seededPromptPayload: [AnalyticsParameterId: AnalyticsValue] {
        [
            .tankId:      .string(seededTankID.uuidString),
            .tankOrdinal: .int(1),
            .dayNumber:   .int(1),
        ]
    }

    /// The launch case the old denominator stood in for. The tank reports itself before the
    /// probe lands, so that report can never show the prompt; the answer's own arrival is the
    /// moment the prompt goes up in front of someone, and it has to count itself.
    @Test("an access answer that puts the connect prompt on a tank someone is looking at reports the prompt's impression")
    func accessAnswerOnVisibleTankReportsThePrompt() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            Self.seedActiveTank(&state)
            Self.seedDiverHelloSaid(&state)
            // The tank tab on screen in the foreground, as it is when the launch probe lands.
            state.tank.tank.isSceneVisible = true
        })

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        await store.receive(\.tank.tank.stepsAccessAnswered)
        await store.receive(\.tank.tank.stepsConnectPromptAppeared)
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(false)])),
            .track(.init(id: .tankConnectHealthViewed, properties: Self.seededPromptPayload)),
        ])
    }

    /// The same answer landing while another tab is on screen shows the prompt to nobody, so
    /// it counts nothing - and the report of the tank that follows, when the user comes back
    /// to it, is what counts the prompt instead. Once, not twice.
    @Test("an access answer while the tank is out of sight counts nothing until the tank is reported again")
    func accessAnswerOutOfSightWaitsForTheTankReport() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            Self.seedActiveTank(&state)
            Self.seedDiverHelloSaid(&state)
            state.tank.tank.isSceneVisible = false
        })

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(false)])),
        ])

        await store.send(.tabAppeared(.tank))
        // The tank coming back into view also brings the diving buddy's line for it, which is
        // the tank's own business, pinned in `TankFeatureTests`: left out of the count here.
        await store.skipInFlightEffects(strict: false)
        await store.finish()
        let commands = await recorder.commands.filter { command in
            guard case let .track(event) = command else { return true }
            return event.id != .diverVisitShown
        }
        let trackedIDs = commands.compactMap { command -> AnalyticsEventId? in
            guard case let .track(event) = command else { return nil }
            return event.id
        }
        #expect(trackedIDs == [.healthSyncAuthorizationChanged, .tankViewed, .tankConnectHealthViewed])
        #expect(commands.last == .track(.init(id: .tankConnectHealthViewed, properties: Self.seededPromptPayload)))
    }

    /// The diving buddy's hello is the tank's own business, pinned in `TankFeatureTests`. The
    /// connect prompt's cases above say it was already said, on the tank as it is seeded, so a
    /// denied answer on a tank in view - which would bring the buddy's hello about the missing
    /// steps - adds no visit of its own to the events they count, nor a rise still waiting on
    /// this suite's test clock.
    private static func seedDiverHelloSaid(_ state: inout AppFeature.State) {
        state.tank.tank.diverHelloOwed = false
        state.tank.tank.diverTankWasInView = true
    }

    /// The access answer reaches the tank through the app root, as a push rather than a tank
    /// action, so this is the path the buddy's hello about missing steps comes by: a denied
    /// answer on a tank somebody is looking at brings it, saying the line that points at the
    /// connect note under the bar.
    @Test("a denied access answer on a tank in view brings the diving buddy's hello about the missing steps")
    func deniedAccessAnswerBringsTheDiversStepsHello() async throws {
        let store = Self.makeStore(configure: { state in
            Self.seedActiveTank(&state)
            state.tank.tank.isSceneVisible = true
        })

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        // The hello is asked for on the answer itself, before the prompt's impression.
        await store.receive(\.tank.tank.stepsAccessAnswered)
        let visit = try #require(store.state.tank.tank.diverVisit)
        #expect(visit.moment == .hello)
        // It opens on the day and the stage, then points at the connect note.
        if case .dayAndStage = visit.line {} else { Issue.record("the hello should open on the day and the stage") }
        #expect(visit.nextLine == .stepsAccessNeeded(name: "Goldie"))
        await store.receive(\.tank.tank.stepsConnectPromptAppeared)

        // Out of view, the visit ends and its rise with it.
        await store.send(.tank(.tank(.sceneVisibilityChanged(false))))
        #expect(store.state.tank.tank.diverVisit == nil)
        await store.finish()
    }

    /// The reported bug: a denial that puts no connect prompt in front of anybody sent the tank
    /// no action at all, so the buddy's owed hello - which waits for the answer - stayed unsaid
    /// until something else happened to the tank. Here the prompt is already up (an earlier
    /// answer said no), so this answer reports no impression; on the simulator's development
    /// build, which never draws the prompt, every denial was this case.
    @Test("a denied access answer with the connect prompt already up still brings the diving buddy's hello")
    func deniedAccessAnswerWithThePromptUpBringsTheHello() async throws {
        let store = Self.makeStore(configure: { state in
            Self.seedActiveTank(&state)
            state.tank.tank.isSceneVisible = true
            // The prompt is already showing, so the answer turns nothing on.
            state.tank.tank.canReadSteps = false
        })
        #expect(store.state.tank.tank.diverVisit == nil)

        await store.send(.healthSync(.delegate(.healthAccessChanged(false))))
        await store.receive(\.tank.tank.stepsAccessAnswered)
        let visit = try #require(store.state.tank.tank.diverVisit)
        #expect(visit.moment == .hello)
        // It opens on the day and the stage, then points at the connect note.
        if case .dayAndStage = visit.line {} else { Issue.record("the hello should open on the day and the stage") }
        #expect(visit.nextLine == .stepsAccessNeeded(name: "Goldie"))

        await store.send(.tank(.tank(.sceneVisibilityChanged(false))))
        await store.finish()
    }

    // MARK: - Scene phase → permission re-probe

    /// The reported bug: the user taps the tank's connect prompt, turns Steps on in
    /// the Health app and comes back to a prompt that is still there. Access was only
    /// ever probed at launch, and coming back is not a launch. The return is the one
    /// moment a permission can have changed under a running process, so it is where
    /// both readers of permission state ask again.
    @Test("returning to the foreground re-probes Health access and refreshes the Settings rows")
    func foregroundReturnReprobesAccess() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            // The state the prompt is shown in.
            state.tank.tank.$currentTank.withLock { $0 = nil }
            _ = state.tank.tank.reduce(canReadSteps: false)
            state.settings.reduce(stepsAccessible: false)
            // Already on screen, so this trip is a return rather than a first activation.
            state.hasBeenActive = true
        }, dependencies: {
            // What the Health app answers once Steps is on.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
        })

        // The phases a trip to the Health app produces: resign, leave, and come back.
        await store.send(.scenePhaseChanged(.inactive))
        await store.send(.scenePhaseChanged(.background)) {
            $0.backgroundedSinceActive = true
        }
        await store.send(.scenePhaseChanged(.inactive))
        await store.send(.scenePhaseChanged(.active)) {
            $0.backgroundedSinceActive = false
        }
        await store.receive(\.healthSync.refreshAccess)
        await store.receive(\.settings.refreshStatus)
        await store.receive(\.tank.tank.refreshWeather)
        // Whichever tab is showing: the tab's own prompt sends the reader to the Health app too.
        await store.receive(\.progress.refreshStepsAccess)
        await store.finish()
        // The two re-probes above are the edge under test; their answers arrive
        // behind them, as `authorizationResult` / `healthAccessChanged` /
        // `statusResolved`. This suite is non-exhaustive, and a received action the
        // test never asserts still runs through the reducer but leaves `store.state`
        // on the pre-probe snapshot - which is why the analytics below sees the
        // grant while the reads would not. `finish()` waits for the effects; only
        // draining the queue advances the state past them.
        await store.skipReceivedActions()

        #expect(store.state.tank.tank.canReadSteps == true)
        #expect(store.state.settings.stepsAccessible == true)
        #expect(store.state.settings.notificationsAuthorized == true)
        // The probe reports through HealthSync's own delegate telemetry; neither
        // the return nor the Settings re-read adds an event of its own.
        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(true)])),
        ])
    }

    /// Weather switched on in Settings is fetched straight away, not at the next return.
    @Test("weather turned on in Settings has the tank refresh its weather")
    func weatherTurnedOnRefreshesTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // Tankless, so the refresh itself reads nothing.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.settings(.delegate(.weatherTurnedOn)))
        await store.receive(\.tank.tank.refreshWeather)
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Going to the background drops the tank's weather request in flight, so the return
    /// starts a fresh one instead of timing out one that was suspended.
    @Test("going to the background tells the tank, so its weather request is dropped")
    func backgroundCancelsTheTanksWeather() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.tank.tank.weatherRequestID = 3
        }

        await store.send(.scenePhaseChanged(.background))
        await store.receive(\.tank.tank.appBackgrounded)
        await store.finish()
        #expect(store.state.tank.tank.weatherRequestID == nil)
        #expect(await recorder.commands == [])
    }

    /// The defect: `TankView` watched `scenePhase` itself, beside the app screen's own watcher,
    /// and SwiftUI delivered its send while the root store was still processing the app
    /// screen's, which TCA reports as a re-entrant action. The tank now hears every phase,
    /// the one the screen appears in included, from `AppFeature`.
    @Test("the tank hears the scene phase from the app screen, away and back")
    func scenePhaseReachesTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            // Tankless, so the return's re-probes arm no step observer.
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.hasBeenActive = true
        }, dependencies: {
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
        })

        await store.send(.scenePhaseChanged(.background))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
        }
        #expect(store.state.tank.tank.isForeground == false)

        await store.send(.scenePhaseChanged(.active))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = true
        }
        #expect(store.state.tank.tank.isForeground == true)

        await store.finish()
        await store.skipReceivedActions()
    }

    /// A normal launch passes through `.inactive` only, and its launch probe has just run,
    /// so a re-probe on its activation would only double it. The activation still asks for
    /// widget adoption, once - it is the first moment anyone is looking.
    ///
    /// Exhaustive, so it covers the step re-read that rides the same edge: a stray
    /// `refreshSteps` here would be an unasserted received action, and the observer arming
    /// at launch delivers the count on its own anyway.
    @Test("a normal launch's inactive → active hop re-probes nothing, and asks for widget adoption once")
    func normalLaunchActivationDoesNotReprobe() async {
        let recorder = RecordingAnalyticsProvider()
        let widgets = StubWidgetInfoService(families: [.systemSmall])
        let store = Self.makeStore(recorder: recorder, dependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.widgetInfoService = widgets
        })
        store.exhaustivity = .on

        // The phase the view appears in, then the activation. The tank hears both.
        await store.send(.scenePhaseChanged(.inactive))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
            $0.tank.tank.simulation.isVisible = false
        }
        await store.send(.scenePhaseChanged(.active)) {
            $0.hasBeenActive = true
        }
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = true
        }
        await store.receive(\.widgetConfigsLoaded)

        await store.finish()
        #expect(widgets.queries.value == 1)
        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetActive,
                properties: [.widgetCount: .int(1), .widgetFamilies: .string("system_small")]
            )),
        ])
    }

    /// Control Center, a notification pulled down over the app, an incoming call: the scene
    /// resigns and comes straight back without ever leaving, so nothing can have changed.
    @Test("an activation that never left the app re-probes nothing and asks nothing twice")
    func activationWithoutDepartureIsQuiet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.hasBeenActive = true
        }, dependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
        })
        store.exhaustivity = .on

        await store.send(.scenePhaseChanged(.inactive))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
            $0.tank.tank.simulation.isVisible = false
        }
        await store.send(.scenePhaseChanged(.active))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = true
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The case the old Bool edge could miss. A view built by a background relaunch appears in
    /// `.background`, and if SwiftUI coalesces the open into a single change straight to
    /// `.active`, an active/inactive Bool saw `true` follow its own `true` default and called it
    /// no return - skipping the one re-probe a launch made with nobody looking needs most.
    @Test("the first open of a process launched in the background re-probes, with no inactive phase between")
    func backgroundLaunchFirstOpenReprobes() async {
        let recorder = RecordingAnalyticsProvider()
        let widgets = StubWidgetInfoService(families: [])
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }, dependencies: {
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.widgetInfoService = widgets
        })

        await store.send(.scenePhaseChanged(.background)) {
            $0.backgroundedSinceActive = true
        }
        await store.send(.scenePhaseChanged(.active)) {
            $0.backgroundedSinceActive = false
            $0.hasBeenActive = true
        }
        await store.receive(\.healthSync.refreshAccess)
        await store.receive(\.settings.refreshStatus)
        await store.receive(\.widgetConfigsLoaded)

        await store.finish()
        #expect(widgets.queries.value == 1)
    }

    /// A return is also where a *walk* lands, and nothing used to read it. The step
    /// observer reports when HealthKit writes a batch of samples - minutes apart at best,
    /// and capped at hourly while the app is away - so a user who walked three thousand
    /// steps and opened the app met the number it showed before they left. The permission
    /// probe beside this one reads a 60-day window and throws its count away, so it was
    /// never going to cover it.
    @Test("a return re-reads the step count, so a walk taken away from the app reaches the bar")
    func returnRereadsTheStepCount() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            Self.seedActiveTank(&state)
            // What any return is already in: the launch probe answered long ago and the
            // observer has been armed since. Without it the read is guarded off, which is
            // correct at launch and would make this case prove nothing.
            state.healthSync.canReadSteps = true
            state.healthSync.isObserving = true
        }, dependencies: {
            // The walk: 24,000 against the seeded tank's 20,000.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 24_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.widgetInfoService = StubWidgetInfoService(families: [])
        })

        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.receive(\.healthSync.refreshSteps)
        await store.receive(\.healthSync.stepCountReceived)
        await store.receive(\.healthSync.delegate.stepsUpdated)
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.healthSync.lifetimeSteps == 24_000)
    }

    /// The other moment a permission changes under a running process, and the one the scene
    /// phase cannot see. The replay's Connect button asks in-app whenever Pixfin has never
    /// asked - the state of someone who swiped past the Health page on their first run - and
    /// Apple's sheet is presented over the app, so granting in it involves no trip to the
    /// background and no return to re-probe on. Before this, that person came back to Settings
    /// reading "Not connected", a tank still asking them to connect Health, and an unarmed step
    /// observer, until the app next left the foreground.
    ///
    /// Settings' Apple Health row is the third: never asked, it puts the same sheet up itself.
    @Test("closing the onboarding replay, or answering the Health row's sheet, re-probes Health access and refreshes the Settings rows",
          arguments: [SettingsFeature.Delegate.onboardingReplayClosed, .healthAccessRequested])
    func onboardingReplayCloseReprobesAccess(delegate: SettingsFeature.Delegate) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            // What the app believed before the replay: no step access.
            state.tank.tank.$currentTank.withLock { $0 = nil }
            _ = state.tank.tank.reduce(canReadSteps: false)
            state.settings.reduce(stepsAccessible: false)
        }, dependencies: {
            // What Health answers once Steps was granted inside the tour.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
        })

        await store.send(.settings(.delegate(delegate)))
        await store.receive(\.healthSync.refreshAccess)
        await store.receive(\.settings.refreshStatus)
        await store.receive(\.progress.refreshStepsAccess)
        await store.finish()
        // Same drain as the foreground case: the probes' answers arrive behind them, and a
        // non-exhaustive store leaves `store.state` on the pre-probe snapshot until skipped.
        await store.skipReceivedActions()

        #expect(store.state.tank.tank.canReadSteps == true)
        #expect(store.state.settings.stepsAccessible == true)
        #expect(store.state.settings.notificationsAuthorized == true)
        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(true)])),
        ])
    }

    // MARK: - CloudSync → Tank progression (reinstall stage-restore)

    /// A restore launch reported the user as having no creature at all.
    ///
    /// CloudKit seats `currentTank` asynchronously, well after the tab has loaded and sent
    /// its `tank_viewed`, so on the first launch after a reinstall or on a new device that
    /// event carries no species, no stage, no journey. Seen on a real device: a contextless
    /// `tank_viewed`, then a progression event moments later reporting a full guppy tank
    /// that no `tank_created` had ever announced.
    ///
    /// `tank_viewed` is the denominator every other tank-tab number divides by, so the cost
    /// is not a missing row - it is a returning user landing in the never-created-a-tank
    /// cohort. The correction waits for the re-anchored observer's first delivery, because
    /// that is the first moment the creature's stage is knowable: the tank is seated before
    /// HealthKit re-anchors, so re-reporting off the tank alone would describe a hatchling.
    @Test("a restored tank re-reports tank_viewed with the creature it now has")
    func restoredTankReReportsTankViewed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // The launch state a restore lands into: no tank, so the tab's own report was
            // necessarily contextless. That is also the condition CloudSync guards on.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.cloudSync(.restoredCurrentTank(Self.restoredTank()))) {
            // CloudSync seats the slice itself; mirrored here so the re-report below has a
            // creature to describe. The assertion is that it describes it, not that it fires.
            $0.tank.tank.$currentTank.withLock { $0 = Self.restoredTank() }
        }
        // Progression first, then the observer - the order is a later test's subject.
        await store.receive(\.tank.tank.progression.restoredFromCloud)
        await store.receive(\.healthSync.reanchor)
        // Progression's own follow-on to `.restoredFromCloud`, so it queues behind the
        // concatenation's second send rather than inside it.
        await store.receive(\.tank.tank.progression.start)

        // The re-anchored observer's first delivery settles the restore.
        await store.send(.healthSync(.stepCountReceived(20_000)))
        await store.receive(\.healthSync.delegate.stepsUpdated)
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.receive(\.tank.tank.progression.start)
        await store.receive(\.tank.tank.progression.delegate.restoreSyncCompleted)
        await store.receive(\.tank.tank.cloudRestoreCompleted)
        await store.finish()

        let recorded = await recorder.commands
        // The track without a screen: the tab never changed, only what is on it.
        #expect(recorded.contains { command in
            if case let .track(event) = command, event.id == .tankViewed {
                return event.properties[.speciesId] != nil
            }
            return false
        })
        #expect(!recorded.contains(.screen(.tank)))
    }

    /// The restored-tank path re-syncs progression BEFORE it re-anchors the step observer, and
    /// it re-syncs as a *restore*: crossing memory was armed at launch against no tank at all,
    /// and the step count is still this device's, so the re-anchored observer's first delivery
    /// would otherwise replay every stage the restored creature had already reached as a fresh
    /// advance - a flourish, a buzz and a `progression_creature_advanced` for growth the user
    /// watched happen on their other device. `.restoredFromCloud` marks that delivery as the
    /// restore catching up, so it re-arms instead of advancing.
    @Test("a restored creature's stages are not replayed as fresh advances on the first step delivery")
    func restoredTankStagesAreNotReplayed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }, dependencies: {
            // Fails on contact: the only buzz this path could produce is a replayed advance.
            $0.hapticsService = UnimplementedHapticsService()
        })
        let restored = Self.restoredTank()

        await store.send(.cloudSync(.restoredCurrentTank(restored)))
        // Concatenated, not merged: `.restoredFromCloud` marks the restore before the
        // observer is armed, so the first delivery can never be read as fresh growth. The
        // `.start` it triggers queues behind that second send and lands after it - still
        // in this same burst, and so long before any delivery, which is asynchronous.
        await store.receive(\.tank.tank.progression.restoredFromCloud)
        await store.receive(\.healthSync.reanchor)
        await store.receive(\.tank.tank.progression.start)

        // The re-anchored observer's first delivery: the 20,000 steps this tank has been
        // walked, which is a juvenile. It re-runs `.start` rather than diffing against the
        // crossing memory armed at zero, so no advance is emitted for stages 1 and 2 - the
        // `restoreSyncCompleted` delegate in its place is the re-report, not an advance.
        await store.send(.healthSync(.stepCountReceived(20_000)))
        await store.receive(\.healthSync.delegate.stepsUpdated)
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.receive(\.tank.tank.progression.start)
        await store.receive(\.tank.tank.progression.delegate.restoreSyncCompleted)
        await store.receive(\.tank.tank.cloudRestoreCompleted)
        await store.finish()

        // Not `== []`: the same delivery settles the restore, so the re-report rides it.
        // What must be absent is any advance - `UnimplementedHapticsService` above covers
        // the buzz, and this covers the analytics row the user would see as fake growth.
        let recorded = await recorder.commands
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .progressionCreatureAdvanced }
            return false
        })
    }

    /// The other half: an ordinary launch must not re-report. Every launch delivers steps,
    /// so if the restore flag were set by anything but a restore this would double-report
    /// `tank_viewed` for every user on every open.
    @Test("an ordinary launch's step delivery does not re-report")
    func ordinaryStepDeliveryDoesNotReReport() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            Self.seedActiveTank(&state)
        }

        // What a launch does before any delivery arrives: arm progression's crossing
        // memory at the stage the seeded tank is already at. Without it `lastStageIndex`
        // sits at 0 and the first delivery replays stages 1 and 2 as fresh advances - two
        // creature_advanced rows and a stage flourish, which is noise here and is the
        // exact failure the restore cases above exist to prevent.
        await store.send(.tank(.tank(.progression(.start))))

        // 22,000 rather than the seeded tank's own 20,000: HealthSync drops a delivery
        // that repeats the count it already holds, which would make this a no-op proving
        // nothing. It has to stay under 24,000 too - `seedActiveTank` leaves
        // `growthSegmentsPerBar` at its 5 default rather than the goldfish's own 4, so
        // against tank #1's 40,000 the segment boundaries are every 8,000 and segment 2
        // ends there. 22,000 is a delivery that moves the count and crosses nothing.
        await store.send(.healthSync(.stepCountReceived(22_000)))
        await store.receive(\.healthSync.delegate.stepsUpdated)
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - Gallery to Tank ("raise this one next")

    @Test("raiseSpeciesRequested switches to the Tank tab and seeds the flow with that species")
    func raiseSpeciesRequestedSwitchesTabAndSeedsFlow() async {
        let recorder = RecordingAnalyticsProvider()
        let octopus = BundledSpeciesRepository().species(id: "octopus")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.tank.tank.$entitlement.withLock { $0 = .lifetime }
        }

        await store.send(.gallery(.delegate(.raiseSpeciesRequested(octopus))))

        #expect(store.state.selectedTab == .tank)
        // With no tank the tab's root already is the theme step, so the flow is
        // seeded there rather than pushed on top of it.
        #expect(store.state.tank.path.isEmpty)
        #expect(store.state.tank.pendingPreferredSpecies == octopus)
        // The flow opens on the species' own biome, so the user is one tap from
        // the scene step rather than back at the top of the theme list.
        #expect(store.state.tank.newTankRoot.selectedTheme == .tropicalReef)

        await store.finish()
    }

    @Test("raiseSpeciesRequested still switches tabs while a tank is in flight, but opens no flow")
    func raiseSpeciesRequestedRefusesOverALiveTank() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            // Premium, or the hard gate refuses this tap before the live-tank
            // guard gets to - and the empty path would pass the test for the
            // wrong reason.
            state.tank.tank.$entitlement.withLock { $0 = .lifetime }
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Date(timeIntervalSinceReferenceDate: 0),
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: goldfish,
                    companionName: "Goldie"
                )
            }
        }

        await store.send(.gallery(.delegate(.raiseSpeciesRequested(goldfish))))

        // Mid-tank abandonment is forbidden, so the honest answer to
        // "raise this next" here is the tank they already have.
        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.path.isEmpty)

        await store.finish()
    }

    /// The camera belongs to the tank, so the button switches tabs and starts the tank's own
    /// memory flow. Nothing is announced: the tank is under the camera, and its reveal when the
    /// camera closes announces it.
    @Test("Gallery's addMemoryRequested on a running tank switches to the Tank tab and opens the camera")
    func galleryAddMemoryRequestedOpensMemory() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            Self.seedActiveTank(&state)
        }

        await store.send(.gallery(.delegate(.addMemoryRequested))) {
            $0.selectedTab = .tank
            $0.tank.tank.startMemory()
        }
        await store.finish()

        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.tank.memory != nil)
        #expect(await recorder.commands == [])
    }

    @Test("Gallery's addMemoryRequested from the Tank tab already opens the camera and reports nothing")
    func galleryAddMemoryRequestedOnTankOpensMemory() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .tank
            Self.seedActiveTank(&state)
        }

        await store.send(.gallery(.delegate(.addMemoryRequested)))
        await store.finish()

        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.tank.memory != nil)
        #expect(await recorder.commands == [])
    }

    /// A finished tank keeps no more memories, so the button is only a tab switch, announced
    /// like the widget's since nothing on the tank opens for it.
    @Test("Gallery's addMemoryRequested on a completed tank only switches to the Tank tab and announces it")
    func galleryAddMemoryRequestedOnCompletedTankSwitchesOnly() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            Self.seedActiveTank(&state)
            state.tank.tank.$currentTank.withLock { $0?.completedAt = Self.tankStart.addingTimeInterval(1_800) }
        }

        await store.send(.gallery(.delegate(.addMemoryRequested))) {
            $0.selectedTab = .tank
        }
        await store.finish()

        #expect(store.state.tank.tank.memory == nil)
        let recorded = await recorder.commands
        #expect(recorded.first == .screen(.tank))
    }

    /// Something left open over the tank (here the creature's colour sheet) is out of sight on
    /// the Gallery tab, and the camera cannot come up over it.
    @Test("Gallery's addMemoryRequested with a sheet left over the tank opens no camera")
    func galleryAddMemoryRequestedUnderSheetSwitchesOnly() async {
        let store = Self.makeStore { state in
            state.selectedTab = .gallery
            Self.seedActiveTank(&state)
            let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
            // A roster to show: the sheet's init refuses an empty one.
            state.tank.tank.morphSheet = MorphFeature.State(
                species: goldfish,
                variants: [CreatureVariant(id: "shubunkin", speciesID: "goldfish")],
                entryPoint: .encyclopedia
            )
        }
        #expect(store.state.tank.tank.morphSheet != nil, "the sheet is up over the tank")

        await store.send(.gallery(.delegate(.addMemoryRequested))) {
            $0.selectedTab = .tank
        }
        await store.finish()

        #expect(store.state.tank.tank.memory == nil)
    }

    // MARK: - Tank to Gallery (a creature was archived)

    /// The Gallery holds its roster as a snapshot taken through `galleryRepository`, so
    /// something has to invalidate it when a tank archives. Nothing did, and the hook here
    /// returned `.none` under a comment claiming the Gallery "auto-mirrors" the shared
    /// slice - it does not. A device log showed `records_count: 0` on every gallery open
    /// after a tank had demonstrably archived, and the grid was as stale as the count.
    ///
    /// Asserted through the *state* the reload seats rather than by watching for the
    /// action: what matters is that the creature is on the grid, not which action carried
    /// it there.
    @Test("a completed tank refreshes the Gallery's roster before the user can reach the tab")
    func tankCompletionRefreshesTheGalleryRoster() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let archived = GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: goldfish,
            theme: .freshwater,
            startedAt: Self.tankStart,
            completedAt: Self.tankStart.addingTimeInterval(5 * 86_400),
            daysToComplete: 5,
            totalSteps: 40_000,
            seed: 0
        )
        let completed = Tank(
            startedAt: Self.tankStart,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            completedAt: Self.tankStart.addingTimeInterval(5 * 86_400)
        )
        // Stands for the archive Tank has already written: the delegate announces a
        // completion that has *happened*, so the slice is what the reload will find. Seeded
        // on the global slice rather than on state because the Gallery reaches it through
        // the live repository, which is the path being proved.
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        $galleryRecords.withLock { $0 = [archived] }
        defer { $galleryRecords.withLock { $0 = [] } }

        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .tank
        }
        #expect(store.state.gallery.gallery.records.isEmpty, "the grid starts on its stale snapshot")

        await store.send(.tank(.tank(.delegate(.tankCompleted(completed)))))
        await store.finish()
        // `finish()` waits for the reload but leaves the actions it delivered out of
        // `store.state`, which a non-exhaustive store only updates once they are received
        // or skipped. Skipping seats the roster without naming the action that carried it.
        await store.skipReceivedActions()

        #expect(
            store.state.gallery.gallery.records.contains(archived),
            "the creature that just archived must be on the grid before the user switches tabs"
        )
    }

    // MARK: - Gallery to Tank ("use this look")

    /// The morph sheet is owned by Tank, not by the encyclopedia that asked for
    /// it, because a purchase has to outlive the screen that started it. So the
    /// hop is a tab switch plus a sheet, and the sheet has to open on the
    /// variety the user was reading rather than on the roster's first entry.
    @Test("wearMorphRequested switches to the Tank tab and opens the offer on that variety")
    func wearMorphRequestedSwitchesTabAndOpensSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Self.tankStart,
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: goldfish,
                    companionName: "Goldie"
                )
            }
        }

        await store.send(.gallery(.delegate(.wearMorphRequested(
            species: goldfish,
            variantID: "shubunkin"
        ))))

        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.tank.morphSheet?.selectedVariantID == "shubunkin")
        // A third entry point, not `.tank`: the whole reason it exists is that
        // "did reading about a variety sell one" cannot be answered by a count
        // merged with the tank button's.
        #expect(store.state.tank.tank.morphSheet?.entryPoint == .encyclopedia)
        // The way back to the species' own colouring leads the strip over any
        // running tank, so it is there even though this creature has never worn a
        // morph - which is what used to withhold it, while a morph cost money.
        #expect(store.state.tank.tank.morphSheet?.includesCanonical == true)

        await store.finish()
    }

    /// Every precondition is re-checked on this side: the entry's CTA is drawn
    /// against a live read, but a background step delivery can finish that tank
    /// between the render and the tap, and the trip through two reducers is
    /// another window again.
    @Test("wearMorphRequested still switches tabs when the tank can't take it, but opens nothing",
          arguments: [true, false])
    func wearMorphRequestedRefusesWhenTankCannotTakeIt(completed: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let repository = BundledSpeciesRepository()
        let goldfish = repository.species(id: "goldfish")!
        // Completed: a finished tank freezes its morph at archival.
        // Otherwise: a tank of a different species - mid-tank abandonment is
        // forbidden, so there is nothing to put the colour on.
        let species = completed ? goldfish : repository.species(id: "betta")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Self.tankStart,
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: species,
                    companionName: "Goldie",
                    completedAt: completed ? Self.tankStart.addingTimeInterval(86_400) : nil
                )
            }
        }

        await store.send(.gallery(.delegate(.wearMorphRequested(
            species: goldfish,
            variantID: "shubunkin"
        ))))

        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.tank.morphSheet == nil)

        await store.finish()
    }

    /// The roster is re-derived on the way in rather than read off
    /// `availableMorphs`, which the Tank tab only fills on its own load - so a user
    /// who launched onto the Gallery tab and browsed straight to a variety would
    /// otherwise have the tap dropped on exactly the path this hop exists for.
    @Test("wearMorphRequested works before the Tank tab has ever loaded")
    func wearMorphRequestedResolvesTheRosterItself() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
            state.tank.tank.$currentTank.withLock {
                $0 = Tank(
                    startedAt: Self.tankStart,
                    tankStartStepsSnapshot: 0,
                    tankOrdinal: 1,
                    companionSpecies: goldfish,
                    companionName: "Goldie"
                )
            }
        }
        // The precondition the test is about: nothing has resolved the roster.
        #expect(store.state.tank.tank.availableMorphs.isEmpty)

        await store.send(.gallery(.delegate(.wearMorphRequested(
            species: goldfish,
            variantID: "tancho"
        ))))

        #expect(store.state.tank.tank.morphSheet?.selectedVariantID == "tancho")

        await store.finish()
    }

    // MARK: - Launch reconcile → held hard gate

    /// "Start a new tank" opens the flow for everybody and is no longer a gate: the door is
    /// the naming step's confirm, so the tap records no gate decision.
    @Test("a start-new tap opens the flow once and records no gate decision", arguments: [Entitlement.lifetime, .notSubscribed])
    func startNewTankOpensTheFlowWithoutAGateDecision(entitlement: Entitlement) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            var completed = Self.restoredTank()
            completed.completedAt = Self.tankStart.addingTimeInterval(3600)
            state.tank.tank.$currentTank.withLock { $0 = completed }
            state.tank.tank.$entitlement.withLock { $0 = entitlement }
            state.tank.$entitlementResolved.withLock { $0 = true }
        })
        await store.send(.tank(.tank(.startNewTankTapped)))
        await store.send(.tank(.tank(.startNewTankTapped)))
        await store.finish()
        #expect(store.state.tank.path.count == 1)
        #expect(store.state.tank.tank.paywall == nil)
        #expect(await recorder.commands == [
            .track(.init(id: .tankStartNewTapped, properties: [.isPremium: .bool(entitlement.isPremium)])),
        ])
    }

    /// Walks the new-tank flow from "Start a new tank" to the naming step, as a reader taps
    /// through it, and returns the naming step's id.
    private static func walkToNaming(_ store: TestStoreOf<AppFeature>, species: Species) async -> StackElementID {
        let theme = species.theme
        let journey = BundledJourneyRepository().defaultJourney(for: theme)
        await store.send(.tank(.tank(.startNewTankTapped)))
        await store.send(.tank(.path(.element(
            id: store.state.tank.path.ids[0],
            action: .themePicker(.delegate(.themeSelected(theme)))
        ))))
        await store.send(.tank(.path(.element(
            id: store.state.tank.path.ids[1],
            action: .journeyPicker(.delegate(.journeySelected(theme: theme, journey: journey)))
        ))))
        await store.send(.tank(.path(.element(
            id: store.state.tank.path.ids[2],
            action: .speciesPicker(.delegate(.speciesSelected(theme: theme, journey: journey, species: species)))
        ))))
        return store.state.tank.path.ids[3]
    }

    /// The October 25 session tapped the completed tank's CTA repeatedly while StoreKit was
    /// still answering, then visited other tabs. The door is the naming confirm now: confirms
    /// held for StoreKit keep the tank named, and settle into the gate after a tab switch,
    /// opening on that tank.
    @Test("repeated naming confirms held for StoreKit still present the gate after a tab switch",
          arguments: [AppFeature.Tab.tank, .progress, .gallery, .settings])
    func repeatedNamingConfirmsSettleIntoTheGate(tab: AppFeature.Tab) async {
        @Shared(.newTankDraft) var draft: NewTankDraft?
        $draft.withLock { $0 = nil }
        defer { $draft.withLock { $0 = nil } }
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            var completed = Self.restoredTank()
            completed.completedAt = Self.tankStart.addingTimeInterval(3600)
            state.tank.tank.$currentTank.withLock { $0 = completed }
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            // Both free tanks spent, so the naming confirm is the gate's door.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
        })
        let completedTank = store.state.tank.tank.currentTank
        let octopus = BundledSpeciesRepository().species(id: "octopus")!
        let journey = BundledJourneyRepository().defaultJourney(for: octopus.theme)
        let naming = await Self.walkToNaming(store, species: octopus)

        for _ in 0..<15 {
            await store.send(.tank(.path(.element(id: naming, action: .creatureNaming(.delegate(.confirmed(
                theme: octopus.theme,
                journey: journey,
                species: octopus,
                name: "Inky",
                variantID: nil
            )))))))
        }
        await store.finish()
        #expect(store.state.tank.pendingHardGate == .newTankGate)
        #expect(store.state.tank.tank.paywall == nil)
        #expect(store.state.tank.path.count == 4, "the naming step stays")
        #expect(store.state.tank.tank.currentTank == completedTank)
        #expect(store.state.tank.tank.newTankDraft?.species == octopus)

        // An equivalent evaluation is a no-op for diagnostics too, even when
        // the completion callback arrives before the shared resolution flag.
        await store.send(.entitlementReconciled)
        await store.send(.entitlementReconciled)

        // Move away while the subscription answer is outstanding, as in the
        // observed session. Use the actual tab binding so app routing runs too.
        await store.send(.binding(.set(\.selectedTab, tab)))
        await store.finish()
        await store.skipReceivedActions(strict: false)

        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)
        await store.finish()
        await store.skipReceivedActions(strict: false)

        #expect(store.state.selectedTab == .tank)
        #expect(store.state.tank.pendingHardGate == nil)
        #expect(store.state.tank.tank.paywall == PaywallFeature.State(
            entryPoint: .newTankGate, presentation: .guided
        ))
        #expect(store.state.tank.tank.paywall?.outcomeForExistingSubscriber(.lifetime)?.chosenSpecies == octopus,
                "the paywall opens on the tank just named")
        #expect(store.state.tank.tank.currentTank == completedTank)

        // A late callback cannot replace or dismiss the cover just seated.
        let presentedPaywall = store.state.tank.tank.paywall
        await store.send(.tank(.tank(.startNewTankTapped)))
        await store.send(.entitlementReconciled)
        await store.finish()
        #expect(store.state.tank.tank.paywall == presentedPaywall)
        let decisions = await recorder.commands.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .paywallGateDecision else { return nil }
            return event
        }
        #expect(decisions.map { $0.properties[.gateDecision] } == [
            .string("waiting"), .string("paywall_requested"),
        ], "repeated callbacks must not duplicate unchanged decisions")
        #expect(decisions.first?.properties[.selectedTab] == .string("tank"))
        #expect(decisions.last?.properties[.selectedTab] == .string(String(describing: tab)),
                "record the tab before the gate brings Tank forward")
        #expect(decisions.allSatisfy { $0.properties[.tankStatus] == .string("completed") })
    }

    /// A gate reached before StoreKit has answered is held, and the launch
    /// reconcile's answer settles it here.
    ///
    /// **Unlike the offer this replaced, the tab makes no difference.** That one
    /// bowed out if the user had moved on, because an offer that interrupts is
    /// worse than one not made; a door has the opposite rule, so the paywall goes
    /// up wherever they are - and the Tank tab comes forward for it, since its
    /// cover goes up only over that tab. Seating it alone left the cover waiting,
    /// unseen, for the reader to come back to the Tank tab.
    /// The launch gate decides from the saved entitlement without waiting once an earlier launch
    /// has resolved, so a reader who subscribed since sees the paywall until StoreKit answers.
    /// Nothing is held then, so the answer has to take the paywall down itself.
    @Test("a premium answer takes down a paywall the saved entitlement put up")
    func premiumAnswerTakesThePaywallDown() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            // Two tanks started before, so the free tanks are spent and the door is a paid one.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = true }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
        }
        #expect(store.state.tank.tank.paywall != nil, "the precondition: the saved answer shut the gate")
        store.exhaustivity = .off

        store.state.tank.tank.$entitlement.withLock { $0 = .lifetime }
        await store.send(.entitlementReconciled)
        await store.receive(\.tank.tank.paywall.presented.delegate.subscribed)

        #expect(store.state.tank.tank.paywall == nil)
        await store.finish()
    }

    /// The gate seats its paywall outside the tank's reducer, so the tank cannot see its cover
    /// change on its own; the app asks it to re-decide its sound, which goes quiet under it.
    @Test("the hard gate going up asks the tank to re-decide its sound")
    func gateGoingUpReevaluatesTheTanksSound() async {
        let store = Self.makeStore { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            var tank = Self.restoredTank()
            tank.completedAt = Self.tankStart.addingTimeInterval(3600)
            state.tank.tank.$currentTank.withLock { $0 = tank }
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
        }
        #expect(store.state.tank.tank.paywall == nil, "the precondition: the gate is held")

        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)
        #expect(store.state.tank.tank.isUnderFullScreenCover)
        await store.receive(\.tank.tank.ambientAudioReevaluate)
        await store.finish()
    }

    @Test("the reconcile's answer settles a held gate, whichever tab is showing",
          arguments: [AppFeature.Tab.tank, .progress, .gallery, .settings], [false, true])
    func entitlementReconciledSettlesTheHeldGate(tab: AppFeature.Tab, completedTank: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // A new user with no tank or a returning user whose tank has
            // already finished. Neither grants grace while StoreKit answers.
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            var tank = Self.restoredTank()
            tank.completedAt = Self.tankStart.addingTimeInterval(3600)
            state.tank.tank.$currentTank.withLock { $0 = completedTank ? tank : nil }
            // Two tanks started before, so the free tanks are spent either way.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
            state.selectedTab = tab
        }
        #expect(store.state.tank.pendingHardGate == .launchGate, "the precondition: a gate is held")
        #expect(store.state.tank.tank.paywall == nil, "and nothing is up while it is held")

        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)

        #expect(
            store.state.tank.tank.paywall
                == PaywallFeature.State(entryPoint: .launchGate, presentation: .guided),
            "the held gate shuts wherever the user has got to (\(tab))"
        )
        #expect(store.state.tank.pendingHardGate == nil, "settled either way (\(tab))")
        #expect(
            store.state.selectedTab == .tank,
            "the Tank tab comes forward, since the cover goes up only over it (\(tab))"
        )

        await store.finish()
        #expect(
            await recorder.commands == [.track(.init(id: .paywallGateDecision, properties: [
                .entryPoint: .string("launch_gate"), .gateDecision: .string("paywall_requested"),
                .isPremium: .bool(false), .entitlementResolved: .bool(true),
                .tankStatus: .string(completedTank ? "completed" : "none"),
                .selectedTab: .string(String(describing: tab)),
            ]))],
            "the policy decision is recorded; the paywall announces its own view"
        )
    }

    /// A sheet a reader had up when the held gate shut over the tab it is on.
    enum SheetUnderGate: CaseIterable, Sendable {
        case feedback
        case onboardingReplay
        case widgetGuide
        case settingsHealthGuide
        case activityLevelInfo
        case progressHealthGuide

        var tab: AppFeature.Tab {
            switch self {
            case .feedback, .onboardingReplay, .widgetGuide, .settingsHealthGuide: .settings
            case .activityLevelInfo, .progressHealthGuide:                          .progress
            }
        }

        /// The tap that puts it up.
        var opening: AppFeature.Action {
            switch self {
            case .feedback:            .settings(.feedbackRowTapped)
            case .onboardingReplay:    .settings(.replayOnboardingRowTapped)
            case .widgetGuide:         .settings(.widgetsHowToAddTapped)
            case .settingsHealthGuide: .settings(.healthKitRowTapped)
            case .activityLevelInfo:   .progress(.activityLevelInfoTapped)
            case .progressHealthGuide: .progress(.connectAppleHealthTapped)
            }
        }

        /// What the gate sends the tab it leaves.
        var shut: CaseKeyPath<AppFeature.Action, Void> {
            switch tab {
            case .progress: \.progress.hardGateShut
            default:        \.settings.hardGateShut
            }
        }

        func isUp(in state: AppFeature.State) -> Bool {
            switch self {
            case .feedback:            state.settings.feedback != nil
            case .onboardingReplay:    state.settings.onboarding != nil
            case .widgetGuide:         state.settings.widgetGuidePresented
            case .settingsHealthGuide: state.settings.healthAccessGuidePresented
            case .activityLevelInfo:   state.progress.showsActivityLevelInfo
            case .progressHealthGuide: state.progress.showsHealthAccessGuide
            }
        }
    }

    /// A sheet the reader opened themselves: the held gate settles while they are on Settings or
    /// Progress with a sheet up. The cover is the Tank tab's and SwiftUI presents a tab's modal
    /// only while that tab is selected, so seated alone it waited, unseen, with the sheet and the
    /// other tabs open, until the reader came back to the Tank tab.
    ///
    /// Now the Tank tab comes forward and the tab it leaves closes its sheet, announcing
    /// nothing: the paywall is what is revealed, and it announces itself. Left to SwiftUI, a
    /// closing Settings sheet would have announced Settings after it, stamping `$screen_name`
    /// `settings` over the paywall. A replay closed this way still re-reads permission state,
    /// as every close of it does.
    @Test("a gate that shuts over another tab's sheet brings the Tank tab forward and closes the sheet, announcing nothing",
          arguments: SheetUnderGate.allCases)
    func shutGateClosesTheSheetItFindsOnAnotherTab(sheet: SheetUnderGate) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            // A free user with no tank, whose answer was not in at launch.
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            // Two tanks started before, so the free tanks are spent and the door is a paid one.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
            state.selectedTab = sheet.tab
            // The Health row puts its guide up only while steps are known to be unreadable.
            state.settings.reduce(stepsAccessible: false)
        }, dependencies: {
            // What the re-read after a closed replay asks.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
        })

        await store.send(sheet.opening)
        if sheet == .settingsHealthGuide {
            // The row asks HealthKit whether its sheet would show before routing to the guide.
            await store.receive(\.settings.healthKitRowRequestStatusResolved)
        }
        #expect(sheet.isUp(in: store.state), "the precondition: \(sheet) is up")
        #expect(
            store.state.selectedTab == sheet.tab,
            "a held gate is not up: the reader keeps the tab they are on (\(sheet))"
        )
        await store.finish()
        let recordedBeforeTheGateShut = await recorder.commands.count

        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)
        await store.receive(sheet.shut)
        await store.finish()
        // The replay's close and the re-read it starts arrive behind the shut, and a
        // non-exhaustive store leaves `store.state` short of them until they are skipped. The
        // other sheets close with nothing behind them, so the skip is not strict.
        await store.skipReceivedActions(strict: false)

        #expect(
            store.state.tank.tank.paywall
                == PaywallFeature.State(entryPoint: .launchGate, presentation: .guided),
            "the gate shuts (\(sheet))"
        )
        #expect(store.state.selectedTab == .tank, "over the Tank tab, the only one its cover goes up over (\(sheet))")
        #expect(!sheet.isUp(in: store.state), "and the tab it left closes \(sheet)")
        #expect(
            store.state.settings.notificationsAuthorized == (sheet == .onboardingReplay),
            "only a closed replay re-reads permission state (\(sheet))"
        )

        // What a sheet's own close reports: the screen behind it, its view event, and the
        // feedback sheet's dismissal.
        let closeEvents: Set<AnalyticsEventId> = [.settingsViewed, .progressViewed, .feedbackDismissed]
        let recordedAfter = await recorder.commands.dropFirst(recordedBeforeTheGateShut)
        let announcements = recordedAfter.filter { command in
            switch command {
            case .screen:           return true
            case let .track(event): return closeEvents.contains(event.id)
            default:                return false
            }
        }
        #expect(announcements.isEmpty, "a sheet the gate closes reveals nothing, so it announces nothing (\(sheet))")
    }

    /// The other half: an unfinished tank is what opens the door without paying,
    /// so the same held gate resolves to grace rather than to a paywall - and grace
    /// is simply the app with nothing locked, so there is nothing else to check.
    @Test("a held gate settles into grace when a tank is still running")
    func entitlementReconciledSettlesIntoGrace() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = Self.restoredTank() }
            state.tank.$entitlementResolved.withLock { $0 = false }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
        })
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.tank.pendingHardGate == .launchGate)

        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)

        #expect(store.state.tank.tank.paywall == nil, "a running tank is seen out, not repossessed")
        #expect(store.state.tank.pendingHardGate == nil)
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .paywallGateDecision, properties: [
            .entryPoint: .string("launch_gate"), .gateDecision: .string("allowed"),
            .isPremium: .bool(false), .entitlementResolved: .bool(true),
            .tankStatus: .string("running"), .selectedTab: .string("tank"),
        ]))])
    }

    /// A CloudKit restore lands the tank the launch evaluation could not see, so
    /// the gate is re-decided against it: a reinstalling user whose tank is still
    /// running was behind the paywall until this, and it takes it back down.
    @Test("a restored running tank re-opens the gate")
    func cloudRestoredRunningTankReopensTheGate() async {
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            // Two tanks started before, so the free tanks are spent and the door is a paid one.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = true }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
        })
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.tank.tank.paywall != nil, "the precondition: the launch gate shut")

        store.state.tank.tank.$currentTank.withLock { $0 = Self.restoredTank() }
        await store.send(.cloudSync(.restoredCurrentTank(Self.restoredTank())))

        #expect(store.state.tank.tank.paywall == nil, "the restored tank takes the gate down")
        await store.finish()
    }

    // MARK: - The tour's hand-off

    /// A reader StoreKit already counts as premium, whose tour chose the octopus and named it
    /// Inky, at the tour's end on a fresh install: no tank, the gate let them through, and the
    /// hand-off the paywall would have made is owed.
    private static func oweTourHandOff(
        _ state: inout AppFeature.State,
        placements: Set<OnboardingProfile.Placement>? = nil
    ) {
        state.tank.tank.$entitlement.withLock { $0 = .lifetime }
        state.tank.tank.$currentTank.withLock { $0 = nil }
        state.tank.$entitlementResolved.withLock { $0 = true }
        seedTourCompanion(placements: placements, in: &state)
        state.evaluateHardGate(.onboardingCompleted)
    }

    /// The tour's answers for that companion, as its companion, naming and placement pages
    /// write them.
    private static func seedTourCompanion(
        placements: Set<OnboardingProfile.Placement>? = nil,
        in state: inout AppFeature.State
    ) {
        state.tank.tank.$onboardingProfile.withLock {
            $0.companionSpeciesID = "octopus"
            $0.companionJourneyID = BundledJourneyRepository.JourneyID.moonlitReef
            $0.companionName = "Inky"
            $0.placements = placements
        }
    }

    /// The owed hand-off starts a tank, and a new tank writes three slices the launch restore
    /// fills only while they are empty - so it waits for the restore to answer, and starts the
    /// companion's tank the moment it has.
    @Test("the tour's hand-off waits for the launch restore, then starts the companion's tank")
    func tourHandOffWaitsForTheRestoreThenStartsTheTank() async throws {
        let store = Self.makeStore(configure: { state in
            Self.oweTourHandOff(&state)
        }, dependencies: {
            // The new tank's id.
            $0.uuid = .incrementing
        })
        #expect(store.state.tank.owesTourHandOff, "the precondition: the tour's handover owed it")
        #expect(store.state.tank.tank.currentTank == nil, "and nothing starts before the restore answers")

        await store.send(.cloudSync(.delegate(.launchRestoreFinished))) {
            $0.launchRestoreFinished = true
        }
        await store.receive(\.tank.tourHandOffDue)
        await store.finish()
        // Drained so the state below is the tank the chain committed.
        await store.skipReceivedActions()

        #expect(!store.state.tank.owesTourHandOff, "paid")
        let tank = try #require(store.state.tank.tank.currentTank, "the companion's tank is running")
        #expect(tank.companionSpecies.id == "octopus")
        #expect(tank.journeyID == BundledJourneyRepository.JourneyID.moonlitReef)
        #expect(tank.companionName == "Inky")
    }

    /// The tour no longer ends on the paywall: a fresh install's reader who does not pay is let
    /// through at once - the first tank is free, so nothing waits on StoreKit - and the launch
    /// gate that follows lets them through too. Their companion's tank starts once the restore
    /// has answered, exactly as a subscriber's does.
    @Test("a fresh install's free reader goes from the tour to the companion's tank, without waiting on StoreKit")
    func freeTourHandOffStartsTheFirstTank() async throws {
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 0)
            state.tank.$entitlementResolved.withLock { $0 = false }
            Self.seedTourCompanion(in: &state)
            state.evaluateHardGate(.onboardingCompleted)
            state.evaluateHardGate(.launchGate)
        }, dependencies: {
            $0.uuid = .incrementing
        })
        #expect(store.state.tank.owesTourHandOff, "the precondition: the tour's handover owed it")
        #expect(store.state.tank.pendingHardGate == nil, "nothing held for StoreKit")
        #expect(store.state.tank.tank.paywall == nil, "and no paywall, at the tour's end or the launch after it")

        await store.send(.cloudSync(.delegate(.launchRestoreFinished))) {
            $0.launchRestoreFinished = true
        }
        await store.receive(\.tank.tourHandOffDue)
        await store.finish()
        await store.skipReceivedActions()

        #expect(!store.state.tank.owesTourHandOff, "paid")
        #expect(store.state.tank.tank.paywall == nil)
        let tank = try #require(store.state.tank.tank.currentTank, "the companion's tank is running")
        #expect(tank.companionSpecies.id == "octopus")
        #expect(tank.companionName == "Inky")
    }

    /// The tour can end before StoreKit has answered, which holds the gate for a reader whose
    /// free tanks are spent, and the restore can answer first. The held gate settling on a
    /// premium answer is then the last half to arrive, and pays at once.
    @Test("a restore that answered before StoreKit did pays the hand-off as the held gate settles")
    func heldGateSettlingAfterTheRestorePaysTheHandOff() async throws {
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            Self.seedTourCompanion(in: &state)
            state.evaluateHardGate(.onboardingCompleted)
            state.launchRestoreFinished = true
        }, dependencies: {
            $0.uuid = .incrementing
        })
        #expect(store.state.tank.pendingHardGate == .onboardingCompleted, "the precondition: the gate is held")
        #expect(!store.state.tank.owesTourHandOff, "and nothing is owed until StoreKit says who is paying")

        // The reconcile publishes what StoreKit said and marks it resolved before it reports.
        store.state.tank.tank.$entitlement.withLock { $0 = .lifetime }
        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)
        await store.receive(\.tank.tourHandOffDue)
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.tank.tank.paywall == nil)
        let tank = try #require(store.state.tank.tank.currentTank, "the companion's tank is running")
        #expect(tank.companionSpecies.id == "octopus")
    }

    /// **The case the wait exists for.** A returning subscriber's tank comes back from CloudKit
    /// while the hand-off waits, still running. It is theirs to finish, so the tour's companion
    /// starts nothing over it - where a hand-off paid at the tour's end would have beaten the
    /// restore, stopped that tank ever coming back, and mirrored the new one over it.
    @Test("a running tank the restore brings back is never replaced by the tour's hand-off")
    func tourHandOffNeverReplacesARestoredRunningTank() async {
        let store = Self.makeStore(configure: { state in
            Self.oweTourHandOff(&state)
        })

        await store.send(.cloudSync(.restoredCurrentTank(Self.restoredTank())))
        await store.receive(\.tank.tank.progression.restoredFromCloud)
        await store.receive(\.healthSync.reanchor)
        await store.receive(\.tank.tank.progression.start)
        #expect(store.state.tank.owesTourHandOff, "still owed: the restore has not said it has finished")

        await store.send(.cloudSync(.delegate(.launchRestoreFinished)))
        await store.receive(\.tank.tourHandOffDue)
        await store.finish()
        await store.skipReceivedActions(strict: false)

        #expect(!store.state.tank.owesTourHandOff, "settled, by starting nothing")
        #expect(store.state.tank.tank.currentTank == Self.restoredTank(), "their own tank, untouched")
    }

    /// A restore that has not answered in time lets the hand-off go rather than paying it, since
    /// a tank started before a returning subscriber's own came back could take its place. The
    /// reader chooses on the theme step instead, the how-to the tour promised waits for the first
    /// tank they start, and a restore that answers after all has nothing left to pay.
    @Test("a restore that has not answered in time lets the hand-off go, and a late answer starts nothing")
    func tourHandOffLapsesWhenTheRestoreIsSlow() async {
        let clock = TestClock()
        let store = Self.makeStore(configure: { state in
            // Held at the tour's end, so the wait starts where a test can reach it: on the
            // entitlement answer. The tour's own handover starts it from the launch cascade,
            // through the same helper.
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            Self.seedTourCompanion(placements: [.homeScreen], in: &state)
            state.evaluateHardGate(.onboardingCompleted)
        }, dependencies: {
            $0.continuousClock = clock
        })

        store.state.tank.tank.$entitlement.withLock { $0 = .lifetime }
        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)
        #expect(store.state.tank.owesTourHandOff, "owed, and waiting on the restore")

        await clock.advance(by: AppFeature.tourHandOffRestoreWait)
        await store.receive(\.tourHandOffWaitElapsed)
        #expect(!store.state.tank.owesTourHandOff, "let go rather than paid")
        #expect(store.state.tank.tank.widgetGuideOwed != nil, "the how-to still waits for the first tank they start")

        await store.send(.cloudSync(.delegate(.launchRestoreFinished)))
        await store.finish()
        #expect(store.state.tank.tank.currentTank == nil, "nothing is started once it has been let go")
    }

    /// Every launch reports the restore, and only one after a tour that ended on a premium
    /// answer owes anything - so on any other the answer must change nothing.
    @Test("the restore answering with no hand-off owed starts nothing")
    func restoreAnsweringWithNothingOwedStartsNothing() async {
        let store = Self.makeStore { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.cloudSync(.delegate(.launchRestoreFinished))) {
            $0.launchRestoreFinished = true
        }
        await store.finish()
        #expect(store.state.tank.tank.currentTank == nil)
    }

    // MARK: - The plan's first day

    /// The moment the stores' shared clock reads: an hour into the seeded tank's first day.
    private static var now: Date { tankStart.addingTimeInterval(3600) }

    /// The day `now` falls on, which is the one the app seats as the plan's first.
    private static var today: DayKey { DayKey(now, calendar: .current) }

    /// With nothing to bring back - a new install, a reader updating to the build that keeps
    /// the plan, or a device with no iCloud at all - the plan starts the day the restore
    /// answers: on a new install, the day the tour showed the reader their plan.
    @Test(
        "the plan's first day is seated when the launch restore answers without one",
        arguments: [CloudAccountStatus.available, .noAccount]
    )
    func planStartIsSeatedWhenTheRestoreAnswers(account: CloudAccountStatus) async {
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.$planStartedOn.withLock { $0 = nil }
        }, dependencies: {
            $0.cloudSyncService = StubCloudSyncService(account: account)
        })

        await store.send(.cloudSync(.start))
        await store.receive(\.cloudSync.delegate.launchRestoreFinished)
        await store.finish()

        #expect(store.state.planStartedOn == Self.today)
    }

    /// **The reason the seat waits.** A reinstall brings the reader's own start back from
    /// iCloud, and the restore fills a slice only while it is empty - so a start seated any
    /// earlier than the restore's answer, on launch or as the restore began, would have stopped
    /// this one coming back and then mirrored today over it. Seated on the answer, the restored
    /// day is what is kept.
    @Test("a start the restore brings back is kept, never replaced by today")
    func restoredPlanStartIsKept() async {
        let restored = DayKey(year: 2000, month: 11, day: 3)
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.$planStartedOn.withLock { $0 = nil }
        }, dependencies: {
            $0.cloudSyncService = StubCloudSyncService(
                records: ["planStartedOn": try! JSONEncoder().encode(restored)]
            )
        })

        await store.send(.cloudSync(.start))
        await store.receive(\.cloudSync.restoredPlanStartedOn)
        await store.receive(\.cloudSync.delegate.launchRestoreFinished)
        await store.finish()

        #expect(store.state.planStartedOn == restored)
        #expect(restored != Self.today, "the precondition: today would read differently")
    }

    /// The plan started once. Every launch after the first finds its day in place, and the
    /// restore's answer on each of them leaves it there.
    @Test("a start already seated is never replaced")
    func seatedPlanStartIsNeverReplaced() async {
        let seated = DayKey(year: 2000, month: 10, day: 20)
        let store = Self.makeStore { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.$planStartedOn.withLock { $0 = seated }
        }

        await store.send(.cloudSync(.delegate(.launchRestoreFinished))) {
            $0.launchRestoreFinished = true
        }
        await store.finish()

        #expect(store.state.planStartedOn == seated)
    }

    // MARK: - Step deliveries and the Progress tab

    /// The reader is walking with the Progress tab open, so the delivery reaches it as well as
    /// the tank, and the tab reads the days that moved - its last eight, which is all a
    /// delivery on the same day can have changed.
    @Test("a step delivery with the Progress tab on screen reads its recent days")
    func stepDeliveryReachesTheProgressTabOnScreen() async {
        let health = RecordingDailyStepsHealthKitService()
        let store = Self.makeStore(configure: { state in
            // No tank, so the tank's half of the delivery reads nothing of its own.
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.selectedTab = .progress
            state.hasBeenActive = true
            // A tab that has drawn today's history.
            state.progress.stepsAccess = .granted
            state.progress.today = Self.today
            state.progress.stepHistory = [DayCount(day: Self.today, count: 4_000)]
        }, dependencies: {
            $0.healthKitService = health
        })

        await store.send(.healthSync(.delegate(.stepsUpdated(12_345))))
        await store.receive(\.progress.stepsDelivered)
        await store.receive(\.progress.recentStepsLoaded)
        await store.finish()

        let recent = ProgressFeature.recentWindow(now: Self.now)
        #expect(health.windows.value == [DateInterval(start: recent.from, end: recent.to)])
    }

    /// Out of sight - on another tab, with the app in the background, or in a process nobody
    /// has opened yet - the tab reads nothing on a delivery: the return that brings it back
    /// reads the same days, and a read nobody sees is a read wasted.
    @Test(
        "a step delivery reads nothing for a Progress tab out of sight",
        arguments: [
            (AppFeature.Tab.gallery, true, false),
            (.progress, true, true),
            (.progress, false, false),
        ]
    )
    func stepDeliveryLeavesTheProgressTabOutOfSightAlone(
        tab: AppFeature.Tab,
        hasBeenActive: Bool,
        backgrounded: Bool
    ) async {
        let health = RecordingDailyStepsHealthKitService()
        let store = Self.makeStore(configure: { state in
            state.tank.tank.$currentTank.withLock { $0 = nil }
            state.selectedTab = tab
            state.hasBeenActive = hasBeenActive
            state.backgroundedSinceActive = backgrounded
            state.progress.stepsAccess = .granted
            state.progress.today = Self.today
            state.progress.stepHistory = [DayCount(day: Self.today, count: 4_000)]
        }, dependencies: {
            $0.healthKitService = health
        })

        await store.send(.healthSync(.delegate(.stepsUpdated(12_345))))
        await store.receive(\.tank.tank.progression.stepsChanged)
        await store.finish()

        #expect(health.windows.value.isEmpty)
    }

    // MARK: - What's New auto-present

    /// The whole mechanic in one case: a minor update presents, snapshots the
    /// version it is opening *from* so the screen can mark against it, records
    /// the newest so it never opens twice, and reports itself.
    @Test("a feature release auto-presents the changelog, snapshots, records and tracks")
    func featureReleaseAutoPresentsChangelog() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "1.0.0" }
            // A normal launch whose activation landed before the screen's load.
            state.hasBeenActive = true
        }
        store.exhaustivity = .on

        await store.send(.appScreenAppeared) {
            $0.appScreenLoaded = true
            $0.whatsNewDecided = true
            $0.whatsNewSeenUpTo = "1.0.0"
            $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            $0.whatsNewPresented = true
        }
        await store.receive(\.whatsNewAutoPresented)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .whatsNewAutoPresented,
                properties: [.fromVersion: .string("1.0.0")]
            )),
        ])
    }

    /// The other order: the screen's load lands while the scene is still inactive, which is
    /// how a launch that loads its views a beat ahead of activating arrives. The decision waits
    /// for the activation rather than being taken, or skipped, on the load.
    @Test("a screen that loads before the scene activates presents on the activation")
    func screenLoadedBeforeActivationPresentsOnActivation() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "1.0.0" }
        }, dependencies: {
            $0.widgetInfoService = StubWidgetInfoService(families: [])
        })
        store.exhaustivity = .on

        await store.send(.scenePhaseChanged(.inactive))
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
            $0.tank.tank.simulation.isVisible = false
        }
        // Exhaustive, so this closure is also the assertion that nothing was decided,
        // recorded or presented.
        await store.send(.appScreenAppeared) {
            $0.appScreenLoaded = true
        }
        await store.send(.scenePhaseChanged(.active)) {
            $0.hasBeenActive = true
            $0.whatsNewDecided = true
            $0.whatsNewSeenUpTo = "1.0.0"
            $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            $0.whatsNewPresented = true
        }
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = true
        }
        await store.receive(\.whatsNewAutoPresented)
        await store.receive(\.widgetConfigsLoaded)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .whatsNewAutoPresented,
                properties: [.fromVersion: .string("1.0.0")]
            )),
        ])
    }

    /// The defect. A HealthKit delivery or a watch message relaunches the app in the background,
    /// SwiftUI builds the app screen anyway, and deciding on that load recorded the changelog as
    /// read behind a sheet nobody could see. In a sample of 48 background launches, 38 were
    /// followed by another without the app ever being opened, so after an update most people
    /// would never have been shown it.
    @Test("a screen loaded by a background relaunch nobody opens records nothing and presents nothing")
    func backgroundLoadNeverOpenedSpendsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "1.0.0" }
        }
        store.exhaustivity = .on

        await store.send(.scenePhaseChanged(.background)) {
            $0.backgroundedSinceActive = true
        }
        // The tank hears the phase from here, not from its own view.
        await store.receive(\.tank.tank.foregroundChanged) {
            $0.tank.tank.isForeground = false
            $0.tank.tank.backgroundedAt = Self.now
            $0.tank.tank.simulation.isVisible = false
        }
        await store.receive(\.tank.tank.appBackgrounded)
        await store.send(.appScreenAppeared) {
            $0.appScreenLoaded = true
        }

        await store.finish()
        #expect(store.state.lastSeenChangelogVersion == "1.0.0")
        #expect(store.state.whatsNewPresented == false)
        #expect(await recorder.commands == [])
    }

    /// The same relaunch, opened later: the first activation presents, and nothing after it
    /// presents again - not a dismissal, not further trips away and back.
    @Test("a background relaunch presents the changelog on its first activation, exactly once")
    func backgroundLoadPresentsOnceWhenOpened() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "1.0.0" }
            // Tankless, so the re-probes below arm no step observer.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }, dependencies: {
            // The first open of a background launch is a return, so it re-probes permissions.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.widgetInfoService = StubWidgetInfoService(families: [])
        })

        await store.send(.scenePhaseChanged(.background))
        await store.send(.appScreenAppeared)
        #expect(store.state.whatsNewPresented == false)
        #expect(store.state.lastSeenChangelogVersion == "1.0.0")

        await store.send(.scenePhaseChanged(.active)) {
            $0.whatsNewDecided = true
            $0.whatsNewSeenUpTo = "1.0.0"
            $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            $0.whatsNewPresented = true
        }
        await store.receive(\.whatsNewAutoPresented)

        await store.send(.binding(.set(\.whatsNewPresented, false))) {
            $0.whatsNewPresented = false
        }
        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.send(.scenePhaseChanged(.background))
        await store.send(.scenePhaseChanged(.active))
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.whatsNewPresented == false)
        let presentations = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .whatsNewAutoPresented }
            return false
        }
        #expect(presentations == [
            .track(.init(
                id: .whatsNewAutoPresented,
                properties: [.fromVersion: .string("1.0.0")]
            )),
        ])
    }

    /// The launch after that one must be silent, which is what recording buys.
    @Test("the launch after an auto-present does nothing")
    func secondLaunchDoesNotRepresent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            state.hasBeenActive = true
        }

        await store.send(.appScreenAppeared)

        await store.finish()
        #expect(store.state.whatsNewPresented == false)
        #expect(await recorder.commands == [])
    }

    /// A fresh install runs onboarding and then the guided paywall; a changelog
    /// sheet on top of that would be a third modal in a row, and there is
    /// nothing in it the user has missed.
    @Test("an unrecorded version never auto-presents")
    func freshInstallDoesNotAutoPresent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "" }
            state.hasBeenActive = true
        }

        await store.send(.appScreenAppeared)

        await store.finish()
        #expect(store.state.whatsNewPresented == false)
        #expect(await recorder.commands == [])
    }

    /// The update 3.0.0 made reachable: a reader with no subscription and no running tank,
    /// whose StoreKit answer is already on record, meets the launch gate on the very launch
    /// that owes them the changelog. The paywall is up before any view exists, so the
    /// changelog waits - undecided, unrecorded - and goes up a beat after a purchase takes the
    /// paywall down. Never asked for in the same moment as the cover: nothing says which of two
    /// presentations asked for together is the one that shows.
    @Test("a paywall up when the changelog falls due holds it, unrecorded, until a purchase takes the paywall down")
    func paywallUpHoldsTheChangelogUntilAPurchase() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "2.3.0" }
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            // Two tanks started before, so the free tanks are spent and the door is a paid one.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = true }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
            state.hasBeenActive = true
        }, dependencies: {
            $0.continuousClock = clock
        })
        #expect(store.state.tank.tank.paywall != nil, "the precondition: the launch gate shut")
        store.exhaustivity = .on

        // Exhaustive, so this closure is also the assertion that nothing was decided,
        // recorded, presented or scheduled.
        await store.send(.appScreenAppeared) {
            $0.appScreenLoaded = true
        }

        // The purchase: the service publishes the entitlement, then the paywall hands back.
        store.exhaustivity = .off(showSkippedAssertions: false)
        let subscribed = Entitlement(status: .subscribed(renewsOn: nil))
        store.state.tank.tank.$entitlement.withLock { $0 = subscribed }
        await store.send(.tank(.tank(.paywall(.presented(.delegate(.subscribed(
            PaywallFeature.Outcome(entitlement: subscribed)
        )))))))
        #expect(store.state.tank.tank.paywall == nil, "the purchase takes the paywall down")
        #expect(store.state.whatsNewPresented == false, "but not with the cover still coming down")
        #expect(store.state.lastSeenChangelogVersion == "2.3.0")

        await clock.advance(by: AppFeature.whatsNewAfterGateDelay)
        await store.receive(\.whatsNewDue)
        await store.receive(\.whatsNewAutoPresented)
        #expect(store.state.whatsNewPresented)
        #expect(store.state.whatsNewSeenUpTo == "2.3.0", "marked against the version it was held at")
        #expect(store.state.lastSeenChangelogVersion == Changelog.latestVersion)

        await store.finish()
        let presentations = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .whatsNewAutoPresented }
            return false
        }
        #expect(presentations == [
            .track(.init(
                id: .whatsNewAutoPresented,
                properties: [.fromVersion: .string("2.3.0")]
            )),
        ])
    }

    /// **The order that would spend the update.** StoreKit has not answered at the first
    /// activation - a Release build re-reads for about twelve seconds before deciding somebody
    /// does not pay - so the gate is held, not up. Decided then, the changelog went up first and
    /// the paywall settled over it a few seconds later, and the cover took the sheet down under
    /// it with the version already recorded (measured on the iOS 26.5 and 27.0 simulators).
    /// Held, a free answer puts the paywall up with nothing else asked for, and a premium one
    /// clears the gate, after which the changelog goes up a beat later.
    @Test("a gate held for StoreKit holds the changelog through its answer", arguments: [false, true])
    func heldGateHoldsTheChangelogThroughStoreKitsAnswer(premium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(recorder: recorder, configure: { state in
            state.$lastSeenChangelogVersion.withLock { $0 = "2.3.0" }
            state.tank.tank.$entitlement.withLock { $0 = .notSubscribed }
            state.tank.tank.$currentTank.withLock { $0 = nil }
            // Two tanks started before, so the free tanks are spent and the door is a paid one.
            state.tank.tank.$lifetimeTanksStarted = Shared(value: 2)
            state.tank.$entitlementResolved.withLock { $0 = false }
            // A tank named and kept at the door: a launch shuts the gate only on one.
            state.tank.tank.$newTankDraft = Shared(value: Self.keptDraft)
            state.evaluateHardGate(.launchGate)
            state.hasBeenActive = true
        }, dependencies: {
            $0.continuousClock = clock
        })
        #expect(store.state.tank.pendingHardGate == .launchGate, "the precondition: the gate is held")
        store.exhaustivity = .on

        await store.send(.appScreenAppeared) {
            $0.appScreenLoaded = true
        }

        // The reconcile publishes what StoreKit said and marks it resolved before it reports.
        store.exhaustivity = .off(showSkippedAssertions: false)
        store.state.tank.tank.$entitlement.withLock { $0 = premium ? .lifetime : .notSubscribed }
        store.state.tank.$entitlementResolved.withLock { $0 = true }
        await store.send(.entitlementReconciled)

        if premium {
            #expect(store.state.tank.tank.paywall == nil, "premium clears the gate")
            await clock.advance(by: AppFeature.whatsNewAfterGateDelay)
            await store.receive(\.whatsNewDue)
            await store.receive(\.whatsNewAutoPresented)
            #expect(store.state.whatsNewPresented)
            #expect(store.state.lastSeenChangelogVersion == Changelog.latestVersion)
        } else {
            #expect(store.state.tank.tank.paywall != nil, "a free answer puts the paywall up")
            #expect(store.state.whatsNewPresented == false, "with nothing else asked for")
            #expect(store.state.isWhatsNewScheduled == false, "or about to be")
            #expect(store.state.lastSeenChangelogVersion == "2.3.0", "and the update unspent")
        }

        // With nothing scheduled, a beat left running would time this out.
        await store.finish()
        let presentations = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .whatsNewAutoPresented }
            return false
        }
        #expect(presentations.count == (premium ? 1 : 0))
    }

    /// A hotfix badges the Settings row and must not interrupt.
    ///
    /// Asserted through the rule rather than by driving the reducer: the
    /// decision reads the *shipped* catalog, whose newest release is a minor
    /// one, so no `lastSeenChangelogVersion` can put `AppFeature` in the
    /// patch-only state. `ChangelogCatalogTests` covers the rule itself against
    /// synthetic versions; this pins that the reducer asks the narrow question.
    @Test("the reducer gates on the feature-release rule, not the badge rule")
    func autoPresentGatesOnFeatureReleases() async {
        for lastSeen in Changelog.releases.map(\.version) + ["", "0.0.1"] {
            let recorder = RecordingAnalyticsProvider()
            let store = Self.makeStore(recorder: recorder) { state in
                state.$lastSeenChangelogVersion.withLock { $0 = lastSeen }
                state.hasBeenActive = true
            }
            store.exhaustivity = .on
            let shouldPresent = Changelog.hasUnseenFeatureRelease(since: lastSeen)

            if shouldPresent {
                await store.send(.appScreenAppeared) {
                    $0.appScreenLoaded = true
                    $0.whatsNewDecided = true
                    $0.whatsNewSeenUpTo = lastSeen
                    $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
                    $0.whatsNewPresented = true
                }
                await store.receive(\.whatsNewAutoPresented)
            } else {
                // Decided all the same: a hotfix or nothing new is still an answer, and one the
                // process does not ask for again.
                await store.send(.appScreenAppeared) {
                    $0.appScreenLoaded = true
                    $0.whatsNewDecided = true
                }
            }
            await store.finish()
        }
    }

    /// Closing the sheet is a plain binding write, so there is no action and
    /// nothing to record - and crucially it does not touch the recorded version,
    /// which the presentation already advanced.
    @Test("dismissing the sheet clears it and records nothing further")
    func dismissingTheSheetTracksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            state.whatsNewPresented = true
            state.whatsNewSeenUpTo = "1.0.0"
        }

        await store.send(.binding(.set(\.whatsNewPresented, false))) {
            $0.whatsNewPresented = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

}

// MARK: - Stub services

/// The Health app's answer once Steps is on: a recent step total, which is what
/// `stepsReadAccess()` reads, and an observer that never yields.
private struct StubHealthKitService: HealthKitService {

    let stepsInWindow: Int

    func requestAuthorization() async throws -> Bool {
        Issue.record("AppFeature must not request HealthKit authorization")
        return false
    }
    // Already asked, so Settings' Apple Health row routes rather than putting up Apple's sheet.
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus { .unnecessary }
    func cumulativeSteps(since startDate: Date) async throws -> Int { stepsInWindow }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

/// Steps readable, and every daily read recorded: the Progress tab's read of its recent days
/// is the one a step delivery can cause here, so whether it happened is whether this is empty.
private struct RecordingDailyStepsHealthKitService: HealthKitService {

    let windows = LockIsolated<[DateInterval]>([])

    func requestAuthorization() async throws -> Bool {
        Issue.record("AppFeature must not request HealthKit authorization")
        return false
    }
    func cumulativeSteps(since startDate: Date) async throws -> Int { 5_000 }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        windows.withValue { $0.append(DateInterval(start: from, end: to)) }
        return []
    }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

/// The launch restore against a private database holding `records`, or no account at all.
private struct StubCloudSyncService: CloudSyncService {

    var account: CloudAccountStatus = .available
    var records: [String: Data] = [:]

    func accountStatus() async -> CloudAccountStatus { account }
    func upsert(recordName: String, data: Data) async {}
    func fetch(recordName: String) async -> Data? { records[recordName] }
    func upsertElements(collection: String, elements: [CloudElement]) async -> Bool { true }
    func deleteElements(recordNames: [String]) async -> Bool { true }
    func fetchElements(collection: String) async -> [CloudElement]? { nil }
}

/// The widget-adoption query, answered with a fixed set of families and counted, so a case can
/// assert how many times a process asked rather than only what it recorded.
private struct StubWidgetInfoService: WidgetInfoService {

    let families: [WidgetFamilyKind]
    let queries = LockIsolated(0)

    func installedFamilies() async -> [WidgetFamilyKind] {
        queries.withValue { $0 += 1 }
        return families
    }
}

private struct StubNotificationsService: NotificationsService {

    let authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {}
    func cancelAllReminders() async {}
}
