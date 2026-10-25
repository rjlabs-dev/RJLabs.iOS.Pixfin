import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
// For `HKError`: the locked-device cases throw the real error a read fails with there.
import HealthKit
import Models
import Progression
import SharedUI
import Testing

@testable import Progress

@MainActor
struct ProgressFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    /// The first load asks Health once whether steps are readable, then reads the whole
    /// history in one go - ten years of days - and every card is a slice of what comes back.
    /// The steps check and the read follow each other, so the load is asserted exhaustively.
    @Test("onLoad with steps readable: one read of the whole history, and the tab announces itself")
    func onLoadReadsTheWholeHistoryOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series([4_200, 0, 6_100, 5_800], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsResult: .success(history))

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: nil)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            // The first visit, which the cards report against.
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        // A recreated view must not start another read or report another visit.
        await store.send(.onLoad)
        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.wholeWindow])
        // No tank - the Home tab on the theme step - so no tank's days to read, and no companion.
        #expect(health.companionWindows.value.isEmpty)
        #expect(store.state.companion == nil)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// One read, and every card cut from it: Your steps' week, the periods Changes compares, the
    /// calendar's month and the bests all come from the same series, so none can disagree with
    /// another about a day. Nothing on the tab is locked, so a free reader's load
    /// reads exactly what a subscriber's does. Both tiers, because a card that only drew for one
    /// would pass a test that ran the other.
    @Test("every card is a slice of the one read, whatever the tier", arguments: [false, true])
    func everyCardSlicesTheOneRead(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        // Nineteen days of May 2026 ending today - the 19th, or the 20th east of UTC+11.
        let values = [
            5_200, 8_400, 11_200, 6_800, 9_300, 14_100, 3_600, 7_700, 10_500, 16_200,
            8_900, 12_400, 4_300, 9_800, 13_600, 7_100, 15_400, 6_200, 10_100,
        ]
        let history = Self.series(values, endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsResult: .success(history))

        let initial = ProgressFeature.State()
        // Value-backed rather than written through the persisted `.iapEntitlements` key: the
        // cases of a parameterized test share one dependency cache, so a persisted write from
        // one case can land in the other.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.historyLoaded.success)
        await store.finish()

        #expect(health.dailyStepsWindows.value.count == 1, "one read for every card")
        #expect(store.state.calendarSteps == history.filter { $0.day.month == 5 && $0.day.year == 2026 })
        #expect(store.state.stepsBests == ProgressFeature.metricBests(from: history, today: Self.expectedToday, calendar: .current))
        // Your steps: this week in the calendar's own order, each day that has come read from the
        // same series.
        let steps = store.state.steps
        #expect(steps.days.map(\.day) == ProgressGoalsMet.week(of: Self.expectedToday, calendar: .current))
        for day in steps.days where !day.isToCome {
            #expect(day.steps == history.first { $0.day == day.day }?.count)
        }
        // Changes: the last seven days against the seven before them, the only period nineteen
        // days reach on both sides.
        #expect(store.state.changes.rows.map(\.period) == [.days(7)])
        // Activity level: the last 30 whole days, of which the history reaches the eighteen before
        // today - 170,700 steps, 9,483 a day, rounded to 9,500.
        #expect(store.state.activityLevel?.yourSteps == 9_500)
        #expect(!store.state.isLoadingSteps)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    @Test("onLoad with steps not readable: stepsAccess.denied, no read, and the Connect prompt counts its impression")
    func onLoadStepsNotReadableShowsConnectPrompt() async {
        let recorder = RecordingAnalyticsProvider()
        // The probe reads no steps (lifetimeSteps 0), so the steps cards show the Connect
        // prompt.
        let health = StubHealthKitService(lifetimeSteps: 0)

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .notReadable) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        // Nothing is read over a denied probe: a denied read returns zeros, which would draw
        // a history of nothing under the prompt.
        #expect(health.dailyStepsWindows.value.isEmpty)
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
    /// cards must not claim it is off. They keep their loading state - neither a chart they
    /// have no data for nor a prompt they have no reason for.
    @Test("onLoad on a locked device: no Connect prompt, no read, and the cards keep waiting")
    func onLoadWithHealthLockedWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()
        let health = StubHealthKitService(lifetimeSteps: 10_000, probeLocked: true)

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        // Not `.denied`, and still loading: no read follows, since there is no access to read
        // with.
        await store.receive(\.stepsAuthChecked, .unknown) {
            $0.stepsAccess = .unavailable
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value.isEmpty)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// The store locking between the probe and the read is the same open question as a locked
    /// probe, so it waits the same way instead of falling back to the prompt the way any other
    /// failed steps read does.
    @Test("a history read on a locked store waits rather than falling back to the prompt")
    func lockedHistoryReadWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsLocked: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        // Still loading, and no prompt.
        await store.receive(\.historyLoaded.failure) {
            $0.stepsAccess = .unavailable
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad - the read fails (silent fallback to denied)

    @Test("a failed history read: silent fallback to .denied, the Connect prompt rather than an alert")
    func historyReadFailureSilentFallback() async {
        let recorder = RecordingAnalyticsProvider()

        let initial = ProgressFeature.State()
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

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.failure) {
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
        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .lifetime)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
        }

        await store.finish()
        // The view event alone: the app root announces the screen for a tab coming back.
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(true)])),
        ])
    }

    /// The reader has probably walked since they last looked, so a return reads again - but
    /// only the last eight days, the only ones a walk or a late Watch sync can still move, and
    /// puts them in place of what the history held for them. In place, too: nothing drops into
    /// its loading state, and the calendar stays on the month the reader left it on.
    @Test("a return on the same day reads the last eight days again and merges them in place")
    func returnOnTheSameDayMergesTheRecentDays() async {
        let recorder = RecordingAnalyticsProvider()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let history = Self.series(Array(repeating: 5_000, count: 12), endingOn: Self.expectedToday)
        // Yesterday synced late from a Watch, and today has been walked.
        let recent = Self.series([5_000, 5_000, 5_000, 5_000, 5_000, 5_000, 6_300, 7_400], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 7_400, dailyStepsResult: .success(recent))

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // A tab that has loaded today, with the reader on last month's calendar.
        initial.stepsAccess = .granted
        initial.stepHistory = history
        initial.today = Self.expectedToday
        initial.calendarMonthStart = lastMonth
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // No loading state and no move of the calendar: nothing changes on the way in but the tab
        // being in front again.
        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success) {
            $0.stepHistory = Array(history.prefix(4)) + recent
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.recentWindow])
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// A new day moves every card's window - the week, the periods Changes compares, the
    /// calendar's today - so a history that ends yesterday is read whole again rather than
    /// patched. Still in place: yesterday's history stays drawn until today's lands, with today
    /// read as nothing walked for that moment.
    @Test("a return on a new day reads the whole history again, in place")
    func returnOnANewDayReadsTheWholeHistory() async {
        let recorder = RecordingAnalyticsProvider()
        let yesterday = Self.day(-1)
        let stale = Self.series(Array(repeating: 5_000, count: 10), endingOn: yesterday)
        let fresh = Self.series(Array(repeating: 5_000, count: 10) + [3_300], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 3_300, dailyStepsResult: .success(fresh))

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.stepsAccess = .granted
        initial.stepHistory = stale
        initial.today = yesterday
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
            $0.today = Self.expectedToday
        }
        // Until the read lands, the week holds a today the history does not reach yet, read as
        // nothing walked.
        #expect(store.state.steps.days.first(where: \.isToday)?.steps == 0)
        #expect(!store.state.isLoadingSteps)

        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.historyLoaded.success) {
            $0.stepHistory = fresh
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.wholeWindow])
        #expect(store.state.steps.days.first(where: \.isToday)?.steps == 3_300)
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

        // The prompt's count is cleared for the new visit and set again by its impression, so no
        // net change there.
        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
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
        let history = Self.series([5_800], endingOn: Self.expectedToday)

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
                dailyStepsResult: .success(history)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
        await store.receive(\.reload) {
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - refreshStepsAccess - returning to the foreground

    /// The Connect prompt sends the reader to the Health app; they turn Steps on and come back
    /// to the tab, still showing the prompt, because it loaded before the trip. The return
    /// re-probes, and a flip reads the whole history again, even one read before the denial
    /// and running through today: it is a reload, and what it held was read without access.
    @Test("refreshStepsAccess while denied, steps now readable: reloads the whole history without re-announcing the tab")
    func refreshWhileDeniedReloadsOnceReadable() async {
        let recorder = RecordingAnalyticsProvider()
        let before = Self.series([0, 0, 0], endingOn: Self.expectedToday)
        let history = Self.series([6_200, 5_900, 5_800], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 5_000, dailyStepsResult: .success(history))

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        // What the first load left behind.
        initial.stepsAccess = .denied
        initial.stepHistory = before
        initial.today = Self.expectedToday
        initial.calendarMonthStart = Self.expectedMonthStart
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .readable)
        await store.receive(\.reload) {
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.wholeWindow])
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

    /// A tab whose load found the store locked holds no steps answer anywhere, so a return
    /// runs the whole load again rather than only the probe, and this time the answer is real.
    @Test("refreshStepsAccess while unavailable reloads the tab without re-announcing it")
    func refreshWhileUnavailableReloads() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series([5_800], endingOn: Self.expectedToday)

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
                dailyStepsResult: .success(history)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.reload) {
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.finish()
        // No `$screen: progress` and no `progress_viewed`: the tab never left the screen.
        #expect(await recorder.commands == [])
    }

    /// A return from the background is usually a return from a walk, so a tab with readable
    /// steps reads its recent days again - in place, as a return to the tab does.
    @Test("refreshStepsAccess while granted reads the recent days again in place")
    func refreshWhileGrantedMergesInPlace() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series(Array(repeating: 4_000, count: 9), endingOn: Self.expectedToday)
        let recent = Self.series([4_000, 4_000, 4_000, 4_000, 4_000, 4_000, 4_000, 7_400], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 7_400, dailyStepsResult: .success(recent))

        var initial = ProgressFeature.State()
        initial.stepsAccess = .granted
        initial.stepHistory = history
        initial.today = Self.expectedToday
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success) {
            $0.stepHistory = Array(history.prefix(1)) + recent
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.recentWindow])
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

    // MARK: - stepsDelivered - walking with the tab open

    /// HealthKit wrote steps while the reader was looking at the tab, so the days they landed
    /// on moved - and those are always recent. A delivery reads the last eight days, with no
    /// steps check first: a delivery is Health saying steps are readable.
    @Test("a step delivery reads the last eight days and merges them in")
    func stepDeliveryMergesTheRecentDays() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series(Array(repeating: 6_000, count: 10), endingOn: Self.expectedToday)
        let recent = Self.series([6_000, 6_000, 6_000, 6_000, 6_000, 6_000, 6_000, 8_150], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 8_150, dailyStepsResult: .success(recent))

        var initial = ProgressFeature.State()
        initial.stepsAccess = .granted
        initial.stepHistory = history
        initial.today = Self.expectedToday
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsDelivered)
        await store.receive(\.recentStepsLoaded.success) {
            $0.stepHistory = Array(history.prefix(2)) + recent
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.recentWindow])
        #expect(await recorder.commands == [])
    }

    /// A tab left open past midnight moves on with the reader: the first delivery of the new
    /// day moves `today`, and the history, which ends yesterday, is read whole.
    @Test("a step delivery on a new day moves the tab on and reads the whole history")
    func stepDeliveryOnANewDayReadsTheWholeHistory() async {
        let recorder = RecordingAnalyticsProvider()
        let yesterday = Self.day(-1)
        let stale = Self.series(Array(repeating: 6_000, count: 5), endingOn: yesterday)
        let fresh = Self.series(Array(repeating: 6_000, count: 5) + [400], endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 400, dailyStepsResult: .success(fresh))

        var initial = ProgressFeature.State()
        initial.stepsAccess = .granted
        initial.stepHistory = stale
        initial.today = yesterday
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsDelivered) {
            $0.today = Self.expectedToday
        }
        await store.receive(\.historyLoaded.success) {
            $0.stepHistory = fresh
        }

        await store.finish()
        #expect(health.dailyStepsWindows.value == [Self.wholeWindow])
        #expect(await recorder.commands == [])
    }

    /// A delivery only keeps a drawn history fresh. Before the tab has an answer, behind the
    /// prompt, on a locked store, or while a read of the whole history is on its way - which
    /// will hold the new steps anyway - it has nothing to add.
    @Test(
        "a step delivery reads nothing without a drawn history to keep fresh",
        arguments: [
            (ProgressFeature.StepsAccess.unknown, false),
            (.denied, false),
            (.unavailable, true),
            (.granted, true),
        ]
    )
    func stepDeliveryWithNothingToKeepFresh(access: ProgressFeature.StepsAccess, isLoading: Bool) async {
        var initial = ProgressFeature.State()
        initial.stepsAccess = access
        initial.isLoadingSteps = isLoading
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.stepsDelivered)
        await store.finish()
    }

    // MARK: - The merge

    /// The recent days replace what the history held for them - a late Watch sync can lower a
    /// day as well as raise it - and everything older stays as it was read.
    @Test("the merge puts the recent days in place of the history's and keeps the rest")
    func mergeReplacesTheRecentDays() {
        let history = Self.series([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], endingOn: Self.expectedToday)
        let recent = Self.series([70, 80, 90, 100], endingOn: Self.expectedToday)
        #expect(ProgressFeature.merge(recent, into: history) == Array(history.prefix(6)) + recent)
    }

    /// A read reaching a day the history does not hold yet adds it on the end, so the history
    /// still runs one entry a day, oldest first.
    @Test("a merge reaching past the history's last day adds the new day on the end")
    func mergeAddsANewDay() {
        let history = Self.series([1, 2, 3, 4], endingOn: Self.day(-1))
        let recent = Self.series([30, 40, 50], endingOn: Self.expectedToday)
        let merged = ProgressFeature.merge(recent, into: history)
        #expect(merged == Array(history.prefix(2)) + recent)
        #expect(merged.map(\.day) == (-4...0).map { Self.day($0) })
    }

    @Test("an empty read changes nothing")
    func mergeOfAnEmptyReadChangesNothing() {
        let history = Self.series([1, 2, 3], endingOn: Self.expectedToday)
        #expect(ProgressFeature.merge([], into: history) == history)
        #expect(ProgressFeature.merge([], into: []) == [])
    }

    // MARK: - Share

    /// Share posts the plan the tab draws, packed from its own cards: Your plan's goal and bar,
    /// Changes' since-start row, Goals met and this week, and Your companion's creature at today's
    /// stage in the colours it wears. A plan two weeks old: a week at about 4,300 a day before it,
    /// which set its first goal at 4,800, then walking that takes today's goal to 6,500 and the last
    /// seven days to 6,000 a day - 1,700 more than the week the plan was set from. Both tiers carry
    /// the same card, and the tier rides the event, as it does every event on the tab.
    @Test(
        "shareTapped posts the plan the tab draws, and tracks progress_share_tapped with the tier",
        arguments: [false, true]
    )
    func shareTappedPostsThePlan(isPremium: Bool) async throws {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.planState(Self.twoWeekPlan, startedOn: Self.day(-13))
        // Value-backed, for the reason `everyCardSlicesTheOneRead` gives.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        // A goldfish three days in, at 22,000 of its 40,000: the juvenile, in its morph.
        let tank = Self.companionTank(startedOn: -3, variantID: "shubunkin")
        initial.$currentTank = SharedReader(value: tank)
        initial.$lifetimeSteps = SharedReader(value: 22_000)
        initial.$galleryRecords = Shared(value: [])
        let goalsMet = try #require(initial.goalsMet)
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
            .progressSummary(ProgressShareData(
                goal: 6_500,
                rise: 1_700,
                bar: .fromStart(start: 4_800, target: 8_000, fraction: 0.53125),
                goalsMet: .init(
                    count: 7,
                    week: goalsMet.week.map {
                        .init(day: $0.day, fraction: $0.fraction, isMet: $0.isMet, isToday: $0.isToday)
                    }
                ),
                companion: .init(
                    name: "Goldie",
                    species: tank.companionSpecies,
                    stageIndex: 2,
                    variantID: "shubunkin"
                )
            )),
        ])
        // Every number the card carries is one the tab's cards draw.
        #expect(initial.plan.todayGoal == 6_500)
        #expect(initial.plan.barFraction == 0.53125)
        #expect(initial.changes.sincePlanStarted?.difference == 1_700)
        #expect(goalsMet.count == 7)
        #expect(initial.companion?.currentIndex == 2)
        #expect(await recorder.commands == [
            .track(.init(id: .progressShareTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// The first days of a plan, with no tank: the goal, and a bar with nothing along it yet. No
    /// rise - the plan is not a week old, so Changes has no since-start row - no Goals met before
    /// the first one, and no creature. The plan on its own is still worth posting.
    @Test("shareTapped on a plan's first day with no tank posts the goal and its bar alone")
    func shareTappedOnAPlansFirstDay() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 1_000], startedOn: Self.expectedToday)
        initial.$entitlement = Shared(value: .lifetime)
        initial.$currentTank = SharedReader(value: nil)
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
            .progressSummary(ProgressShareData(
                goal: 4_800,
                bar: .fromStart(start: 4_800, target: 8_000, fraction: 0)
            )),
        ])
        #expect(await recorder.commands == [
            .track(.init(id: .progressShareTapped, properties: [.isPremium: .bool(true)])),
        ])
    }

    /// Share is there only while the plan's cards draw the plan: with the Connect prompt up there
    /// is no plan to state, and while the read is on its way the numbers would be a starter goal
    /// that is not the reader's. The button is disabled then; a tap that lands anyway - one already
    /// on its way as the prompt went up - posts nothing and reports nothing.
    @Test(
        "shareTapped without a plan to post shares nothing and reports nothing",
        arguments: [
            (ProgressFeature.StepsAccess.denied, false),
            (.unknown, false),
            (.granted, true),
            (.unavailable, true),
        ]
    )
    func shareTappedWithoutAPlanSharesNothing(access: ProgressFeature.StepsAccess, isLoading: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 1_000], startedOn: Self.expectedToday)
        initial.$entitlement = Shared(value: .lifetime)
        initial.stepsAccess = access
        initial.isLoadingSteps = isLoading
        #expect(!initial.canShare)
        #expect(initial.shareData(from: initial.planHistory) == nil)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.sharingService = UnimplementedSharingService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.shareTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Share follows what the plan's cards draw, over every answer about steps: the plan, including
    /// over a store found locked on a return, which keeps what the tab drew.
    @Test(
        "Share is enabled exactly when the plan's cards draw the plan",
        arguments: [
            (ProgressFeature.StepsAccess.unknown, false, false),
            (.unknown, true, false),
            (.granted, true, false),
            (.granted, false, true),
            (.unavailable, true, false),
            (.unavailable, false, true),
            (.denied, false, false),
        ]
    )
    func canShareFollowsThePlanCards(access: ProgressFeature.StepsAccess, isLoading: Bool, expected: Bool) {
        var state = ProgressFeature.State()
        state.stepsAccess = access
        state.isLoadingSteps = isLoading
        #expect(state.canShare == expected)
        #expect(state.canShare == (state.planCards == .plan))
    }

    // MARK: - Connect-Health prompt

    /// The tier rides along because the tap and its impression share one payload, so the tap
    /// rate splits the way its denominator does.
    @Test(
        "connectAppleHealthTapped puts up the Health access guide and tracks progress_connect_health_tapped with the tier",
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

        await store.send(.connectAppleHealthTapped) {
            $0.showsHealthAccessGuide = true
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressConnectHealthTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    @Test(
        "the Health access guide's Go to Settings takes it down and tracks progress_health_guide_settings_tapped with the tier",
        arguments: [false, true]
    )
    func healthAccessGuideGoToSettingsTracks(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        // Value-backed for the reason `connectAppleHealthTappedTracks` gives.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        initial.stepsAccess = .denied
        initial.showsHealthAccessGuide = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.healthAccessGuideGoToSettingsTapped) {
            $0.showsHealthAccessGuide = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressHealthGuideSettingsTapped, properties: [.isPremium: .bool(isPremium)])),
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
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .failure(.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The reload racing a flip back to off.
        await store.send(.stepsAuthChecked(.notReadable)) {
            $0.isLoadingSteps = false
        }

        // Access came back, and the read that followed failed.
        await store.send(.stepsAuthChecked(.readable)) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.failure) {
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

    /// Every month is a slice of the one read, so moving to one reads nothing: it is on screen
    /// the moment it is chosen, with no loading state between.
    @Test("moving back a month shows that month's days from the history, and reads nothing")
    func calendarPreviousMonthReadsNothing() async {
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let april = [
            DayCount(day: DayKey(year: 2026, month: 4, day: 29), count: 6_100),
            DayCount(day: DayKey(year: 2026, month: 4, day: 30), count: 10_400),
        ]
        let may = [DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 9_400)]

        var initial = ProgressFeature.State()
        initial.stepHistory = april + may
        initial.calendarMonthStart = Self.expectedMonthStart
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        #expect(store.state.calendarSteps == may)

        await store.send(.calendarPreviousMonthTapped) {
            $0.calendarMonthStart = lastMonth
        }
        #expect(store.state.calendarSteps == april)

        await store.finish()
    }

    @Test("moving forward from a past month shows that month's days, and reads nothing")
    func calendarNextMonthFromAPastMonthReadsNothing() async {
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: Self.expectedMonthStart)
            ?? Self.expectedMonthStart
        let may = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 9_400),
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 11_800),
        ]

        var initial = ProgressFeature.State()
        initial.stepHistory = [DayCount(day: DayKey(year: 2026, month: 4, day: 30), count: 7_000)] + may
        initial.calendarMonthStart = lastMonth
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        // Forward onto the current month is allowed; only a step past it is not (the test
        // below).
        await store.send(.calendarNextMonthTapped) {
            $0.calendarMonthStart = Self.expectedMonthStart
        }
        #expect(store.state.calendarSteps == may)

        await store.finish()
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
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.calendarNextMonthTapped)
        await store.finish()
        #expect(store.state.calendarMonthStart == Self.expectedMonthStart)
    }

    // MARK: - Your steps' week

    /// The week menu moves Your steps to another week: a slice of the one read, so it reads
    /// nothing and is on screen the moment it is chosen. Each move reports the week it lands on,
    /// and nothing about the week's steps, which are Health's.
    @Test("picking a week moves Your steps there, reads nothing, and reports the week it lands on")
    func pickingAWeekMovesYourSteps() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.today = Self.expectedToday
        initial.stepHistory = Self.series(Array(repeating: 5_000, count: 28), endingOn: Self.expectedToday)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsWeekPicked(2)) {
            $0.stepsWeeksAgo = 2
        }
        #expect(store.state.steps.weeksAgo == 2)
        #expect(store.state.steps.days.map(\.day) == ProgressGoalsMet.week(of: Self.day(-14), calendar: .current))
        #expect(store.state.steps.headline == .dailyAverage(5_000))

        await store.send(.stepsWeekPicked(0)) {
            $0.stepsWeeksAgo = 0
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressStepsWeekChanged, properties: [.weeksAgo: .int(2)])),
            .track(.init(id: .progressStepsWeekChanged, properties: [.weeksAgo: .int(0)])),
        ])
    }

    /// Choosing the week already on show moves nothing, so it reports nothing either: the event
    /// counts moves to another week.
    @Test("picking the week already on show changes nothing and reports nothing")
    func pickingTheWeekOnShowReportsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        initial.stepsWeeksAgo = 1
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsWeekPicked(1))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The tab offers this week and the three before it; a week past those is held to the last, and
    /// reported as the week it landed on.
    @Test("a week past the four offered is held to the last of them")
    func pickingPastTheWeeksOfferedIsHeld() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ProgressFeature.State()) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsWeekPicked(9)) {
            $0.stepsWeeksAgo = 3
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressStepsWeekChanged, properties: [.weeksAgo: .int(3)])),
        ])
    }

    /// The first load puts Your steps back on this week, as it puts the calendar back on this
    /// month; a return to a tab already drawn keeps the week the reader left it on.
    @Test("the first load puts Your steps on this week, and a return keeps the week")
    func firstLoadPutsYourStepsOnThisWeek() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series(Array(repeating: 5_000, count: 21), endingOn: Self.expectedToday)
        let health = StubHealthKitService(lifetimeSteps: 5_000, dailyStepsResult: .success(history))

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: nil)
        // Left on two weeks ago before the tab was last torn down - or by a test that says so.
        initial.stepsWeeksAgo = 2
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
            $0.stepsWeeksAgo = 0
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.send(.stepsWeekPicked(1)) {
            $0.stepsWeeksAgo = 1
        }
        // A repeated arrival during this visit does not read or report again.
        await store.send(.tabReappeared)
        // A real return follows leaving the tab and keeps the selected week.
        await store.send(.tabDisappeared) {
            $0.isInFront = false
        }
        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success)

        await store.finish()
        #expect(store.state.stepsWeeksAgo == 1)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressStepsWeekChanged, properties: [.weeksAgo: .int(1)])),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// Changes needs the plan's first day for its last row, and nothing else: its periods are cut
    /// from the one read. A plan a week old is compared with the week it was set from.
    @Test("Changes from the one read: every period it can compare, and since the plan started")
    func changesFromTheOneRead() throws {
        // Three weeks at 4,300 a day, then the plan's first week at 5,500, and today.
        let values = Array(repeating: 4_300, count: 21) + Array(repeating: 5_500, count: 7) + [1_000]
        let state = Self.planState(values, startedOn: Self.day(-7))
        let changes = state.changes

        #expect(changes.rows.map(\.period) == [.days(7), .sincePlanStarted])
        let since = try #require(changes.sincePlanStarted)
        #expect(since.recentAverage == 5_500)
        #expect(since.earlierAverage == 4_300)
        #expect(since.direction == .up)
        // Before the plan's first day is known there is no row for it, and the rest stand.
        #expect(Self.planState(values, startedOn: nil).changes.rows.map(\.period) == [.days(7)])
    }

    // MARK: - Activity level

    /// Activity level needs the one read and nothing else: the last 30 whole days, and today's goal
    /// or the 8,000 the plan leads to. Not the plan's first day, which it never reads, so a start
    /// not yet seated changes nothing.
    @Test("Activity level from the one read: the last 30 whole days, and today's goal or 8,000")
    func activityLevelFromTheOneRead() throws {
        // Thirty days at 5,200 a day, and today's 1,000.
        let values = Array(repeating: 5_200, count: 30) + [1_000]
        let level = try #require(Self.planState(values, startedOn: Self.day(-14)).activityLevel)
        #expect(level.yourSteps == 5_200)
        #expect(level.planSteps == 8_000)
        #expect(level.headline == .takesYouTo(.moderate))
        #expect(Self.planState(values, startedOn: nil).activityLevel == level)

        // A week at 10,600 a day under the month sets today's goal at 11,100, past 8,000: the plan's
        // number, and a band above the reader's month.
        let rising = Array(repeating: 9_000, count: 23) + Array(repeating: 10_600, count: 7) + [0]
        let risingLevel = try #require(Self.planState(rising, startedOn: nil).activityLevel)
        #expect(risingLevel.planSteps == 11_100)
        #expect(risingLevel.headline == .takesYouTo(.high))
    }

    /// Fewer than three of the last thirty days with steps, and there is no card: a band from two
    /// days is a guess. Today does not count, however far it has got.
    @Test("fewer than three days with steps in the last 30: no Activity level")
    func activityLevelNeedsThreeDays() {
        #expect(Self.planState([6_000, 6_000, 9_000], startedOn: nil).activityLevel == nil)
        #expect(Self.planState([6_000, 6_000, 6_000, 0], startedOn: nil).activityLevel != nil)
        #expect(Self.planState([], startedOn: nil).activityLevel == nil)
    }

    /// The info button opens the sheet of bands, their ranges and their source, and reports the open
    /// with no properties at all: the reader's band is a measurement of them, read from Health. The
    /// sheet closes through the binding - its close button, or a swipe - which reports nothing.
    @Test("the info button opens Activity level's sheet and reports the open, with nothing about the reader")
    func activityLevelInfoOpensTheSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ProgressFeature.State()) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.activityLevelInfoTapped) {
            $0.showsActivityLevelInfo = true
        }
        await store.send(.binding(.set(\.showsActivityLevelInfo, false))) {
            $0.showsActivityLevelInfo = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressActivityLevelInfoOpened)),
        ])
    }

    /// A sheet the tab presents, for the case that closes whichever one is up.
    enum Sheet: CaseIterable, Sendable {
        case activityLevelInfo
        case healthAccessGuide
    }

    /// The hard gate shutting while the tab is on screen. The app root brings the Tank tab
    /// forward, since the paywall's cover goes up only over that tab, and the tab closes the
    /// sheet it has up, reporting nothing: nothing behind it is revealed.
    @Test("the hard gate shutting closes the sheet that is up and reports nothing", arguments: Sheet.allCases)
    func hardGateShutClosesTheSheet(sheet: Sheet) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ProgressFeature.State()
        switch sheet {
        case .activityLevelInfo: initial.showsActivityLevelInfo = true
        case .healthAccessGuide: initial.showsHealthAccessGuide = true
        }
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.hardGateShut) {
            $0.showsActivityLevelInfo = false
            $0.showsHealthAccessGuide = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - The plan

    /// The tab's plan and the tank's today's walk are set from the same steps, so they can never
    /// show two goals for today - whether the week before has enough in it to set one, or the
    /// reader's answer on the tour sets the starter goal instead.
    @Test(
        "the tab's plan sets today's goal exactly as the tank's walk does",
        arguments: [
            [4_300, 5_100, 4_800, 0, 5_600, 4_900, 5_200, 3_100],
            [0, 0, 0, 0, 0, 2_900, 3_300, 1_200],
        ]
    )
    func planHistoryMatchesTodaysWalk(values: [Int]) {
        var state = ProgressFeature.State()
        state.$onboardingProfile = SharedReader(value: OnboardingProfile(activity: .onFeet))
        state.today = Self.expectedToday
        // Six older days, then the week and today the tank reads.
        state.stepHistory = Self.series([9_000, 9_000, 9_000, 9_000, 9_000, 9_000] + values, endingOn: Self.expectedToday)

        let walk = DailyWalk(
            dailyCounts: Array(state.stepHistory.suffix(8)),
            today: Self.fixedNow,
            calendar: .current,
            activity: .onFeet
        )
        let plan = state.planHistory
        #expect(plan.activity == .onFeet)
        #expect(plan.goal(on: Self.expectedToday) == walk.goal)
        #expect(plan.steps(on: Self.expectedToday) == walk.steps)
        #expect(plan.isGoalMet(on: Self.expectedToday) == walk.isMet)

        // Your plan's number and pill are that same walk: the goal under the tank's steps bar,
        // and the time left beside it.
        state.$planStartedOn = SharedReader(value: Self.expectedToday)
        #expect(state.plan.walk == walk)
        #expect(state.plan.todayGoal == walk.goal)
    }

    // MARK: - Your plan and Plan progress

    /// A plan two weeks old, from a seeded series: a week at about 4,300 a day before it, which set
    /// its first goal at 4,800, then two weeks of walking more, which take today's goal to 6,500 -
    /// 1,700 of the 3,200 to 8,000, so 53% of the way - and 3,200 walked so far today, which leaves
    /// about 35 minutes. At 6,500 the plan reaches 8,000 in three weeks, which the dashed rise
    /// draws from today.
    @Test("the plan cards' numbers from a seeded series and the plan's first day")
    func planFromASeededSeriesAndItsStart() {
        let state = Self.planState(Self.twoWeekPlan, startedOn: Self.day(-13))
        let plan = state.plan

        #expect(plan.start == ProgressPlan.Start(day: Self.day(-13), goal: 4_800))
        #expect(plan.todayGoal == 6_500)
        #expect(plan.walk == DailyWalk(day: Self.expectedToday, steps: 3_200, goal: 6_500))
        #expect(plan.walk.minutesLeft == 35)
        #expect(plan.percentOfTheWay == 53)
        #expect(plan.barFraction == 0.53125)

        // The goal each day since the plan started, one point a day, today's last.
        #expect(plan.todayIndex == 13)
        #expect(plan.walked.map(\.day) == Array(0...13))
        #expect(plan.walked.map(\.steps) == [
            4_800, 4_900, 5_000, 5_100, 5_200, 5_300, 5_500, 5_700, 5_900, 6_000, 6_200, 6_400, 6_400, 6_500,
        ])

        // Where it goes from today: the plan page's rise, from today's goal.
        #expect(plan.daysToTarget == 21)
        #expect(plan.daysToTarget == WalkPlanProjection.daysToTarget(fromGoal: plan.todayGoal))
        #expect(plan.arrivalIndex == 34)
        #expect(plan.rise == [
            .init(day: 13, steps: 6_500), .init(day: 20, steps: 7_000),
            .init(day: 27, steps: 7_500), .init(day: 34, steps: 8_000),
        ])
    }

    /// The plan's first day is today: one point, the whole rise ahead of it, and none of the way
    /// walked yet - the reference's own day one.
    @Test("day one: one point, the rise from it, and 0% of the way")
    func planOnItsFirstDay() {
        let state = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 1_000], startedOn: Self.expectedToday)
        let plan = state.plan

        #expect(plan.start == ProgressPlan.Start(day: Self.expectedToday, goal: 4_800))
        #expect(plan.todayIndex == 0)
        #expect(plan.walked == [.init(day: 0, steps: 4_800)])
        #expect(plan.percentOfTheWay == 0)
        #expect(plan.barFraction == 0.0)
        #expect(plan.rise == WalkPlanProjection.curve(startingAt: 4_800))
        #expect(plan.arrivalIndex == 45)
    }

    /// A plan whose goal has reached 8,000 a day has arrived: all of the way, a full bar, and no
    /// rise left to draw - the sentence says it is already past the target. It started short of
    /// 8,000, so its bar is still the one from its start, not the scale.
    @Test("at 8,000 a day: 100% of the way, a full bar, and no rise")
    func planAtTheTarget() {
        let values = [
            4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300,
            9_000, 9_000, 9_000, 9_000, 9_000, 9_000, 9_000, 8_200,
        ]
        let plan = Self.planState(values, startedOn: Self.day(-7)).plan

        #expect(plan.start?.goal == 4_800)
        #expect(plan.todayGoal == 9_500)
        #expect(plan.percentOfTheWay == 100)
        #expect(plan.barFraction == 1.0)
        #expect(plan.daysToTarget == nil)
        #expect(plan.arrivalIndex == nil)
        #expect(plan.rise.isEmpty)
        #expect(!plan.walk.isMet)
        #expect(!plan.startedAtOrPastTarget)
    }

    /// A plan that started at 8,000 a day or more never had a way to go: no percentage for the
    /// pill, a bar with nothing left to fill - and Your plan draws today's goal against the target
    /// on the scale instead of that bar, which would read as a fall from the start to 8,000.
    @Test("a start already past 8,000: no percentage, a full bar, and the scale in its place")
    func planStartedPastTheTarget() {
        let values = [
            9_800, 9_600, 9_700, 9_900, 9_500, 9_800, 9_600,
            9_000, 9_200, 9_100, 8_900, 9_300, 9_000, 9_100, 4_000,
        ]
        let plan = Self.planState(values, startedOn: Self.day(-7)).plan

        #expect(plan.start?.goal == 10_200)
        #expect(plan.percentOfTheWay == nil)
        #expect(plan.barFraction == 1.0)
        #expect(plan.rise.isEmpty)
        #expect(plan.startedAtOrPastTarget)
    }

    /// A plan that started at exactly 8,000 a day had no way to go either: the scale, with the plan
    /// pointed at on the target.
    @Test("a start of exactly 8,000: the scale too")
    func planStartedAtTheTarget() {
        let plan = Self.planState([7_500, 7_500, 7_500, 7_500, 7_500, 7_500, 7_500, 1_000], startedOn: Self.expectedToday).plan

        #expect(plan.start?.goal == 8_000)
        #expect(plan.percentOfTheWay == nil)
        #expect(plan.startedAtOrPastTarget)
    }

    /// A goal that fell below where the plan started is at the start, not behind it: 0%, an empty
    /// bar, and the rise drawn from today's lower goal, never a gap back to the promise.
    @Test("a goal that fell below its start: 0%, an empty bar, and the rise from today")
    func planWhoseGoalFellBelowItsStart() {
        let values = [
            6_300, 6_300, 6_300, 6_300, 6_300, 6_300, 6_300,
            4_000, 4_000, 4_000, 4_000, 4_000, 4_000, 4_000, 2_000,
        ]
        let plan = Self.planState(values, startedOn: Self.day(-7)).plan

        #expect(plan.start?.goal == 6_800)
        #expect(plan.todayGoal == 4_500)
        #expect(plan.percentOfTheWay == 0)
        #expect(plan.barFraction == 0.0)
        #expect(plan.rise.first == WalkPlanProjection.Point(day: 7, steps: 4_500))
    }

    /// The first seconds of a first launch, before the launch restore has answered: the plan's
    /// first day is not seated yet. Today's goal, today's walk and the sentence need nothing
    /// else; the bar, the line and the percentage wait for the day.
    @Test("before the plan's first day is known: today's goal and the sentence, and nothing that needs the start")
    func planBeforeItsStartIsKnown() {
        let plan = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 1_000], startedOn: nil).plan

        #expect(plan.start == nil)
        #expect(plan.todayGoal == 4_800)
        #expect(plan.daysToTarget == 45)
        #expect(plan.walked.isEmpty)
        #expect(plan.percentOfTheWay == nil)
        #expect(plan.barFraction == nil)
        #expect(!plan.startedAtOrPastTarget)
    }

    /// A first day after today - a clock put back, or a flight west - is today, so the line never
    /// starts in the future.
    @Test("a first day after today is taken as today")
    func planStartAfterTodayIsToday() {
        let plan = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 1_000], startedOn: Self.day(2)).plan
        #expect(plan.start?.day == Self.expectedToday)
        #expect(plan.walked == [.init(day: 0, steps: 4_800)])
    }

    /// The two plan cards draw the Connect prompt without steps, their loading state until the
    /// read has landed, and the plan once it has - including over a store found locked on a
    /// return, which keeps what the tab drew.
    @Test(
        "what the plan cards draw, by steps access and the read",
        arguments: [
            (ProgressFeature.StepsAccess.unknown, false, ProgressFeature.PlanCards.waiting),
            (.unknown, true, .waiting),
            (.granted, true, .waiting),
            (.granted, false, .plan),
            (.unavailable, true, .waiting),
            (.unavailable, false, .plan),
            (.denied, false, .connectPrompt),
        ]
    )
    func planCardsFollowTheSteps(
        access: ProgressFeature.StepsAccess,
        isLoading: Bool,
        expected: ProgressFeature.PlanCards
    ) {
        var state = ProgressFeature.State()
        state.stepsAccess = access
        state.isLoadingSteps = isLoading
        #expect(state.planCards == expected)
    }

    /// "How we set it" opens and closes on the card and reports nothing, as on the plan page: the
    /// tab's events are its visits, its prompt and its share.
    @Test("How we set it opens and closes; not tracked")
    func howWeSetItOpensAndClosesUntracked() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ProgressFeature.State()) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.showsHowWeSetIt, true))) { $0.showsHowWeSetIt = true }
        await store.send(.binding(.set(\.showsHowWeSetIt, false))) { $0.showsHowWeSetIt = false }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Goals met

    /// Goals met is the plan's own count, from the tab's one read: a week at 4,300 a day, then a
    /// day that met its 4,800 the day before the plan started, the plan's first day meeting its
    /// 5,000, a day at 3,060 of its 5,100, and today at 2,500 of 5,000 so far. One goal met - the
    /// day before the plan is not counted - and today drawn as far as it has got.
    @Test("Goals met counts the goals met since the plan started, from the one read")
    func goalsMetFromTheOneRead() throws {
        let state = Self.planState(Self.goalsMetWalk(today: 2_500), startedOn: Self.day(-2))
        let goalsMet = try #require(state.goalsMet)

        #expect(goalsMet.count == 1)
        #expect(goalsMet.count == state.planHistory.goalsMet(from: Self.day(-2), through: Self.expectedToday))
        #expect(goalsMet.week.count == 7)
        #expect(goalsMet.week.filter(\.isToday).map(\.day) == [Self.expectedToday])
        #expect(goalsMet.week.first(where: \.isToday)?.status == .partway(0.5))

        // Today counts from the moment it is met.
        let met = try #require(Self.planState(Self.goalsMetWalk(today: 5_000), startedOn: Self.day(-2)).goalsMet)
        #expect(met.count == 2)
        #expect(met.week.first(where: \.isToday)?.status == .met)
    }

    /// Before the plan's first day is known - the first seconds of a first launch - there is
    /// nothing to count from: the card waits, and the calendar marks nothing.
    @Test("before the plan's first day is known, no count and no marks")
    func goalsMetWaitsForThePlansStart() {
        var state = Self.planState(Self.goalsMetWalk(today: 5_000), startedOn: nil)
        state.calendarMonthStart = Self.expectedMonthStart
        #expect(state.goalsMet == nil)
        #expect(state.calendarGoalsMet.isEmpty)
    }

    /// The activity calendar marks the days of its month that met their goal, from the plan's
    /// first day on: not the day before the plan, though it met its own goal, and today once it is
    /// met.
    @Test("the calendar marks the days that met their goal, from the plan's first day on")
    func calendarMarksTheGoalsMet() {
        var short = Self.planState(Self.goalsMetWalk(today: 2_500), startedOn: Self.day(-2))
        short.calendarMonthStart = Self.expectedMonthStart
        #expect(short.calendarGoalsMet == [Self.day(-2)])

        var met = Self.planState(Self.goalsMetWalk(today: 5_000), startedOn: Self.day(-2))
        met.calendarMonthStart = Self.expectedMonthStart
        #expect(met.calendarGoalsMet == [Self.day(-2), Self.expectedToday])

        // A plan started ten days back: every day since that met its goal is marked, three days
        // back among them.
        var older = Self.planState(Self.goalsMetWalk(today: 5_000), startedOn: Self.day(-10))
        older.calendarMonthStart = Self.expectedMonthStart
        #expect(older.calendarGoalsMet == [Self.day(-3), Self.day(-2), Self.expectedToday])
    }

    /// A month before the plan started, or one still to come, marks nothing.
    @Test("a month outside the plan marks nothing")
    func calendarMarksNothingOutsideThePlan() {
        let state = Self.planState(Self.goalsMetWalk(today: 5_000), startedOn: Self.day(-2))
        let calendar = Calendar.current
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: Self.expectedMonthStart) ?? Self.expectedMonthStart
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: Self.expectedMonthStart) ?? Self.expectedMonthStart
        for month in [lastMonth, nextMonth] {
            #expect(ProgressFeature.goalsMet(
                inMonthStarting: month,
                of: state.planHistory,
                from: Self.day(-2),
                through: Self.expectedToday
            ).isEmpty)
        }
    }

    // MARK: - Your companion

    /// With a tank running, the tab reads its days beside the history: from the moment the tank
    /// started - so its first day holds only what the tank saw - through today. Whole, since a tank
    /// runs for days rather than years, and kept with the tank it was read for.
    @Test("onLoad with a running tank reads the tank's own days beside the history")
    func onLoadReadsTheTanksDays() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.companionTank(startedOn: -2)
        let history = Self.series([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 6_000, 5_000, 3_000], endingOn: Self.expectedToday)
        let days = Self.series([2_500, 5_000, 3_000], endingOn: Self.expectedToday)
        let health = StubHealthKitService(
            lifetimeSteps: 10_500,
            dailyStepsResult: .success(history),
            companionStepsResult: .success(days)
        )

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: tank)
        initial.$lifetimeSteps = SharedReader(value: 10_500)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        #expect(store.state.companionCards == .waiting)
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }
        // The plan's cards draw now; the ladder waits for the tank's days.
        #expect(store.state.companionCards == .waiting)
        await store.receive(\.companionStepsLoaded) {
            $0.companionSteps = .init(tankID: tank.id, days: days)
        }

        await store.finish()
        #expect(store.state.companionCards == .plan)
        #expect(health.dailyStepsWindows.value == [Self.wholeWindow])
        #expect(health.companionWindows.value == [DateInterval(start: tank.startedAt, end: Self.expectedWindowEnd)])
        // No event of its own: the tab's view event is the visit, and the days never leave the
        // device.
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// The tank's days run from the moment it started through today; a completed tank's through
    /// the day it completed, since nothing after that dates a stage.
    @Test("the tank's days run from its start through today, or through the day it completed")
    func companionWindowRunsThroughTheLastDay() {
        let running = Self.companionTank(startedOn: -3)
        let window = ProgressFeature.companionWindow(for: running, now: Self.fixedNow)
        #expect(window.since == running.startedAt)
        #expect(window.to == Self.expectedWindowEnd)

        let completed = Self.companionTank(startedOn: -5, completedOn: -2)
        let completedWindow = ProgressFeature.companionWindow(for: completed, now: Self.fixedNow)
        #expect(completedWindow.since == completed.startedAt)
        // The start of the day after it completed.
        #expect(completedWindow.to == Self.dayStart(-1))
    }

    /// A return reads the tank's days again with the recent days, in place: the ladder keeps what
    /// it drew until the new days land.
    @Test("a return reads the tank's days again, in place")
    func returnReadsTheTanksDaysAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.companionTank(startedOn: -2)
        let history = Self.series(Array(repeating: 5_000, count: 12), endingOn: Self.expectedToday)
        let recent = Self.series([5_000, 5_000, 5_000, 5_000, 5_000, 5_000, 5_000, 7_400], endingOn: Self.expectedToday)
        let before = Self.series([2_500, 5_000, 5_000], endingOn: Self.expectedToday)
        let after = Self.series([2_500, 5_000, 7_400], endingOn: Self.expectedToday)
        let health = StubHealthKitService(
            lifetimeSteps: 14_900,
            dailyStepsResult: .success(recent),
            companionStepsResult: .success(after)
        )

        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: tank)
        initial.$lifetimeSteps = SharedReader(value: 14_900)
        initial.stepsAccess = .granted
        initial.stepHistory = history
        initial.today = Self.expectedToday
        initial.companionSteps = .init(tankID: tank.id, days: before)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
        await store.receive(\.stepsAuthChecked, .readable)
        #expect(store.state.companionCards == .plan)
        await store.receive(\.recentStepsLoaded.success) {
            $0.stepHistory = Array(history.prefix(4)) + recent
        }
        await store.receive(\.companionStepsLoaded) {
            $0.companionSteps = .init(tankID: tank.id, days: after)
        }

        await store.finish()
        #expect(health.companionWindows.value == [DateInterval(start: tank.startedAt, end: Self.expectedWindowEnd)])
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// A delivery with the tab in front moves the tank's count, so the ladder reads the days that
    /// moved with the history's.
    @Test("a step delivery reads the tank's days again")
    func stepDeliveryReadsTheTanksDaysAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.companionTank(startedOn: -1)
        let history = Self.series(Array(repeating: 5_000, count: 9), endingOn: Self.expectedToday)
        let recent = Self.series([5_000, 5_000, 5_000, 5_000, 5_000, 5_000, 5_000, 8_100], endingOn: Self.expectedToday)
        let after = Self.series([3_000, 8_100], endingOn: Self.expectedToday)
        let health = StubHealthKitService(
            lifetimeSteps: 11_100,
            dailyStepsResult: .success(recent),
            companionStepsResult: .success(after)
        )

        var initial = ProgressFeature.State()
        initial.$currentTank = SharedReader(value: tank)
        initial.$lifetimeSteps = SharedReader(value: 11_100)
        initial.stepsAccess = .granted
        initial.stepHistory = history
        initial.today = Self.expectedToday
        initial.companionSteps = .init(tankID: tank.id, days: Self.series([3_000, 5_000], endingOn: Self.expectedToday))
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsDelivered)
        await store.receive(\.recentStepsLoaded.success) {
            $0.stepHistory = Array(history.prefix(1)) + recent
        }
        await store.receive(\.companionStepsLoaded) {
            $0.companionSteps = .init(tankID: tank.id, days: after)
        }

        await store.finish()
        #expect(health.companionWindows.value.count == 1)
        #expect(await recorder.commands == [])
    }

    /// The tank's days are a read of the same steps as the history, so a failed read of them means
    /// what a failed history read means: no access, and the Connect prompt, counted once.
    @Test("a failed read of the tank's days falls back to the Connect prompt, as a failed history read does")
    func failedTankDaysReadFallsBackToThePrompt() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.companionTank(startedOn: -1)
        let history = Self.series([5_800, 4_100], endingOn: Self.expectedToday)
        let health = StubHealthKitService(
            lifetimeSteps: 6_000,
            dailyStepsResult: .success(history),
            companionStepsResult: .failure(.boom)
        )

        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: tank)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = health
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }
        await store.receive(\.companionStepsLoaded) {
            $0.stepsAccess = .denied
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        #expect(store.state.companionCards == .connectPrompt)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .progressConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// A read that could not open Health's store is the open question it is for the history: the
    /// ladder waits with the other cards rather than prompting.
    @Test("a read of the tank's days on a locked store waits with the history")
    func lockedTankDaysReadWaits() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.companionTank(startedOn: -1)
        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: tank)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsLocked: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.failure) {
            $0.stepsAccess = .unavailable
        }
        await store.receive(\.companionStepsLoaded)

        await store.finish()
        #expect(store.state.companionCards == .waiting)
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// Your companion draws the Connect prompt without steps, the plan's loading state while the
    /// read is on its way, and its ladder once the tank's own days have landed - its own tank's, not
    /// a tank's the tab read before this one was started.
    @Test(
        "what Your companion draws, by steps access, the read and the tank's own days",
        arguments: [
            (ProgressFeature.StepsAccess.granted, false, CompanionRead.thisTank, ProgressFeature.PlanCards.plan),
            (.granted, false, .notRead, .waiting),
            (.granted, false, .anotherTank, .waiting),
            (.granted, true, .thisTank, .waiting),
            (.unknown, false, .notRead, .waiting),
            (.unavailable, false, .thisTank, .plan),
            (.denied, false, .notRead, .connectPrompt),
        ]
    )
    func companionCardsFollowTheReads(
        access: ProgressFeature.StepsAccess,
        isLoading: Bool,
        read: CompanionRead,
        expected: ProgressFeature.PlanCards
    ) {
        let tank = Self.companionTank(startedOn: -1)
        var state = ProgressFeature.State()
        state.$currentTank = SharedReader(value: tank)
        state.stepsAccess = access
        state.isLoadingSteps = isLoading
        switch read {
        case .notRead:
            state.companionSteps = nil
        case .thisTank:
            state.companionSteps = .init(tankID: tank.id, days: [])
        case .anotherTank:
            state.companionSteps = .init(tankID: UUID(), days: [])
        }
        #expect(state.companionCards == expected)
    }

    /// The card from a seeded tank, its days and its live count: a goldfish three days in, the fry
    /// reached yesterday and ringed as today's stage, the juvenile tomorrow at today's goal, and the
    /// two stages after it still to come - all in the colour morph the creature wears.
    @Test("Your companion from a seeded tank: its stages dated, today's marked, the next with its day")
    func companionFromASeededTank() throws {
        // A week at 4,300 a day sets today's goal at 4,800; 3,000 walked so far leaves 1,800.
        var state = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 3_000], startedOn: Self.expectedToday)
        let tank = Self.companionTank(startedOn: -3, variantID: "shubunkin")
        state.$currentTank = SharedReader(value: tank)
        state.$lifetimeSteps = SharedReader(value: 14_100)
        state.$galleryRecords = Shared(value: [])
        // 2,500 of its first day, after it started; then 6,800, 11,100 - the fry - and 14,100.
        state.companionSteps = .init(
            tankID: tank.id,
            days: Self.series([2_500, 4_300, 4_300, 3_000], endingOn: Self.expectedToday)
        )
        let companion = try #require(state.companion)

        #expect(companion.name == "Goldie")
        #expect(companion.species.id == "goldfish")
        #expect(companion.variantID == "shubunkin")
        #expect(companion.currentIndex == 1)
        #expect(companion.currentStage.id == "fry")
        #expect(companion.daysToGrowUp == nil)
        #expect(companion.stages.map(\.status) == [
            .reached(Self.day(-3)),
            .reached(Self.day(-1)),
            // 5,900 short of the juvenile's 20,000: today's last 1,800, then 4,100 of tomorrow's
            // 4,800.
            .next(daysFromToday: 1),
            .later,
            .later,
        ])
        #expect(companion.stages.map(\.isCurrent) == [false, true, false, false, false])
        #expect(state.companionCards == .plan)
    }

    /// The next stage's day is the tank's own projection, which names none more than a week out: a
    /// third tank's octopus, nothing walked yet, and a goal of 1,000 a day is weeks from its first
    /// line at 30,000.
    @Test("a next stage more than a week out carries no day")
    func nextStageTooFarOutCarriesNoDay() throws {
        var state = Self.planState([400, 400, 400, 400, 400, 400, 400, 0], startedOn: Self.expectedToday)
        let tank = Self.companionTank("octopus", ordinal: 3, startedOn: 0)
        state.$currentTank = SharedReader(value: tank)
        state.$lifetimeSteps = SharedReader(value: 0)
        state.companionSteps = .init(tankID: tank.id, days: Self.series([0], endingOn: Self.expectedToday))
        let companion = try #require(state.companion)

        #expect(companion.stages.map(\.status) == [.reached(Self.expectedToday), .next(daysFromToday: nil), .later])
    }

    /// A completed tank, waiting for "Start a new tank": every stage dated, the last its bar reaches
    /// ringed, and the days it took the completed screen's own number - its archived record's when
    /// the gallery holds it, and otherwise counted the way that screen counts without one.
    @Test("a completed tank: every stage dated, and the completed screen's own number of days", arguments: [true, false])
    func companionOfACompletedTank(archived: Bool) throws {
        var state = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 3_000], startedOn: Self.expectedToday)
        let tank = Self.companionTank(startedOn: -5, completedOn: -1)
        state.$currentTank = SharedReader(value: tank)
        // Whatever the count says now, a completed tank reached every stage its bar reaches.
        state.$lifetimeSteps = SharedReader(value: 3_000)
        state.companionSteps = .init(
            tankID: tank.id,
            days: Self.series([6_000, 9_000, 10_000, 10_000, 6_000], endingOn: Self.day(-1))
        )
        // Six days on the record, where counting gives five, so which one the card says tells whose
        // number it is.
        state.$galleryRecords = Shared(value: archived ? [Self.record(for: tank, daysToComplete: 6)] : [])
        let companion = try #require(state.companion)

        #expect(companion.currentIndex == 4)
        #expect(companion.stages.map(\.status) == [
            .reached(Self.day(-5)),
            .reached(Self.day(-4)),
            .reached(Self.day(-3)),
            .reached(Self.day(-2)),
            .reached(Self.day(-1)),
        ])
        #expect(companion.stages.map(\.isCurrent) == [false, false, false, false, true])
        #expect(companion.daysToGrowUp == (archived ? 6 : 5))
    }

    /// Days read for a tank that is no longer the running one describe nothing on it: the ladder
    /// waits for its own, with today's stage from the tank's count and no day under any stage.
    @Test("days read for another tank are not this one's: the ladder waits for its own")
    func daysOfAnotherTankWait() throws {
        var state = Self.planState([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 3_000], startedOn: Self.expectedToday)
        let tank = Self.companionTank(startedOn: -1)
        state.$currentTank = SharedReader(value: tank)
        state.$lifetimeSteps = SharedReader(value: 12_000)
        state.companionSteps = .init(tankID: UUID(), days: Self.series([30_000, 30_000], endingOn: Self.expectedToday))
        let companion = try #require(state.companion)

        #expect(state.companionCards == .waiting)
        #expect(companion.currentIndex == 1)
        #expect(companion.stages.map(\.status) == [
            .reached(nil),
            .reached(nil),
            // 8,000 short of the juvenile: today's last 1,800, then two days of 4,800.
            .next(daysFromToday: 2),
            .later,
            .later,
        ])
    }

    // MARK: - Personal bests

    /// Best day, best seven days running and best calendar month, from the history. Eight days
    /// in May: the best day is 18,000 on the 17th, the best week the 12th to the 18th, and the
    /// best month all of May. None is new: eight days are far short of the 28 with steps a record
    /// needs before it (`ProgressPersonalBestsTests`).
    @Test("the bests are the history's best day, week and month")
    func bestsComeFromTheHistory() {
        let today = DayKey(year: 2026, month: 5, day: 19)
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
        let bests = MetricBests(
            bestDay: PersonalBest(value: 18_000, day: DayKey(year: 2026, month: 5, day: 17)),
            bestWeek: PersonalBest(value: 84_000, day: DayKey(year: 2026, month: 5, day: 12)),
            bestMonth: PersonalBest(value: 94_500, day: DayKey(year: 2026, month: 5, day: 1))
        )
        #expect(ProgressFeature.metricBests(from: days, today: today, calendar: .current) == bests)

        var state = ProgressFeature.State()
        state.stepHistory = days
        state.today = today
        #expect(state.stepsBests == bests)
    }

    /// The card's tags are worked out against the tab's own today, the day its cards count from:
    /// a best day set yesterday is new, and the same history on a today eight days after it - a
    /// return on a new day, before its read has landed - no longer is.
    @Test("the tab's bests are new against its own today")
    func bestsAreNewAgainstTheTabsToday() {
        var values = Array(repeating: 5_000, count: 40)
        values[values.count - 2] = 12_000
        var state = ProgressFeature.State()
        state.stepHistory = Self.series(values, endingOn: Self.expectedToday)
        state.today = Self.expectedToday

        #expect(state.stepsBests.bestDay == PersonalBest(value: 12_000, day: Self.day(-1)))
        #expect(state.stepsBests.isNew(.day))

        state.today = Self.day(7)
        #expect(!state.stepsBests.isNew(.day))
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
        let today = DayKey(year: 2026, month: 5, day: 19)
        #expect(ProgressFeature.metricBests(from: [], today: today, calendar: .current) == .empty)
        let idle = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 18), count: 0),
            DayCount(day: DayKey(year: 2026, month: 5, day: 19), count: 0),
        ]
        #expect(ProgressFeature.metricBests(from: idle, today: today, calendar: .current) == .empty)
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

    // MARK: - How far down the tab

    /// The ids are what PostHog groups by, so they are frozen, and the order is the tab's, which a
    /// card's position is read from.
    @Test("the cards' ids are the wire ids, in the order the tab draws them")
    func cardIdsAreTheWireIds() {
        #expect(ProgressCard.allCases.map(\.rawValue) == [
            "goals_met", "your_plan", "plan_progress", "your_companion", "your_steps",
            "changes", "activity_level", "activity_calendar", "personal_bests", "tank_records",
        ])
    }

    /// A card's position counts among the cards drawn, and three are drawn only sometimes: Your
    /// companion with a tank, Changes and Activity level over the plan and with something to say.
    @Test("the cards drawn, with and without the ones drawn only sometimes")
    func drawnCardsFollowTheConditions() {
        let all = ProgressCard.allCases
        // A plan two weeks old: a week to compare, and a band to place.
        #expect(Self.depthState(withTank: true).drawnCards == all)
        #expect(Self.depthState(withTank: false).drawnCards == all.filter { $0 != .yourCompanion })

        // The history on its way: the plan's cards wait, and neither of its two extra ones is drawn.
        var loading = Self.depthState(withTank: true)
        loading.isLoadingSteps = true
        #expect(loading.drawnCards == [
            .goalsMet, .yourPlan, .planProgress, .yourCompanion, .yourSteps,
            .activityCalendar, .personalBests, .tankRecords,
        ])

        // The Connect prompt in place of the plan's numbers, and no tank.
        var prompt = Self.depthState(withTank: false)
        prompt.stepsAccess = .denied
        #expect(prompt.drawnCards == [
            .goalsMet, .yourPlan, .planProgress, .yourSteps,
            .activityCalendar, .personalBests, .tankRecords,
        ])

        // Four days walked: no week before them to compare, but a band to place from.
        let short = Self.planState([6_000, 6_000, 6_000, 6_000, 1_000], startedOn: nil)
        short.$currentTank = SharedReader(value: nil)
        #expect(short.drawnCards == [
            .goalsMet, .yourPlan, .planProgress, .yourSteps,
            .activityLevel, .activityCalendar, .personalBests, .tankRecords,
        ])
    }

    /// Half on screen counts, once a visit: the scroll view says both ways, and a card that goes
    /// off and comes back on in the same visit was reached once. Its position is its place among
    /// the cards drawn - Changes is fifth with no tank above it.
    @Test("a card reports the first time it is half on screen in a visit, and not again")
    func aCardReportsOncePerVisit() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.depthState(withTank: false)
        // A visit under way.
        initial.isInFront = true
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.cardVisibilityChanged(.goalsMet, isVisible: true)) {
            $0.visibleCards = [.goalsMet]
            $0.reportedCards = [.goalsMet]
        }
        await store.send(.cardVisibilityChanged(.changes, isVisible: true)) {
            $0.visibleCards = [.goalsMet, .changes]
            $0.reportedCards = [.goalsMet, .changes]
        }
        // Scrolled off, and back.
        await store.send(.cardVisibilityChanged(.goalsMet, isVisible: false)) {
            $0.visibleCards = [.changes]
        }
        await store.send(.cardVisibilityChanged(.goalsMet, isVisible: true)) {
            $0.visibleCards = [.goalsMet, .changes]
        }

        await store.finish()
        #expect(await recorder.commands == [
            Self.cardViewed(.goalsMet, position: 1),
            Self.cardViewed(.changes, position: 5),
        ])
    }

    /// The first load is `.task`-backed, so the cards at the top can say they are on screen before
    /// it arrives. They count for the first visit, after it.
    @Test("the cards on screen before the first load arrives count for the first visit")
    func theFirstLoadCountsTheCardsAlreadyOnScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series(Self.twoWeekPlan, endingOn: Self.expectedToday)
        let initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: nil)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsResult: .success(history))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Before the tab is in front, nothing reports: the cards wait.
        await store.send(.cardVisibilityChanged(.goalsMet, isVisible: true)) {
            $0.visibleCards = [.goalsMet]
        }
        await store.send(.cardVisibilityChanged(.yourPlan, isVisible: true)) {
            $0.visibleCards = [.goalsMet, .yourPlan]
        }
        await store.send(.onLoad) {
            $0.didLoad = true
            $0.isInFront = true
            $0.reportedCards = [.goalsMet, .yourPlan]
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
            $0.isLoadingSteps = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.progress),
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            Self.cardViewed(.goalsMet, position: 1),
            Self.cardViewed(.yourPlan, position: 2),
        ])
    }

    /// A return is a new visit, and the cards on screen when the reader left are on screen when they
    /// come back: they count for it at once, whether or not the scroll view says so again - and
    /// when it does, nothing reports twice. Every card is drawn here, so Changes is sixth.
    @Test("a return reports the cards on screen again, as a new visit")
    func aReturnReportsTheCardsOnScreenAgain() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.depthState(withTank: true)
        // Left in the middle of the tab, where the last visit counted these two.
        initial.visibleCards = [.changes, .activityLevel]
        initial.reportedCards = [.changes, .activityLevel]
        initial.companionSteps = .init(tankID: Self.companionTankID, days: Self.depthCompanionDays)
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = Self.depthHealth
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
        }
        // The recent days read again, and the tank's, as every return reads them: the same days.
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success)
        await store.receive(\.companionStepsLoaded)

        // The scroll view saying so again reports nothing more; a card further down still counts.
        await store.send(.cardVisibilityChanged(.changes, isVisible: true))
        await store.send(.cardVisibilityChanged(.activityCalendar, isVisible: true)) {
            $0.visibleCards = [.changes, .activityLevel, .activityCalendar]
            $0.reportedCards = [.changes, .activityLevel, .activityCalendar]
        }

        await store.finish()
        // The visit, then the cards it starts with in the order they are drawn.
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            Self.cardViewed(.changes, position: 6),
            Self.cardViewed(.activityLevel, position: 7),
            Self.cardViewed(.activityCalendar, position: 8),
        ])
    }

    /// `onScrollVisibilityChange` measures against the scroll view, not the screen, so cards move
    /// with nobody looking when a read lands while another tab is up. What turns visible then waits
    /// for the next visit, and reports with it - after its `progress_viewed`, never before.
    @Test("a card that turns visible while the tab is away reports on the next visit, and not before")
    func aCardTurningVisibleWhileAwayWaitsForTheNextVisit() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.depthState(withTank: false)
        // A visit under way at the top of the tab.
        initial.isInFront = true
        initial.visibleCards = [.goalsMet, .yourPlan]
        initial.reportedCards = [.goalsMet, .yourPlan]
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = Self.depthHealth
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabDisappeared) {
            $0.isInFront = false
        }
        // Away: Your plan pushed off, and Plan progress brought on.
        await store.send(.cardVisibilityChanged(.yourPlan, isVisible: false)) {
            $0.visibleCards = [.goalsMet]
        }
        await store.send(.cardVisibilityChanged(.planProgress, isVisible: true)) {
            $0.visibleCards = [.goalsMet, .planProgress]
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
            $0.reportedCards = [.goalsMet, .planProgress]
        }
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success)

        await store.finish()
        // Asserted by the order of the whole list rather than by reading the recorder while away,
        // which would race the analytics effect and pass for the wrong reason.
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            Self.cardViewed(.goalsMet, position: 1),
            Self.cardViewed(.planProgress, position: 3),
        ])
    }

    /// A card that stopped being drawn while the tab was away - the tank gone, so no Your companion -
    /// is not on screen, whatever the scroll view last said: a card says nothing on its way out. The
    /// return leaves it out and forgets it, and the card after it takes its place.
    @Test("a return leaves out a card no longer drawn")
    func aReturnLeavesOutACardNoLongerDrawn() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.depthState(withTank: false)
        initial.visibleCards = [.yourCompanion, .yourSteps]
        initial.reportedCards = [.yourCompanion, .yourSteps]
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = Self.depthHealth
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.tabReappeared) {
            $0.isInFront = true
            $0.visibleCards = [.yourSteps]
            $0.reportedCards = [.yourSteps]
        }
        await store.receive(\.stepsAuthChecked, .readable)
        await store.receive(\.recentStepsLoaded.success)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .progressViewed, properties: [.isPremium: .bool(false)])),
            Self.cardViewed(.yourSteps, position: 4),
        ])
    }

    /// A reload reads the whole history again inside the visit it happens in, so it starts none: a
    /// return to the foreground that finds a locked load behind it reloads with the reader on
    /// another tab, and reports nothing for the cards.
    @Test("a reload is not a visit: the tab stays away and no card reports")
    func aReloadStartsNoVisit() async {
        let recorder = RecordingAnalyticsProvider()
        let history = Self.series(Self.twoWeekPlan, endingOn: Self.expectedToday)
        var initial = ProgressFeature.State()
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.$currentTank = SharedReader(value: nil)
        // What a load on a locked store left behind, with the reader since gone to another tab.
        initial.stepsAccess = .unavailable
        initial.isLoadingSteps = true
        initial.visibleCards = [.goalsMet]
        let store = TestStore(initialState: initial) {
            ProgressFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsResult: .success(history))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.reload) {
            $0.today = Self.expectedToday
            $0.calendarMonthStart = Self.expectedMonthStart
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.historyLoaded.success) {
            $0.isLoadingSteps = false
            $0.stepHistory = history
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The event says which card was reached, where it sat and the standing tier, and nothing the
    /// card says: every number on the tab is a Health measurement of the reader. Checked for every
    /// card of a tab full of them, in both tiers.
    @Test("the depth event names the card, its place and the tier, and nothing from Health", arguments: [false, true])
    func theDepthEventCarriesNothingFromHealth(isPremium: Bool) {
        let state = Self.depthState(withTank: true)
        // Value-backed, since the cases of a parameterized test share one dependency cache.
        state.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        for (index, card) in state.drawnCards.enumerated() {
            let command = ProgressFeature.cardViewedCommand(card, position: index + 1, state: state)
            guard case let .track(event) = command else {
                Issue.record("\(card.rawValue) is not a tracked event")
                continue
            }
            #expect(event.id == .progressCardViewed)
            #expect(event.properties == [
                .progressCard: .string(card.rawValue),
                .position: .int(index + 1),
                .isPremium: .bool(isPremium),
            ])
        }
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

    /// Where a read that runs through today ends at `fixedNow`, exclusive: the start of tomorrow.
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

    /// The window a read of the whole history asks for at `fixedNow`.
    fileprivate static var wholeWindow: DateInterval {
        let window = ProgressFeature.allTimeWindow(now: fixedNow)
        return DateInterval(start: window.from, end: window.to)
    }

    /// The window a read of the recent days asks for at `fixedNow`: the week before today,
    /// and today.
    fileprivate static var recentWindow: DateInterval {
        let window = ProgressFeature.recentWindow(now: fixedNow)
        return DateInterval(start: window.from, end: window.to)
    }

    /// The day `offset` days from today.
    fileprivate static func day(_ offset: Int) -> DayKey {
        DayKey(Calendar.current.date(byAdding: .day, value: offset, to: todayStart) ?? todayStart, calendar: .current)
    }

    /// A tab that has read `values`, one a day ending today, for a plan that started on
    /// `startedOn` (`nil`: not known yet), with no answer about how active the reader's days are.
    /// Value-backed, since the cases of a parameterized test share one dependency cache.
    fileprivate static func planState(_ values: [Int], startedOn: DayKey?) -> ProgressFeature.State {
        var state = ProgressFeature.State()
        state.$onboardingProfile = SharedReader(value: OnboardingProfile())
        state.$planStartedOn = SharedReader(value: startedOn)
        state.today = expectedToday
        state.stepsAccess = .granted
        state.stepHistory = series(values, endingOn: expectedToday)
        return state
    }

    /// The start of the day `offset` days from today.
    fileprivate static func dayStart(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: todayStart) ?? todayStart
    }

    /// A tank of `speciesID` named Goldie - a first tank's goldfish unless a case says otherwise,
    /// its lines at 10,000, 20,000, 30,000 and 40,000 steps - started at nine in the morning
    /// `startedOn` days from today, and completed at six in the evening `completedOn` days from today
    /// when that is given. One id throughout, so a case's days are this tank's.
    fileprivate static func companionTank(
        _ speciesID: String = "goldfish",
        ordinal: Int = 1,
        startedOn: Int,
        completedOn: Int? = nil,
        variantID: String? = nil
    ) -> Tank {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let calendar = Calendar.current
        let startedAt = calendar.date(byAdding: .hour, value: 9, to: dayStart(startedOn)) ?? dayStart(startedOn)
        let completedAt = completedOn.map { calendar.date(byAdding: .hour, value: 18, to: dayStart($0)) ?? dayStart($0) }
        return Tank(
            id: companionTankID,
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            companionName: "Goldie",
            completedAt: completedAt,
            variantID: variantID
        )
    }

    fileprivate static let companionTankID = UUID(uuidString: "C0DE0000-0000-0000-0000-000000000005")!

    /// The record a completed `tank` archived, saying it took `daysToComplete` days.
    fileprivate static func record(for tank: Tank, daysToComplete: Int) -> GalleryRecord {
        GalleryRecord(
            tankID: tank.id,
            tankOrdinal: tank.tankOrdinal,
            creatureName: tank.companionName,
            species: tank.companionSpecies,
            theme: tank.companionSpecies.theme,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? tank.startedAt,
            daysToComplete: daysToComplete,
            totalSteps: 41_000,
            seed: 1
        )
    }

    /// Twenty-one days to today for a plan two weeks old, oldest first: a week at about 4,300 a day
    /// before it, which set its first goal at 4,800 (`day(-13)`), then two weeks of walking more,
    /// which take today's goal to 6,500, and 3,200 walked so far today.
    fileprivate static let twoWeekPlan = [
        4_300, 4_200, 0, 4_400, 4_300, 4_300, 4_200,
        4_800, 5_100, 4_900, 5_300, 0, 5_600, 5_400,
        5_800, 6_100, 5_900, 6_400, 6_200, 6_300, 3_200,
    ]

    /// A tab that has read `twoWeekPlan`, on the free tier: a plan two weeks old, which gives Changes
    /// a week to compare and Activity level a band, so every card is drawn - ten with a tank running
    /// for Your companion, nine without one. Not in front: a tab the reader has left.
    fileprivate static func depthState(withTank: Bool) -> ProgressFeature.State {
        let state = planState(twoWeekPlan, startedOn: day(-13))
        state.$entitlement = Shared(value: .notSubscribed)
        state.$currentTank = SharedReader(value: withTank ? companionTank(startedOn: -2) : nil)
        state.$lifetimeSteps = SharedReader(value: withTank ? 10_700 : 0)
        state.$galleryRecords = Shared(value: [])
        return state
    }

    /// The days of `depthState`'s tank, from the morning it started.
    fileprivate static var depthCompanionDays: [DayCount] {
        series([2_500, 5_000, 3_200], endingOn: expectedToday)
    }

    /// What a return reads on `depthState`'s tab: its history's last eight days, and its tank's days,
    /// both as the tab already holds them - so the reads run and change nothing.
    fileprivate static var depthHealth: StubHealthKitService {
        StubHealthKitService(
            lifetimeSteps: 10_700,
            dailyStepsResult: .success(Array(series(twoWeekPlan, endingOn: expectedToday).suffix(8))),
            companionStepsResult: .success(depthCompanionDays)
        )
    }

    /// `progress_card_viewed` for `card` at `position`, on the free tier.
    fileprivate static func cardViewed(_ card: ProgressCard, position: Int) -> AnalyticsCommand {
        .track(.init(
            id: .progressCardViewed,
            properties: [
                .progressCard: .string(card.rawValue),
                .position: .int(position),
                .isPremium: .bool(false),
            ]
        ))
    }

    /// Eleven days to today for Goals met, oldest first: a week at 4,300 a day, which sets a goal of
    /// 4,800; 6,000 against it three days back; 5,000 against 5,000 two days back; 3,060 against
    /// 5,100 yesterday; and `today`'s steps against today's 5,000.
    fileprivate static func goalsMetWalk(today: Int) -> [Int] {
        Array(repeating: 4_300, count: 7) + [6_000, 5_000, 3_060, today]
    }

    /// One entry a day, oldest first, the last one on `last`: the shape one read of
    /// `HealthKitService.dailySteps(from:to:)` returns.
    fileprivate static func series(_ counts: [Int], endingOn last: DayKey) -> [DayCount] {
        let calendar = Calendar.current
        let lastStart = last.start(in: calendar) ?? todayStart
        return counts.enumerated().map { offset, count in
            let date = calendar.date(byAdding: .day, value: offset - (counts.count - 1), to: lastStart) ?? lastStart
            return DayCount(day: DayKey(date, calendar: calendar), count: count)
        }
    }
}

