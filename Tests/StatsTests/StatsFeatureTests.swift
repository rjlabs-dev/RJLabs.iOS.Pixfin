import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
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

        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: true,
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
        await store.receive(\.stepsAuthChecked, true) {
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
        #expect(recorded == [.screen(.stats)])
    }

    // MARK: - onLoad — steps denied, water still loads

    @Test("onLoad with isAuthorized=false: stepsAccess.denied, water loads independently")
    func onLoadDeniedWaterStillLoads() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)
        let expectedWindowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
        let expectedWindowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let waterCounts = [
            DayCount(day: DayKey(todayStart, calendar: calendar), count: 1),
        ]

        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: false,
                // Should not be reached when auth fails; UnimplementedHealthKitService
                // would record an issue if hit.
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
        await store.receive(\.stepsAuthChecked, false) {
            $0.stepsAccess = .denied
            $0.isLoadingSteps = false
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.stats)])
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

        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: true,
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
        await store.receive(\.stepsAuthChecked, true) {
            $0.stepsAccess = .granted
        }
        await store.receive(\.loadWaterCompleted.success) {
            $0.isLoadingWater = false
            $0.dailyWater = waterCounts
        }
        await store.receive(\.loadStepsCompleted.failure) {
            $0.isLoadingSteps = false
            $0.stepsAccess = .denied
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.stats)])
    }

    // MARK: - onLoad — water read fails (error alert)

    @Test("loadWaterCompleted.failure: surfaces error alert with waterLoadFailedMessage")
    func loadWaterFailureSurfacesAlert() async {
        let recorder = RecordingAnalyticsProvider()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Self.fixedNow)

        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.healthKitService = StubHealthKitService(
                isAuthorizedResult: true,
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
        await store.receive(\.stepsAuthChecked, true) {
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
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.stats)])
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

    @Test("shareTapped: renders the weekly-stats summary for sharing; tracks statsShareTapped; touches no repo")
    func shareTappedSharesSummaryAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let initial = StatsFeature.State()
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
        #expect(await sharer.shared == [
            .statsSummary(StatsShareData(
                steps: initial.dailySteps,
                water: initial.dailyWater,
                windowStart: initial.windowStart,
                windowEnd: initial.windowEnd
            )),
        ])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .statsShareTapped))])
    }

    @Test("connectAppleHealthTapped: no state change, no effect, no analytics")
    func connectAppleHealthTappedNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: StatsFeature.State()) {
            StatsFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectAppleHealthTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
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
    let dailyStepsResult: Result<[DayCount], StubError>

    init(
        isAuthorizedResult: Bool = true,
        dailyStepsResult: Result<[DayCount], StubError> = .success([])
    ) {
        self.isAuthorizedResult = isAuthorizedResult
        self.dailyStepsResult = dailyStepsResult
    }

    func isAuthorized() async -> Bool { isAuthorizedResult }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        switch dailyStepsResult {
        case .success(let counts): return counts
        case .failure(let error): throw error
        }
    }

    func requestAuthorization() async throws -> Bool {
        Issue.record("HealthKitService.requestAuthorization should not be called in Stats tests")
        return false
    }
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        Issue.record("HealthKitService.cumulativeSteps should not be called in Stats tests")
        return 0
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
