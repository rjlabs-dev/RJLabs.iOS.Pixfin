import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Sharing
import Testing

@testable import WaterLog

@MainActor
struct WaterRemindersFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Auth status load

    @Test("onLoad reads auth status: authorized → state reflects granted")
    func onLoadAuthorized() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isCheckingAuth = true
        }
        await store.receive(\.authStatusLoaded, true) {
            $0.isCheckingAuth = false
            $0.isAuthorized = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.waterReminders),
            .track(.init(
                id: .waterRemindersViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    @Test("onLoad reads auth status: not authorized → state reflects denied")
    func onLoadNotAuthorized() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isCheckingAuth = true
        }
        await store.receive(\.authStatusLoaded, false) {
            $0.isCheckingAuth = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.waterReminders),
            .track(.init(
                id: .waterRemindersViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    /// The impression's own test, on a schedule the two auth tests above cannot provide:
    /// they start empty, so `reminder_count` and `enabled_count` both read 0 and the
    /// assertion would pass with the two wired to one source. Three reminders with two
    /// switched on makes them different numbers.
    ///
    /// The ORDER is asserted as much as the payload. PostHog stamps `$screen_name` from the
    /// most recent screen onto everything after it, so an impression emitted ahead of its
    /// own screen is filed under whichever screen the user came from - which here is
    /// `water_log`, the sheet this one opens over.
    @Test("onLoad reports the schedule the user arrived with, after the screen")
    func onLoadReportsArrivalSchedule() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                isAuthorized: true
            )
        ) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.authStatusLoaded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.waterReminders),
            .track(.init(
                id: .waterRemindersViewed,
                properties: [.reminderCount: .int(3), .enabledCount: .int(2)]
            )),
        ])
    }

    // MARK: - Request authorization

    @Test("requestAuthTapped → granted: state authorized + schedules current list")
    func requestAuthGrantedSchedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(reminders: [Fixtures.reminder1])) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                isAuthorized: false,
                authResult: .success(true)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped) {
            $0.isRequestingAuth = true
        }
        await store.receive(\.authResponse.success) {
            $0.isRequestingAuth = false
            $0.isAuthorized = true
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterRemindersAuthRequested)),
            .track(.init(
                id: .waterRemindersAuthResolved,
                properties: [.granted: .bool(true)]
            )),
        ])
    }

    @Test("requestAuthTapped → denied: not authorized, no schedule")
    func requestAuthDeniedDoesNotSchedule() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                isAuthorized: false,
                authResult: .success(false)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped) {
            $0.isRequestingAuth = true
        }
        await store.receive(\.authResponse.success) {
            $0.isRequestingAuth = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterRemindersAuthRequested)),
            .track(.init(
                id: .waterRemindersAuthResolved,
                properties: [.granted: .bool(false)]
            )),
        ])
    }

    @Test("requestAuthTapped → failure: surfaces error alert")
    func requestAuthFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                isAuthorized: false,
                authResult: .failure(.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped) {
            $0.isRequestingAuth = true
        }
        await store.receive(\.authResponse.failure) {
            $0.isRequestingAuth = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: WaterRemindersFeature.errorTitle,
                message: WaterRemindersFeature.authFailedMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterRemindersAuthRequested)),
            .track(.init(id: .waterRemindersAuthFailed)),
        ])
    }

    @Test("requestAuthTapped while in flight: no-op")
    func requestAuthInFlightNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(isRequestingAuth: true)) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Add / change / toggle / delete

    @Test("addReminderTapped (authorized): appends and schedules")
    func addReminderAppendsAndSchedules() async {
        let recorder = RecordingAnalyticsProvider()
        let service = CapturingNotificationsService()
        let store = TestStore(initialState: makeState(isAuthorized: true)) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = service
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [HydrationReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)
        #expect(await service.lastScheduledIDs.first == Fixtures.id1)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .waterRemindersAdded, properties: [.reminderCount: .int(0), .enabledCount: .int(0)]))])
    }

    @Test("addReminderTapped (not authorized): no-op")
    func addReminderUnauthorizedNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.addReminderTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("timeChanged: edits the matching reminder and reschedules")
    func timeChangedEditsAndReschedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(reminders: [Fixtures.reminder1], isAuthorized: true)
        ) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.timeChanged(id: Fixtures.id1, hour: 14, minute: 30)) {
            $0.$reminders.withLock {
                $0 = [HydrationReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .waterRemindersTimeChanged, properties: [.hour: .int(14)]))])
    }

    /// The schedule is three reminders with two switched on, so the three asserted values
    /// are three DIFFERENT things - 3, 2, and false. A single enabled reminder would make
    /// `reminder_count` and `enabled_count` both read 1, and the assertion would pass with
    /// the two wired to one source.
    ///
    /// It also pins the off-by-one that is the point of the pair: `enabled_count` is read
    /// before the flip and `enabled` is the state the flip lands on, so they describe the
    /// same instant from either side of it.
    @Test("toggleTapped: flips isEnabled, reschedules, and reports the schedule the flip was made against")
    func toggleFlipsAndReschedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                isAuthorized: true
            )
        ) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.toggleTapped(id: Fixtures.id1)) {
            $0.$reminders.withLock {
                $0 = [
                    HydrationReminder(id: Fixtures.id1, hour: 9, minute: 0, isEnabled: false),
                    Fixtures.reminder2,
                    Fixtures.reminder3,
                ]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .waterRemindersToggled,
            properties: [
                .reminderCount: .int(3),
                .enabledCount:  .int(2),
                .enabled:       .bool(false),
            ]
        ))])
    }

    @Test("deleteSwiped: removes reminder and reschedules")
    func deleteRemovesAndReschedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2],
                isAuthorized: true
            )
        ) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(isAuthorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.deleteSwiped(id: Fixtures.id1)) {
            $0.$reminders.withLock {
                $0 = [Fixtures.reminder2]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .waterRemindersDeleted, properties: [.reminderCount: .int(2), .enabledCount: .int(2)]))])
    }

    // MARK: - Schedule failure

    @Test("scheduleFailed: surfaces error alert")
    func scheduleFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(isAuthorized: true)) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                isAuthorized: true,
                scheduleResult: .failure(.boom)
            )
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [HydrationReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleFailed)
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: WaterRemindersFeature.errorTitle,
                message: WaterRemindersFeature.scheduleFailedMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .waterRemindersAdded, properties: [.reminderCount: .int(0), .enabledCount: .int(0)])),
            // One reminder by now: the schedule is attempted after the append, so the
            // failure reports the schedule that failed rather than the one before it.
            .track(.init(id: .waterRemindersScheduleFailed, properties: [.reminderCount: .int(1), .enabledCount: .int(1)])),
        ])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate.dismissed")
    func closeEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WaterRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .waterRemindersDismissed, properties: [.reminderCount: .int(0), .enabledCount: .int(0)]))])
    }
}

