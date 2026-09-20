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
import Paywall
import SharedUI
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
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            // onLoad must NOT read the subscription service — the entitlement
            // row reads the @Shared slice the service maintains elsewhere.
            $0.subscriptionService = UnimplementedSubscriptionService()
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
        let initial = SettingsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            // Steps readable (granted + has data), notifications denied.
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
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            // Both granted during the trip; the rows start unknown and off.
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
        var initial = SettingsFeature.State()
        initial.reduce(stepsAccessible: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
        var initial = SettingsFeature.State()
        initial.stepsAccessible = prior
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { _ in true }
        }

        await store.send(.healthKitRowTapped)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .settingsHealthKitTapped)),
        ])
    }

    // MARK: - Subscription row

    @Test("subscriptionRowTapped presents guided Paywall sheet; tracks tap with is_premium=false")
    func subscriptionRowTappedPresentsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.subscriptionRowTapped) {
            $0.paywall = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        }

        await store.finish()
        let recorded = await recorder.commands
        // The tier is what separates this door from the manage-sheet one below: the event id
        // is the same for both, and only a subscriber's tap is a cancel-intent signal.
        #expect(recorded == [
            .track(.init(id: .settingsSubscriptionTapped, properties: [.isPremium: .bool(false)])),
        ])
    }

    @Test("subscriptionRowTapped with active subscription → opens Apple manage sheet (not the paywall); tracks tap with is_premium=true")
    func subscriptionRowTappedOpensManageSheetForSubscribed() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = SettingsFeature.State()
        initial.$entitlement.withLock {
            $0 = Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_800_000_000)))
        }
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Apple's `.manageSubscriptionsSheet` lets users cancel, renew, or
        // switch plans via StoreKit — the canonical path for management of
        // an already-owned auto-renewing subscription. We surface it
        // instead of the paywall (paywall is for prospects).
        await store.send(.subscriptionRowTapped) {
            $0.isPresentingManageSubscriptions = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsSubscriptionTapped, properties: [.isPremium: .bool(true)])),
        ])
    }

    @Test("subscriptionRowTapped during a free trial → also opens manage sheet (trial is an auto-renewing subscription); tracks is_premium=true")
    func subscriptionRowTappedOpensManageSheetForTrial() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = SettingsFeature.State()
        initial.$entitlement.withLock {
            $0 = Entitlement(status: .trialActive(until: Date(timeIntervalSince1970: 1_800_000_000)))
        }
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.subscriptionRowTapped) {
            $0.isPresentingManageSubscriptions = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsSubscriptionTapped, properties: [.isPremium: .bool(true)])),
        ])
    }

    @Test("manageSubscriptionsDismissed → clears intent flag and re-reads entitlement (cancellation lands immediately)")
    func manageSubscriptionsDismissedRefreshesEntitlement() async {
        // Scenario: user opens the manage sheet as a subscriber, then
        // cancels mid-cycle in Apple's flow. The view's `.onChange` bridge
        // dispatches `.manageSubscriptionsDismissed` when SwiftUI tears the
        // sheet down. The reducer clears its intent flag and re-reads
        // StoreKit; the stub returns `.notSubscribed` to simulate the
        // post-cancel state. Row text updates without requiring a re-enter
        // of the Settings tab.
        var initial = SettingsFeature.State()
        initial.$entitlement.withLock {
            $0 = Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_800_000_000)))
        }
        initial.isPresentingManageSubscriptions = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.healthKitService = StubHealthKitService()
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.manageSubscriptionsDismissed) {
            $0.isPresentingManageSubscriptions = false
        }
        // The re-read publishes the post-cancel entitlement to the shared
        // slice (the stub mirrors the production publishing contract).
        await store.receive(\.statusResolved) {
            $0.$entitlement.withLock { $0 = .notSubscribed }
        }
    }

    @Test("subscriptionRowTapped with lifetime entitlement → no paywall, no tracking (the row is read-only)")
    func subscriptionRowTappedIsNoOpForLifetime() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = SettingsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The view's `isInteractive: !isLifetime` already blocks the tap
        // from firing, but the reducer mirrors the gate so a stray dispatch
        // can't open a dead-end paywall over a non-consumable purchase.
        await store.send(.subscriptionRowTapped)
        // No state change — `$0.paywall` stays nil.

        await store.finish()
        let recorded = await recorder.commands
        // No analytics either — the tap funnel only counts taps that
        // actually lead somewhere.
        #expect(recorded == [])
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
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onboarding(.presented(.delegate(.completed(
            OnboardingFeature.OnboardingResult(healthKitGranted: false, notificationsGranted: true)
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
                    .notificationsGranted: .bool(true),
                ]
            )),
            .screen(.settings),
            .track(.init(id: .settingsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    @Test("paywall delegate(.subscribed) dismisses the sheet (entitlement arrives via the shared slice, not this reducer)")
    func paywallSubscribedDismissesSheet() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
        }

        await store.finish()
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
    /// All three sheets Settings presents are covered, and every route each one closes by:
    /// they arrive as different actions, and a fix that handles only some of them leaves the
    /// bug in place. A close button reaches the parent as a child delegate, an interactive
    /// swipe-down nils the presentation without the child emitting anything at all, and the
    /// replay tour can also close by completing.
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

        // The gesture half of the dismissal event. `.closeTapped` is the child's to report
        // and is covered in `PaywallFeatureTests`; these routes never run it - a swipe does
        // not reach the paywall at all - so without the parent emitting it, every swipe was
        // an impression with no dismissal and per-surface abandonment read low.
        //
        // Both directions, because the rule is conditional: subscribing closes the sheet
        // too and is a conversion rather than an abandonment, so it must NOT be counted.
        // `guided`, because that is the shape this card opens - an abandonment has to be
        // split the way the impression and the purchase it is weighed against are.
        let recordedDismissal = recorded.contains(
            .track(.init(id: .paywallDismissed, properties: [
                .entryPoint:   .string("settings_subscription"),
                .presentation: .string("guided"),
            ]))
        )
        #expect(
            recordedDismissal == (dismissal == .paywallSwipeDown),
            "only the swipe owes a dismissal event from here (\(dismissal)): the ✕ is reported by the paywall itself, and subscribing is a conversion"
        )

        // The same gesture half for the feedback sheet, which had the identical hole. Its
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

    @Test("paywall delegate(.dismissed) clears the sheet")
    func paywallDismissedClearsSheet() async {
        var initial = SettingsFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
    }

    // MARK: - Restore Purchases

    @Test("restoreTapped → success premium clears flag, shows confirmation, sets entitlement; tracks succeeded")
    func restoreTappedSuccessPremium() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        // The service (stubbed with the same publishing contract as the live
        // impl) writes the shared slice during the effect; the reducer clears
        // its flag and shows the success confirmation.
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.$entitlement.withLock { $0 = .lifetime }
            $0.restoreMessage = .restored
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreSucceeded)),
        ])
    }

    @Test("restoreTapped → success free sets restoreMessage; tracks empty")
    func restoreTappedSuccessFree() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.restoreMessage = .nothingToRestore
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreEmpty)),
        ])
    }

    @Test("restoreTapped → failure sets failure message; tracks failed")
    func restoreTappedFailure() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = ThrowingRestoreSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.restoreMessage = .failed
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(
                id: .settingsRestoreFailed,
                properties: [.errorCode: .string("unknown")]
            )),
        ])
    }

    @Test("restoreTapped → cancelled leaves no message; tracks cancelled, not failed")
    func restoreTappedCancelled() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = ThrowingRestoreSubscriptionService(error: SubscriptionError.cancelled)
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        // `restoreMessage` stays nil, and exhaustive matching asserts it. It used
        // to be `.failed` - "Couldn't reach the App Store. Please try again." -
        // which names a cause that didn't happen and asks the user to retry the
        // thing they just declined.
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreCancelled)),
        ])
    }

    @Test("restoreTapped while already restoring is a no-op; does not re-track")
    func restoreTappedWhileBusyIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.isRestoring = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Redeem a code

    @Test("redeemCodeTapped asks for Apple's sheet and clears a stale restore result; tracks the tap")
    func redeemCodeTappedPresentsSheet() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.restoreMessage = .nothingToRestore
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            // Opening the sheet reads nothing; the re-read waits for it to close.
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeTapped) {
            $0.isPresentingRedeemCode = true
            $0.restoreMessage = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // No `is_premium`: only a free user has the row, so it could only read `false`.
        #expect(recorded == [.track(.init(id: .settingsRedeemCodeTapped))])
    }

    /// Anyone already premium is not offered a code: the ones Pixfin hands out unlock what
    /// they already have, and a subscription code redeemed over Lifetime would start a
    /// subscription they then pay for. The view doesn't draw the row; the reducer holds the
    /// same gate, so a stray dispatch can't open the sheet either.
    @Test(
        "redeemCodeTapped while premium in any form is a no-op and is not tracked",
        arguments: [
            Entitlement.lifetime,
            Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_800_000_000))),
            Entitlement(status: .trialActive(until: Date(timeIntervalSince1970: 1_800_000_000))),
        ]
    )
    func redeemCodeTappedIsNoOpWhilePremium(_ entitlement: Entitlement) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = SettingsFeature.State()
        // A reference of its own per case: argument cases run in parallel and would
        // otherwise share one persisted entitlement slice.
        initial.$entitlement = Shared(value: entitlement)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("redeemCodeTapped while a restore is in flight is a no-op and is not tracked")
    func redeemCodeTappedDuringRestoreIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.isRestoring = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("redeemCodeDismissed clears the flag and re-reads the entitlement once; untracked")
    func redeemCodeDismissedRereadsEntitlement() async {
        let recorder = RecordingAnalyticsProvider()
        let service = ReadCountingSubscriptionService()
        var initial = SettingsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.isPresentingRedeemCode = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = service
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeDismissed) {
            $0.isPresentingRedeemCode = false
        }

        await store.finish()
        #expect(service.reads.value == 1)
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("redeemCodeDismissed with no sheet asked for is a no-op and reads nothing")
    func redeemCodeDismissedWithoutSheetIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeDismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Permission row deep-links

    @Test("healthKitRowTapped opens the Health app; tracks with granted=false")
    func healthKitRowTappedOpensHealthApp() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        // A resolved denial, which is what `granted: false` has to mean.
        initial.stepsAccessible = false
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthKitRowTapped)

        await store.finish()
        #expect(captured.value == [URL(string: "x-apple-health://")!])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .settingsHealthKitTapped,
                properties: [.granted: .bool(false)]
            )),
        ])
    }

    @Test("notificationsRowTapped opens system Settings URL; tracks with granted state")
    func notificationsRowTappedOpensSystemSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        initial.notificationsAuthorized = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.notificationsRowTapped)

        await store.finish()
        #expect(captured.value == [URL(string: SettingsFeature.systemSettingsURLString)!])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .settingsNotificationsTapped,
                properties: [.granted: .bool(true)]
            )),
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

    @Test("widgetGuideRowTapped flips widgetGuidePresented; tracks tap")
    func widgetGuideRowTappedFlipsBinding() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.widgetGuideRowTapped) {
            $0.widgetGuidePresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWidgetGuideTapped))])
    }

    // MARK: - Replay onboarding

    @Test("replayOnboardingRowTapped presents the Onboarding sheet with a close button; tracks tap")
    func replayOnboardingRowTappedPresentsOnboarding() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let result = OnboardingFeature.OnboardingResult(
            healthKitGranted: true,
            notificationsGranted: false
        )
        await store.send(.onboarding(.presented(.delegate(.completed(result))))) {
            $0.onboarding = nil
        }
        #expect(store.state.paywall == nil)
    }

    @Test("onboarding delegate(.dismissed) dismisses the replay sheet")
    func onboardingDismissedDismissesSheet() async {
        var initial = SettingsFeature.State()
        initial.onboarding = OnboardingFeature.State(showsCloseButton: true)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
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

    /// The other two sheets close without touching a permission, so they owe the screen and
    /// nothing more. Exhaustive, which is what makes the absence of a delegate an assertion.
    @Test(
        "closing the paywall or the feedback sheet announces Settings and reports no replay close",
        arguments: SettingsSheetDismissal.allCases.filter { !$0.closesReplay }
    )
    func otherSheetClosesDoNotReportReplayClose(dismissal: SettingsSheetDismissal) async {
        var initial = SettingsFeature.State()
        dismissal.present(on: &initial)
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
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
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.feedback(.presented(.delegate(.dismissed)))) {
            $0.feedback = nil
        }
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

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed

    func currentEntitlement() async -> Entitlement { publish(current) }

    func refreshEntitlements() async throws -> Entitlement { publish(current) }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { publish(current) }

    func restorePurchases() async throws -> Entitlement { publish(current) }

    /// Mirrors the production contract: every `SubscriptionService`
    /// implementation publishes the entitlement it hands back to the
    /// app-wide `@Shared(.iapEntitlements)` slice.
    private func publish(_ entitlement: Entitlement) -> Entitlement {
        @Shared(.iapEntitlements) var shared: Entitlement
        $shared.withLock { $0 = entitlement }
        return entitlement
    }
}

