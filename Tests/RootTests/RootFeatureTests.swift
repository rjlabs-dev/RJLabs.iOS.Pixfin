import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Onboarding
import Paywall
import Sharing
import Testing

@testable import AppRoot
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

    // MARK: - Onboarding completion

    @Test("first-run onboarding opens the guided paywall regardless of permission choices",
          arguments: [true, false], [true, false])
    func onboardingCompletionPresentsGuidedPaywall(healthKitGranted: Bool, notificationsGranted: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            let result = OnboardingFeature.OnboardingResult(
                healthKitGranted: healthKitGranted,
                notificationsGranted: notificationsGranted
            )

            await store.send(.screen(.onboarding(.delegate(.completed(result))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                app.tank.tank.paywall = PaywallFeature.State(
                    entryPoint: .onboardingCompleted, presentation: .guided
                )
                $0.screen = .app(app)
            }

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
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(healthKitGranted),
            .notificationsGranted: .bool(notificationsGranted),
        ]))])
    }

    @Test("onboarding completion skips the offer for an existing premium entitlement", arguments: [
        Entitlement.lifetime,
        Entitlement(status: .subscribed(renewsOn: nil)),
        Entitlement(status: .trialActive(until: .distantFuture)),
    ])
    func premiumOnboardingCompletionSkipsPaywall(entitlement: Entitlement) async {
        let recorder = RecordingAnalyticsProvider()
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        } operation: {
            @Shared(.iapEntitlements) var currentEntitlement: Entitlement
            $currentEntitlement.withLock { $0 = entitlement }
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            let result = OnboardingFeature.OnboardingResult(
                healthKitGranted: true, notificationsGranted: true
            )
            await store.send(.screen(.onboarding(.delegate(.completed(result))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                $0.screen = .app(.init())
            }
            await store.finish()
        }
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingCompleted, properties: [
            .isReplay: .bool(false),
            .healthKitGranted: .bool(true),
            .notificationsGranted: .bool(true),
        ]))])
    }

    // MARK: - Launch

    @Test(".launch during onboarding is a no-op (app screen not mounted yet)")
    func launchDuringOnboardingNoOp() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }
            // Fresh install → onboarding screen. `.launch` forwards `.app(.onLoad)`
            // only when the app screen is mounted, so here it changes nothing.
            // (On an already-onboarded launch it forwards to AppFeature.onLoad;
            // that arms the launch cascade, exercised at runtime / integration.)
            await store.send(.launch)
            await store.finish()
        }
    }

    // MARK: - Helpers

    /// Each test uses its own UserDefaults suite so persisted `@Shared` state
    /// from one test can't leak into another. The suite is cleaned up by iOS
    /// when the test process exits.
    private static func uniqueSuite() -> String {
        "RootFeatureTests.\(UUID().uuidString)"
    }
}
