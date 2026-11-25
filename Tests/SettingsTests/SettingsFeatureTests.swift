import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Feedback
import Foundation
// For `HKError`: the locked-device cases throw the real error a read fails with there.
import HealthKit
import Models
import Onboarding
import SharedUI
import WalkReminders
import WhatsNew
import Sharing
import Testing

@testable import Settings

@MainActor
struct SettingsFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad → free user, both perms off resolves status without touching StoreKit; tracks viewed with isPremium=false")
    func onLoadFreeUserNoPerms() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            // onLoad must NOT read the subscription service: Settings shows no
            // entitlement at all, and reads the @Shared slice for analytics only.
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService()
            $0.notificationsService = StubNotificationsService(authorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.statusResolved) {
            // From "not known yet" to a real denial.
            $0.stepsAccessible = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad → premium user (seeded shared slice), both perms on; viewed records isPremium=true")
    func onLoadPremiumUserAllPerms() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = SettingsFeature.State(weatherEnabled: Shared(value: false))
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.statusResolved) {
            $0.stepsAccessible = true
            $0.notificationsAuthorized = true
        }

        await store.finish()
        let recorded = await recorder.commands
        // Entitlement gating reads the @Shared slice directly, so the viewed
        // event reflects premium immediately — no resolve round-trip.
        #expect(recorded == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(true)]
            )),
        ])
    }

    /// Steps are the only thing Pixfin asks Health for, so readable steps are the whole
    /// "Connected" answer - there is no second Health permission left to hold the row back.
    /// The notifications row resolves on its own and stays off.
    @Test("onLoad → steps readable, notifications off: the Health row connects on steps alone")
    func onLoadStepsReadableNotificationsOff() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            // Steps readable (granted + has data), notifications denied.
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.statusResolved) {
            $0.stepsAccessible = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    /// The rows send the user out of the app - Health for the Steps toggle, iOS Settings
    /// for notifications - and `.onLoad` fired long before that trip, so without this they
    /// come back to the pre-trip answer.
    @Test("refreshStatus re-reads both permission rows on return; tracks nothing")
    func refreshStatusReReadsBothRows() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            // Both granted during the trip; the rows start unknown and off.
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStatus)
        await store.receive(\.statusResolved) {
            $0.stepsAccessible = true
            $0.notificationsAuthorized = true
        }

        await store.finish()
        // No screen and no `settings_viewed`: nothing new is on screen, the rows just
        // caught up - unlike `.onLoad`, which this otherwise mirrors.
        #expect(await recorder.commands == [])
    }

    // MARK: - Locked device

    /// A read that could not open Health's store says nothing about the permission, so the
    /// Health row keeps the answer it already had - here, the one HealthSync pushed in -
    /// rather than turning a locked device into "Not connected". The notifications row is a
    /// status read, so it still updates.
    @Test("refreshStatus on a locked device keeps the Health answer it had and updates the notifications row")
    func refreshStatusWithHealthLockedKeepsStepsAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State(weatherEnabled: Shared(value: false))
        initial.reduce(stepsAccessible: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000, healthLocked: true)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStatus)
        await store.receive(\.statusResolved) {
            // No `stepsAccessible` change: the exhaustive store fails if it moved.
            $0.notificationsAuthorized = true
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A row that has never had an answer stays without one, which the view draws as
    /// "Checking…" - not the "Not connected" a `false` would draw.
    @Test("onLoad on a locked device with no known answer leaves the Health row unknown")
    func onLoadWithHealthLockedLeavesStepsUnknown() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000, healthLocked: true)
            $0.notificationsService = StubNotificationsService(authorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        // No state change at all: notifications were already off, and the steps answer stays
        // unknown. The exhaustive store fails if either moved.
        await store.receive(\.statusResolved)

        await store.finish()
        #expect(store.state.stepsAccessible == nil)
        #expect(await recorder.commands == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    // MARK: - Health row states

    /// The Apple Health row has three states - Connected, Not connected and Checking… - and
    /// they are `stepsAccessible` true, false and nil, with the guidance footnote only under
    /// false. Every answer from every prior state: a real answer replaces whatever the row
    /// showed, while a locked store's `.unknown` leaves it exactly as it was, so "Checking…"
    /// lasts only until something actually answers and never overwrites a real answer.
    @Test(
        "statusResolved sets the Health row from the steps answer alone; a locked store leaves it as it was",
        arguments: [nil, true, false] as [Bool?], [StepsReadAccess.readable, .notReadable, .unknown]
    )
    func statusResolvedDrivesTheHealthRow(prior: Bool?, answer: StepsReadAccess) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State(weatherEnabled: Shared(value: false))
        initial.stepsAccessible = prior
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expected: Bool?
        switch answer {
        case .readable:    expected = true
        case .notReadable: expected = false
        case .unknown:     expected = prior
        }

        // A trailing closure only where state changes: TestStore fails a closure that changes
        // nothing. Notifications arrive as the off they already were, so only the Health row
        // can move.
        if expected == prior {
            await store.send(.statusResolved(stepsAccess: answer, notifications: false))
        } else {
            await store.send(.statusResolved(stepsAccess: answer, notifications: false)) {
                $0.stepsAccessible = expected
            }
        }

        await store.finish()
        // A status read is not a screen: nothing is tracked.
        #expect(await recorder.commands == [])
    }

    /// `granted` is the funnel's denominator split, and a tap made while the row read
    /// "Checking…" was made over an open question - so it carries no answer at all rather than
    /// the `false` it would once have defaulted to.
    @Test("healthKitRowTapped while steps access is unknown reports no granted property")
    func healthKitRowTappedWhileUnknownOmitsGranted() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { _ in true }
        }

        await store.send(.healthKitRowTapped) { $0.isCheckingHealthAuthorization = true }
        await store.receive(\.healthKitRowRequestStatusResolved) { $0.isCheckingHealthAuthorization = false }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped)),
        ])
    }

    /// `AnalyticsReducer` runs its map before its base, so a parent announcing directly on a
    /// child's delegate emits *ahead* of the child's own event for that same delegate. The
    /// replay tour is the one place that bites: `OnboardingFeature` tracks
    /// `onboarding_completed` on `.delegate(.completed)` (deliberately - it is the single
    /// point both the grant and skip paths funnel through), so Settings announcing there put
    /// `screen(settings)` first and PostHog stamped the completion with `settings` instead of
    /// `onboarding`. Seen in a DEBUG trace exactly that way round.
    ///
    /// Every other child tracks on its own actions rather than on a delegate, so this is the
    /// only pairing that can currently produce it, which is why it needs a test rather than a
    /// comment. Deferring the announcement to `screenReappeared` is the fix.
    ///
    /// This asserts across two ACTIONS, which is only meaningful because the pipeline
    /// guarantees it: `AnalyticsReducer` records commands synchronously from the reducer body,
    /// so the queue's order is the action order. It could not be asserted while the whole send
    /// was dispatched into a detached effect - a version of this test that tried was reporting
    /// which of two racing tasks the executor happened to run first, and failed.
    @Test("completing the replay tour tracks the completion before announcing Settings again")
    func onboardingCompletionIsTrackedBeforeSettingsReappears() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.onboarding = OnboardingFeature.State(showsCloseButton: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onboarding(.presented(.delegate(.completed(
            OnboardingFeature.OnboardingResult(healthKitGranted: false)
        ))))) {
            $0.onboarding = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // Exact list, not `contains`: the ordering is the contract. Reversed, the completion
        // is attributed to the screen the user landed on rather than the one they finished.
        #expect(recorded == [
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .isReplay: .bool(true),
                    .healthKitGranted: .bool(false),
                ]
            )),
            .screen(.settings),
            .track(.init(id: .settingsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }


    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// every event that follows. Settings once emitted `.screen(.settings)` from `.onLoad`
    /// only, so after a presented sheet announced itself nothing re-announced Settings when
    /// that sheet closed, and every later Settings tap was attributed to the sheet.
    ///
    /// The view event is asserted alongside the screen because the two have to stay a pair:
    /// `settings_viewed` is only comparable against `$screen: settings` if it fires wherever
    /// the screen does. It did not until this shipped, and a single session that closed the
    /// replay tour and the paywall logged four screens against two view events.
    ///
    /// This is not hypothetical. In the App Review session on 2026-08-30,
    /// `settings_restore_tapped`, `settings_appearance_changed` and `settings_language_tapped`
    /// all arrived carrying `screen: paywall`, recorded after the paywall had been dismissed.
    /// Any funnel that groups or filters on screen misattributes them.
    ///
    /// Both sheets Settings presents are covered, and every route each one closes by:
    /// they arrive as different actions, and a fix that handles only some of them leaves the
    /// bug in place. A close button reaches the parent as a child delegate, an interactive
    /// swipe-down nils the presentation without the child emitting anything at all, and the
    /// replay tour can also close by completing. (The paywall was a third until the hard
    /// gate made onboarding its only entry.)
    @Test("dismissing any sheet re-announces the Settings screen, so later events stop reading the sheet's",
          arguments: SettingsSheetDismissal.allCases)
    func sheetDismissalRestoresScreenAttribution(dismissal: SettingsSheetDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        dismissal.present(on: &initial)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            dismissal.clear(on: &$0)
        }

        await store.finish()
        let recorded = await recorder.commands
        // `contains` rather than an exact list: the point is that Settings announces itself
        // again, not that nothing else may be recorded alongside it. The completion route
        // records the tour's own event first, and asserting a whole list here would make
        // this suite a second copy of the ordering test above.
        #expect(
            recorded.contains(.screen(.settings)),
            "Settings must re-announce its screen when the sheet closes (\(dismissal)); without it every later Settings event is stamped with the sheet's screen"
        )
        #expect(
            recorded.contains(.track(.init(id: .settingsViewed, properties: [.isPremium: .bool(false)]))),
            "the view event must travel with the screen (\(dismissal)); without it `settings_viewed` counts fewer appearances than `$screen: settings` reports"
        )

        // The gesture half for the feedback sheet. Its
        // ✕ reaches `FeedbackFeature.closeTapped` and is covered in `FeedbackFeatureTests`;
        // a swipe-down never reaches that reducer, so this is the only place it can be
        // counted. The onboarding replay is absent from this pair on purpose: it has no
        // dismissal event of its own, so none of its three routes may record one.
        let recordedFeedbackDismissal = recorded.contains(.track(.init(id: .feedbackDismissed)))
        #expect(
            recordedFeedbackDismissal == (dismissal == .feedbackSwipeDown),
            "only the feedback swipe owes a dismissal event from here (\(dismissal)): the ✕ is reported by the feedback sheet itself"
        )
    }

    /// The hard gate shutting while Settings is on screen. The app root brings the Tank tab
    /// forward, since the paywall's cover goes up only over that tab, and Settings closes the
    /// sheet it has up - announcing nothing, unlike every other close above, because the cover
    /// is what comes up. A replay closed this way still tells the parent, which re-reads
    /// permission state for every close of it.
    @Test("the hard gate shutting closes the sheet that is up and announces nothing",
          arguments: SettingsSheet.allCases)
    func hardGateShutClosesTheSheetQuietly(sheet: SettingsSheet) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        sheet.present(on: &initial)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.hardGateShut) {
            sheet.clear(on: &$0)
        }
        if sheet == .onboardingReplay {
            await store.receive(\.delegate.onboardingReplayClosed)
        }

        await store.finish()
        #expect(await recorder.commands == [], "nothing is revealed behind the sheet, so nothing is announced (\(sheet))")
    }

    // MARK: - Permission row deep-links

    /// Steps known to be unreadable: the switch is six taps into iOS Settings, so the row puts
    /// up the guide to them rather than opening the Health app.
    @Test("healthKitRowTapped with steps not readable puts up the Health access guide, opens nothing yet; tracks with granted=false")
    func healthKitRowTappedWhileDeniedPutsUpTheGuide() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        // A resolved denial, which is what `granted: false` has to mean.
        initial.stepsAccessible = false
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthKitRowTapped) { $0.isCheckingHealthAuthorization = true }
        await store.receive(\.healthKitRowRequestStatusResolved) {
            $0.isCheckingHealthAuthorization = false
            $0.healthAccessGuidePresented = true
        }

        await store.finish()
        #expect(captured.value == [])
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped, properties: [.granted: .bool(false)])),
        ])
    }

    @Test("healthKitRowTapped with steps readable opens the Health app; tracks with granted=true")
    func healthKitRowTappedWhileConnectedOpensHealthApp() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        initial.stepsAccessible = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthKitRowTapped) { $0.isCheckingHealthAuthorization = true }
        await store.receive(\.healthKitRowRequestStatusResolved) { $0.isCheckingHealthAuthorization = false }

        await store.finish()
        #expect(captured.value == [URL(string: "x-apple-health://")!])
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped, properties: [.granted: .bool(true)])),
        ])
    }

    /// Never asked: Health lists no Pixfin entry and Settings has no switch, so the row puts up
    /// Apple's sheet, as the Notifications and Location rows put up theirs. The answer is read
    /// back from steps, and the parent is told so the observer arms without a return from the
    /// background.
    @Test("healthKitRowTapped when Health was never asked puts up Apple's sheet and reads steps after it",
          arguments: [true, false])
    func healthKitRowPromptsWhenNeverAsked(readable: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        initial.stepsAccessible = false
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: readable ? 5_000 : 0,
                requestStatus: .shouldRequest,
                request: .success(true)
            )
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthKitRowTapped) { $0.isCheckingHealthAuthorization = true }
        await store.receive(\.healthKitRowRequestStatusResolved)
        await store.receive(\.healthKitPromptAnswered) {
            $0.isCheckingHealthAuthorization = false
            $0.stepsAccessible = readable
        }
        await store.receive(\.delegate.healthAccessRequested)

        await store.finish()
        // No guide and no trip out of the app: Apple's sheet was the way in.
        #expect(captured.value == [])
        #expect(store.state.healthAccessGuidePresented == false)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsHealthKitResolved, properties: [.granted: .bool(readable)])),
        ])
    }

    @Test("healthKitRowTapped when Apple's sheet cannot be shown leaves the row as it was and tells nobody")
    func healthKitRowPromptUnavailableChangesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.stepsAccessible = false
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(requestStatus: .shouldRequest, request: .failure(.boom))
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { _ in
                Issue.record("nothing opens when the sheet could not be shown")
                return true
            }
        }

        await store.send(.healthKitRowTapped) { $0.isCheckingHealthAuthorization = true }
        await store.receive(\.healthKitRowRequestStatusResolved)
        await store.receive(\.healthKitPromptAnswered) { $0.isCheckingHealthAuthorization = false }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped, properties: [.granted: .bool(false)])),
        ])
    }

    @Test("a second tap on the Apple Health row while HealthKit is answering does nothing and tracks nothing")
    func healthKitRowIgnoresATapWhileChecking() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.isCheckingHealthAuthorization = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.healthKitRowTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("the Health access guide's Go to Settings takes it down, opens Pixfin's page in Settings and tracks the tap")
    func healthAccessGuideGoToSettingsOpensSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        initial.stepsAccessible = false
        initial.healthAccessGuidePresented = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthAccessGuideGoToSettingsTapped) {
            $0.healthAccessGuidePresented = false
        }

        await store.finish()
        #expect(captured.value == [HealthAccessGuideSheet.settingsURL].compactMap { $0 })
        #expect(!captured.value.isEmpty)
        #expect(await recorder.commands == [.track(.init(id: .settingsHealthGuideSettingsTapped))])
    }

    @Test(arguments: [NotificationAuthorization.authorized, .denied])
    func notificationsRowOpensSystemSettingsOnceAsked(authorization: NotificationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let notifications = SettingsNotificationsStub()
        notifications.status.setValue(authorization)
        var initial = SettingsFeature.State()
        initial.notificationsAuthorized = authorization == .authorized
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.notificationsRowTapped) { $0.isCheckingNotificationAuthorization = true }
        await store.receive(\.notificationsRowAuthorizationResolved) {
            $0.isCheckingNotificationAuthorization = false
        }

        await store.finish()
        #expect(captured.value == [URL(string: SettingsFeature.systemSettingsURLString)!])
        #expect(notifications.promptCount.value == 0)
        #expect(await recorder.commands == [
            .track(.init(
                id: .settingsNotificationsTapped,
                properties: [.granted: .bool(authorization == .authorized)]
            )),
        ])
    }

    /// iOS Settings has no Notifications row for an app that has never asked, so sending
    /// somebody there would leave them nothing to turn on.
    @Test(arguments: [true, false])
    func notificationsRowPromptsWhenNeverAsked(granted: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let notifications = SettingsNotificationsStub()
        notifications.promptAnswer.setValue(granted)
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.notificationsRowTapped) { $0.isCheckingNotificationAuthorization = true }
        await store.receive(\.notificationsRowAuthorizationResolved)
        await store.receive(\.notificationsPromptAnswered) {
            $0.isCheckingNotificationAuthorization = false
            $0.notificationsAuthorized = granted
        }

        await store.finish()
        #expect(notifications.promptCount.value == 1)
        #expect(captured.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsNotificationsTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsNotificationsResolved, properties: [.granted: .bool(granted)])),
        ])
    }

    @Test("Notifications row, never asked: a prompt that cannot be shown still opens iOS Settings")
    func notificationsRowPromptUnavailableOpensSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.notificationsService = SettingsNotificationsStub()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.notificationsRowTapped) { $0.isCheckingNotificationAuthorization = true }
        await store.receive(\.notificationsRowAuthorizationResolved)
        await store.receive(\.notificationsPromptAnswered) {
            $0.isCheckingNotificationAuthorization = false
        }

        await store.finish()
        #expect(captured.value == [URL(string: SettingsFeature.systemSettingsURLString)!])
        #expect(await recorder.commands == [
            .track(.init(id: .settingsNotificationsTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsNotificationsResolved, properties: [.granted: .bool(false)])),
        ])
    }

    // MARK: - Language

    @Test("languageRowTapped opens system Settings URL; tracks tap")
    func languageRowTappedOpensSystemSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.languageRowTapped)

        await store.finish()
        // The per-app pane is the only place iOS exposes Preferred Language;
        // there is no deep link to the language sub-screen itself.
        #expect(captured.value == [URL(string: SettingsFeature.systemSettingsURLString)!])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsLanguageTapped))])
    }

    // MARK: - Widget guide

    /// "How to add" beside the Widgets header opens the widget how-to, which no Help row opens
    /// any more.
    @Test("widgetsHowToAddTapped opens the widget how-to; tracks the tap")
    func widgetsHowToAddOpensTheGuide() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.widgetsHowToAddTapped) {
            $0.widgetGuidePresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWidgetsHowToAddTapped))])
    }

    /// A widget at the top of the screen opens the how-to as well - nothing inside an app can
    /// put one on the Home Screen - and says which size the reader reached for.
    @Test(
        "widgetPreviewTapped opens the widget how-to; tracks the size that was tapped",
        arguments: [WidgetFamilyKind.systemSmall, .systemMedium]
    )
    func widgetPreviewTappedOpensTheGuide(family: WidgetFamilyKind) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.widgetPreviewTapped(family)) {
            $0.widgetGuidePresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .settingsWidgetPreviewTapped,
            properties: [.family: .string(family.rawValue)]
        ))])
    }

    // MARK: - Replay onboarding

    @Test("replayOnboardingRowTapped presents the Onboarding sheet with a close button; tracks tap")
    func replayOnboardingRowTappedPresentsOnboarding() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.replayOnboardingRowTapped) {
            // Replayed from Settings → carries a close button (first-launch onboarding has none).
            $0.onboarding = OnboardingFeature.State(showsCloseButton: true)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsReplayOnboardingTapped))])
    }

    @Test("onboarding delegate(.completed) dismisses the sheet (does not flip hasSeenOnboarding)")
    func onboardingCompletedDismissesSheet() async {
        var initial = SettingsFeature.State()
        initial.onboarding = OnboardingFeature.State(showsCloseButton: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let result = OnboardingFeature.OnboardingResult(
            healthKitGranted: true
        )
        await store.send(.onboarding(.presented(.delegate(.completed(result))))) {
            $0.onboarding = nil
        }
    }

    @Test("onboarding delegate(.dismissed) dismisses the replay sheet")
    func onboardingDismissedDismissesSheet() async {
        var initial = SettingsFeature.State()
        initial.onboarding = OnboardingFeature.State(showsCloseButton: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onboarding(.presented(.delegate(.dismissed)))) {
            $0.onboarding = nil
        }
    }

    /// The replay is the one place after launch where Apple's own permission sheets can
    /// appear, and they are presented over the app, so a grant made in one never takes the
    /// scene to the background - the only other moment anything re-reads permission state.
    /// Before this, someone who swiped past the Health page on their first run and connected
    /// it through the replay came back to a tank still asking them to connect Health.
    ///
    /// Every route counts, the swipe included, since it never reaches the tour's own reducer.
    /// And the order is asserted, not just the presence: the screen goes first so an answer
    /// the parent's re-probe turns up is stamped with the screen that is actually showing.
    @Test(
        "closing the onboarding replay tells the parent, after Settings has announced itself",
        arguments: SettingsSheetDismissal.allCases.filter(\.closesReplay)
    )
    func onboardingReplayCloseNotifiesParent(dismissal: SettingsSheetDismissal) async {
        var initial = SettingsFeature.State()
        dismissal.present(on: &initial)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            dismissal.clear(on: &$0)
        }
        // In order: a non-exhaustive `receive` discards whatever it skips, so a delegate that
        // arrived first would be dropped here and fail the second receive.
        await store.receive(\.screenReappeared)
        await store.receive(\.delegate.onboardingReplayClosed)
        await store.finish()
    }

    /// The feedback sheet closes without touching a permission, so it owes the screen and
    /// nothing more. Exhaustive, which is what makes the absence of a delegate an assertion.
    @Test(
        "closing the feedback sheet announces Settings and reports no replay close",
        arguments: SettingsSheetDismissal.allCases.filter { !$0.closesReplay }
    )
    func otherSheetClosesDoNotReportReplayClose(dismissal: SettingsSheetDismissal) async {
        var initial = SettingsFeature.State()
        dismissal.present(on: &initial)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        }

        await store.send(dismissal.action) {
            dismissal.clear(on: &$0)
        }
        await store.receive(\.screenReappeared)
        await store.finish()
    }

    // MARK: - Feedback

    @Test("feedbackRowTapped presents the Feedback sheet; tracks tap")
    func feedbackRowTappedPresentsFeedback() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.feedbackRowTapped) {
            $0.feedback = FeedbackFeature.State()
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsFeedbackTapped))])
    }

    @Test("feedback delegate(.dismissed) clears the sheet")
    func feedbackDismissedClearsSheet() async {
        var initial = SettingsFeature.State()
        initial.feedback = FeedbackFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.feedback(.presented(.delegate(.dismissed)))) {
            $0.feedback = nil
        }
    }

    // MARK: - Walk reminders

    private static let reminderNow = Date(timeIntervalSince1970: 1_800_000_000)

    private static var goldfishTank: Tank {
        Tank(
            startedAt: reminderNow.addingTimeInterval(-3 * 86_400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
            journeyID: "",
            companionName: "Goldie"
        )
    }

    private static func remindersStore(
        _ state: SettingsFeature.State,
        recorder: RecordingAnalyticsProvider = RecordingAnalyticsProvider()
    ) -> TestStoreOf<SettingsFeature> {
        TestStore(initialState: state) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.date.now = reminderNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    /// The row is the schedule's only door, so it opens the sheet seated with what the tank
    /// would have given it - today's walk and the running tank's creature - and counts the
    /// tap with the reminders switched on.
    @Test("walkRemindersRowTapped presents the reminders sheet with today's walk and the companion; tracks enabled_count")
    func walkRemindersRowPresentsTheSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.goldfishTank
        let walk = DailyWalk(day: DayKey(Self.reminderNow), steps: 2_000, goal: 4_800)
        let state = SettingsFeature.State(reminderSchedule: SharedReader(value: [
            WalkReminder(hour: 8, minute: 0, isEnabled: true),
            WalkReminder(hour: 12, minute: 30, isEnabled: true),
            WalkReminder(hour: 18, minute: 0, isEnabled: false),
        ]))
        state.$currentTank = SharedReader(value: tank)
        state.$currentLifetimeSteps = SharedReader(value: 9_000)
        state.$dailyWalk = SharedReader(value: walk)
        let store = Self.remindersStore(state, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.walkRemindersRowTapped)
        #expect(store.state.walkReminders == WalkRemindersFeature.State(
            dailyWalk: walk,
            companion: WalkReminderCompanion(tank: tank, lifetimeSteps: 9_000)
        ))

        await store.finish()
        #expect(await recorder.commands == [.track(.init(
            id: .settingsWalkRemindersTapped,
            properties: [.enabledCount: .int(2)]
        ))])
    }

    /// A walk read on an earlier day is not today's, and a finished tank has no creature for a
    /// reminder to speak for.
    @Test("walkRemindersRowTapped leaves out yesterday's walk and a finished tank's creature")
    func walkRemindersRowDropsStaleWalkAndFinishedTank() async {
        var tank = Self.goldfishTank
        tank.completedAt = Self.reminderNow
        let state = SettingsFeature.State(reminderSchedule: SharedReader(value: []))
        state.$currentTank = SharedReader(value: tank)
        state.$dailyWalk = SharedReader(value: DailyWalk(
            day: DayKey(Self.reminderNow.addingTimeInterval(-86_400)), steps: 6_000, goal: 4_800
        ))
        let store = Self.remindersStore(state)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.walkRemindersRowTapped)
        #expect(store.state.walkReminders == WalkRemindersFeature.State())
        await store.finish()
    }

    @Test("the reminders row counts enabled reminders, not the whole schedule")
    func walkRemindersRowCountsOnlyEnabled() {
        func count(_ schedule: [WalkReminder]) -> Int {
            SettingsFeature.State(reminderSchedule: SharedReader(value: schedule)).enabledReminderCount
        }
        let three = [
            WalkReminder(hour: 8, minute: 0, isEnabled: true),
            WalkReminder(hour: 12, minute: 30, isEnabled: true),
            WalkReminder(hour: 18, minute: 0, isEnabled: false),
        ]
        #expect(count(three) == 2)
        #expect(count(three.map { var r = $0; r.isEnabled = false; return r }) == 0)
        #expect(count([]) == 0)
    }

    /// The close button reaches Settings as the sheet's delegate, and the sheet reports its own
    /// dismissal; Settings clears it and announces itself again.
    @Test("the reminders sheet's close clears it and re-announces Settings")
    func walkRemindersCloseClearsAndReannounces() async {
        let recorder = RecordingAnalyticsProvider()
        var state = SettingsFeature.State(reminderSchedule: SharedReader(value: []))
        state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
        let store = Self.remindersStore(state, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.walkReminders(.presented(.delegate(.dismissed)))) {
            $0.walkReminders = nil
        }
        await store.receive(\.screenReappeared)
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.settings)))
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .walkRemindersDismissed }
            return false
        }, "a close button is reported by the sheet itself")
    }

    /// A swipe-down is absorbed by the `ifLet` and never reaches the sheet's reducer, so Settings
    /// reports the dismissal with the sheet's payload, then announces itself again.
    @Test("a swipe down on the reminders sheet reports its dismissal and re-announces Settings")
    func walkRemindersSwipeReportsDismissal() async {
        let recorder = RecordingAnalyticsProvider()
        var state = SettingsFeature.State(reminderSchedule: SharedReader(value: []))
        state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
        let store = Self.remindersStore(state, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.walkReminders(.dismiss)) {
            $0.walkReminders = nil
        }
        await store.receive(\.screenReappeared)
        await store.finish()

        let recorded = await recorder.commands
        #expect(recorded.first == .track(.init(
            id: .walkRemindersDismissed,
            properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
        )))
        #expect(recorded.contains(.screen(.settings)))
    }

    /// The sheet's denied card sends the user to iOS Settings and back to a sheet that loaded
    /// once, so the return re-reads its permission as well as the rows'.
    @Test("returning to the foreground with the reminders sheet up asks it to re-read notification permission")
    func refreshStatusRefreshesPresentedReminders() async {
        var state = SettingsFeature.State(reminderSchedule: SharedReader(value: []))
        state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
        let store = TestStore(initialState: state) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            // The reminders sheet's re-read reschedules from today.
            $0.date = .constant(Date(timeIntervalSince1970: 1_790_000_000))
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshStatus)
        await store.receive(\.walkReminders.presented.refreshAuthStatus)
        await store.skipReceivedActions()
        await store.finish()
    }

    // MARK: - Legal screens

    @Test("privacyTapped pushes the in-app Privacy Policy web view (no external URL opened); tracks tap")
    func privacyTappedPushesPrivacyDocument() async {
        let recorder = RecordingAnalyticsProvider()
        // The tap pushes an in-app WebView screen — it must NOT punt to an
        // external browser. A recording openURL asserted empty locks in that
        // the legal page stays inside the app.
        let opened = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.privacyTapped) {
            $0.legalDocument = .privacy
        }

        await store.finish()
        #expect(opened.value == [])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsPrivacyTapped))])
    }

    @Test("termsTapped pushes the in-app Terms of Service web view (no external URL opened); tracks tap")
    func termsTappedPushesTermsDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.termsTapped) {
            $0.legalDocument = .terms
        }

        await store.finish()
        #expect(opened.value == [])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsTermsTapped))])
    }

    @Test("system back from a legal screen clears legalDocument via binding; does not track")
    func legalDocumentBindingClears() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.legalDocument = .privacy
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // navigationDestination(item:) nils the binding when the user pops via
        // the system back chevron — no dedicated action, no analytics.
        await store.send(.binding(.set(\.legalDocument, nil))) {
            $0.legalDocument = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - What's New

    /// `lastSeenChangelogVersion` is `@Shared(.appStorage)`, so every test that
    /// touches it gets its own `UserDefaults` suite. Without that the assertions
    /// below would read whatever a previous run - or the dev's own app - left in
    /// the real defaults, and the write would be a no-op on a machine that had
    /// already recorded the current version.
    private func isolatedDefaults() -> UserDefaults {
        UserDefaults(suiteName: "SettingsFeatureTests.\(UUID().uuidString)")!
    }

    @Test("whatsNewRowTapped snapshots what was seen, records the newest, and pushes; tracks the tap")
    func whatsNewRowTappedSnapshotsThenRecords() async {
        let recorder = RecordingAnalyticsProvider()
        let defaults = isolatedDefaults()
        defaults.set("2.0.0", forKey: "lastSeenChangelogVersion")

        let store = withDependencies {
            $0.defaultAppStorage = defaults
        } operation: {
            TestStore(initialState: SettingsFeature.State()) {
                SettingsFeature()
            } withDependencies: {
                $0.defaultAppStorage = defaults
                $0.subscriptionService = UnimplementedSubscriptionService()
                $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
                $0.notificationsService = UnimplementedNotificationsService()
                $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            }
        }

        await store.send(.whatsNewRowTapped) {
            // The order is the whole point: the screen is handed the *old*
            // boundary so it can mark the releases above it, while the badge
            // behind the reader clears.
            $0.whatsNewSeenUpTo = "2.0.0"
            $0.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
            $0.whatsNewPresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWhatsNewTapped))])
    }

    /// Opening the screen a second time must mark nothing: the first visit
    /// recorded the newest version, so there is no longer anything above it.
    @Test("a second visit snapshots the newest version, so nothing is marked")
    func whatsNewSecondVisitMarksNothing() async {
        let defaults = isolatedDefaults()
        defaults.set(Changelog.latestVersion, forKey: "lastSeenChangelogVersion")

        let store = withDependencies {
            $0.defaultAppStorage = defaults
        } operation: {
            TestStore(initialState: SettingsFeature.State()) {
                SettingsFeature()
            } withDependencies: {
                $0.defaultAppStorage = defaults
                $0.subscriptionService = UnimplementedSubscriptionService()
                $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
                $0.notificationsService = UnimplementedNotificationsService()
                $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
            }
        }

        await store.send(.whatsNewRowTapped) {
            $0.whatsNewSeenUpTo = Changelog.latestVersion
            $0.whatsNewPresented = true
        }
        #expect(!Changelog.hasUnseen(since: store.state.whatsNewSeenUpTo))

        await store.finish()
    }

    /// The badge is what makes the row worth looking at, so the rule behind it
    /// is asserted directly rather than left to the view.
    @Test("the row badges only when a release sits above the recorded version")
    func rowBadgesOnlyWhenSomethingIsUnseen() {
        // A fresh suite per probe: `@Shared(.appStorage)` reads its value when
        // the State is constructed, so writing into a suite already bound to a
        // live Shared would be racing KVO inside a synchronous body.
        func hasBadge(lastSeen: String) -> Bool {
            let defaults = isolatedDefaults()
            defaults.set(lastSeen, forKey: "lastSeenChangelogVersion")
            return withDependencies {
                $0.defaultAppStorage = defaults
            } operation: {
                SettingsFeature.State().hasUnseenChangelog
            }
        }

        #expect(!hasBadge(lastSeen: ""), "An unrecorded reader has missed nothing")
        #expect(!hasBadge(lastSeen: Changelog.latestVersion), "Everything read")
        #expect(hasBadge(lastSeen: "0.0.1"), "Every release above a stale record")
    }

    @Test("the system back chevron pops the changelog screen; does not track")
    func whatsNewBackClearsPresentation() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.whatsNewPresented = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // A pushed read-only leaf: the chevron clears the binding directly, so
        // there is no dedicated action and nothing to record.
        await store.send(.binding(.set(\.whatsNewPresented, false))) {
            $0.whatsNewPresented = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Website

    @Test("websiteRowTapped pushes the in-app web screen; tracks the tap")
    func websiteRowTappedPushesWebScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            // `openURL` is deliberately left unoverridden: its `testValue`
            // reports an issue when called, so this test fails outright if the
            // row ever goes back to punting the page out to Safari.
        }

        await store.send(.websiteRowTapped) {
            $0.websitePresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWebsiteTapped))])
    }

    @Test("the system back chevron pops the website screen; does not track")
    func websiteBackClearsPresentation() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.websitePresented = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // `navigationDestination(isPresented:)` flips the binding on the back
        // chevron - no dedicated action, no analytics, mirroring the legal rows.
        await store.send(.binding(.set(\.websitePresented, false))) {
            $0.websitePresented = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("websiteShareTapped shares the page's link, in the language it is showing")
    func websiteShareTappedSharesTheLink() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        var initial = SettingsFeature.State()
        initial.websitePresented = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.sharingService = sharer
        }

        await store.send(.websiteShareTapped)

        await store.finish()
        // A link, never a card: the page carries its own Open Graph metadata, so
        // the receiver unfurls the pitch without one.
        #expect(await sharer.sharedURLs == [SettingsFeature.websiteURL])
        #expect(await sharer.shared.isEmpty)
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWebsiteShareTapped))])
    }

    @Test(
        "each shipped localization maps to the site's own page for it",
        arguments: [
            ("de", "https://rjlabs.app/apps/pixfin/de/"),
            ("es", "https://rjlabs.app/apps/pixfin/es/"),
            ("fr", "https://rjlabs.app/apps/pixfin/fr/"),
            ("it", "https://rjlabs.app/apps/pixfin/it/"),
            ("ja", "https://rjlabs.app/apps/pixfin/ja/"),
            ("pt", "https://rjlabs.app/apps/pixfin/pt-br/"),
            ("zh-Hans", "https://rjlabs.app/apps/pixfin/zh-hans/"),
            ("zh-Hant", "https://rjlabs.app/apps/pixfin/zh-hant/"),
        ]
    )
    func websiteURLPerLocalization(localization: String, expected: String) {
        // Locks the two shapes the site actually uses and the app's codes don't:
        // the store's `pt-BR` is the app's `pt` and the site's `pt-br`, and both
        // Chinese scripts lowercase. Trailing slash included - it is the site's
        // canonical form, and without it the fetch costs a redirect. A wrong
        // segment here is a 404 the app itself cannot detect.
        #expect(SettingsFeature.websiteURL(forLocalization: localization).absoluteString == expected)
    }

    @Test("English and any unshipped localization both fall back to the base landing page")
    func websiteURLFallsBackToEnglish() {
        // The site does no server-side language negotiation, so the bare URL is
        // the English page: the right answer for `en`, and the right *failure*
        // for a localization the site hasn't published yet, since it lands on an
        // English page rather than a 404.
        let base = "https://rjlabs.app/apps/pixfin/"
        #expect(SettingsFeature.websiteURL(forLocalization: "en").absoluteString == base)
        #expect(SettingsFeature.websiteURL(forLocalization: "ko").absoluteString == base)
        #expect(SettingsFeature.websiteURL(forLocalization: nil).absoluteString == base)
    }

    // MARK: - Write a Review

    @Test("writeReviewRowTapped opens the App Store write-review deep link; tracks tap")
    func writeReviewRowTappedOpensAppStore() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.locationService = DeniedLocationService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        // A deliberate tap goes to the App Store review composer
        // (`?action=write-review`), NOT the rate-limited in-app prompt.
        await store.send(.writeReviewRowTapped)

        await store.finish()
        #expect(captured.value == [URL(string: SettingsFeature.writeReviewURLString)!])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWriteReviewTapped))])
    }

    @Test("the write-review deep link targets the App Store review composer for Pixfin's app id")
    func writeReviewURLIsAppStoreReviewComposer() {
        // Lock the contract the live `openURL` relies on: the production App
        // Store id plus Apple's `action=write-review` query (jumps straight to
        // the star/Title/Review sheet rather than the listing's top).
        #expect(
            SettingsFeature.writeReviewURLString
                == "https://apps.apple.com/app/id6778206531?action=write-review"
        )
    }

    @Test("soundToggled flips the shared soundEnabled flag both directions and tracks the state each tap lands on")
    func soundToggleFlips() async {
        let recorder = RecordingAnalyticsProvider()
        let sound = Shared(value: false)
        let store = TestStore(initialState: SettingsFeature.State(soundEnabled: sound)) {
            SettingsFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off

        await store.send(.soundToggled)
        #expect(sound.wrappedValue == true)

        await store.send(.soundToggled)
        #expect(sound.wrappedValue == false)

        await store.finish()
        // `enabled` reports the state each tap RESULTS in — true then false —
        // not the pre-tap state the analytics closure actually reads.
        #expect(await recorder.commands == [
            .track(.init(id: .settingsSoundToggled, properties: [.enabled: .bool(true)])),
            .track(.init(id: .settingsSoundToggled, properties: [.enabled: .bool(false)])),
        ])
    }

    @Test("voiceToggled flips the shared diverVoiceEnabled flag both directions and tracks the state each tap lands on")
    func voiceToggleFlips() async {
        let recorder = RecordingAnalyticsProvider()
        let voice = Shared(value: false)
        let store = TestStore(initialState: SettingsFeature.State(diverVoiceEnabled: voice)) {
            SettingsFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off

        await store.send(.voiceToggled)
        #expect(voice.wrappedValue == true)

        await store.send(.voiceToggled)
        #expect(voice.wrappedValue == false)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsVoiceToggled, properties: [.enabled: .bool(true)])),
            .track(.init(id: .settingsVoiceToggled, properties: [.enabled: .bool(false)])),
        ])
    }

    @Test("weatherToggled flips the shared weatherEnabled flag both directions and tracks the state each tap lands on")
    func weatherToggleFlips() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.allowed)
        let weather = Shared(value: true)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: weather)) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off

        await store.send(.weatherToggled)
        #expect(weather.wrappedValue == false)

        await store.send(.weatherToggled)
        await store.receive(\.weatherEnableAuthorizationResolved)
        #expect(weather.wrappedValue == true)
        await store.receive(\.delegate.weatherTurnedOn)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsWeatherToggled, properties: [.enabled: .bool(false)])),
            .track(.init(id: .settingsWeatherToggled, properties: [.enabled: .bool(true)])),
        ])
    }

    @Test("appearanceModeSelected writes the shared appearance mode and tracks each change")
    func appearanceModeSelectionPersistsAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let appearance = Shared(value: AppearanceMode.system)
        let store = TestStore(initialState: SettingsFeature.State(appearanceMode: appearance)) {
            SettingsFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off

        await store.send(.appearanceModeSelected(.dark))
        #expect(appearance.wrappedValue == .dark)

        await store.send(.appearanceModeSelected(.system))
        #expect(appearance.wrappedValue == .system)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsAppearanceChanged, properties: [.mode: .string("dark")])),
            .track(.init(id: .settingsAppearanceChanged, properties: [.mode: .string("system")])),
        ])
    }
}

