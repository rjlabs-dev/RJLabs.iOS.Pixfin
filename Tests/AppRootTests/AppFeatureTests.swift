import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import AppRoot
// The cross-tab raise-next cases assert on `pendingPreferredSpecies` and the
// seeded theme step, both internal to their own targets.
@testable import Tank
@testable import ThemePicker

/// Covers AppFeature's app-global wiring: widget adoption + tap-through
/// analytics and the deep-link routing. These actions don't fan into the tab
/// subtrees, so the store only needs the analytics + widget-info dependencies.
@MainActor
struct AppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func makeStore(
        recorder: RecordingAnalyticsProvider,
        configure: (inout AppFeature.State) -> Void = { _ in }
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
                // The widget query only runs from `.onLoad`, which these tests
                // don't exercise — flag it loudly if a path reaches it.
                $0.widgetInfoService = UnimplementedWidgetInfoService()
            }
            store.exhaustivity = .off(showSkippedAssertions: false)
            return store
        }
    }

    private static func uniqueSuite() -> String {
        "AppFeatureTests.\(UUID().uuidString)"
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

    @Test("widgetOpened surfaces the tank tab and tracks widget_opened with the family")
    func widgetOpenedSelectsTankAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) {
            $0.selectedTab = .gallery   // start elsewhere to prove the switch
        }

        await store.send(.widgetOpened(.systemSmall)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetOpened,
                properties: [.family: .string("system_small")]
            )),
        ])
    }

    // MARK: - Notification tap-through

    @Test(
        "a notification tap surfaces the tank tab and tracks push_opened with its kind",
        arguments: [PushNotificationKind.milestone, .waterReminder, .other]
    )
    func notificationOpenedSelectsTankAndTracks(_ kind: PushNotificationKind) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder) {
            $0.selectedTab = .settings   // start elsewhere to prove the switch
        }

        await store.send(.notificationOpened(kind)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        // The kind is on the event rather than pooled: a milestone celebration
        // and a hydration nudge are different asks, so "do pushes bring people
        // back" has a different answer for each.
        #expect(await recorder.commands == [
            .track(.init(id: .pushOpened, properties: [.pushKind: .string(kind.rawValue)])),
        ])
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

    // MARK: - CloudSync → Tank progression (reinstall stage-restore)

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
}
