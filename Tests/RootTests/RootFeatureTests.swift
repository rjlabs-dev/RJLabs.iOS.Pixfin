import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Onboarding
import SharedUI
import Sharing
import Testing

@testable import AppRoot
@testable import Paywall
@testable import Root

@MainActor
struct RootFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Initial routing from persisted flag

    @Test("State.init() with no persisted hasSeenOnboarding starts on .onboarding")
    func initialStateOnboardingNotSeen() {
        withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
        } operation: {
            let state = RootFeature.State()
            #expect(state.hasSeenOnboarding == false)
            #expect(state.screen.is(\.onboarding))
        }
    }

    @Test("State.init() with hasSeenOnboarding=true starts on .app")
    func initialStateOnboardingSeen() {
        let suite = Self.uniqueSuite()
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "hasSeenOnboarding")

        withDependencies {
            $0.defaultAppStorage = defaults
        } operation: {
            let state = RootFeature.State()
            #expect(state.hasSeenOnboarding == true)
            #expect(state.screen.is(\.app))
            guard case let .app(app) = state.screen else { return }
            #expect(app.tank.tank.paywall == nil)
        }
    }

    /// A fresh install's empty tank slice. The gate reads it - an unfinished tank
    /// is what grants grace - and these suites share a process, so a tank another
    /// test left behind would silently open the door.
    private static func clearCurrentTank() {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock { $0 = nil }
    }

    /// How many tanks this install has counted: nought on a fresh install, whose first tank is
    /// free, and more for a reader who has raised one before. Pinned, because it decides the gate.
    private static func setTanksStarted(_ count: Int) {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = count }
    }

    /// A first tank grown up and archived: the moment the Home Screen gift comes on offer.
    private static func finishFirstTank() {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock {
            $0 = Tank(
                startedAt: Date(timeIntervalSinceReferenceDate: 0),
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
                companionName: "Goldie",
                completedAt: Date(timeIntervalSinceReferenceDate: 86_400)
            )
        }
        Self.setTanksStarted(1)
    }

    // MARK: - Home Screen gift

    @Test("a gift purchase or restore finishes onboarding on the theme chooser",
          arguments: [false, true], [
            Entitlement.lifetime,
            Entitlement(status: .subscribed(renewsOn: .distantFuture)),
            Entitlement(status: .trialActive(until: .distantFuture)),
          ])
    func giftConversionOpensThemeChooser(isRestore: Bool, entitlement: Entitlement) async throws {
        try await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            Self.clearCurrentTank()
            // SubscriptionService publishes before delivering a successful purchase/restore.
            @Shared(.iapEntitlements) var currentEntitlement: Entitlement
            $currentEntitlement.withLock { $0 = entitlement }
            @Shared(.onboardingProfile) var profile: OnboardingProfile
            $profile.withLock {
                $0 = OnboardingProfile()
                $0.companionSpeciesID = "octopus"
                $0.companionJourneyID = BundledJourneyRepository.JourneyID.moonlitReef
                $0.companionName = "Inky"
            }
            var initial = RootFeature.State()
            initial.pendingHomeScreenGift = true
            initial.onboardingGift = PaywallFeature.State(entryPoint: .homeScreenGift, presentation: .guided)
            initial.onboardingGift?.showsGift = false
            initial.onboardingGift?.showsSpecialOffer = true
            initial.onboardingGift?.isLoading = !isRestore
            initial.onboardingGift?.isPurchasingSpecialOffer = !isRestore
            initial.onboardingGift?.isRestoring = isRestore
            let store = TestStore(initialState: initial) { RootFeature() }

            // The subscribed delegate can write the shared onboarding flag before
            // TestStore finishes asserting the child action. Assert the flag with
            // the delegate and check only the paywall fields on completion.
            _ = await store.withExhaustivity(.off(showSkippedAssertions: false)) {
                if isRestore {
                    await store.send(.onboardingGift(.presented(.restoreComplete(.success(entitlement))))) {
                        $0.onboardingGift?.isRestoring = false
                        $0.onboardingGift?.entitlement = entitlement
                    }
                } else {
                    await store.send(.onboardingGift(.presented(.purchaseComplete(.success(entitlement))))) {
                        $0.onboardingGift?.isLoading = false
                        $0.onboardingGift?.isPurchasingSpecialOffer = false
                        $0.onboardingGift?.entitlement = entitlement
                    }
                }
            }
            await store.receive(\.onboardingGift.presented.delegate.subscribed) {
                $0.onboardingGift = nil
                $0.pendingHomeScreenGift = false
                $0.$hasSeenOnboarding.withLock { $0 = true }
                $0.screen = .app(.init())
            }
            await store.finish()

            let app = try #require(store.state.screen.app)
            #expect(app.selectedTab == .tank)
            #expect(app.tank.path.isEmpty)
            #expect(app.tank.newTankRoot == .init())
            #expect(app.tank.tank.currentTank == nil)
            #expect(app.tank.tank.paywall == nil)
            #expect(!app.tank.owesTourHandOff,
                    "the shortcut must let the reader choose a theme instead of starting the tour's companion")
            #expect(RootFeature.State().screen.is(\.app), "relaunch must not reopen onboarding")
        }
    }

    @Test("closing the Home Screen gift preserves onboarding and its answers")
    func closingGiftPreservesOnboarding() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            $entitlement.withLock { $0 = .notSubscribed }
            @Shared(.onboardingProfile) var profile: OnboardingProfile
            $profile.withLock {
                $0 = OnboardingProfile()
                $0.companionSpeciesID = "octopus"
                $0.companionName = "Inky"
            }
            let answers = profile
            var initial = RootFeature.State()
            initial.onboardingGift = PaywallFeature.State(entryPoint: .homeScreenGift, presentation: .guided)
            let onboarding = initial.screen
            let store = TestStore(initialState: initial) { RootFeature() }

            await store.send(.onboardingGift(.presented(.giftCloseTapped)))
            await store.receive(\.onboardingGift.presented.delegate.dismissed) { $0.onboardingGift = nil }
            await store.finish()

            #expect(store.state.screen == onboarding)
            #expect(!store.state.hasSeenOnboarding)
            #expect(profile == answers)
            #expect(RootFeature.State().screen.is(\.onboarding))
        }
    }

    @Test("a stale gift shortcut does nothing for a subscriber", arguments: [
        Entitlement.lifetime,
        Entitlement(status: .subscribed(renewsOn: .distantFuture)),
        Entitlement(status: .trialActive(until: .distantFuture)),
    ])
    func subscriberCannotOpenGift(entitlement: Entitlement) async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            @Shared(.iapEntitlements) var currentEntitlement: Entitlement
            $currentEntitlement.withLock { $0 = entitlement }
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }

            await store.send(.homeScreenGiftRequested)
            await store.finish()
            #expect(store.state.onboardingGift == nil)
            #expect(!store.state.pendingHomeScreenGift)
        }
    }

    @Test("the gift shortcut waits for the subscription check")
    func giftWaitsForEntitlementResolution() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            @Shared(.entitlementResolved) var resolved: Bool
            $entitlement.withLock { $0 = .notSubscribed }
            $resolved.withLock { $0 = false }
            Self.finishFirstTank()
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }

            await store.send(.homeScreenGiftRequested) { $0.pendingHomeScreenGift = true }
            await store.finish()
            #expect(store.state.onboardingGift == nil)
            #expect(store.state.screen.is(\.onboarding))
        }
    }

    @Test("gift shortcut visibility follows resolved entitlement changes", .timeLimit(.minutes(1)))
    func giftShortcutTracksEntitlementChanges() async {
        let (synced, sync) = AsyncStream.makeStream(of: Void.self)
        let (visibility, updates) = AsyncStream.makeStream(of: Bool.self)
        defer {
            sync.finish()
            updates.finish()
        }
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.subscriptionService = UnsyncedSubscriptionService(entitlement: .notSubscribed, syncLanded: synced)
            $0.homeScreenQuickActionService = HomeScreenQuickActionService { updates.yield($0) }
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            @Shared(.entitlementResolved) var resolved: Bool
            $entitlement.withLock { $0 = .notSubscribed }
            $resolved.withLock { $0 = false }
            Self.finishFirstTank()
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }
            store.exhaustivity = .off(showSkippedAssertions: false)
            var iterator = visibility.makeAsyncIterator()

            let launch = await store.send(.launch)
            await store.receive(\.giftShortcutVisibilityChanged, false)
            #expect(await iterator.next() == false)

            sync.yield()
            await store.receive(\.giftShortcutVisibilityChanged, true)
            #expect(await iterator.next() == true)

            $entitlement.withLock { $0 = .lifetime }
            await store.receive(\.giftShortcutVisibilityChanged, false)
            #expect(await iterator.next() == false)

            $entitlement.withLock { $0 = .notSubscribed }
            await store.receive(\.giftShortcutVisibilityChanged, true)
            #expect(await iterator.next() == true)

            await launch.cancel()
            await store.finish()
        }
    }

    /// The free first tank costs nothing and nothing is gated until it is done, so the gift
    /// is not on the Home Screen before then - not on a fresh install, not while the first
    /// tank runs - and comes on offer the moment it grows up.
    @Test("the gift shortcut waits for the free first tank to be done", .timeLimit(.minutes(1)))
    func giftShortcutWaitsForTheFirstTank() async {
        let (synced, sync) = AsyncStream.makeStream(of: Void.self)
        let (visibility, updates) = AsyncStream.makeStream(of: Bool.self)
        defer {
            sync.finish()
            updates.finish()
        }
        // The launch's StoreKit answer lands at once, as the free answer it already holds.
        sync.yield()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.subscriptionService = UnsyncedSubscriptionService(entitlement: .notSubscribed, syncLanded: synced)
            $0.homeScreenQuickActionService = HomeScreenQuickActionService { updates.yield($0) }
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            @Shared(.entitlementResolved) var resolved: Bool
            @Shared(.currentTank) var currentTank: Tank?
            $entitlement.withLock { $0 = .notSubscribed }
            $resolved.withLock { $0 = true }
            Self.clearCurrentTank()
            Self.setTanksStarted(0)
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }
            store.exhaustivity = .off(showSkippedAssertions: false)
            var iterator = visibility.makeAsyncIterator()

            let launch = await store.send(.launch)
            await store.receive(\.giftShortcutVisibilityChanged, false)
            #expect(await iterator.next() == false, "a fresh install has had no free tank yet")

            // The free first tank running: still nothing on offer.
            let running = Tank(
                startedAt: Date(timeIntervalSinceReferenceDate: 0),
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
                companionName: "Goldie"
            )
            $currentTank.withLock { $0 = running }
            Self.setTanksStarted(1)

            // Grown up: the gift comes on offer.
            Self.finishFirstTank()
            await store.receive(\.giftShortcutVisibilityChanged, true)
            #expect(await iterator.next() == true)

            await launch.cancel()
            await store.finish()
        }
    }

    @Test("a gift shortcut tapped before the free first tank is done opens nothing")
    func giftBeforeTheFirstTankOpensNothing() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            @Shared(.entitlementResolved) var resolved: Bool
            $entitlement.withLock { $0 = .notSubscribed }
            $resolved.withLock { $0 = true }
            Self.clearCurrentTank()
            Self.setTanksStarted(0)
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }

            await store.send(.homeScreenGiftRequested)
            await store.finish()
            #expect(store.state.onboardingGift == nil)
            #expect(!store.state.pendingHomeScreenGift)
        }
    }

    // MARK: - Onboarding completion

    /// The tour's Let's go starts the hand-off: Root puts the bubble curtain up over the whole
    /// app, once, and leaves the tour on screen until it finishes under the curtain.
    @Test("the tour starting its hand-off puts the bubble curtain up once and keeps the tour up")
    func handOffStartedPutsTheCurtainUp() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let start = Date(timeIntervalSince1970: 1_000)
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.continuousClock = clock
            $0.date = .constant(start)
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            await store.send(.screen(.onboarding(.delegate(.handOffStarted)))) {
                $0.handOffCurtain = BubbleCurtain.Run(startedAt: start)
            }
            // A second start meanwhile is not a second curtain.
            await store.send(.screen(.onboarding(.delegate(.handOffStarted))))
            #expect(store.state.screen.is(\.onboarding))
            #expect(store.state.hasSeenOnboarding == false)

            await store.skipInFlightEffects()
            #expect(await recorder.commands == [])
        }
    }

    /// The curtain keeps streaming over the tank until the tank has settled, lets go a beat
    /// later, and is dropped once it has risen clear: it rises in once and out once.
    @Test("the curtain lets go once the tank has settled and is dropped once it has risen clear")
    func curtainLetsGoOnceTheTankSettles() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let start = Date(timeIntervalSince1970: 1_000)
        let now = LockIsolated(start)
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.continuousClock = clock
            $0.date = DateGenerator { now.value }
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.screen(.onboarding(.delegate(.handOffStarted))))
            // The tank settles well after the cover.
            now.setValue(start.addingTimeInterval(2))
            await clock.advance(by: .seconds(2))
            await store.send(.handOffTankSettled)
            #expect(store.state.handOffCurtain?.releasedAt == nil)

            now.setValue(start.addingTimeInterval(2.2))
            await clock.advance(by: RootFeature.handOffSettleBeat)
            await store.receive(\.handOffCurtainReleased) {
                $0.handOffCurtain = BubbleCurtain.Run(startedAt: start, releasedAt: start.addingTimeInterval(2.2))
            }
            // Settling again changes nothing once it has let go.
            await store.send(.handOffTankSettled)

            await clock.advance(by: .seconds(BubbleCurtain.clearTime))
            await store.receive(\.handOffCurtainCleared) {
                $0.handOffCurtain = nil
            }
            await store.finish()
            #expect(await recorder.commands == [])
        }
    }

    /// A tank that never settles - a forecast that takes its full limit - is not waited for
    /// past the longest hold.
    @Test("the curtain lets go after its longest hold when the tank never settles")
    func curtainLetsGoAfterItsLongestHold() async {
        let clock = TestClock()
        let start = Date(timeIntervalSince1970: 1_000)
        let now = LockIsolated(start)
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
            $0.continuousClock = clock
            $0.date = DateGenerator { now.value }
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            await store.send(.screen(.onboarding(.delegate(.handOffStarted)))) {
                $0.handOffCurtain = BubbleCurtain.Run(startedAt: start)
            }
            let longest = Duration.seconds(BubbleCurtain.coverTime) + RootFeature.handOffCurtainLongestHold
            await clock.advance(by: longest - .milliseconds(1))
            now.setValue(start.addingTimeInterval(BubbleCurtain.coverTime + 4))
            await clock.advance(by: .milliseconds(1))
            await store.receive(\.handOffCurtainReleased) {
                $0.handOffCurtain?.releasedAt = start.addingTimeInterval(BubbleCurtain.coverTime + 4)
            }
            await clock.advance(by: .seconds(BubbleCurtain.clearTime))
            await store.receive(\.handOffCurtainCleared) {
                $0.handOffCurtain = nil
            }
            await store.finish()
        }
    }

    /// Settling with no curtain up - any tank appearing outside the tour's hand-off - does
    /// nothing.
    @Test("the tank settling with no curtain up does nothing")
    func tankSettlingWithoutACurtainDoesNothing() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            await store.send(.handOffTankSettled)
            await store.send(.handOffCurtainReleased)
        }
    }

    /// The tour no longer ends on the paywall: a fresh install has never started a tank, and
    /// the first one is free (`PremiumGate`), so a free reader goes from the tour's last page
    /// straight to the tank, owed the tank of the companion the tour chose.
    @Test("first-run onboarding hands a free user straight to their companion's tank regardless of the Health choice",
          arguments: [true, false])
    func onboardingCompletionGoesStraightToTheTank(healthKitGranted: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        } operation: {
            // StoreKit has already answered that this user doesn't pay - the launch reconcile
            // runs during the tour and usually finishes first. The same value in every case, so
            // sharing the slice across them is safe.
            @Shared(.entitlementResolved) var entitlementResolved: Bool
            $entitlementResolved.withLock { $0 = true }
            @Shared(.onboardingProfile) var profile: OnboardingProfile
            $profile.withLock {
                $0.companionSpeciesID = "octopus"
                $0.companionJourneyID = BundledJourneyRepository.JourneyID.moonlitReef
                $0.companionName = "Inky"
            }
            // A fresh install: no tank, and none ever started. Pinned rather than left to
            // whatever the ambient container holds, because both are inputs to the decision.
            Self.clearCurrentTank()
            Self.setTanksStarted(0)
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            let result = OnboardingFeature.OnboardingResult(
                healthKitGranted: healthKitGranted
            )

            await store.send(.screen(.onboarding(.delegate(.completed(result))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                app.evaluateHardGate(.onboardingCompleted)
                $0.screen = .app(app)
            }
            #expect(store.state.screen.app?.tank.tank.paywall == nil, "no paywall at the tour's end")
            #expect(store.state.screen.app?.tank.owesTourHandOff == true,
                    "owed the companion's tank, which the app screen starts once the restore answers")

            await store.finish()
            // The persisted onboarding flag routes a subsequent launch straight
            // to the app without presenting the offer again.
            let returningState = RootFeature.State()
            guard case let .app(app) = returningState.screen else {
                Issue.record("Completed onboarding must remain completed on relaunch")
                return
            }
            #expect(app.tank.tank.paywall == nil)
        }
        let recorded = Self.withoutDiagnostics(await recorder.commands)
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(healthKitGranted),
        ]))])
    }

    @Test("onboarding completion leaves the gate open for an existing premium entitlement", arguments: [
        Entitlement.lifetime,
        Entitlement(status: .subscribed(renewsOn: nil)),
        Entitlement(status: .trialActive(until: .distantFuture)),
    ])
    func premiumOnboardingCompletionSkipsTheGate(entitlement: Entitlement) async {
        let recorder = RecordingAnalyticsProvider()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        } operation: {
            @Shared(.iapEntitlements) var currentEntitlement: Entitlement
            $currentEntitlement.withLock { $0 = entitlement }
            Self.clearCurrentTank()
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            let result = OnboardingFeature.OnboardingResult(healthKitGranted: true)
            await store.send(.screen(.onboarding(.delegate(.completed(result))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                app.evaluateHardGate(.onboardingCompleted)
                $0.screen = .app(app)
            }
            await store.finish()
        }
        let recorded = Self.withoutDiagnostics(await recorder.commands)
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(true),
        ]))])
    }

    /// A reader StoreKit already counts as premium who walks the whole tour - Get started rather
    /// than Skip ahead - and chooses and names a companion meets no paywall, so nothing used to
    /// start that companion's tank: they landed on the theme step and were asked for it again.
    /// The handover now owes them what a purchase would have started, which the app screen pays
    /// once the launch restore has answered. The expected state goes through the gate's own call
    /// because the hand-off is the gate's to build; the second check is what says it was built.
    @Test("a premium reader whose tour chose a companion is owed its tank at the handover")
    func premiumOnboardingCompletionOwesTheToursHandOff() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            @Shared(.iapEntitlements) var currentEntitlement: Entitlement
            $currentEntitlement.withLock { $0 = .lifetime }
            @Shared(.onboardingProfile) var profile: OnboardingProfile
            $profile.withLock {
                $0.companionSpeciesID = "octopus"
                $0.companionJourneyID = BundledJourneyRepository.JourneyID.moonlitReef
                $0.companionName = "Inky"
            }
            Self.clearCurrentTank()
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            await store.send(.screen(.onboarding(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true)
            ))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                app.evaluateHardGate(.onboardingCompleted)
                $0.screen = .app(app)
            }

            #expect(store.state.screen.app?.tank.tank.paywall == nil, "premium meets no gate")
            #expect(store.state.screen.app?.tank.owesTourHandOff == true,
                    "and is owed the companion's tank the gate's paywall would have started")
            await store.finish()
        }
    }

    /// A subscriber who deletes the app and installs it again starts with nothing on disk. The App
    /// Group container goes with the app, so the entitlement slice is back at its `.notSubscribed`
    /// default and nothing has resolved it on this install, while StoreKit, which does hold the
    /// subscription, may not have synced it back yet.
    ///
    /// The tour's handover is where the offer is decided, and it used to read that empty default
    /// as a free user: the launch reconcile only started from the app screen, after the handover.
    /// Seen on device: subscribed on 2.1.2, deleted, installed 2.2.0, and the guided paywall came up
    /// straight after the tour.
    ///
    /// The worst case is modelled on purpose - the tour ends before StoreKit has answered at all -
    /// because the reconcile now starting during the tour makes that rarer rather than impossible.
    /// The premium test above cannot see any of this, because it seeds the slice before the tour
    /// ends, which is an install an earlier launch already reconciled. And the first assertion is
    /// on the handover itself: a sheet that comes up and is taken down again once StoreKit answers
    /// is still the sheet the subscriber saw.
    @Test("a subscriber who reinstalls is not shown the hard paywall after onboarding")
    func reinstalledSubscriberSkipsTheHardGate() async {
        let recorder = RecordingAnalyticsProvider()
        let subscription = Entitlement(status: .subscribed(renewsOn: .distantFuture))
        let (syncLanded, sync) = AsyncStream.makeStream(of: Void.self)
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.subscriptionService = UnsyncedSubscriptionService(
                entitlement: subscription,
                syncLanded: syncLanded
            )
        } operation: {
            // Pinned rather than left to the defaults, because the reinstall is the whole case:
            // nothing cached, and nothing resolved.
            @Shared(.iapEntitlements) var cachedEntitlement: Entitlement
            @Shared(.entitlementResolved) var entitlementResolved: Bool
            $cachedEntitlement.withLock { $0 = .notSubscribed }
            $entitlementResolved.withLock { $0 = false }
            Self.clearCurrentTank()

            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            // Non-exhaustive because the offer is the only thing under test.
            store.exhaustivity = .off(showSkippedAssertions: false)

            // In the order a reinstall runs them: the app delegate's launch at process start,
            // then the tour ending while StoreKit is still syncing.
            let launch = await store.send(.launch)
            await store.send(.screen(.onboarding(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true)
            )))))

            #expect(store.state.screen.is(\.app), "completing onboarding hands over to the app")
            #expect(
                store.state.screen.app?.tank.tank.paywall == nil,
                "the gate was decided before StoreKit had answered, so a reinstalled subscriber met the hard paywall"
            )

            // StoreKit catches up and the reconcile publishes what the account owns.
            //
            // The held offer is settled by the copy of the answer the root forwards to the app
            // screen, and that has to be received as well. A test store's `state` only moves on
            // to an action once it is asserted, and `finish()` doesn't move it at all, so without
            // this receive every check below reads the app as it was before the answer reached
            // it. The entitlement check would still pass, since the reconcile publishes before it
            // reports, but the paywall one would pass whatever the settle did.
            sync.yield()
            await store.receive(\.entitlementReconciled)
            await store.receive(\.screen.app.entitlementReconciled)
            // The shortcut observer lives for the process; end it with this launch.
            await launch.cancel()
            await store.finish()

            #expect(
                store.state.screen.app?.tank.tank.entitlement == subscription,
                "the reconcile's answer landed, so the check below is not vacuous"
            )
            #expect(
                store.state.screen.app?.tank.tank.paywall == nil,
                "an answer of subscribed leaves the door open rather than shutting it"
            )
        }
        let recorded = Self.withoutDiagnostics(await recorder.commands)
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(true),
        ]))])
    }

    /// The same timeline for a free user on a fresh install. Their first tank is free, so the
    /// gate neither waits for StoreKit at the tour's end nor shuts once it answers that they
    /// don't pay: the tour hands over to the Tank tab, and nothing covers it.
    @Test("a free user whose entitlement StoreKit answers after the tour never meets the gate")
    func freeUserNeverMeetsTheGateAfterTheTour() async {
        let recorder = RecordingAnalyticsProvider()
        let (syncLanded, sync) = AsyncStream.makeStream(of: Void.self)
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.subscriptionService = UnsyncedSubscriptionService(
                entitlement: .notSubscribed,
                syncLanded: syncLanded
            )
        } operation: {
            @Shared(.iapEntitlements) var cachedEntitlement: Entitlement
            @Shared(.entitlementResolved) var entitlementResolved: Bool
            $cachedEntitlement.withLock { $0 = .notSubscribed }
            $entitlementResolved.withLock { $0 = false }
            Self.clearCurrentTank()
            Self.setTanksStarted(0)

            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            let launch = await store.send(.launch)
            await store.send(.screen(.onboarding(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true)
            )))))
            #expect(store.state.screen.app?.tank.tank.paywall == nil, "no paywall at the tour's end")
            #expect(store.state.screen.app?.tank.pendingHardGate == nil, "and nothing held for StoreKit")

            // The forwarded answer is received too, for the reason given in the subscriber test
            // above: the offer is made by that action, and `state` doesn't reach it otherwise.
            sync.yield()
            await store.receive(\.entitlementReconciled)
            await store.receive(\.screen.app.entitlementReconciled)
            // The shortcut observer lives for the process; end it with this launch.
            await launch.cancel()
            await store.finish()

            #expect(
                store.state.screen.app?.tank.tank.paywall == nil,
                "an answer of free changes nothing: the first tank is free"
            )
        }
        let recorded = Self.withoutDiagnostics(await recorder.commands)
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(true),
        ]))])
        let diagnostics = await recorder.commands.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id != .onboardingCompleted else { return nil }
            return event
        }
        #expect(diagnostics.map(\.id) == [
            .subscriptionCheckStarted, .paywallGateDecision,
            .subscriptionCheckResolved, .subscriptionCheckDelivered,
        ])
        #expect(diagnostics.filter { $0.id == .paywallGateDecision }.map { $0.properties[.gateDecision] }
                == [.string("allowed")])
        let times = diagnostics.compactMap { event -> Int? in
            guard case let .int(elapsed)? = event.properties[.elapsedMs] else { return nil }
            return elapsed
        }
        #expect(times.count == 2)
        #expect(times.allSatisfy { $0 >= 0 })
        #expect(times == times.sorted(), "delivery must follow entitlement resolution")
    }

    // MARK: - Launch

    @Test("a stalled renewal-status request cannot hold the entitlement answer or paywall", .timeLimit(.minutes(1)))
    func stalledSubscriptionEndingDoesNotHoldTheGate() async {
        let (entitlements, resolveEntitlements) = AsyncStream.makeStream(of: Void.self)
        let (ending, finishEnding) = AsyncStream.makeStream(of: Void.self)
        let (started, endingStarted) = AsyncStream.makeStream(of: Void.self)
        let service = UnsyncedSubscriptionService(
            entitlement: .notSubscribed,
            syncLanded: entitlements,
            endingMayFinish: ending,
            endingStarted: endingStarted
        )
        defer {
            resolveEntitlements.finish()
            finishEnding.finish()
            endingStarted.finish()
        }

        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.subscriptionService = service
        } operation: {
            @Shared(.iapEntitlements) var entitlement: Entitlement
            @Shared(.entitlementResolved) var resolved: Bool
            $entitlement.withLock { $0 = .notSubscribed }
            $resolved.withLock { $0 = false }
            Self.clearCurrentTank()
            // A reader who has started a tank before, so the free first tank is spent and the
            // gate holds for StoreKit at the tour's end.
            Self.setTanksStarted(1)
            let store = TestStore(initialState: RootFeature.State()) { RootFeature() }
            store.exhaustivity = .off(showSkippedAssertions: false)

            let launch = await store.send(.launch)
            // Handshake instead of sleeping: the secondary StoreKit request is
            // definitely outstanding before the entitlement answer is released.
            var iterator = started.makeAsyncIterator()
            _ = await iterator.next()
            await store.send(.screen(.onboarding(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true)
            )))))
            #expect(store.state.screen.app?.tank.tank.paywall == nil)

            resolveEntitlements.yield()
            await store.receive(\.entitlementReconciled)
            await store.receive(\.screen.app.entitlementReconciled)
            // Settled on the free answer: the tour's end shuts the gate only on a tank kept at a
            // naming confirm, and there is none, so the reader goes on to the new-tank flow.
            #expect(store.state.screen.app?.tank.pendingHardGate == nil)
            #expect(store.state.screen.app?.tank.tank.paywall == nil)
            #expect(!service.endingFinished.value,
                    "settling must not wait for the optional renewal-status request")

            finishEnding.yield()
            // The shortcut observer lives for the process; end it with this launch.
            await launch.cancel()
            await store.finish()
        }
    }

    /// The entitlement reconcile runs from `.launch` whichever screen is up, so a fresh install
    /// asks StoreKit while the tour is still on screen rather than after it has handed over. The
    /// rest of the launch cascade still waits for the app screen.
    @Test(".launch during onboarding reconciles the entitlement and forwards nothing to the app")
    func launchDuringOnboardingReconcilesEntitlement() async {
        let recorder = RecordingAnalyticsProvider()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            // Answers at once: the protocol's own `reconcileAtLaunch` is a single read that
            // marks the entitlement resolved.
            $0.subscriptionService = MockSubscriptionServiceFreeTier()
        } operation: {
            @Shared(.entitlementResolved) var entitlementResolved: Bool
            $entitlementResolved.withLock { $0 = false }
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            // Visibility updates are covered separately; this test asserts the reconcile.
            store.exhaustivity = .off(showSkippedAssertions: false)
            // Fresh install → onboarding screen. Nothing is forwarded to `AppFeature`, which
            // does not exist yet: the answer is simply left in the slice for the handover.
            // (On an already-onboarded launch `.launch` also forwards `.app(.onLoad)`, which
            // arms the rest of the launch cascade, exercised at runtime / integration.)
            let launch = await store.send(.launch)
            await store.receive(\.entitlementReconciled)
            // The shortcut observer lives for the process; end it with this launch.
            await launch.cancel()
            await store.finish()

            #expect(entitlementResolved, "the reconcile ran while onboarding was on screen")
            #expect(store.state.screen.is(\.onboarding))
        }
        let events = await recorder.commands.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(events.map(\.id) == [
            .subscriptionCheckStarted, .subscriptionCheckResolved, .subscriptionCheckDelivered,
        ])
        for event in events.dropFirst() {
            guard case let .int(elapsed)? = event.properties[.elapsedMs] else {
                Issue.record("Subscription completion diagnostics must carry elapsed milliseconds")
                continue
            }
            #expect(elapsed >= 0)
            #expect(event.properties[.entitlementResolved] == .bool(true))
        }
    }

    // MARK: - Helpers

    /// Each test uses its own UserDefaults suite so persisted `@Shared` state
    /// from one test can't leak into another. The suite is cleaned up by iOS
    /// when the test process exits.
    private static func uniqueSuite() -> String {
        "RootFeatureTests.\(UUID().uuidString)"
    }

    /// Keep onboarding payload assertions focused on that contract. Dedicated
    /// checks below assert the diagnostic sequence and payloads separately.
    private static func withoutDiagnostics(_ commands: [AnalyticsCommand]) -> [AnalyticsCommand] {
        commands.filter { command in
            guard case let .track(event) = command else { return true }
            switch event.id {
            case .subscriptionCheckStarted, .subscriptionCheckResolved,
                 .subscriptionCheckDelivered, .paywallGateDecision:
                return false
            default:
                return true
            }
        }
    }
}

