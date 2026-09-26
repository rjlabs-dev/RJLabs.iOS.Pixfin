import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
// For `HKError`: the locked-device cases throw the real error a read fails with there.
import HealthKit
import Models
import SharedUI
import Testing

@testable import Progress

@MainActor
struct ProgressFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    // Every card reads on a load, whatever the tier - nothing on the tab is locked - and the
    // four reads land in no fixed order. So every case that loads is non-exhaustive, and
    // asserts the reads it is about one at a time.

    @Test("onLoad with steps granted: every card loads, the weekly steps populate, the tab announces itself")
    func onLoadGrantedStepsSucceed() async {
        let recorder = RecordingAnalyticsProvider()
        let stepsCounts = [
            DayCount(day: DayKey(Self.expectedWindowStart, calendar: .current), count: 4_200),
            DayCount(day: Self.expectedToday, count: 5_800),
        ]

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.windowStart = Self.expectedWindowStart
            $0.windowEnd = Self.expectedWindowEnd
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.calendarToday = Self.expectedToday
            $0.isLoadingSteps = true
            $0.isLoadingMonthlySteps = true
            $0.isLoadingCalendar = true
            $0.isLoadingPersonalBests = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// Nothing on the tab is locked, so a free reader's load reads exactly what a
    /// subscriber's does. Both tiers, because a card that only loaded for one would pass a
    /// test that ran the other.
    @Test("onLoad reads every card for either tier", arguments: [false, true])
    func onLoadReadsEveryCardWhateverTheTier(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let days = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 18), count: 7_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 19), count: 9_000),
        ]
        let monthly = [
            MonthAverage(month: DayKey(year: 2025, month: 7, day: 1), value: 9_000),
            MonthAverage(month: DayKey(year: 2026, month: 5, day: 1), value: 11_000),
        ]

        var initial = ProgressFeature.State()
        // Value-backed rather than written through the persisted `.iapEntitlements` key: the
        // cases of a parameterized test share one dependency cache, so a persisted write from
        // one case can land in the other.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .success(days),
                monthlyAveragesResult: .success(monthly)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingSteps = true
            $0.isLoadingMonthlySteps = true
            $0.isLoadingCalendar = true
            $0.isLoadingPersonalBests = true
        }
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.dailySteps == days)
        #expect(store.state.monthlySteps == monthly)
        #expect(store.state.calendarSteps == days)
        #expect(store.state.stepsBests == MetricBests(
            bestDay: PersonalBest(value: 9_000, day: DayKey(year: 2026, month: 5, day: 19)),
            bestWeek: PersonalBest(value: 16_000, day: DayKey(year: 2026, month: 5, day: 18)),
            bestMonth: PersonalBest(value: 16_000, day: DayKey(year: 2026, month: 5, day: 1))
        ))
        #expect(!store.state.isLoadingSteps)
        #expect(!store.state.isLoadingMonthlySteps)
        #expect(!store.state.isLoadingCalendar)
        #expect(!store.state.isLoadingPersonalBests)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    @Test("onLoad with steps not readable: stepsAccess.denied, and the Connect prompt counts its impression")
    func onLoadStepsNotReadableShowsConnectPrompt() async {
        let recorder = RecordingAnalyticsProvider()

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            // The probe reads no steps (lifetimeSteps 0), so the steps cards show the
            // Connect prompt.
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 0)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .notReadable) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        // The prompt's impression comes from the answer that puts it up, behind the load's own
        // report: `progress_viewed` went out while the steps check was still in flight, so it
        // could never have said the prompt was showing.
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad - Health's store locked

    /// A read that could not open Health's store answered nothing about the permission, so the
    /// steps chart must not claim it is off. It keeps its loading state - neither a chart it has
    /// no data for nor a prompt it has no reason for.
    @Test("onLoad on a locked device: no Connect prompt, the steps chart keeps waiting")
    func onLoadWithHealthLockedWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, probeLocked: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .unknown) {
            $0.stepsAccess = .unavailable
        }

        await store.finish()
        await store.skipReceivedActions()
        // Not `.denied`, and still loading: no weekly fetch follows, since there is no access
        // to fetch with.
        #expect(store.state.stepsAccess == .unavailable)
        #expect(store.state.isLoadingSteps)
        #expect(!store.state.connectPromptReported)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// The store locking between the probe and the fetch is the same open question as a locked
    /// probe, so it waits the same way instead of falling back to the prompt the way any other
    /// failed steps read does.
    @Test("loadStepsCompleted on a locked store: waits rather than falling back to the prompt")
    func lockedStepsFetchWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsLocked: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.stepsAccess = .unavailable
        }

        await store.finish()
        await store.skipReceivedActions()
        #expect(store.state.isLoadingSteps)
        #expect(!store.state.connectPromptReported)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad - steps read fails (silent fallback to denied)

    @Test("loadStepsCompleted.failure: silent fallback to .denied, the Connect prompt rather than an alert")
    func loadStepsFailureSilentFallback() async {
        let recorder = RecordingAnalyticsProvider()

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .failure(.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.isLoadingSteps = false
            $0.stepsAccess = .denied
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        // The failed read is what puts the prompt up here - the probe had said readable - so
        // it is the one that counts the impression.
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - tabReappeared - a return to the tab

    /// A return to the tab re-reports the visit, so `progress_viewed` counts what the app
    /// root's `$screen: progress` counts. A tab whose first load is still in flight has its
    /// own probe on the way, so the return reads nothing more.
    @Test("a return to a tab whose first load is in flight reports the visit and reads nothing more")
    func returnWhileTheFirstLoadIsInFlightReadsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .lifetime)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared)

        await store.finish()
        // The view event alone: the app root announces the screen for a tab coming back.
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(true)])),
        ])
    }

    /// The reader has probably walked since they last looked, so a return reads every card
    /// again - in place. Nothing drops into its loading state, and the calendar stays on the
    /// month the reader left it on: moving it would draw the old month's days into the new
    /// month's grid until its read landed.
    @Test("a return to the tab reads every card again in place")
    func returnToTheTabReadsEveryCardAgainInPlace() async {
        let recorder = RecordingAnalyticsProvider()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let walked = [DayCount(day: Self.expectedToday, count: 7_400)]
        let health = StubHealthKitService(lifetimeSteps: 7_400, dailyStepsResult: .success(walked))

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // A tab that has loaded, with the reader on last month's calendar.
        initial.stepsAccess = .granted
        initial.dailySteps = [DayCount(day: Self.expectedToday, count: 3_000)]
        initial.calendarMonthStart = lastMonth
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.tabReappeared) {
            $0.windowStart = Self.expectedWindowStart
            $0.windowEnd = Self.expectedWindowEnd
            $0.calendarToday = Self.expectedToday
        }
        #expect(!store.state.isLoadingSteps)
        #expect(!store.state.isLoadingMonthlySteps)
        #expect(!store.state.isLoadingCalendar)
        #expect(!store.state.isLoadingPersonalBests)
        #expect(store.state.calendarMonthStart == lastMonth)

        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.loadStepsCompleted.success) {
            $0.dailySteps = walked
        }

        await store.finish()
        // The calendar read the month on screen rather than this one.
        #expect(health.dailyStepsStarts.value.contains(lastMonth))
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// Once per visit, and a return to the tab is a new visit: a prompt counted the last time
    /// is counted again the moment the tab is back in front of someone. The return also asks
    /// Health once, in case the reader fixed it; still off is the common answer, and costs
    /// that one read.
    @Test("a return to the tab with the connect prompt up counts it again, as a new visit")
    func returnToTheTabCountsThePromptOncePerVisit() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.stepsAccess = .denied
        // Counted on the visit before this one.
        initial.connectPromptReported = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 0)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Cleared for the new visit and set again by its impression, so no net change.
        await store.send(.tabReappeared)
        await store.receive(\.connectPromptAppeared)
        await store.receive(\.stepsAccessRefreshed, .notReadable)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// A tab whose load found Health's store locked holds no steps answer anywhere, so a
    /// return runs the whole load again, loading states and all.
    @Test("a return to a tab whose load found Health locked runs the whole load again")
    func returnAfterALockedLoadReloads() async {
        let recorder = RecordingAnalyticsProvider()
        let stepsCounts = [DayCount(day: Self.expectedToday, count: 5_800)]

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // What a load on a locked store left behind.
        initial.stepsAccess = .unavailable
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 5_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.tabReappeared)
        await store.receive(\.reload) {
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingMonthlySteps = true
            $0.isLoadingCalendar = true
            $0.isLoadingPersonalBests = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - refreshStepsAccess - returning to the foreground

    /// The Connect prompt sends the reader to the Health app; they turn Steps on and come back
    /// to the tab, still showing the prompt, because it loaded before the trip. The return
    /// re-probes, and a flip reloads every card: the weekly steps chart, and the steps-backed
    /// cards that loaded nothing over the denied read.
    @Test("refreshStepsAccess while denied, steps now readable: reloads the tab without re-announcing it")
    func refreshWhileDeniedReloadsOnceReadable() async {
        let recorder = RecordingAnalyticsProvider()
        let stepsCounts = [DayCount(day: Self.expectedToday, count: 5_800)]

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // What the first load left behind.
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 5_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .readable)
        await store.receive(\.reload) {
            $0.windowStart = Self.expectedWindowStart
            $0.windowEnd = Self.expectedWindowEnd
            $0.isLoadingSteps = true
            $0.isLoadingMonthlySteps = true
            $0.isLoadingCalendar = true
            $0.isLoadingPersonalBests = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        // No `$screen: progress` and no `progress_viewed`: the tab never left the screen.
        #expect(await recorder.commands == [])
    }

    /// The common answer - the reader opened Health and changed nothing - costs one cheap read
    /// and no reload. And the return is the same visit, so a prompt already counted in it
    /// counts nothing.
    @Test("refreshStepsAccess while denied, steps still unreadable: stays denied, no reload, no second impression")
    func refreshWhileDeniedStillUnreadable() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.stepsAccess = .denied
        initial.connectPromptReported = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 0)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .notReadable)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A locked store answers nothing, so a prompt put up by a real denial stays up - the
    /// return did not learn that access came back, only that it could not ask.
    @Test("refreshStepsAccess while denied on a locked device: stays denied, no reload")
    func refreshWhileDeniedWithHealthLocked() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000, probeLocked: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .unknown)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A tab whose load found the store locked holds no steps answer anywhere - every card's
    /// read failed against the same store - so a return runs the whole load again rather than
    /// only the probe, and this time the answer is real.
    @Test("refreshStepsAccess while unavailable reloads the tab without re-announcing it")
    func refreshWhileUnavailableReloads() async {
        let recorder = RecordingAnalyticsProvider()
        let stepsCounts = [DayCount(day: Self.expectedToday, count: 5_800)]

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // What a load on a locked store left behind.
        initial.stepsAccess = .unavailable
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 5_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshStepsAccess)
        await store.receive(\.reload) {
            $0.windowStart = Self.expectedWindowStart
            $0.windowEnd = Self.expectedWindowEnd
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        // No `$screen: progress` and no `progress_viewed`: the tab never left the screen.
        #expect(await recorder.commands == [])
    }

    /// A return from the background is usually a return from a walk, so a tab with readable
    /// steps reads its cards again - in place, as a return to the tab does.
    @Test("refreshStepsAccess while granted reads every card again in place")
    func refreshWhileGrantedReloadsInPlace() async {
        let recorder = RecordingAnalyticsProvider()
        let walked = [DayCount(day: Self.expectedToday, count: 7_400)]

        var initial = ProgressFeature.State()
        initial.stepsAccess = .granted
        initial.dailySteps = [DayCount(day: Self.expectedToday, count: 3_000)]
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 7_400, dailyStepsResult: .success(walked))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshStepsAccess) {
            $0.windowStart = Self.expectedWindowStart
            $0.windowEnd = Self.expectedWindowEnd
        }
        #expect(!store.state.isLoadingSteps)
        #expect(!store.state.isLoadingMonthlySteps)
        #expect(!store.state.isLoadingCalendar)
        #expect(!store.state.isLoadingPersonalBests)

        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.loadStepsCompleted.success) {
            $0.dailySteps = walked
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A tab never opened, or one whose first load's probe is still in flight, has nothing to
    /// read again - the app root sends this whichever tab is showing.
    @Test("refreshStepsAccess before the first probe has answered reads nothing")
    func refreshWhileUnknownIsANoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ProgressFeature.State()) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Share

    /// Everyone who can open the tab has premium, so the card carries the all-time records for
    /// both tiers: the weekly-only card went with the locks. The tier still rides the event,
    /// as it does every view event on the tab.
    @Test(
        "shareTapped shares the week with the all-time records, and tracks progress_share_tapped with the tier",
        arguments: [false, true]
    )
    func shareTappedSharesTheWeekAndTheRecords(isPremium: Bool) async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        var initial = ProgressFeature.State()
        // Value-backed, for the reason `onLoadReadsEveryCardWhateverTheTier` gives.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        initial.stepsBests = MetricBests(
            bestDay: PersonalBest(value: 18_432, day: DayKey(year: 2026, month: 5, day: 3)),
            bestWeek: nil,
            bestMonth: nil
        )
        let completed = Date(timeIntervalSince1970: 1_778_000_000)
        initial.$galleryRecords = Shared(value: [
            GalleryRecord(
                tankID: UUID(), tankOrdinal: 1, creatureName: "Goldie", species: goldfish,
                theme: .freshwater, startedAt: completed, completedAt: completed,
                daysToComplete: 5, totalSteps: 52_000, seed: 1
            ),
        ])
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.sharingService = sharer
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.shareTapped)

        await store.finish()
        let shared = await sharer.shared
        #expect(shared.count == 1)
        guard case let .statsSummary(data) = shared.first else {
            Issue.record("expected a statsSummary share")
            return
        }
        #expect(data.steps == initial.dailySteps)
        // Best steps day + fastest tank + most-raised species.
        #expect(data.records.count == 3)
        // Most-raised value is the resolved display name, not the id.
        #expect(data.records.last?.value == goldfish.displayName)
        #expect(await recorder.commands == [
            .track(.init(id: .progressShareTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    @Test("shareTapped with no records yet shares the week on its own")
    func shareTappedWithoutRecordsSharesTheWeek() async {
        let sharer = RecordingSharingService()
        // A recording service rather than the inert one: this store is exhaustive, and the
        // inert service's flush never returns, which `finish()` would report as an effect
        // still in flight.
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .lifetime)
        initial.$galleryRecords = Shared(value: [])
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.sharingService = sharer
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.shareTapped)

        await store.finish()
        #expect(await sharer.shared == [
            .statsSummary(StatsShareData(
                steps: initial.dailySteps,
                windowStart: initial.windowStart,
                windowEnd: initial.windowEnd
            )),
        ])
        #expect(await recorder.commands == [
            .track(.init(id: .progressShareTapped, properties: [.isPremium: .bool(true)])),
        ])
    }

    // MARK: - Connect-Health prompt

    /// The tier rides along because the tap and its impression share one payload, so the tap
    /// rate splits the way its denominator does.
    @Test(
        "connectAppleHealthTapped tracks progress_connect_health_tapped with the tier, and changes nothing",
        arguments: [false, true]
    )
    func connectAppleHealthTappedTracks(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        // Value-backed rather than written through the persisted `.iapEntitlements` key. The
        // dependency cache is scoped to the test, not the argument, so every case of a
        // parameterized test holds the same persisted reference - and cases running in parallel
        // overwrote each other's tier, failing whichever lost the race: free in one run,
        // premium in the next.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        // The state the button is drawn in.
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectAppleHealthTapped)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressConnectHealthTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// The answer that first puts the prompt up counts it, whether it arrives on the first load
    /// or on the reload after a load that found Health's store locked - and carries the tier.
    @Test(
        "the answer that first puts the connect prompt up counts its impression, with the tier",
        arguments: [ProgressFeature.StepsAccess.unknown, .unavailable], [false, true]
    )
    func notReadableAnswerCountsThePromptTheFirstTime(access: ProgressFeature.StepsAccess, isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        // Value-backed for the reason `connectAppleHealthTappedTracks` gives. Here both free cases
        // or both premium cases failed together, and the pair that failed changed between runs.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        initial.stepsAccess = access
        // A load or a reload in flight, which is what every one of these answers arrives into.
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsAuthChecked(.notReadable)) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// An answer that finds the prompt already counted in this visit counts nothing, by either
    /// of the two ways back to it: the reload racing a flip back to off, which finds the prompt
    /// still drawn, and a steps read failing right after access came back, which takes the
    /// prompt down and puts it straight back up.
    @Test("an answer that puts the connect prompt back up after it was counted counts nothing")
    func answerAfterThePromptWasCountedCountsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.stepsAccess = .denied
        initial.isLoadingSteps = true
        initial.connectPromptReported = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .failure(.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The reload racing a flip back to off.
        await store.send(.stepsAuthChecked(.notReadable)) {
            $0.isLoadingSteps = false
        }

        // Access came back, and the weekly read that followed failed.
        await store.send(.stepsAuthChecked(.readable)) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.stepsAccess = .denied
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("reduceMotionChanged(true): state.reduceMotion becomes true")
    func reduceMotionChangedStoresValue() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ProgressFeature.State()) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reduceMotionChanged(true)) {
            $0.reduceMotion = true
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Activity calendar

    @Test("loadCalendarStepsCompleted: populates calendarSteps and clears the loading flag")
    func calendarStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        let days = [
            DayCount(day: DayKey(year: 2026, month: 6, day: 1), count: 8_200),
            DayCount(day: DayKey(year: 2026, month: 6, day: 2), count: 12_000),
        ]
        var initial = ProgressFeature.State()
        initial.isLoadingCalendar = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadCalendarStepsCompleted(.success(days))) {
            $0.calendarSteps = days
            $0.isLoadingCalendar = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The month's steps are the calendar's only fetch, so its failure is what clears the
    /// loading overlay - a flag left set would dim the card for good. The days it last showed
    /// stay: an empty grid would read as a month with no walking in it.
    @Test("loadCalendarStepsCompleted.failure: clears the loading flag and keeps the days, no tracking")
    func calendarStepsLoadFailureClearsLoading() async {
        let recorder = RecordingAnalyticsProvider()
        let days = [DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 7_300)]
        var initial = ProgressFeature.State()
        initial.calendarSteps = days
        initial.isLoadingCalendar = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadCalendarStepsCompleted(.failure(StubError.boom))) {
            $0.isLoadingCalendar = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("calendarPreviousMonthTapped: steps the displayed month back one and loads its steps")
    func calendarPreviousMonthFetches() async {
        let recorder = RecordingAnalyticsProvider()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let days = [
            DayCount(day: DayKey(year: 2026, month: 4, day: 1), count: 6_100),
            DayCount(day: DayKey(year: 2026, month: 4, day: 2), count: 10_400),
        ]

        var initial = ProgressFeature.State()
        initial.calendarMonthStart = Self.expectedMonthStart
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .success(days))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // One fetch per month, so the whole round trip is deterministic and asserted
        // exhaustively.
        await store.send(.calendarPreviousMonthTapped) {
            $0.calendarMonthStart = lastMonth
            $0.isLoadingCalendar = true
        }
        await store.receive(\.loadCalendarStepsCompleted.success) {
            $0.calendarSteps = days
            $0.isLoadingCalendar = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("calendarNextMonthTapped from a past month: steps the displayed month forward one and loads its steps")
    func calendarNextMonthFromAPastMonthFetches() async {
        let recorder = RecordingAnalyticsProvider()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let days = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 9_400),
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 11_800),
        ]

        var initial = ProgressFeature.State()
        initial.calendarMonthStart = lastMonth
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .success(days))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Forward onto the current month is allowed; only a step past it is not (the test
        // below).
        await store.send(.calendarNextMonthTapped) {
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingCalendar = true
        }
        await store.receive(\.loadCalendarStepsCompleted.success) {
            $0.calendarSteps = days
            $0.isLoadingCalendar = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("calendarNextMonthTapped at the current month: no-op (the next month is the future)")
    func calendarNextMonthAtCurrentMonthIsNoOp() async {
        var initial = ProgressFeature.State()
        initial.calendarMonthStart = Self.expectedMonthStart
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.calendarNextMonthTapped)
        await store.finish()
        #expect(store.state.calendarMonthStart == Self.expectedMonthStart)
    }

    // MARK: - Personal bests

    @Test("loadPersonalBestStepsCompleted: derives best day / best week / best month and clears loading")
    func personalBestStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        // 8 days in May. Best day = 18k on the 17th; best 7-day window = the 12th-18th (84k);
        // best month = all of May (94.5k). No streak: the tab has none.
        let days = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 12), count: 11_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 13), count: 12_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 14), count: 13_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 15), count: 14_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 16), count: 5_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 17), count: 18_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 18), count: 11_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 19), count: 10_500),
        ]
        var initial = ProgressFeature.State()
        initial.isLoadingPersonalBests = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadPersonalBestStepsCompleted(.success(days))) {
            $0.isLoadingPersonalBests = false
            $0.stepsBests = MetricBests(
                bestDay: PersonalBest(value: 18_000, day: DayKey(year: 2026, month: 5, day: 17)),
                bestWeek: PersonalBest(value: 84_000, day: DayKey(year: 2026, month: 5, day: 12)),
                bestMonth: PersonalBest(value: 94_500, day: DayKey(year: 2026, month: 5, day: 1))
            )
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The steps series is the card's only fetch, so its failure alone clears the loading
    /// overlay. Records left over from an earlier load are dropped rather than kept: a failed
    /// read is usually a denied one, and the card shows the Connect prompt over it.
    @Test("loadPersonalBestStepsCompleted.failure: clears loading and empties the records, no tracking")
    func personalBestStepsFailureEmptiesRecords() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.isLoadingPersonalBests = true
        initial.stepsBests = MetricBests(
            bestDay: PersonalBest(value: 18_000, day: DayKey(year: 2026, month: 5, day: 17)),
            bestWeek: nil,
            bestMonth: nil
        )
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadPersonalBestStepsCompleted(.failure(StubError.boom))) {
            $0.isLoadingPersonalBests = false
            $0.stepsBests = .empty
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("bestMonth: picks the calendar month with the highest total")
    func bestMonthPicksHighestTotal() {
        let days = [
            // April totals 10
            DayCount(day: DayKey(year: 2026, month: 4, day: 10), count: 3),
            DayCount(day: DayKey(year: 2026, month: 4, day: 20), count: 7),
            // May totals 18 - the best month
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 5),
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 9),
            DayCount(day: DayKey(year: 2026, month: 5, day: 3), count: 4),
        ]
        let best = ProgressFeature.bestMonth(days)
        #expect(best == PersonalBest(value: 18, day: DayKey(year: 2026, month: 5, day: 1)))
    }

    @Test("metricBests of a series with no walking in it: no records at all")
    func metricBestsOfAnEmptySeries() {
        #expect(ProgressFeature.metricBests(from: []) == .empty)
        let idle = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 18), count: 0),
            DayCount(day: DayKey(year: 2026, month: 5, day: 19), count: 0),
        ]
        #expect(ProgressFeature.metricBests(from: idle) == .empty)
    }

    // MARK: - Tank records

    @Test("tankRecords: fastest/biggest tank, busiest month, and most-raised species")
    func tankRecordsComputes() {
        let repo = BundledSpeciesRepository()
        let goldfish = repo.species(id: "goldfish")!
        let betta = repo.species(id: "betta")!

        func record(_ name: String, species: Species, days: Int, steps: Int, on date: Date) -> GalleryRecord {
            GalleryRecord(
                tankID: UUID(), tankOrdinal: 1, creatureName: name, species: species, theme: .freshwater,
                startedAt: date, completedAt: date, daysToComplete: days,
                totalSteps: steps, seed: 1
            )
        }
        func day(_ month: Int, _ d: Int) -> Date {
            DateComponents(calendar: .current, year: 2026, month: month, day: d).date!
        }

        let records = [
            record("Goldie", species: goldfish, days: 7, steps: 60_000, on: day(5, 10)),  // May
            record("Speedy", species: goldfish, days: 4, steps: 90_000, on: day(5, 20)),  // May - fastest + biggest
            record("Finn", species: betta, days: 9, steps: 50_000, on: day(6, 5)),        // June
        ]

        let result = ProgressFeature.tankRecords(from: records)

        #expect(result.fastestTank == .init(value: 4, creatureName: "Speedy"))
        #expect(result.biggestTank == .init(value: 90_000, creatureName: "Speedy"))
        // May has 2 completions, June 1 → busiest month is May with 2.
        #expect(result.mostInMonth == .init(month: DayKey(year: 2026, month: 5, day: 1), count: 2))
        // goldfish raised twice, betta once. The record carries the species
        // itself, not a resolved name - the row renders it as a `Text` so the
        // name follows the environment locale.
        #expect(result.topSpecies == .init(species: goldfish, count: 2))
    }

    @Test("tankRecords: an empty roster yields no records")
    func tankRecordsEmpty() {
        #expect(ProgressFeature.tankRecords(from: []) == .empty)
    }

    // MARK: - Monthly average

    @Test("loadMonthlyStepsCompleted.failure: silent - clears loading, no alert, no tracking")
    func monthlyStepsLoadFailureSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.isLoadingMonthlySteps = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadMonthlyStepsCompleted(.failure(StubError.boom))) {
            $0.isLoadingMonthlySteps = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("loadMonthlyStepsCompleted: populates monthlySteps and clears loading")
    func monthlyStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        let monthly = [
            MonthAverage(month: DayKey(year: 2025, month: 7, day: 1), value: 9_000),
            MonthAverage(month: DayKey(year: 2026, month: 6, day: 1), value: 11_000),
        ]
        var initial = ProgressFeature.State()
        initial.isLoadingMonthlySteps = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadMonthlyStepsCompleted(.success(monthly))) {
            $0.isLoadingMonthlySteps = false
            $0.monthlySteps = monthly
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }
}