// MARK: - Stubs

private struct StubHealthKitService: HealthKitService {

    /// What the steps probe reads: any steps prove access, none reads as no access.
    var lifetimeSteps: Int = 0
    /// Every steps read fails the way it does on a locked device, where Health's store can't
    /// be opened.
    var healthLocked = false
    /// Whether Apple's sheet would show. Already asked by default, the state of every reader
    /// who reached Health's page in the tour.
    var requestStatus: HealthAuthorizationRequestStatus = .unnecessary
    /// What putting up the sheet does: `nil` records an issue, since only the never-asked
    /// tests expect it; an error stands for a sheet that could not be shown.
    var request: Result<Bool, StubError>?

    func requestAuthorization() async throws -> Bool {
        guard let request else {
            Issue.record("HealthKitService.requestAuthorization should not be called in this test")
            return false
        }
        return try request.get()
    }
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus { requestStatus }
    // `stepsReadAccess()` (the protocol's default) reads this.
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        if healthLocked { throw HKError(.errorDatabaseInaccessible) }
        return lifetimeSteps
    }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

private struct StubNotificationsService: NotificationsService {

    var authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {}
    func cancelAllReminders() async {}
}

/// Each sheet Settings presents, for the case that closes whichever one is up. Internal for the
/// reason `SettingsSheetDismissal` gives.
enum SettingsSheet: CaseIterable, Sendable {
    case onboardingReplay
    case feedback
    case widgetGuide
    case healthAccessGuide

