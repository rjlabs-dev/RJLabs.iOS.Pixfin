import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
// For `HKError`: the locked-device cases throw the real error a read fails with there.
import HealthKit
import Models
import Paywall
import SharedUI
import Testing

@testable import Stats

@MainActor
struct StatsFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad — happy path (steps granted, both loads succeed)

    @Test("onLoad with steps granted: window math, both metrics populate, screen event recorded")
    func onLoadGrantedBothSucceed() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let expectedWindowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        let expectedWindowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let stepsCounts = [
            DayCount(day: DayKey(expectedWindowStart, calendar: calendar), count: 4_200),
            DayCount(day: DayKey(todayStart,          calendar: calendar), count: 5_800),
        ]
        let waterCounts = [
            DayCount(day: DayKey(expectedWindowStart, calendar: calendar), count: 2),
            DayCount(day: DayKey(todayStart,          calendar: calendar), count: 3),
        ]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.hydrationRepository = StubHydrationRepository(
                dailyCountsResult: .success(waterCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = expectedWindowStart
            $0.windowEnd = expectedWindowEnd
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad — water-write off but steps readable (connected)

    @Test("onLoad with water-write off but steps readable: connected via lifetime steps, chart shown")
    func onLoadConnectedViaLifetimeSteps() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let expectedWindowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let expectedWindowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        let stepsCounts = [
            DayCount(day: DayKey(todayStart, calendar: calendar), count: 6_000),
        ]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            // The reported bug: steps-read granted, water-write OFF. Stats gates
            // on hasReadableSteps(), which sees the readable lifetime steps and
            // resolves to granted regardless of the water-write permission.
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: false,
                lifetimeSteps: 12_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = expectedWindowStart
            $0.windowEnd = expectedWindowEnd
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad — steps denied, water still loads

    @Test("onLoad with water-write on but steps not readable: stepsAccess.denied (water-write is not steps access)")
    func onLoadWaterWriteOnButStepsNotReadable() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let expectedWindowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        let expectedWindowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let waterCounts = [
            DayCount(day: DayKey(todayStart, calendar: calendar), count: 1),
        ]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                // The reported bug: water-write ON but steps NOT readable
                // (lifetimeSteps 0). Stats gates on stepsReadAccess(), not the
                // write proxy, so the steps card shows the Connect prompt and
                // dailyStepsResult is never reached.
                isAuthorizedResult: true,
                lifetimeSteps: 0,
                dailyStepsResult: .success([])
            )
            $0.hydrationRepository = StubHydrationRepository(
                dailyCountsResult: .success(waterCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = expectedWindowStart
            $0.windowEnd = expectedWindowEnd
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .notReadable) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }

        await store.finish()
        let recorded = await recorder.commands
        // The prompt's impression comes from the answer that puts it up, behind the load's own
        // report: `stats_viewed` went out while the steps check was still in flight, so it
        // could never have said the prompt was showing.
        #expect(recorded == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad - Health's store locked

    /// A read that could not open Health's store answered nothing about the permission, so the
    /// steps half must not claim it is off. It keeps its loading state - neither a chart it has
    /// no data for nor a prompt it has no reason for - and water loads as always.
    @Test("onLoad on a locked device: no Connect prompt, the steps half keeps waiting")
    func onLoadWithHealthLockedWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let waterCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 2)]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, probeLocked: true)
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success(waterCounts))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            $0.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .unknown) {
            // Not `.denied`, and `isLoadingSteps` stays set: the exhaustive store fails on
            // either. No weekly fetch follows, since there is no access to fetch with.
            $0.stepsAccess = .unavailable
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// The store locking between the probe and the fetch is the same open question as a locked
    /// probe, so it waits the same way instead of falling back to the prompt the way any other
    /// failed steps read does.
    @Test("loadStepsCompleted on a locked store: waits rather than falling back to the prompt")
    func lockedStepsFetchWaitsInsteadOfPrompting() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let waterCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 0)]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 10_000, dailyStepsLocked: true)
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success(waterCounts))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            $0.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.stepsAccess = .unavailable
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - refreshStepsAccess — returning from the Health app

    /// The reported bug, on this surface: the Connect prompt sends the user to the
    /// Health app, they turn Steps on and come back to the same sheet - still showing
    /// the prompt, because it loaded once. The return re-probes, and a flip reloads
    /// every card: the weekly steps chart, and (for a subscriber) the steps-backed
    /// premium cards that loaded zeros over the denied read.
    @Test("refreshStepsAccess while denied, steps now readable: reloads the screen without re-announcing it")
    func refreshWhileDeniedReloadsOnceReadable() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let expectedWindowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        let expectedWindowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let stepsCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 5_800)]
        let waterCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 3)]

        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        // What the launch load left behind.
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 5_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success(waterCounts))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .readable)
        await store.receive(\.reload) {
            $0.windowStart = expectedWindowStart
            $0.windowEnd = expectedWindowEnd
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        // No `screen(.stats)` and no `stats_viewed`: the sheet never left the screen.
        #expect(await recorder.commands == [])
    }

    /// The common answer - the user opened Health and changed nothing - costs one
    /// cheap read and no reload.
    @Test("refreshStepsAccess while denied, steps still unreadable: stays denied, no reload")
    func refreshWhileDeniedStillUnreadable() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 0)
            $0.hydrationRepository = UnimplementedHydrationRepository()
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
        var initial = StatsFeature.State()
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(lifetimeSteps: 5_000, probeLocked: true)
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.stepsAccessRefreshed, .unknown)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A screen whose load found the store locked holds no steps answer anywhere - the premium
    /// cards' reads failed against the same store - so a return runs the whole load again rather
    /// than only the probe, and this time the answer is real.
    @Test("refreshStepsAccess while unavailable reloads the screen without re-announcing it")
    func refreshWhileUnavailableReloads() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let stepsCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 5_800)]
        let waterCounts = [DayCount(day: DayKey(todayStart, calendar: calendar), count: 3)]

        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        // What a load on a locked store left behind.
        initial.stepsAccess = .unavailable
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 5_000,
                dailyStepsResult: .success(stepsCounts)
            )
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success(waterCounts))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)
        await store.receive(\.reload) {
            $0.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            $0.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = stepsCounts
        }

        await store.finish()
        // No `screen(.stats)` and no `stats_viewed`: the sheet never left the screen.
        #expect(await recorder.commands == [])
    }

    /// A granted screen is already right, and an unknown one has its launch probe still in
    /// flight. (The other two states each have a case of their own above: the prompt re-probes,
    /// and a load that found the store locked reloads.)
    @Test(
        "refreshStepsAccess while granted or still loading probes nothing",
        arguments: [StatsFeature.StepsAccess.unknown, .granted]
    )
    func refreshWhileNotDeniedIsANoOp(access: StatsFeature.StepsAccess) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.stepsAccess = access
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshStepsAccess)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - onLoad — steps read fails (silent fallback to denied)

    @Test("loadStepsCompleted.failure: silent fallback to .denied, no error alert")
    func loadStepsFailureSilentFallback() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let waterCounts = [
            DayCount(day: DayKey(todayStart, calendar: calendar), count: 0),
        ]

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .failure(.boom)
            )
            $0.hydrationRepository = StubHydrationRepository(
                dailyCountsResult: .success(waterCounts)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            $0.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.isLoadingSteps = false
            $0.stepsAccess = .denied
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        let recorded = await recorder.commands
        // The failed read is what puts the prompt up here - the probe had said readable - so
        // it is the one that counts the impression.
        #expect(recorded == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - onLoad — water read fails (error alert)

    @Test("loadWaterCompleted.failure: surfaces error alert with waterLoadFailedMessage")
    func loadWaterFailureSurfacesAlert() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)

        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .success([])
            )
            $0.hydrationRepository = StubHydrationRepository(
                dailyCountsResult: .failure(.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            $0.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            $0.isLoadingSteps = true
            $0.isLoadingWater = true
        }
        await store.receive(\.stepsAuthChecked, .readable) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.failure) {
            $0.isLoadingWater = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: StatsFeature.errorTitle,
                message: StatsFeature.waterLoadFailedMessage
            )
        }
        await store.receive(\.loadStepsCompleted.success) {
            $0.isLoadingSteps = false
            $0.dailySteps = []
            $0.stepsAccess = .granted
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    // MARK: - Toolbar actions

    @Test("closeTapped → delegate.dismissed, no analytics")
    func closeTappedEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("shareTapped (free): shares the weekly-only summary (no records); tracks statsShareTapped; touches no repo")
    func shareTappedSharesSummaryAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.sharingService = sharer
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.shareTapped)

        await store.finish()
        // Free → records default to empty (weekly-only card).
        #expect(await sharer.shared == [
            .statsSummary(StatsShareData(
                steps: initial.dailySteps,
                water: initial.dailyWater,
                windowStart: initial.windowStart,
                windowEnd: initial.windowEnd
            )),
        ])
        // Tier rides along because the card is tier-adaptive: this one is the
        // weekly chart alone, the premium one below also carries the all-time
        // records section, and pooling the two would hide which card people
        // actually think is worth posting.
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsShareTapped, properties: [.isPremium: .bool(false)])),
        ])
    }

    @Test("shareTapped (premium): the shared card carries the all-time records section; tracked as premium")
    func shareTappedPremiumIncludesRecords() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        initial.stepsBests = MetricBests(
            bestDay: PersonalBest(value: 18_432, day: DayKey(year: 2026, month: 5, day: 3)),
            bestWeek: nil, bestMonth: nil, streak: .none
        )
        let completed = Date(timeIntervalSince1970: 1_778_000_000)
        initial.$galleryRecords.withLock {
            $0 = [
                GalleryRecord(
                    tankID: UUID(), tankOrdinal: 1, creatureName: "Goldie", species: goldfish,
                    theme: .freshwater, startedAt: completed, completedAt: completed,
                    daysToComplete: 5, totalSteps: 52_000, totalWaterLogs: 15, seed: 1
                )
            ]
        }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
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
        // best steps day + fastest tank + most-raised species
        #expect(data.records.count == 3)
        // Most-raised value is the resolved display name, not the id.
        #expect(data.records.last?.value == goldfish.displayName)
        // The same event as the free case, split by the tier that decided which
        // card got rendered.
        #expect(await recorder.commands == [
            .track(.init(id: .statsShareTapped, properties: [.isPremium: .bool(true)])),
        ])
    }

    // MARK: - Connect-Health prompt

    /// The tap used to record nothing at all, behind a reducer note saying the action existed
    /// "so the future analytics event has a place to land". The tier rides along because it
    /// decides how many cards were drawing the prompt the user tapped.
    @Test(
        "connectAppleHealthTapped tracks stats_connect_health_tapped with the tier, and changes nothing",
        arguments: [false, true]
    )
    func connectAppleHealthTappedTracks(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        // Value-backed rather than written through the persisted `.iapEntitlements` key. The
        // dependency cache is scoped to the test, not the argument, so every case of a
        // parameterized test holds the same persisted reference - and cases running in parallel
        // overwrote each other's tier, failing whichever lost the race: free in one run,
        // premium in the next.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        // The state the button is drawn in.
        initial.stepsAccess = .denied
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectAppleHealthTapped)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .statsConnectHealthTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// A reveal - the paywall closing back over the screen - reports `stats_viewed` every time,
    /// since that has to count what `$screen` counts. The prompt's impression rides along only
    /// when the prompt is up and this presentation has not counted it yet; the already-counted
    /// half is the device log's case, where every close counted it again.
    @Test(
        "a reveal counts the connect prompt only while it is up and not yet counted in this presentation",
        arguments: [StatsFeature.StepsAccess.unknown, .granted, .denied, .unavailable], [false, true]
    )
    func revealCountsThePromptOncePerPresentation(access: StatsFeature.StepsAccess, alreadyCounted: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        // Value-backed for the reason `connectAppleHealthTappedTracks` gives. Every case here is
        // free, so nothing leaks today, but a case added with the other tier would.
        initial.$entitlement = Shared(value: .notSubscribed)
        initial.stepsAccess = access
        initial.connectPromptReported = alreadyCounted
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        // `unavailable` draws as a load in flight, not as the prompt, so it owes nothing either.
        let owesImpression = access == .denied && !alreadyCounted

        // A trailing closure only where state changes. TestStore fails a closure that changes
        // nothing, and a conditional one did exactly that on seven of these eight cases.
        if owesImpression {
            await store.send(.screenReappeared) {
                $0.connectPromptReported = true
            }
            await store.receive(\.connectPromptAppeared)
        } else {
            await store.send(.screenReappeared)
        }

        await store.finish()
        var expected: [AnalyticsCommand] = [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ]
        if owesImpression {
            expected.append(
                .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(false)]))
            )
        }
        #expect(await recorder.commands == expected)
    }

    /// The answer that first puts the prompt up counts it, whether it arrives on the first load
    /// or on the reload after a load that found Health's store locked - and carries the tier,
    /// which says whether one card was drawing the prompt or up to five.
    @Test(
        "the answer that first puts the connect prompt up counts its impression, with the tier",
        arguments: [StatsFeature.StepsAccess.unknown, .unavailable], [false, true]
    )
    func notReadableAnswerCountsThePromptTheFirstTime(access: StatsFeature.StepsAccess, isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        // Value-backed for the reason `connectAppleHealthTappedTracks` gives. Here both free cases
        // or both premium cases failed together, and the pair that failed changed between runs.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        initial.stepsAccess = access
        // A load or a reload in flight, which is what every one of these answers arrives into.
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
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
            .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// An answer that finds the prompt already counted in this presentation counts nothing, by
    /// either of the two ways back to it: the reload racing a flip back to off, which finds the
    /// prompt still drawn, and a steps read failing right after access came back, which takes
    /// the prompt down and puts it straight back up.
    @Test("an answer that puts the connect prompt back up after it was counted counts nothing")
    func answerAfterThePromptWasCountedCountsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.stepsAccess = .denied
        initial.isLoadingSteps = true
        initial.connectPromptReported = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .failure(.boom))
            $0.hydrationRepository = UnimplementedHydrationRepository()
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

    /// A prompt that goes up while the paywall covers the screen was seen by nobody, so the
    /// answer counts nothing - and the paywall's close, which re-reports the screen, counts it
    /// instead. Once, not twice.
    @Test("a connect prompt that goes up behind the paywall is counted once, when the paywall closes")
    func promptBehindThePaywallCountsOnTheReveal() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.isLoadingSteps = true
        initial.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .monthlyAverage)
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsAuthChecked(.notReadable)) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
        }
        await store.finish()
        #expect(await recorder.commands == [])

        // The ✕ rather than the swipe, so the only events are the reveal's: the paywall reports
        // its own close, and a swipe would add the dismissal this feature owes on its behalf.
        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
        await store.receive(\.screenReappeared) {
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    /// The device log that changed the rule: one free visit with the prompt up, and the user
    /// tapping Unlock on the locked cards one after another. Every paywall that closed revealed
    /// the screen and counted the prompt again - six impressions for one visit. Each reveal
    /// still reports `stats_viewed`; the prompt stays counted once.
    @Test("a visit through several locked cards counts the connect prompt once, while stats_viewed reports every reveal")
    func visitThroughLockedCardsCountsThePromptOnce() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        // The load's steps check still in flight.
        initial.isLoadingSteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsAuthChecked(.notReadable)) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
            $0.connectPromptReported = true
        }
        await store.receive(\.connectPromptAppeared)

        // Each closed with its ✕, for the reason the test above gives: the swipe adds a
        // dismissal event that says nothing about the prompt.
        for card in [PaywallStatsCard.monthlyAverage, .personalBests] {
            await store.send(.unlockTapped(card)) {
                $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: card)
            }
            await store.send(.paywall(.presented(.delegate(.dismissed)))) {
                $0.paywall = nil
            }
            await store.receive(\.screenReappeared)
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .statsConnectHealthViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("monthly_average")])),
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("personal_bests")])),
            .screen(.stats),
            .track(.init(id: .statsViewed, properties: [.isPremium: .bool(false)])),
        ])
    }

    @Test("reduceMotionChanged(true): state.reduceMotion becomes true")
    func reduceMotionChangedStoresValue() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reduceMotionChanged(true)) {
            $0.reduceMotion = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Error alert dismissal

    @Test("OK on the water-failure error alert dismisses it")
    func waterFailureAlertOKDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        var initialState = StatsFeature.State()
        initialState.errorAlert.alert = expectedErrorAlert(
            title: StatsFeature.errorTitle,
            message: StatsFeature.waterLoadFailedMessage
        )

        let store = TestStore(initialState: initialState) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Monthly average (premium gating)

    @Test("onLoad while premium: dispatches monthly steps + water fetches alongside the weekly charts")
    func onLoadPremiumFetchesMonthly() async {
        let monthly = [
            MonthAverage(month: DayKey(year: 2025, month: 7, day: 1), value: 9_000),
            MonthAverage(month: DayKey(year: 2026, month: 6, day: 1), value: 11_000),
        ]
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: true,
                dailyStepsResult: .success([]),
                monthlyAveragesResult: .success(monthly)
            )
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.analyticsService = InertAnalyticsService()
        }
        // The onLoad fan-out (steps auth + water + monthly) interleaves
        // non-deterministically; assert the monthly outcome rather than the
        // exact action order.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad) {
            $0.isLoadingMonthlySteps = true
            $0.isLoadingMonthlyWater = true
            $0.isLoadingCalendar = true
            $0.isLoadingPersonalBestsSteps = true
            $0.isLoadingPersonalBestsWater = true
            $0.isLoadingStepsWater = true
        }
        // The fan-out (steps auth + weekly water + monthly steps + monthly
        // water) completes in a non-deterministic order, so assert only the
        // deterministic dispatch here — the premium branch sets both monthly
        // loading flags — and let finish() drain. The completions' population
        // is covered by monthlyStepsPopulates / monthlyWaterAggregates.
        await store.finish()
    }

    @Test("onLoad while not premium: monthly is never fetched (locked placeholder, no query)")
    func onLoadFreeSkipsMonthly() async {
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            // Free tier: onLoad must NOT enter the premium branch (which would
            // set the monthly loading flags and fetch monthly steps + water).
            // The post-onLoad assertions below catch a stray fetch.
            $0.healthKitService = StubHealthKitService(isAuthorizedResult: true)
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()
        #expect(store.state.monthlySteps == [])
        #expect(store.state.monthlyWater == [])
        #expect(store.state.isLoadingMonthlySteps == false)
        #expect(store.state.isLoadingMonthlyWater == false)
        #expect(store.state.stepsBests == .empty)
        #expect(store.state.waterBests == .empty)
        #expect(store.state.isLoadingPersonalBests == false)
        #expect(store.state.stepsWaterComparison == .empty)
        #expect(store.state.isLoadingStepsWater == false)
    }

    /// FAILING ON PURPOSE - this documents a live bug and is expected to stay red until the
    /// screen attribution is fixed. Do not delete it or weaken the assertion to get green.
    ///
    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// every event that follows. Stats announces itself from `.onLoad` only, so once the
    /// paywall sheet has announced its own screen, nothing re-announces Stats when that
    /// sheet closes and every later Stats event is attributed to the sheet.
    ///
    /// Observed in production on the Settings → paywall pair during the App Review session on
    /// 2026-08-30, where `settings_restore_tapped`, `settings_appearance_changed` and
    /// `settings_language_tapped` all arrived carrying `screen: paywall` minutes after the
    /// paywall had gone. The same gap exists here; it is the same defect, not a similar one.
    ///
    /// Both dismissal routes are covered because they arrive as different actions and a fix
    /// that handles only one leaves the bug in place: the sheet's close button reaches the
    /// parent as a child delegate, while an interactive swipe-down nils the presentation
    /// without the child emitting anything at all. Swipe-down is the commoner gesture and the
    /// easier one to miss.
    @Test("dismissing the paywall re-announces the Stats screen, so later events stop reading `screen: paywall`",
          arguments: StatsPaywallDismissal.allCases)
    func paywallDismissalRestoresScreenAttribution(dismissal: StatsPaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .personalBests)
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            // Working stubs rather than Unimplemented: the `.subscribed` route refetches
            // every premium card, and a service that fails on call would fail this test for
            // a reason that has nothing to do with screen attribution.
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                lifetimeSteps: 10_000,
                dailyStepsResult: .success([])
            )
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            $0.paywall = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // `contains` rather than an exact list: the point is that the screen is announced
        // again, not that nothing else may be recorded alongside it.
        #expect(
            recorded.contains(.screen(.stats)),
            "Stats must re-announce its screen when the sheet closes (\(dismissal)); without it every later Stats event is misattributed to the sheet"
        )

        // The gesture half of the dismissal event. `.closeTapped` is the child's to report
        // and is covered in `PaywallFeatureTests`; these routes never run it - a swipe does
        // not reach the paywall at all - so without the parent emitting it, every swipe was
        // an impression with no dismissal and per-surface abandonment read low.
        //
        // Both directions, because the rule is conditional: subscribing closes the sheet
        // too and is a conversion rather than an abandonment, so it must NOT be counted.
        // `card` alongside the entry point, because the gate rides the whole funnel: an
        // abandonment that could not name which of the five locked cards was abandoned
        // would leave the impression the only event that knows, which is a count of views
        // per card and no rate.
        let recordedDismissal = recorded.contains(
            .track(.init(id: .paywallDismissed, properties: [
                .entryPoint:   .string("stats_card"),
                .card:         .string("personal_bests"),
                .presentation: .string("standard"),
            ]))
        )
        #expect(
            recordedDismissal == (dismissal == .swipeDown),
            "only the swipe owes a dismissal event from here (\(dismissal)): the ✕ is reported by the paywall itself, and subscribing is a conversion"
        )
    }

    @Test("unlockTapped: presents the paywall and tracks statsUnlockTapped(monthly_average)")
    func unlockTappedPresentsPaywallAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.unlockTapped(.monthlyAverage)) {
            $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .monthlyAverage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("monthly_average")])),
        ])
    }

    // MARK: - Activity calendar (premium)

    @Test("calendar Unlock CTA: presents the paywall and tracks statsUnlockTapped(activity_calendar)")
    func calendarUnlockTracksActivityCalendar() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.unlockTapped(.activityCalendar)) {
            $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .activityCalendar)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("activity_calendar")])),
        ])
    }

    @Test("loadCalendarStepsCompleted: populates calendarSteps and clears the loading flag")
    func calendarStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        let days = [
            DayCount(day: DayKey(year: 2026, month: 6, day: 1), count: 8_200),
            DayCount(day: DayKey(year: 2026, month: 6, day: 2), count: 12_000),
        ]
        var initial = StatsFeature.State()
        initial.isLoadingCalendar = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadCalendarStepsCompleted(.success(days))) {
            $0.calendarSteps = days
            $0.isLoadingCalendar = false
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("calendarPreviousMonthTapped: steps the displayed month back one and refetches")
    func calendarPreviousMonthFetches() async {
        let calendar = Calendar.current
        let thisMonth = calendar.dateInterval(of: .month, for: Self.fixedNow)?.start ?? Self.fixedNow
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: thisMonth) ?? thisMonth

        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        initial.calendarMonthStart = thisMonth
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(dailyStepsResult: .success([]))
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.analyticsService = InertAnalyticsService()
        }
        // The two calendar fetches (steps + water) complete in a
        // non-deterministic order; assert only the deterministic dispatch.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.calendarPreviousMonthTapped) {
            $0.calendarMonthStart = lastMonth
            $0.isLoadingCalendar = true
        }
        await store.finish()
    }

    @Test("calendarNextMonthTapped at the current month: no-op (the next month is the future)")
    func calendarNextMonthAtCurrentMonthIsNoOp() async {
        let calendar = Calendar.current
        let thisMonth = calendar.dateInterval(of: .month, for: Self.fixedNow)?.start ?? Self.fixedNow

        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        initial.calendarMonthStart = thisMonth
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.calendarNextMonthTapped)
        await store.finish()
        #expect(store.state.calendarMonthStart == thisMonth)
    }

    // MARK: - Personal bests (premium)

    @Test("personal bests Unlock CTA: presents the paywall and tracks statsUnlockTapped(personal_bests)")
    func personalBestsUnlockTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.unlockTapped(.personalBests)) {
            $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .personalBests)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("personal_bests")])),
        ])
    }

    @Test("loadPersonalBestStepsCompleted: derives best day / best week / streak and clears loading")
    func personalBestStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        // 8 days ending on today (2026-05-19 per fixedNow), all in May. Best day
        // = 18k on the 17th; best 7-day window = the 12th–18th (84k); best month
        // = all of May (94.5k). A day counts toward the streak at ≥ 10,000 steps
        // (the daily goal): the early [12–15] run is 4 and the trailing
        // [17,18,19] run reaches today → longest 4, current 3.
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
        var initial = StatsFeature.State()
        initial.isLoadingPersonalBestsSteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadPersonalBestStepsCompleted(.success(days))) {
            $0.isLoadingPersonalBestsSteps = false
            $0.stepsBests = MetricBests(
                bestDay: PersonalBest(value: 18_000, day: DayKey(year: 2026, month: 5, day: 17)),
                bestWeek: PersonalBest(value: 84_000, day: DayKey(year: 2026, month: 5, day: 12)),
                bestMonth: PersonalBest(value: 94_500, day: DayKey(year: 2026, month: 5, day: 1)),
                streak: StreakRecord(
                    longest: 4,
                    current: 3,
                    longestStart: DayKey(year: 2026, month: 5, day: 12),
                    longestEnd: DayKey(year: 2026, month: 5, day: 15)
                )
            )
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("loadPersonalBestWaterCompleted: best day / week / streak use a ≥1-log threshold")
    func personalBestWaterPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        // 7 days, all in May. Best day = 6 logs on the 15th; the full 7-day
        // window totals 26 (starting the 13th); best month = all of May (26 too,
        // since the series is one ≤7-day month). A day counts toward the streak
        // at ≥ 1 log (logging water at all): every day qualifies, so the longest
        // and current streak are both 7 — the unbroken 13th–19th run.
        let days = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 13), count: 5),
            DayCount(day: DayKey(year: 2026, month: 5, day: 14), count: 4),
            DayCount(day: DayKey(year: 2026, month: 5, day: 15), count: 6),
            DayCount(day: DayKey(year: 2026, month: 5, day: 16), count: 3),
            DayCount(day: DayKey(year: 2026, month: 5, day: 17), count: 1),
            DayCount(day: DayKey(year: 2026, month: 5, day: 18), count: 4),
            DayCount(day: DayKey(year: 2026, month: 5, day: 19), count: 3),
        ]
        var initial = StatsFeature.State()
        initial.isLoadingPersonalBestsWater = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadPersonalBestWaterCompleted(.success(days))) {
            $0.isLoadingPersonalBestsWater = false
            $0.waterBests = MetricBests(
                bestDay: PersonalBest(value: 6, day: DayKey(year: 2026, month: 5, day: 15)),
                bestWeek: PersonalBest(value: 26, day: DayKey(year: 2026, month: 5, day: 13)),
                bestMonth: PersonalBest(value: 26, day: DayKey(year: 2026, month: 5, day: 1)),
                streak: StreakRecord(
                    longest: 7,
                    current: 7,
                    longestStart: DayKey(year: 2026, month: 5, day: 13),
                    longestEnd: DayKey(year: 2026, month: 5, day: 19)
                )
            )
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("streak: an unfinished today (below threshold) is pending, not a break")
    func streakTodayPendingDoesNotBreak() {
        // The last entry is today and below the threshold, but the three days
        // before it all qualify — today is pending, so the current streak is 3.
        let todayKey = DayKey(Self.fixedNow, calendar: .current)
        let days = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 15), count: 9_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 16), count: 10_000),
            DayCount(day: DayKey(year: 2026, month: 5, day: 17), count: 8_500),
            DayCount(day: todayKey, count: 0),
        ]
        let streak = StatsFeature.streak(days, threshold: 8_000, now: Self.fixedNow)
        #expect(streak.longest == 3)
        #expect(streak.current == 3)
        #expect(streak.longestStart == DayKey(year: 2026, month: 5, day: 15))
        #expect(streak.longestEnd == DayKey(year: 2026, month: 5, day: 17))
    }

    @Test("bestMonth: picks the calendar month with the highest total")
    func bestMonthPicksHighestTotal() {
        let days = [
            // April totals 10
            DayCount(day: DayKey(year: 2026, month: 4, day: 10), count: 3),
            DayCount(day: DayKey(year: 2026, month: 4, day: 20), count: 7),
            // May totals 18 — the best month
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 5),
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 9),
            DayCount(day: DayKey(year: 2026, month: 5, day: 3), count: 4),
        ]
        let best = StatsFeature.bestMonth(days)
        #expect(best == PersonalBest(value: 18, day: DayKey(year: 2026, month: 5, day: 1)))
    }

    // MARK: - Steps & water (premium)

    @Test("steps & water Unlock CTA: presents the paywall and tracks statsUnlockTapped(steps_water)")
    func stepsWaterUnlockTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.unlockTapped(.stepsWater)) {
            $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .stepsWater)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("steps_water")])),
        ])
    }

    @Test("loadStepsWaterCompleted: stores the comparison and clears loading")
    func stepsWaterPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        let comparison = StepsWaterComparison(
            activeAverage: 3.0, quietAverage: 1.5, activeDayCount: 4, quietDayCount: 6
        )
        var initial = StatsFeature.State()
        initial.isLoadingStepsWater = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadStepsWaterCompleted(.success(comparison))) {
            $0.isLoadingStepsWater = false
            $0.stepsWaterComparison = comparison
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("stepsWaterComparison: splits days at the goal, averages water, skips fully-empty days")
    func stepsWaterComparisonSplits() {
        let steps = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 3_000),   // quiet
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 8_000),   // quiet
            DayCount(day: DayKey(year: 2026, month: 5, day: 3), count: 6_000),   // quiet
            DayCount(day: DayKey(year: 2026, month: 5, day: 4), count: 12_000),  // active
            DayCount(day: DayKey(year: 2026, month: 5, day: 5), count: 16_000),  // active
            DayCount(day: DayKey(year: 2026, month: 5, day: 6), count: 0),       // empty → skipped
        ]
        let water = [
            DayCount(day: DayKey(year: 2026, month: 5, day: 1), count: 1),
            DayCount(day: DayKey(year: 2026, month: 5, day: 2), count: 2),
            DayCount(day: DayKey(year: 2026, month: 5, day: 3), count: 0),
            DayCount(day: DayKey(year: 2026, month: 5, day: 4), count: 4),
            DayCount(day: DayKey(year: 2026, month: 5, day: 5), count: 5),
            DayCount(day: DayKey(year: 2026, month: 5, day: 6), count: 0),
        ]

        let result = StatsFeature.stepsWaterComparison(steps: steps, water: water, goal: 10_000)

        // quiet (days 1–3): (1 + 2 + 0) / 3 = 1.0 ; active (days 4–5): (4 + 5) / 2 = 4.5
        #expect(result == StepsWaterComparison(
            activeAverage: 4.5, quietAverage: 1.0, activeDayCount: 2, quietDayCount: 3
        ))
    }

    @Test("unlockTapped(.tankRecords): presents the paywall and tracks card=tank_records")
    func tankRecordsUnlockTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.unlockTapped(.tankRecords)) {
            $0.paywall = PaywallFeature.State(entryPoint: .statsCard, lockedStatsCard: .tankRecords)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .statsUnlockTapped, properties: [.card: .string("tank_records")])),
        ])
    }

    @Test("tankRecords: fastest/biggest tank, busiest month, and most-raised species")
    func tankRecordsComputes() {
        let repo = BundledSpeciesRepository()
        let goldfish = repo.species(id: "goldfish")!
        let betta = repo.species(id: "betta")!

        func record(_ name: String, species: Species, days: Int, steps: Int, on date: Date) -> GalleryRecord {
            GalleryRecord(
                tankID: UUID(), tankOrdinal: 1, creatureName: name, species: species, theme: .freshwater,
                startedAt: date, completedAt: date, daysToComplete: days,
                totalSteps: steps, totalWaterLogs: 15, seed: 1
            )
        }
        func day(_ month: Int, _ d: Int) -> Date {
            DateComponents(calendar: .current, year: 2026, month: month, day: d).date!
        }

        let records = [
            record("Goldie", species: goldfish, days: 7, steps: 60_000, on: day(5, 10)),  // May
            record("Speedy", species: goldfish, days: 4, steps: 90_000, on: day(5, 20)),  // May — fastest + biggest
            record("Finn", species: betta, days: 9, steps: 50_000, on: day(6, 5)),        // June
        ]

        let result = StatsFeature.tankRecords(from: records)

        #expect(result.fastestTank == .init(value: 4, creatureName: "Speedy"))
        #expect(result.biggestTank == .init(value: 90_000, creatureName: "Speedy"))
        // May has 2 completions, June 1 → busiest month is May with 2.
        #expect(result.mostInMonth == .init(month: DayKey(year: 2026, month: 5, day: 1), count: 2))
        // goldfish raised twice, betta once. The record carries the species
        // itself, not a resolved name — the row renders it as a `Text` so the
        // name follows the environment locale.
        #expect(result.topSpecies == .init(species: goldfish, count: 2))
    }

    @Test("tankRecords: an empty roster yields no records")
    func tankRecordsEmpty() {
        #expect(StatsFeature.tankRecords(from: []) == .empty)
    }
    func paywallSubscribedFetchesMonthly() async {
        let monthly = [MonthAverage(month: DayKey(year: 2026, month: 6, day: 1), value: 10_900)]
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        initial.paywall = PaywallFeature.State(entryPoint: .statsCard)
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(monthlyAveragesResult: .success(monthly))
            $0.hydrationRepository = StubHydrationRepository(dailyCountsResult: .success([]))
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
            $0.isLoadingMonthlySteps = true
            $0.isLoadingMonthlyWater = true
            $0.isLoadingPersonalBestsSteps = true
            $0.isLoadingPersonalBestsWater = true
            $0.isLoadingStepsWater = true
        }
        // Assert the deterministic dispatch (dismiss + both monthly loads
        // kicked off); finish() drains. Population is covered by the direct
        // completion-handler tests below.
        await store.finish()
    }

    @Test("paywall delegate(.dismissed): clears the paywall, no monthly fetch")
    func paywallDismissedClearsSheet() async {
        var initial = StatsFeature.State()
        initial.$entitlement.withLock { $0 = .notSubscribed }
        initial.paywall = PaywallFeature.State(entryPoint: .statsCard)
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
    }

    @Test("loadMonthlyStepsCompleted.failure: silent — clears loading, no alert, no tracking")
    func monthlyStepsLoadFailureSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.isLoadingMonthlySteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadMonthlyStepsCompleted(.failure(StubError.boom))) {
            $0.isLoadingMonthlySteps = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("loadMonthlyStepsCompleted: populates monthlySteps and clears loading")
    func monthlyStepsPopulates() async {
        let recorder = RecordingAnalyticsProvider()
        let monthly = [
            MonthAverage(month: DayKey(year: 2025, month: 7, day: 1), value: 9_000),
            MonthAverage(month: DayKey(year: 2026, month: 6, day: 1), value: 11_000),
        ]
        var initial = StatsFeature.State()
        initial.isLoadingMonthlySteps = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadMonthlyStepsCompleted(.success(monthly))) {
            $0.isLoadingMonthlySteps = false
            $0.monthlySteps = monthly
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("loadMonthlyWaterCompleted: aggregates daily counts into per-month daily-averages")
    func monthlyWaterAggregates() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.isLoadingMonthlyWater = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // July: 3 days (2, 4, 6) → total 12 ÷ 3 = avg 4.
        // August: 2 days (1, 2) → total 3 ÷ 2 = 1.5 → rounds to 2.
        let daily = [
            DayCount(day: DayKey(year: 2025, month: 7, day: 1), count: 2),
            DayCount(day: DayKey(year: 2025, month: 7, day: 2), count: 4),
            DayCount(day: DayKey(year: 2025, month: 7, day: 3), count: 6),
            DayCount(day: DayKey(year: 2025, month: 8, day: 1), count: 1),
            DayCount(day: DayKey(year: 2025, month: 8, day: 2), count: 2),
        ]
        await store.send(.loadMonthlyWaterCompleted(.success(daily))) {
            $0.isLoadingMonthlyWater = false
            $0.monthlyWater = [
                MonthAverage(month: DayKey(year: 2025, month: 7, day: 1), value: 4),
                MonthAverage(month: DayKey(year: 2025, month: 8, day: 1), value: 2),
            ]
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("loadMonthlyWaterCompleted.failure: silent — clears loading, no alert, no tracking")
    func monthlyWaterLoadFailureSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = StatsFeature.State()
        initial.isLoadingMonthlyWater = true
        let store = TestStore(initialState: initial) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.loadMonthlyWaterCompleted(.failure(StubError.boom))) {
            $0.isLoadingMonthlyWater = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Fixtures

extension StatsFeatureTests {

    /// 2026-05-19 at noon UTC — picked to land mid-day so `startOfDay`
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
}

// MARK: - Stub dependencies

private struct StubHealthKitService: HealthKitService {

    let isAuthorizedResult: Bool
    let lifetimeSteps: Int
    let dailyStepsResult: Result<[DayCount], StubError>
    let monthlyAveragesResult: Result<[MonthAverage], StubError>
    /// The access probe fails the way a read does on a locked device.
    let probeLocked: Bool
    /// The weekly steps fetch fails that way - the store locking between probe and fetch.
    let dailyStepsLocked: Bool

    init(
        isAuthorizedResult: Bool = true,
        lifetimeSteps: Int = 0,
        dailyStepsResult: Result<[DayCount], StubError> = .success([]),
        monthlyAveragesResult: Result<[MonthAverage], StubError> = .success([]),
        probeLocked: Bool = false,
        dailyStepsLocked: Bool = false
    ) {
        self.isAuthorizedResult = isAuthorizedResult
        self.lifetimeSteps = lifetimeSteps
        self.dailyStepsResult = dailyStepsResult
        self.monthlyAveragesResult = monthlyAveragesResult
        self.probeLocked = probeLocked
        self.dailyStepsLocked = dailyStepsLocked
    }

    func isWaterWriteAuthorized() async -> Bool { isAuthorizedResult }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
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
        Issue.record("HealthKitService.requestAuthorization should not be called in Stats tests")
        return false
    }
    // `stepsReadAccess()` (the protocol's default) reads this.
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        if probeLocked { throw HKError(.errorDatabaseInaccessible) }
        return lifetimeSteps
    }
    func writeWater(on date: Date) async throws {
        Issue.record("HealthKitService.writeWater should not be called in Stats tests")
    }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        Issue.record("HealthKitService.stepUpdates should not be called in Stats tests")
        return AsyncStream { _ in }
    }
}