/// Which of a running tank's reads a case of Your companion's content has landed.
enum CompanionRead: Sendable {
    /// None yet: the first load, or a tank never read.
    case notRead
    /// The running tank's own days.
    case thisTank
    /// Days read for a tank that is no longer the one running.
    case anotherTank
}

// MARK: - Stub dependencies

private struct StubHealthKitService: HealthKitService {

    let lifetimeSteps: Int
    let dailyStepsResult: Result<[DayCount], StubError>
    /// What a read of the running tank's days answers.
    let companionStepsResult: Result<[DayCount], StubError>
    /// The access probe fails the way a read does on a locked device.
    let probeLocked: Bool
    /// Every daily-steps read fails that way - the store locking between probe and read.
    let dailyStepsLocked: Bool
    /// Every daily-steps window asked for, in order: what a case needs is whether the tab read
    /// its whole history or only the recent days, and how many times.
    let dailyStepsWindows = LockIsolated<[DateInterval]>([])
    /// Every read of a tank's days, in order: from the moment the tank started to the end of its
    /// last day.
    let companionWindows = LockIsolated<[DateInterval]>([])

    init(
        lifetimeSteps: Int = 0,
        dailyStepsResult: Result<[DayCount], StubError> = .success([]),
        companionStepsResult: Result<[DayCount], StubError> = .success([]),
        probeLocked: Bool = false,
        dailyStepsLocked: Bool = false
    ) {
        self.lifetimeSteps = lifetimeSteps
        self.dailyStepsResult = dailyStepsResult
        self.companionStepsResult = companionStepsResult
        self.probeLocked = probeLocked
        self.dailyStepsLocked = dailyStepsLocked
    }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        dailyStepsWindows.withValue { $0.append(DateInterval(start: from, end: to)) }
        if dailyStepsLocked { throw HKError(.errorDatabaseInaccessible) }
        switch dailyStepsResult {
        case .success(let counts): return counts
        case .failure(let error): throw error
        }
    }

    func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        companionWindows.withValue { $0.append(DateInterval(start: start, end: to)) }
        if dailyStepsLocked { throw HKError(.errorDatabaseInaccessible) }
        switch companionStepsResult {
        case .success(let counts): return counts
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