// MARK: - Fixtures

extension ProgressFeatureTests {

    /// 2026-05-19 at noon UTC - picked to land mid-day so `startOfDay`
    /// truncation is observable but doesn't roll into yesterday in
    /// most timezones (a UTC fixedNow stays on the 19th from UTC-23
    /// through UTC+11). Tests that depend on the precise window
    /// recompute via `Calendar.current` against this anchor.
    fileprivate static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 5; c.day = 19
        c.hour = 12;   c.minute = 0
        c.timeZone = TimeZone(identifier: "UTC")
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static var todayStart: Date {
        Calendar.current.startOfDay(for: fixedNow)
    }

    /// The weekly chart's window at `fixedNow`: the six days before today, and today.
    fileprivate static var expectedWindowStart: Date {
        Calendar.current.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
    }

    /// Exclusive: the start of tomorrow.
    fileprivate static var expectedWindowEnd: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
    }

    /// The month a load puts the calendar on at `fixedNow`.
    fileprivate static var expectedMonthStart: Date {
        Calendar.current.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
    }

    fileprivate static var expectedToday: DayKey {
        DayKey(todayStart, calendar: .current)
    }
}

// MARK: - Stub dependencies

private struct StubHealthKitService: HealthKitService {

    let lifetimeSteps: Int
    let dailyStepsResult: Result<[DayCount], StubError>
    let monthlyAveragesResult: Result<[MonthAverage], StubError>
    /// The access probe fails the way a read does on a locked device.
    let probeLocked: Bool
    /// Every daily-steps read fails that way - the store locking between probe and fetch.
    let dailyStepsLocked: Bool
    /// The start of every daily-steps window asked for: the weekly chart's, the calendar
    /// month's and the all-time series', in whatever order they land. What a case needs is
    /// which month the calendar read.
    let dailyStepsStarts = LockIsolated<[Date]>([])