private struct StubHydrationRepository: HydrationRepository {

    let dailyCountsResult: Result<[DayCount], StubError>

    init(dailyCountsResult: Result<[DayCount], StubError> = .success([])) {
        self.dailyCountsResult = dailyCountsResult
    }

    func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        switch dailyCountsResult {
        case .success(let counts): return counts
        case .failure(let error): throw error
        }
    }

    func entries(on date: Date) async throws -> [HydrationEntry] {
        Issue.record("HydrationRepository.entries should not be called in Stats tests")
        return []
    }
    func add(on date: Date) async throws -> HydrationEntry {
        Issue.record("HydrationRepository.add should not be called in Stats tests")
        return HydrationEntry(loggedAt: Date())
    }
    func delete(id: UUID) async throws {
        Issue.record("HydrationRepository.delete should not be called in Stats tests")
    }
}

/// The two ways the paywall sheet can close, which reach the parent as different actions.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum StatsPaywallDismissal: CaseIterable, Sendable {
    /// The sheet's close button, which the child reports as a delegate.
    case closeButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route.
    case swipeDown
    /// Subscribing closes the sheet too, and is the one route that also refetches - so the
    /// screen has to be re-announced alongside a burst of other work rather than on its own.
    case subscribed

    var action: StatsFeature.Action {
        switch self {
        case .closeButton: return .paywall(.presented(.delegate(.dismissed)))
        case .swipeDown:   return .paywall(.dismiss)
        case .subscribed:  return .paywall(.presented(.delegate(.subscribed(.lifetime))))
        }
    }
}