    func present(on state: inout SettingsFeature.State) {
        switch self {
        case .onboardingReplay:  state.onboarding = OnboardingFeature.State(showsCloseButton: true)
        case .feedback:          state.feedback = FeedbackFeature.State()
        case .widgetGuide:       state.widgetGuidePresented = true
        case .healthAccessGuide: state.healthAccessGuidePresented = true
        }
    }

    func clear(on state: inout SettingsFeature.State) {
        switch self {
        case .onboardingReplay:  state.onboarding = nil
        case .feedback:          state.feedback = nil
        case .widgetGuide:       state.widgetGuidePresented = false
        case .healthAccessGuide: state.healthAccessGuidePresented = false
        }
    }
}

/// Every way a sheet presented over Settings can close, as the actions they reach the parent
/// as. Settings presents three, and all three leave the same gap.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types. Marking the test
/// `fileprivate` instead would also satisfy the compiler, but a test that fails to register
/// is worse than a slightly wider helper: it would stop running silently, which is exactly
/// the failure mode a bug-catching test must not have. Scope is still just this test target.
enum SettingsSheetDismissal: CaseIterable, Sendable {
    // The three paywall routes are gone with Settings' paywall: the hard gate
    // made onboarding the only entry, so this screen no longer presents one.
    // The onboarding replay and the feedback sheet still do, and both leave the
    // same gap the paywall did.
    case onboardingCloseButton
    /// The replay tour run to the end. It closes the sheet exactly as the close button does,
    /// so it owes the same re-announcement.
    case onboardingCompleted
    case onboardingSwipeDown
    case feedbackCloseButton
    case feedbackSwipeDown