/// Counts entitlement reads and publishes nothing, so a test can assert a re-read happened
/// without the value it returns changing anything on screen.
private struct ReadCountingSubscriptionService: SubscriptionService {

    let reads = LockIsolated(0)

    func currentEntitlement() async -> Entitlement {
        reads.withValue { $0 += 1 }
        return .notSubscribed
    }

    func refreshEntitlements() async throws -> Entitlement { await currentEntitlement() }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement { .notSubscribed }
}

private struct ThrowingRestoreSubscriptionService: SubscriptionService {

    /// Defaulted to a generic error so the failure-path call sites read as they
    /// did; a cancellation is a `SubscriptionError.cancelled`, which is what the
    /// live service maps `StoreKitError.userCancelled` to.
    var error: any Error & Sendable = StubError()

    func currentEntitlement() async -> Entitlement { .notSubscribed }

    func refreshEntitlements() async throws -> Entitlement { .notSubscribed }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement {
        throw error
    }
}

private struct StubHealthKitService: HealthKitService {

    /// What the steps probe reads: any steps prove access, none reads as no access.
    var lifetimeSteps: Int = 0
    /// Every steps read fails the way it does on a locked device, where Health's store can't
    /// be opened.
    var healthLocked = false

    func requestAuthorization() async throws -> Bool {
        Issue.record("HealthKitService.requestAuthorization should not be called in Settings tests")
        return false
    }
    // `stepsReadAccess()` (the protocol's default) reads this.
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        if healthLocked { throw HKError(.errorDatabaseInaccessible) }
        return lifetimeSteps
    }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