    init(
        lifetimeSteps: Int = 0,
        dailyStepsResult: Result<[DayCount], StubError> = .success([]),
        monthlyAveragesResult: Result<[MonthAverage], StubError> = .success([]),
        probeLocked: Bool = false,
        dailyStepsLocked: Bool = false
    ) {
        self.lifetimeSteps = lifetimeSteps
        self.dailyStepsResult = dailyStepsResult
        self.monthlyAveragesResult = monthlyAveragesResult
        self.probeLocked = probeLocked
        self.dailyStepsLocked = dailyStepsLocked
    }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        dailyStepsStarts.withValue { $0.append(from) }
        if dailyStepsLocked { throw HKError(.errorDatabaseInaccessible) }
        switch dailyStepsResult {
        case .success(let counts): return counts
        case .failure(let error): throw error
        }
    }

    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] {
        switch monthlyAveragesResult {
        case .success(let averages): return averages
        case .failure(let error): throw error
        }
    }

    func requestAuthorization() async throws -> Bool {
        Issue.record("HealthKitService.requestAuthorization should not be called in Progress tests")
        return false
    }
    // `stepsReadAccess()` (the protocol's default) reads this.
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        if probeLocked { throw HKError(.errorDatabaseInaccessible) }
        return lifetimeSteps
    }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        Issue.record("HealthKitService.stepUpdates should not be called in Progress tests")
        return AsyncStream { _ in }
    }
}