    var action: SettingsFeature.Action {
        switch self {
        case .onboardingCloseButton: return .onboarding(.presented(.delegate(.dismissed)))
        case .onboardingCompleted:
            return .onboarding(.presented(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true)
            ))))
        case .onboardingSwipeDown:   return .onboarding(.dismiss)
        case .feedbackCloseButton:   return .feedback(.presented(.delegate(.dismissed)))
        case .feedbackSwipeDown:     return .feedback(.dismiss)
        }
    }

    /// Seeds the sheet this case dismisses, so the store starts in the state the dismissal
    /// is meant to leave.
    func present(on state: inout SettingsFeature.State) {
        switch self {
        case .onboardingCloseButton, .onboardingCompleted, .onboardingSwipeDown:
            state.onboarding = OnboardingFeature.State(showsCloseButton: true)
        case .feedbackCloseButton, .feedbackSwipeDown:
            state.feedback = FeedbackFeature.State()
        }
    }

    func clear(on state: inout SettingsFeature.State) {
        switch self {
        case .onboardingCloseButton, .onboardingCompleted, .onboardingSwipeDown:
            state.onboarding = nil
        case .feedbackCloseButton, .feedbackSwipeDown:
            state.feedback = nil
        }
    }

    /// Whether this route closes the onboarding replay, and so owes the parent
    /// `Delegate.onboardingReplayClosed`. Spelled out case by case rather than defaulted, so a
    /// route added later has to decide.
    var closesReplay: Bool {
        switch self {
        case .onboardingCloseButton, .onboardingCompleted, .onboardingSwipeDown:
            return true
        case .feedbackCloseButton, .feedbackSwipeDown:
            return false
        }
    }
}