// MARK: - Stubs

/// StoreKit on the first launch after a reinstall: the account owns `entitlement`, but the device
/// has not synced it back until `syncLanded` yields.
///
/// Modelled on what the live service does in that window, not on the answer the user is owed in
/// the end. Until the sync lands a single read of `Transaction.currentEntitlements` comes back
/// empty, so `currentEntitlement()` and `refreshEntitlements()` publish `.notSubscribed`, exactly
/// as `SubscriptionServiceImpl` would. Only the launch reconcile waits the sync out - it re-reads
/// on a backoff and commits nothing until a read finds the purchase - so here it suspends until
/// the test lets the sync land, then publishes the account's entitlement and marks it resolved.
///
/// Holding the answer back is what lets a test end the tour first, which a real reinstall does
/// not promise against. A stub that answered at once would also pass for an offer decided on
/// whichever read happened to land in time.
private struct UnsyncedSubscriptionService: SubscriptionService {

    /// What the account owns, once StoreKit has it.
    let entitlement: Entitlement
    /// Yields when StoreKit has synced the account's purchases back to this install.
    let syncLanded: AsyncStream<Void>
    var endingMayFinish: AsyncStream<Void>? = nil
    var endingStarted: AsyncStream<Void>.Continuation? = nil
    let endingFinished = LockIsolated(false)
    let synced = LockIsolated(false)

