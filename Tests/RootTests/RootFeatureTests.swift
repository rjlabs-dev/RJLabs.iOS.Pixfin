import Analytics
import AppRoot
import ComposableArchitecture
import Foundation
import Onboarding
import Sharing
import Testing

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
        }
    }

    // MARK: - Onboarding completion

    @Test("onboarding .delegate(.completed) flips hasSeenOnboarding and swaps screen to .app")
    func onboardingCompletionAdvancesToApp() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
            // Empty providers array: AnalyticsServiceImpl.send(...) becomes a
            // no-op, so the .analytics modifier on OnboardingFeature flushes
            // immediately and store.finish() returns without hanging.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        } operation: {
            let store = TestStore(initialState: RootFeature.State()) {
                RootFeature()
            }

            let result = OnboardingFeature.OnboardingResult(
                healthKitGranted: true,
                notificationsGranted: false
            )

            await store.send(.screen(.onboarding(.delegate(.completed(result))))) {
                $0.$hasSeenOnboarding.withLock { $0 = true }
                $0.screen = .app(.init())
            }

            await store.finish()
        }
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