extension SettingsFeatureTests {
    @Test("the Location row reflects access and weather switches off without it",
          arguments: [LocationAuthorization.notDetermined, .denied, .restricted, .allowed])
    func locationRowFollowsAuthorization(authorization: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        var state = SettingsFeature.State(weatherEnabled: Shared(value: true))
        state.locationAllowed = authorization != .allowed
        let store = TestStore(initialState: state) { SettingsFeature() } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.statusResolved(stepsAccess: .unknown, notifications: false, location: authorization)) {
            $0.locationAllowed = authorization == .allowed
            $0.$weatherEnabled.withLock { $0 = authorization == .allowed }
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The tank fetches as soon as weather is on, rather than at the next return from the
    /// background; the app root forwards this delegate to it.
    @Test("Turning weather on with location allowed tells the app root, which has the tank fetch")
    func weatherTurnedOnReportsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.allowed)
        let weather = Shared(value: false)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: weather)) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.weatherToggled)
        await store.receive(\.weatherEnableAuthorizationResolved)
        await store.receive(\.delegate.weatherTurnedOn)
        await store.finish()
        #expect(weather.wrappedValue == true)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsWeatherToggled, properties: [.enabled: .bool(true)])),
        ])
    }

    /// Everybody updating lands here: the tour's weather page is the only other place that
    /// asks, and iOS Settings lists no Location row for an app that has never asked.
    @Test("Weather switch, never asked: the prompt's grant turns weather on and has the tank fetch")
    func weatherSwitchPromptsAndGrants() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        location.promptAnswer.setValue(.allowed)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The stub can grant access before TestStore checks the earlier action.
        // Assert the shared weather setting with the prompt answer below.
        await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.weatherToggled) { $0.isCheckingWeatherAuthorization = true }
            await store.receive(\.weatherEnableAuthorizationResolved, .notDetermined)
        }
        await store.receive(\.weatherLocationPromptAnswered) {
            $0.isCheckingWeatherAuthorization = false
            $0.locationAllowed = true
            $0.$weatherEnabled.withLock { $0 = true }
        }
        await store.receive(\.delegate.weatherTurnedOn)

        await store.finish()
        #expect(location.promptCount.value == 1)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(true)])),
            .track(.init(id: .settingsWeatherToggled, properties: [.enabled: .bool(true)])),
        ])
    }

    @Test("Weather switch, never asked: declining the prompt leaves it off, with no alert after it")
    func weatherSwitchPromptDeclined() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        location.promptAnswer.setValue(.denied)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.weatherToggled) { $0.isCheckingWeatherAuthorization = true }
        await store.receive(\.weatherEnableAuthorizationResolved)
        await store.receive(\.weatherLocationPromptAnswered) {
            $0.isCheckingWeatherAuthorization = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(false)])),
        ])
    }

    @Test("Weather switch, never asked: a prompt that cannot be shown raises the Settings alert")
    func weatherSwitchPromptUnavailable() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.weatherToggled) { $0.isCheckingWeatherAuthorization = true }
        await store.receive(\.weatherEnableAuthorizationResolved)
        await store.receive(\.weatherLocationPromptAnswered) {
            $0.isCheckingWeatherAuthorization = false
            $0.weatherLocationAlert = SettingsFeature.weatherLocationAlertState
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(false)])),
        ])
    }

    @Test(arguments: [LocationAuthorization.denied, .restricted])
    func weatherSwitchDecidedLocationShowsAlertWithoutPrompting(authorization: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(authorization)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.weatherToggled) { $0.isCheckingWeatherAuthorization = true }
        await store.receive(\.weatherEnableAuthorizationResolved) {
            $0.isCheckingWeatherAuthorization = false
            $0.weatherLocationAlert = SettingsFeature.weatherLocationAlertState
        }

        await store.finish()
        #expect(location.promptCount.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test("Returning from Settings re-reads location independently of Health and notifications")
    func refreshLocationAfterSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.allowed)
        let initial = SettingsFeature.State(weatherEnabled: Shared(value: true))
        let store = TestStore(initialState: initial) { SettingsFeature() } withDependencies: {
            $0.locationService = location
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 0)
            $0.notificationsService = StubNotificationsService(authorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.refreshStatus)
        await store.receive(\.statusResolved) {
            $0.stepsAccessible = false
            $0.locationAllowed = true
        }
        location.status.setValue(.denied)
        _ = await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.refreshStatus)
        }
        await store.receive(\.statusResolved) {
            $0.locationAllowed = false
            $0.$weatherEnabled.withLock { $0 = false }
        }
        location.status.setValue(.allowed)
        await store.send(.refreshStatus)
        await store.receive(\.statusResolved) { $0.locationAllowed = true }
        await store.finish()
        #expect(!store.state.weatherEnabled)
        #expect(await recorder.commands == [])
    }

    @Test(arguments: [false, true])
    func locationRowOpensSettingsAndTracks(allowed: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let location = SettingsLocationStub()
        location.status.setValue(allowed ? .allowed : .denied)
        var state = SettingsFeature.State(); state.locationAllowed = allowed
        let store = TestStore(initialState: state) { SettingsFeature() } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in opened.withValue { $0.append(url) }; return true }
        }
        await store.send(.locationRowTapped) { $0.isCheckingWeatherAuthorization = true }
        await store.receive(\.locationRowAuthorizationResolved) { $0.isCheckingWeatherAuthorization = false }
        await store.finish()
        #expect(location.promptCount.value == 0)
        #expect(opened.value.map(\.absoluteString) == [SettingsFeature.systemSettingsURLString])
        #expect(await recorder.commands == [.track(.init(id: .settingsLocationTapped, properties: [.granted: .bool(allowed)]))])
    }

    @Test("Location row, never asked: the prompt's grant turns weather on and has the tank fetch")
    func locationRowPromptsAndGrants() async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        location.promptAnswer.setValue(.allowed)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in opened.withValue { $0.append(url) }; return true }
        }

        await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.locationRowTapped) { $0.isCheckingWeatherAuthorization = true }
            await store.receive(\.locationRowAuthorizationResolved, .notDetermined)
        }
        await store.receive(\.weatherLocationPromptAnswered) {
            $0.isCheckingWeatherAuthorization = false
            $0.locationAllowed = true
            $0.$weatherEnabled.withLock { $0 = true }
        }
        await store.receive(\.delegate.weatherTurnedOn)

        await store.finish()
        #expect(location.promptCount.value == 1)
        #expect(opened.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsLocationTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(true)])),
            .track(.init(id: .settingsWeatherToggled, properties: [.enabled: .bool(true)])),
        ])
    }

    @Test("Location row, never asked: declining the prompt opens nothing and raises no alert")
    func locationRowPromptDeclined() async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        location.promptAnswer.setValue(.denied)
        let store = TestStore(initialState: SettingsFeature.State(weatherEnabled: Shared(value: false))) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in opened.withValue { $0.append(url) }; return true }
        }

        await store.send(.locationRowTapped) { $0.isCheckingWeatherAuthorization = true }
        await store.receive(\.locationRowAuthorizationResolved)
        await store.receive(\.weatherLocationPromptAnswered) { $0.isCheckingWeatherAuthorization = false }

        await store.finish()
        #expect(opened.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsLocationTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(false)])),
        ])
    }
}

