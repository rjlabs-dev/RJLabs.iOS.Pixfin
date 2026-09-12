import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import AppRoot
@testable import WhatsNew
// The cross-tab raise-next cases assert on `pendingPreferredSpecies` and the
// seeded theme step; the HealthKit-access case asserts the tank's prompt flag
// and the Settings status row. All are internal to their own targets, so
// without these the tests would pass even if AppFeature stopped forwarding.
@testable import Gallery
@testable import MorphOffer
@testable import Settings
@testable import Tank
@testable import ThemePicker

/// Covers AppFeature's app-global wiring: widget adoption + tap-through
/// analytics and the deep-link routing. These actions don't fan into the tab
/// subtrees, so the store only needs the analytics + widget-info dependencies.
///
/// Serialized because the gameplay slices these cases seed (`currentTank`,
/// `hydrationLog`) are file-backed and therefore process-global, not per-store:
/// one case nilling the tank while another asserts on the creature it seeded
/// would fail intermittently rather than for a reason.
@MainActor
@Suite(.serialized)
struct AppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func makeStore(
        recorder: RecordingAnalyticsProvider,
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
                // `tank_viewed` reads the clock, for `water_cap_reached`. Every re-entry
                // path in this suite now reports that event - a tab switch, a widget tap, a
                // notification tap, a CloudKit restore - so without a date these all trip
                // the unimplemented-dependency guard rather than testing anything.
                //
                // Pinned an hour into the seeded tank's own day, so the daily-cap read is
                // made against the water this suite actually seeds rather than against
                // whatever day the test happens to run on.
                $0.date = .constant(tankStart.addingTimeInterval(3600))
                // The widget query only runs from `.onLoad`, which these tests
                // don't exercise — flag it loudly if a path reaches it.
                $0.widgetInfoService = UnimplementedWidgetInfoService()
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
    private static let seededTankID = UUID(uuidString: "CCCC0000-0000-0000-0000-000000000001")!

    /// Seeds a goldfish tank on `quiet-pond` plus 6 water logs. Against tank
    /// #1's 15-log budget over the 5-segment default bar that is segment 2, so
    /// the creature is a `juvenile` - deliberately mid-ladder, so a re-entry
    /// event reporting a constant stage instead of the live one fails.
    ///
    /// Both slices are file-backed, so seeding them explicitly is what keeps
    /// these cases hermetic; the tests that want the tankless payload nil the
    /// tank for the same reason.
    /// The tank CloudKit hands back, matching what `seedActiveTank` seats locally.
    /// The `*_viewed` id each tab re-reports when it becomes visible again. Payload content
    /// is each feature's own contract and is pinned in that feature's tests; here the point
    /// is only that the event fires, once, after the screen.
    private static func viewedID(for tab: AppFeature.Tab) -> AnalyticsEventId {
        switch tab {
        case .tank:     return .tankViewed
        case .gallery:  return .galleryViewed
        case .settings: return .settingsViewed
        }
    }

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
        state.tank.tank.progression.$hydrationLog.withLock {
            $0 = (0..<6).map { i in
                HydrationEntry(loggedAt: tankStart.addingTimeInterval(TimeInterval(i + 1) * 60))
            }
        }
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

        // The widget draws the creature, its two bars and a "Day N · stage"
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
          arguments: [AppFeature.Tab.gallery, .settings, .tank])
    func switchingTabsAnnouncesTheDestination(tab: AppFeature.Tab) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // Start somewhere else whenever the destination is not the default, so every
            // case is a real switch.
            state.selectedTab = tab == .tank ? .settings : .tank
            // A *return* to a tab, which is the case this covers: the destination's root has
            // loaded before, so it will not announce itself again and this is the only
            // announcement. The first visit is the opposite case and has its own test.
            state.loadedTabs = [.tank, .gallery, .settings]
            Self.seedActiveTank(&state)
        }

        await store.send(.binding(.set(\.selectedTab, tab))) {
            $0.selectedTab = tab
        }
        await store.finish()

        let expected: AnalyticsScreen = switch tab {
        case .tank:     .tank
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
          arguments: [AppFeature.Tab.gallery, .settings])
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

        let expected: AnalyticsScreen = tab == .gallery ? .gallery : .settings
        // Each return contributes a screen and a view event; the first visit contributed
        // neither, which is what makes the suppression a first-visit rule.
        let recorded = await recorder.commands
        #expect(recorded.filter { $0 == .screen(.tank) }.count == 1)
        #expect(recorded.filter { $0 == .screen(expected) }.count == 1)
        #expect(recorded.count == 4)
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
            state.tank.tank.$currentTank.withLock { $0 = nil }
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

    // MARK: - Notification tap-through

    @Test(
        "a notification tap surfaces the tank tab and tracks push_opened with its kind",
        arguments: [PushNotificationKind.milestone, .waterReminder, .other]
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

        // The kind is on the event rather than pooled: a milestone celebration
        // and a hydration nudge are different asks, so "do pushes bring people
        // back" has a different answer for each. The creature context is the
        // same payload the widget tap and the tank view carry, so all three
        // re-entry paths are comparable.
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
                identifier: NotificationsServiceImpl.milestoneIdentifierPrefix + UUID().uuidString
            ) == .milestone
        )
        #expect(
            PushNotificationKind(
                identifier: NotificationsServiceImpl.reminderIdentifierPrefix + UUID().uuidString
            ) == .waterReminder
        )
        // Anything unrecognised gets its own bucket rather than defaulting into
        // one of the real kinds and quietly inflating it.
        #expect(PushNotificationKind(identifier: "something.else") == .other)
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
        // probe; Settings starts pessimistic because its row says "Not allowed"
        // until something proves otherwise. Different defaults, one source.
        #expect(store.state.tank.tank.canReadSteps == true)
        #expect(store.state.settings.stepsAccessible == false)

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

    // MARK: - Foreground return → permission re-probe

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
            state.tank.tank.reduce(canReadSteps: false)
            state.settings.reduce(stepsAccessible: false)
        }, dependencies: {
            // What the Health app answers once Steps is on.
            $0.healthKitService = StubHealthKitService(stepsInWindow: 5_000, waterAuthorized: true)
            $0.notificationsService = StubNotificationsService(authorized: true)
        })

        await store.send(.foregroundChanged(false)) {
            $0.isForeground = false
        }
        await store.send(.foregroundChanged(true)) {
            $0.isForeground = true
        }
        await store.receive(\.healthSync.refreshAccess)
        await store.receive(\.settings.refreshStatus)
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
        #expect(store.state.settings.waterWriteAuthorized == true)
        #expect(store.state.settings.notificationsAuthorized == true)
        // The probe reports through HealthSync's own delegate telemetry; neither
        // the return nor the Settings re-read adds an event of its own.
        #expect(await recorder.commands == [
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(true)])),
        ])
    }

    /// Edge-triggered, so the launch's own inactive → active hop is not a return: the
    /// launch probe has just run, and a second one would only double it. Only a
    /// transition out of and back into the foreground asks again, and the repeated
    /// `false` a real trip produces (inactive, then background) is one departure.
    @Test("an activation that is not a return re-probes nothing")
    func activationWithoutDepartureIsQuiet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder, dependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
        })
        store.exhaustivity = .on

        // The launch-time activation: already foregrounded, so not a return.
        await store.send(.foregroundChanged(true))

        // A trip away reports inactive and then background - one departure.
        await store.send(.foregroundChanged(false)) {
            $0.isForeground = false
        }
        await store.send(.foregroundChanged(false))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - CloudSync → Tank progression (reinstall stage-restore)

    /// A restore launch reported the user as having no creature at all.
    ///
    /// CloudKit seats `currentTank` asynchronously, well after the tab has loaded and sent
    /// its `tank_viewed`, so on the first launch after a reinstall or on a new device that
    /// event carries no species, no stage, no journey. Seen on a real device: a contextless
    /// `tank_viewed`, then `progression_steps_bar_filled` moments later reporting a full
    /// guppy tank that no `tank_created` had ever announced.
    ///
    /// `tank_viewed` is the denominator every other tank-tab number divides by, so the cost
    /// is not a missing row - it is a returning user landing in the never-created-a-tank
    /// cohort. The correction re-reports once the log has landed too, so the stage is right
    /// rather than reading as newly hatched.
    @Test("a restored tank re-reports tank_viewed with the creature it now has")
    func restoredTankReReportsTankViewed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // The launch state a restore lands into: no tank, so the tab's own report was
            // necessarily contextless. That is also the condition CloudSync guards on.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        await store.send(.cloudSync(.restoredCurrentTank(Self.restoredTank()))) {
            $0.restoredTankThisLaunch = true
            // CloudSync seats the slice itself; mirrored here so the re-report below has a
            // creature to describe. The assertion is that it describes it, not that it fires.
            $0.tank.tank.$currentTank.withLock { $0 = Self.restoredTank() }
        }
        await store.receive(\.healthSync.reanchor)

        await store.send(.cloudSync(.reconciledHydrationLog([]))) {
            $0.restoredTankThisLaunch = false
        }
        await store.receive(\.tank.tank.progression.start)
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

    /// The other half: a launch with nothing restored must not re-report. `.reconciledHydrationLog`
    /// is a union that fires on *every* launch, so keying the correction off it alone would
    /// double-report `tank_viewed` for every user on every open.
    @Test("a launch that restored no tank forwards progression only, and reports nothing")
    func nonRestoreLaunchDoesNotReReport() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            Self.seedActiveTank(&state)
        }

        await store.send(.cloudSync(.reconciledHydrationLog([])))
        await store.receive(\.tank.tank.progression.start)
        await store.finish()

        #expect(await recorder.commands == [])
    }

    @Test("cloudSync reconciledHydrationLog re-runs progression.start so the restored creature stage re-derives")
    func cloudSyncHydrationRestoreForwardsToProgressionStart() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            // No active tank → progression.start is a clean no-op, so this asserts
            // only the forward edge without running the completion machinery.
            //
            // Regression: on delete + reinstall, CloudKit restores the hydration
            // log (a collection fetch) AFTER the single-record currentTank, and
            // seating @Shared(.hydrationLog) fires no TankFeature action — so the
            // SpriteKit creature stayed frozen at its stage-1 hatchling sprite
            // even though the live-derived water bar + mood caption read correctly.
            // Forwarding progression.start re-derives the water segment + re-pushes
            // the simulation so the sprite jumps to the restored stage.
            state.tank.tank.$currentTank.withLock { $0 = nil }
        }

        // Payload content is irrelevant to the forward edge (AppFeature intercepts
        // the action itself); an empty array keeps CloudSync's shared-log write out
        // of the test. `.reconciledHydrationLog` is dispatched only from CloudSync's
        // launch restore, so this forward never fires on a normal in-app water log.
        await store.send(.cloudSync(.reconciledHydrationLog([])))
        await store.receive(\.tank.tank.progression.start)
        await store.finish()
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
        #expect(store.state.tank.path.count == 1)
        #expect(store.state.tank.pendingPreferredSpecies == octopus)
        // The flow opens on the species' own biome, so the user is one tap from
        // the scene step rather than back at the top of the theme list.
        #expect(
            store.state.tank.path[id: store.state.tank.path.ids[0], case: \.themePicker]?
                .selectedTheme == .tropicalReef
        )

        await store.finish()
    }

    @Test("raiseSpeciesRequested still switches tabs while a tank is in flight, but opens no flow")
    func raiseSpeciesRequestedRefusesOverALiveTank() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let store = Self.makeStore(recorder: recorder) { state in
            state.selectedTab = .gallery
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
            totalWaterLogs: 15,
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

        #expect(
            store.state.gallery.gallery.records.contains(archived),
            "the creature that just archived must be on the grid before the user switches tabs"
        )
    }

    // MARK: - Gallery to Tank ("use this look")

    /// The offer sheet is owned by Tank, not by the encyclopedia that asked for
    /// it, because a purchase has to outlive the screen that started it. So the
    /// hop is a tab switch plus a sheet, and the sheet has to open on the
    /// variety the user was reading rather than on the roster's first entry.
    @Test("wearMorphRequested switches to the Tank tab and opens the offer on that variety")
    func wearMorphRequestedSwitchesTabAndOpensOffer() async {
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
        #expect(store.state.tank.tank.morphOffer?.selectedVariantID == "shubunkin")
        // A third entry point, not `.tank`: the whole reason it exists is that
        // "did reading about a variety sell one" cannot be answered by a count
        // merged with the tank button's.
        #expect(store.state.tank.tank.morphOffer?.entryPoint == .encyclopedia)
        // The tank has never worn or bought a morph, so the strip offers no way
        // back to the species' own colouring - which is what would have broken
        // had the requested variety been passed as `selecting:` rather than
        // moved into the selection afterwards.
        #expect(store.state.tank.tank.morphOffer?.offersCanonical == false)

        await store.finish()
    }

    /// Every precondition is re-checked on this side: the entry's CTA is drawn
    /// against a live read, but a wrist log or a background step delivery can
    /// finish that tank between the render and the tap, and the trip through two
    /// reducers is another window again.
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
        #expect(store.state.tank.tank.morphOffer == nil)

        await store.finish()
    }

    /// The roster is re-derived on the way in rather than read off
    /// `morphOffers`, which the Tank tab only fills on its own load - so a user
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
        #expect(store.state.tank.tank.morphOffers.isEmpty)

        await store.send(.gallery(.delegate(.wearMorphRequested(
            species: goldfish,
            variantID: "tancho"
        ))))

        #expect(store.state.tank.tank.morphOffer?.selectedVariantID == "tancho")

        await store.finish()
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
        }

        await store.send(.appScreenAppeared) {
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

    /// The launch after that one must be silent, which is what recording buys.
    @Test("the launch after an auto-present does nothing")
    func secondLaunchDoesNotRepresent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) { state in
            state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
        }

        await store.send(.appScreenAppeared)

        await store.finish()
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
        }

        await store.send(.appScreenAppeared)

        await store.finish()
        #expect(await recorder.commands == [])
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
            }
            let shouldPresent = Changelog.hasUnseenFeatureRelease(since: lastSeen)

            if shouldPresent {
                await store.send(.appScreenAppeared) {
                    $0.whatsNewSeenUpTo = lastSeen
                    $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
                    $0.whatsNewPresented = true
                }
                await store.receive(\.whatsNewAutoPresented)
            } else {
                await store.send(.appScreenAppeared)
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

/// The Health app's answer once Steps is on: a recent step total (which is what
/// `hasReadableSteps()` reads) plus water-write, and an observer that never yields.
private struct StubHealthKitService: HealthKitService {

    let stepsInWindow: Int
    let waterAuthorized: Bool

    func requestAuthorization() async throws -> Bool {
        Issue.record("AppFeature must not request HealthKit authorization")
        return false
    }
    func isWaterWriteAuthorized() async -> Bool { waterAuthorized }
    func cumulativeSteps(since startDate: Date) async throws -> Int { stepsInWindow }
    func writeWater(on date: Date) async throws {}
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

private struct StubNotificationsService: NotificationsService {

    let authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func scheduleReminders(_ reminders: [HydrationReminder], title: String, body: String) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(title: String, body: String, after delay: TimeInterval) async throws {}
}