// MARK: - Fixtures (file-scope so @Sendable closures can capture them)

private enum Fixtures {

    static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    static let id3 = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

    /// Fixed "now" for the date dependency — a newly added reminder defaults to this time.
    static let now = Calendar.current.date(
        from: DateComponents(year: 2026, month: 6, day: 15, hour: 14, minute: 30)
    )!

    static let reminder1 = HydrationReminder(
        id: id1, hour: 9, minute: 0, isEnabled: true
    )
    static let reminder2 = HydrationReminder(
        id: id2, hour: 18, minute: 0, isEnabled: true
    )
    /// Switched OFF, so a schedule built from all three has a `reminder_count` and an
    /// `enabled_count` that differ. The toggle test needs that: with one enabled reminder
    /// the two properties read the same number and could both be wired to one source
    /// without any assertion noticing.
    static let reminder3 = HydrationReminder(
        id: id3, hour: 21, minute: 0, isEnabled: false
    )
}

extension WaterRemindersFeatureTests {

    /// Builds a fresh State with an in-memory `Shared` so each test sees an
    /// isolated reminders list and TCA's expected-state diff matches the
    /// `reminders:` argument.
    fileprivate func makeState(
        reminders: [HydrationReminder] = [],
        isAuthorized: Bool = false,
        isRequestingAuth: Bool = false
    ) -> WaterRemindersFeature.State {
        WaterRemindersFeature.State(
            reminders: Shared(value: reminders),
            isAuthorized: isAuthorized,
            isRequestingAuth: isRequestingAuth
        )
    }
}

// MARK: - Stubs

private struct StubNotificationsService: NotificationsService {

    let isAuthorized_: Bool
    let authResult: Result<Bool, StubError>
    let scheduleResult: Result<Void, StubError>

    init(
        isAuthorized: Bool = false,
        authResult: Result<Bool, StubError> = .success(true),
        scheduleResult: Result<Void, StubError> = .success(())
    ) {
        self.isAuthorized_ = isAuthorized
        self.authResult = authResult
        self.scheduleResult = scheduleResult
    }

    func requestAuthorization() async throws -> Bool {
        switch authResult {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }

    func isAuthorized() async -> Bool { isAuthorized_ }

    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {
        switch scheduleResult {
        case .success: return
        case .failure(let error): throw error
        }
    }

    func cancelAllReminders() async {}
    func scheduleMilestone(title: String, body: String, after delay: TimeInterval) async throws {}
}

private actor CapturingNotificationsService: NotificationsService {

    private(set) var lastScheduledIDs: [UUID] = []

    func requestAuthorization() async throws -> Bool { true }

    func isAuthorized() async -> Bool { true }

    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {
        lastScheduledIDs = reminders.map(\.id)
    }

    func cancelAllReminders() async {
        lastScheduledIDs = []
    }

    func scheduleMilestone(title: String, body: String, after delay: TimeInterval) async throws {}
}