private struct SettingsNotificationsStub: NotificationsService {
    let status = LockIsolated<NotificationAuthorization>(.notDetermined)
    /// What the prompt answers; `nil` means it could not be shown.
    let promptAnswer = LockIsolated<Bool?>(nil)
    let promptCount = LockIsolated(0)
    func authorizationStatus() async -> NotificationAuthorization { status.value }
    func isAuthorized() async -> Bool { status.value == .authorized }
    func requestAuthorization() async throws -> Bool {
        if status.value != .notDetermined {
            Issue.record("Settings must prompt for notifications only when it has never been asked")
        }
        promptCount.withValue { $0 += 1 }
        guard let answer = promptAnswer.value else { throw StubError.boom }
        return answer
    }
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {}
    func cancelAllReminders() async {}
}

private struct SettingsLocationStub: LocationService {
    let status = LockIsolated<LocationAuthorization>(.denied)
    /// What the prompt answers; `nil` means it could not be shown.
    let promptAnswer = LockIsolated<LocationAuthorization?>(nil)
    let promptCount = LockIsolated(0)
    func authorizationStatus() async -> LocationAuthorization { status.value }
    func approximateLocation() async throws -> ApproximateLocation {
        Issue.record("Settings must never read a location")
        throw LocationServiceError.unavailable
    }
    func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        if status.value != .notDetermined {
            Issue.record("Settings must prompt for location only when it has never been asked")
        }
        promptCount.withValue { $0 += 1 }
        guard let answer = promptAnswer.value else { throw LocationServiceError.servicesDisabled }
        return answer
    }
}