private struct StubNotificationsService: NotificationsService {

    var authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func scheduleReminders(_ reminders: [WaterReminder], title: String, body: String) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(title: String, body: String, after delay: TimeInterval) async throws {}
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
    case paywallCloseButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route - and it
    /// is the commoner gesture.
    case paywallSwipeDown
    /// Subscribing closes the sheet too, so it owes the same re-announcement.
    case paywallSubscribed
    case onboardingCloseButton
    /// The replay tour run to the end. It closes the sheet exactly as the close button does,
    /// so it owes the same re-announcement.
    case onboardingCompleted
    case onboardingSwipeDown
    case feedbackCloseButton
    case feedbackSwipeDown

    var action: SettingsFeature.Action {
        switch self {
        case .paywallCloseButton:    return .paywall(.presented(.delegate(.dismissed)))
        case .paywallSwipeDown:      return .paywall(.dismiss)
        case .paywallSubscribed:     return .paywall(.presented(.delegate(.subscribed(.lifetime))))
        case .onboardingCloseButton: return .onboarding(.presented(.delegate(.dismissed)))
        case .onboardingCompleted:
            return .onboarding(.presented(.delegate(.completed(
                OnboardingFeature.OnboardingResult(healthKitGranted: true, notificationsGranted: true)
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
        case .paywallCloseButton, .paywallSwipeDown, .paywallSubscribed:
            state.paywall = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        case .onboardingCloseButton, .onboardingCompleted, .onboardingSwipeDown:
            state.onboarding = OnboardingFeature.State(showsCloseButton: true)
        case .feedbackCloseButton, .feedbackSwipeDown:
            state.feedback = FeedbackFeature.State()
        }
    }

    func clear(on state: inout SettingsFeature.State) {
        switch self {
        case .paywallCloseButton, .paywallSwipeDown, .paywallSubscribed:
            state.paywall = nil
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
        case .paywallCloseButton, .paywallSwipeDown, .paywallSubscribed,
             .feedbackCloseButton, .feedbackSwipeDown:
            return false
        }
    }
}

private struct StubError: Error, Sendable {}