    func currentEntitlement() async -> Entitlement { publish(read()) }

    func refreshEntitlements() async throws -> Entitlement { publish(read()) }

    func reconcileAtLaunch() async {
        for await _ in syncLanded { break }
        synced.setValue(true)
        publish(entitlement)
        @Shared(.entitlementResolved) var resolved: Bool
        $resolved.withLock { $0 = true }
    }

    func refreshSubscriptionEnding() async {
        guard let endingMayFinish else { return }
        endingStarted?.yield()
        for await _ in endingMayFinish { break }
        endingFinished.setValue(true)
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        Issue.record("SubscriptionService.purchase should not be called in this test")
        return .notSubscribed
    }

    func restorePurchases() async throws -> Entitlement {
        Issue.record("SubscriptionService.restorePurchases should not be called in this test")
        return .notSubscribed
    }

    /// A single read: empty until the sync has landed, the account's entitlement after.
    private func read() -> Entitlement {
        synced.value ? entitlement : .notSubscribed
    }

    /// Mirrors the production contract: every `SubscriptionService` publishes the entitlement it
    /// hands back to the app-wide `@Shared(.iapEntitlements)` slice, an empty read included.
    @discardableResult
    private func publish(_ entitlement: Entitlement) -> Entitlement {
        @Shared(.iapEntitlements) var shared: Entitlement
        $shared.withLock { $0 = entitlement }
        return entitlement
    }
}