/// A running River Storm tank keeps weather off, and the switch says why.
@MainActor
struct SettingsWeatherJourneyTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func tank(journeyID: String, completedAt: Date? = nil) -> Tank {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        return Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journeyID,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    private static func state(weatherEnabled: Bool, tank: Tank?) -> SettingsFeature.State {
        let state = SettingsFeature.State(weatherEnabled: Shared(value: weatherEnabled))
        state.$currentTank = SharedReader(value: tank)
        return state
    }

    @Test("weather tapped on with River Storm running: the alert goes up and weather stays off, with no location read")
    func riverStormRaisesTheAlert() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.allowed)
        let store = TestStore(
            initialState: Self.state(weatherEnabled: false, tank: Self.tank(journeyID: "river-storm"))
        ) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.weatherToggled) {
            $0.weatherJourneyAlert = SettingsFeature.weatherJourneyAlertState
        }
        await store.send(.weatherJourneyAlert(.presented(.ok))) {
            $0.weatherJourneyAlert = nil
        }

        await store.finish()
        #expect(!store.state.weatherEnabled)
        #expect(location.promptCount.value == 0)
        #expect(await recorder.commands == [
            .track(.init(
                id: .settingsWeatherBlockedByJourney,
                properties: [.journeyId: .string("river-storm")]
            )),
        ])
    }

    /// The flag can be on under River Storm: a tank restored from iCloud, or carried over
    /// an update. The switch reads off with the sky, so a tap is a tap to turn it on.
    @Test("the flag on under River Storm: the switch reads off, and a tap alerts without clearing the flag")
    func flagOnUnderRiverStorm() async {
        let initial = Self.state(weatherEnabled: true, tank: Self.tank(journeyID: "river-storm"))
        #expect(!initial.weatherSwitchIsOn)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = SettingsLocationStub()
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        }

        await store.send(.weatherToggled) {
            $0.weatherJourneyAlert = SettingsFeature.weatherJourneyAlertState
        }
        await store.finish()
        #expect(store.state.weatherEnabled)
    }

    @Test("a finished River Storm tank and any other journey leave the switch alone")
    func otherTanksDoNotBlock() {
        let finished = Self.tank(journeyID: "river-storm", completedAt: Date(timeIntervalSince1970: 86_400))
        #expect(!Self.state(weatherEnabled: true, tank: finished).isWeatherBlockedByJourney)
        #expect(Self.state(weatherEnabled: true, tank: finished).weatherSwitchIsOn)
        #expect(!Self.state(weatherEnabled: true, tank: Self.tank(journeyID: "flooded-forest")).isWeatherBlockedByJourney)
        #expect(!Self.state(weatherEnabled: true, tank: nil).isWeatherBlockedByJourney)
    }

    /// Everywhere else a grant from the Location row turns weather on. With River Storm
    /// running it answers for location alone.
    @Test("a location grant from the Location row with River Storm running does not turn weather on")
    func locationGrantLeavesWeatherOff() async {
        let recorder = RecordingAnalyticsProvider()
        let location = SettingsLocationStub()
        location.status.setValue(.notDetermined)
        location.promptAnswer.setValue(.allowed)
        let store = TestStore(
            initialState: Self.state(weatherEnabled: false, tank: Self.tank(journeyID: "river-storm"))
        ) {
            SettingsFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.locationRowTapped) { $0.isCheckingWeatherAuthorization = true }
            await store.receive(\.locationRowAuthorizationResolved, .notDetermined)
        }
        await store.receive(\.weatherLocationPromptAnswered) {
            $0.isCheckingWeatherAuthorization = false
            $0.locationAllowed = true
        }

        await store.finish()
        #expect(!store.state.weatherEnabled)
        #expect(await recorder.commands == [
            .track(.init(id: .settingsLocationTapped, properties: [.granted: .bool(false)])),
            .track(.init(id: .settingsWeatherLocationResolved, properties: [.granted: .bool(true)])),
        ])
    }
}
