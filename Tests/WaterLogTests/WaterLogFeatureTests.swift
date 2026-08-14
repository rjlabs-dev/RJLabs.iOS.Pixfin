import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import WaterLog

@MainActor
struct WaterLogFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Load

    @Test("onLoad success populates entries and clears isLoading")
    func onLoadSuccessPopulatesEntries() async {
        let recorder = RecordingAnalyticsProvider()
        let entries = [
            HydrationEntry(id: Self.id1, loggedAt: Self.morning),
            HydrationEntry(id: Self.id2, loggedAt: Self.noon),
        ]
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(loadResult: .success(entries))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = entries
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.waterLog)])
    }

    @Test("onLoad failure surfaces error alert")
    func onLoadFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(loadResult: .failure(.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadComplete.failure) {
            $0.isLoading = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: WaterLogFeature.errorTitle, message: WaterLogFeature.loadFailedMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.waterLog)])
    }

    // MARK: - Log

    @Test("logTapped success appends entry, clears isLoading, emits delegate.logged")
    func logTappedSuccessAppendsAndDelegates() async {
        let recorder = RecordingAnalyticsProvider()
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(addResult: .success(entry))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped) {
            $0.isLoading = true
        }
        await store.receive(\.logComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry]
        }
        await store.receive(\.delegate.logged, entry)

        await store.finish()
        let recorded = await recorder.commands
        // The tap is tracked here; the SUCCESS deliberately isn't. A sheet log
        // and a quick-add log are the same act, so both are counted once by
        // `water_logged`, emitted by the parent where they converge — the only
        // place that knows which tank the log belongs to. Asserting the tap
        // alone is what locks that division in place.
        #expect(recorded == [.track(.init(id: .waterLogLogTapped))])
    }

    @Test("logTapped while isLoading: no-op, repository not called")
    func logTappedDuringLoadingNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initialState = WaterLogFeature.State()
        initialState.isLoading = true
        let store = TestStore(initialState: initialState) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("logTapped failure surfaces error alert with logFailedMessage")
    func logTappedFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(addResult: .failure(.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped) {
            $0.isLoading = true
        }
        await store.receive(\.logComplete.failure) {
            $0.isLoading = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: WaterLogFeature.errorTitle, message: WaterLogFeature.logFailedMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterLogLogTapped)),
            .track(.init(id: .waterLogLogFailed)),
        ])
    }

    // MARK: - Delete

    @Test("deleteSwiped success: optimistic remove, completion, delegate.deletedEntry")
    func deleteSwipedSuccessRemovesAndDelegates() async {
        let recorder = RecordingAnalyticsProvider()
        let entry1 = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let entry2 = HydrationEntry(id: Self.id2, loggedAt: Self.noon)
        var initialState = WaterLogFeature.State()
        initialState.todaysEntries = [entry1, entry2]
        let store = TestStore(initialState: initialState) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(deleteResult: .success)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.deleteSwiped(Self.id1)) {
            $0.todaysEntries = [entry2]
        }
        await store.receive(\.deleteComplete.success, Self.id1)
        await store.receive(\.delegate.deletedEntry, Self.id1)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterLogDeleteSwiped)),
            .track(.init(id: .waterLogDeleteSucceeded)),
        ])
    }

    @Test("deleteSwiped failure: error alert + reload to revert optimistic remove")
    func deleteSwipedFailureRevertsViaReload() async {
        let recorder = RecordingAnalyticsProvider()
        let entry1 = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let entry2 = HydrationEntry(id: Self.id2, loggedAt: Self.noon)
        var initialState = WaterLogFeature.State()
        initialState.todaysEntries = [entry1, entry2]
        let store = TestStore(initialState: initialState) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(
                loadResult: .success([entry1, entry2]),
                deleteResult: .failure(.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.deleteSwiped(Self.id1)) {
            $0.todaysEntries = [entry2]
        }
        await store.receive(\.deleteComplete.failure)
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: WaterLogFeature.errorTitle, message: WaterLogFeature.deleteFailedMessage)
        }
        await store.receive(\.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry1, entry2]
        }

        await store.finish()
        let recorded = await recorder.commands
        // The failure path re-dispatches `.onLoad` to revert the optimistic remove,
        // which re-fires `.screen(.waterLog)` through the analytics modifier.
        #expect(recorded == [
            .track(.init(id: .waterLogDeleteSwiped)),
            .track(.init(id: .waterLogDeleteFailed)),
            .screen(.waterLog),
        ])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate.dismissed")
    func closeTappedDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .waterLogDismissed))])
    }

    // MARK: - Error alert OK

    @Test("OK on the error alert dismisses it")
    func errorAlertOKDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(addResult: .failure(.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.logTapped) {
            $0.isLoading = true
        }
        await store.receive(\.logComplete.failure) {
            $0.isLoading = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: WaterLogFeature.errorTitle, message: WaterLogFeature.logFailedMessage)
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterLogLogTapped)),
            .track(.init(id: .waterLogLogFailed)),
        ])
    }
}

// MARK: - Fixtures

extension WaterLogFeatureTests {

    fileprivate static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    fileprivate static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    fileprivate static let morning: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.hour = 8;    c.minute = 30
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static let noon: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.hour = 12;   c.minute = 15
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()
}

// MARK: - Stub repositories

private struct StubHydrationRepository: HydrationRepository {
    enum DeleteOutcome: Sendable {
        case success
        case failure(StubError)
    }

    let loadResult: Result<[HydrationEntry], StubError>
    let addResult: Result<HydrationEntry, StubError>
    let deleteResult: DeleteOutcome

    init(
        loadResult: Result<[HydrationEntry], StubError> = .success([]),
        addResult: Result<HydrationEntry, StubError> = .failure(.boom),
        deleteResult: DeleteOutcome = .success
    ) {
        self.loadResult = loadResult
        self.addResult = addResult
        self.deleteResult = deleteResult
    }

    func entries(on date: Date) async throws -> [HydrationEntry] {
        switch loadResult {
        case .success(let entries): return entries
        case .failure(let error):   throw error
        }
    }

    func add(on date: Date) async throws -> HydrationEntry {
        switch addResult {
        case .success(let entry): return entry
        case .failure(let error): throw error
        }
    }

    func delete(id: UUID) async throws {
        switch deleteResult {
        case .success: return
        case .failure(let error): throw error
        }
    }

    func dailyCounts(from: Date, to: Date) async throws -> [DayCount] { [] }
}
