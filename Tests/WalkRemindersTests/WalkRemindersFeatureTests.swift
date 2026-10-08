import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Sharing
import Testing
#if os(iOS)
import UIKit
#endif

@testable import WalkReminders

@MainActor
struct WalkRemindersFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Auth status load

    @Test("onLoad reads auth status: authorized → state reflects granted")
    func onLoadAuthorized() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isCheckingAuth = true
        }
        await store.receive(\.authStatusLoaded, .authorized) {
            $0.isCheckingAuth = false
            $0.authorization = .authorized
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.walkReminders),
            .track(.init(
                id: .walkRemindersViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    @Test("onLoad reads auth status: never asked → stays not-determined, the card offers Allow")
    func onLoadNotDetermined() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isCheckingAuth = true
        }
        await store.receive(\.authStatusLoaded, .notDetermined) {
            $0.isCheckingAuth = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.walkReminders),
            .track(.init(
                id: .walkRemindersViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    /// The case the whole three-valued status exists for. A declined permission cannot be
    /// asked again - iOS no-ops the request - so an "Allow" here would be a button that
    /// does nothing, forever, and the card has to route to Settings instead.
    ///
    /// Its impression rides the answer that draws the card, after the screen and the
    /// view: `water_reminders_viewed` fires on the load, before the probe has answered,
    /// so it could never say which card went up.
    @Test("onLoad reads auth status: declined → the card routes to Settings, and counts its impression")
    func onLoadDenied() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .denied)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.isCheckingAuth = true
        }
        await store.receive(\.authStatusLoaded, .denied) {
            $0.isCheckingAuth = false
            $0.authorization = .denied
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.walkReminders),
            .track(.init(
                id: .walkRemindersViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
            .track(.init(
                id: .walkRemindersOpenSettingsViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    /// The impression's own test, on a schedule the three auth tests above cannot provide:
    /// they start empty, so `reminder_count` and `enabled_count` both read 0 and the
    /// assertion would pass with the two wired to one source. Three reminders with two
    /// switched on makes them different numbers.
    ///
    /// The ORDER is asserted as much as the payload. PostHog stamps `$screen_name` from the
    /// most recent screen onto everything after it, so an impression emitted ahead of its
    /// own screen is filed under whichever screen the user came from - which here is
    /// `tank`, the screen whose Reminders pill opens this sheet.
    @Test("onLoad reports the schedule the user arrived with, after the screen")
    func onLoadReportsArrivalSchedule() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.authStatusLoaded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.walkReminders),
            .track(.init(
                id: .walkRemindersViewed,
                properties: [.reminderCount: .int(3), .enabledCount: .int(2)]
            )),
        ])
    }

    // MARK: - Request authorization

    @Test("requestAuthTapped → granted: state authorized + schedules current list")
    func requestAuthGrantedSchedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(reminders: [Fixtures.reminder1])) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(
                status: .notDetermined,
                authResult: .success(true)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped) {
            $0.isRequestingAuth = true
        }
        await store.receive(\.authResponse.success) {
            $0.isRequestingAuth = false
            $0.authorization = .authorized
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .walkRemindersAuthRequested)),
            .track(.init(
                id: .walkRemindersAuthResolved,
                properties: [.granted: .bool(true)]
            )),
        ])
    }

    /// A decline swaps the card to its Settings route in the same step, rather than
    /// leaving up an "Allow" that iOS would now ignore - so the card's impression follows
    /// the answer that drew it.
    @Test("requestAuthTapped → declined: the card routes to Settings, no schedule, impression counted")
    func requestAuthDeniedDoesNotSchedule() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                status: .notDetermined,
                authResult: .success(false)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped) {
            $0.isRequestingAuth = true
        }
        await store.receive(\.authResponse.success) {
            $0.isRequestingAuth = false
            $0.authorization = .denied
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .walkRemindersAuthRequested)),
            .track(.init(
                id: .walkRemindersAuthResolved,
                properties: [.granted: .bool(false)]
            )),
            .track(.init(
                id: .walkRemindersOpenSettingsViewed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            )),
        ])
    }

    @Test("requestAuthTapped → failure: surfaces error alert")
    func requestAuthFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                status: .notDetermined,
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
                title: WalkRemindersFeature.errorTitle,
                message: WalkRemindersFeature.authFailedMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .walkRemindersAuthRequested)),
            .track(.init(id: .walkRemindersAuthFailed)),
        ])
    }

    @Test("requestAuthTapped while in flight: no-op")
    func requestAuthInFlightNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(isRequestingAuth: true)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.requestAuthTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - The Settings route

    /// The one control a declined permission leaves, and the thing the dead "Allow" it
    /// replaced never did: it leaves the app. It lands on Pixfin's notification settings
    /// rather than the app's page one level up, which is what the Settings tab's row
    /// opens - a denial means the app has asked before, so that page exists.
    ///
    /// The schedule rides the tap as it rides the impression: two reminders with one
    /// switched on, so the pair are different numbers and cannot pass wired to one source.
    @Test("openSettingsTapped opens Pixfin's notification settings; tracks the tap with the schedule")
    func openSettingsOpensNotificationSettings() async throws {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder3],
                authorization: .denied
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.openSettingsTapped)

        await store.finish()
        let expected = try #require(WalkRemindersFeature.notificationSettingsURL)
        #expect(opened.value == [expected])
        #if os(iOS)
        #expect(expected.absoluteString == UIApplication.openNotificationSettingsURLString)
        #endif
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .walkRemindersOpenSettingsTapped,
            properties: [.reminderCount: .int(2), .enabledCount: .int(1)]
        ))])
    }

    // MARK: - The return from Settings

    /// The route's whole point. The user turned notifications on in Settings and came
    /// back to a sheet that loaded once: the card goes, and the schedule they already had
    /// is queued at once, exactly as a grant from the prompt queues it - rather than
    /// waiting on the next launch to start firing.
    @Test("a return that finds notifications turned on drops the card, schedules, and reports the change")
    func refreshFindsGrantSchedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(reminders: [Fixtures.reminder1], authorization: .denied)
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAuthStatus)
        await store.receive(\.authStatusRefreshed, .authorized) {
            $0.authorization = .authorized
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .walkRemindersAuthChanged,
            properties: [.reminderCount: .int(1), .enabledCount: .int(1), .granted: .bool(true)]
        ))])
    }

    /// The usual answer: the user looked at Settings and left it alone. The card was
    /// already up, so this is not a second impression of it, and nothing changed, so
    /// there is no change to report.
    @Test("a return that finds nothing changed changes nothing and reports nothing")
    func refreshFindsNoChangeIsQuiet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(authorization: .denied)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .denied)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAuthStatus)
        await store.receive(\.authStatusRefreshed, .denied)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The other direction, and the sharper case for the impression's schedule pair: a
    /// user whose reminders were running switched notifications off in Settings, so the
    /// card appears over a schedule that has stopped firing. Nothing is scheduled - the
    /// exhaustive store would fail on an unreceived `scheduleSucceeded`.
    @Test("a return that finds notifications switched off puts the Settings card up and counts it")
    func refreshFindsDenialShowsCard() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(status: .denied)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAuthStatus)
        await store.receive(\.authStatusRefreshed, .denied) {
            $0.authorization = .denied
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .walkRemindersAuthChanged,
                properties: [.reminderCount: .int(3), .enabledCount: .int(2), .granted: .bool(false)]
            )),
            .track(.init(
                id: .walkRemindersOpenSettingsViewed,
                properties: [.reminderCount: .int(3), .enabledCount: .int(2)]
            )),
        ])
    }

    /// The load's own probe is still out, and its answer is newer than anything a second
    /// read could add. The unimplemented service fails the test if it is asked anyway.
    @Test("refreshAuthStatus while the load's probe is out asks nothing")
    func refreshDuringLoadIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(isCheckingAuth: true)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAuthStatus)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The system prompt takes the app inactive and back, so answering it is itself a
    /// return to the foreground, and the tank asks for a refresh while the prompt's answer
    /// is on its way. That answer is the authoritative one: a read landing first would
    /// report the prompt's grant as a change made in Settings.
    @Test("refreshAuthStatus while the prompt is answering asks nothing")
    func refreshDuringPromptIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(isRequestingAuth: true)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAuthStatus)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Add / change / toggle / delete

    @Test("addReminderTapped (authorized): appends and schedules")
    func addReminderAppendsAndSchedules() async {
        let recorder = RecordingAnalyticsProvider()
        let service = CapturingNotificationsService()
        let store = TestStore(initialState: makeState(authorization: .authorized)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = service
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [WalkReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)
        #expect(await service.lastScheduledIDs.first == Fixtures.id1)

        await store.finish()
        let recorded = await recorder.commands
        // The schedule the add LANDS ON: 1 / 1, not the 0 / 0 the schedule it was made
        // against would report. A first add is the case that makes the difference visible -
        // pre-base it could only ever emit zeros.
        #expect(recorded == [.track(.init(id: .walkRemindersAdded, properties: [.reminderCount: .int(1), .enabledCount: .int(1)]))])
    }

    /// The reason these are walk reminders rather than water ones: each states the day's goal,
    /// and the goal is the tank's, read from the shared slice it writes. The text is fixed when
    /// the reminder is queued, so what a reminder says is decided here, at the add.
    @Test("a reminder queued from the sheet states the day's goal the tank worked out")
    func addedReminderStatesTheGoal() async {
        let service = CapturingNotificationsService()
        let store = TestStore(initialState: makeState(dailyWalkGoal: 4_800, authorization: .authorized)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = service
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [WalkReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)
        await store.finish()

        #expect(await service.lastTitle == WalkRemindersFeature.notificationTitle)
        #expect(await service.lastBody == WalkRemindersFeature.notificationBody(goal: 4_800))
    }

    /// Before the tank has read a week of steps there is no goal to state, and the reminder
    /// says what every step does instead - never a goal of zero.
    @Test("with no goal yet, a reminder carries the goal-free body")
    func addedReminderWithoutAGoalSaysWhatStepsDo() async {
        let service = CapturingNotificationsService()
        let store = TestStore(initialState: makeState(authorization: .authorized)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = service
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [WalkReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)
        await store.finish()

        #expect(await service.lastBody == WalkRemindersFeature.notificationBody(goal: 0))
    }

    /// The body is resolved into plain text at schedule time, so the number in it is the one
    /// thing that has to be there. Formatted by the process locale, the one the reminder is
    /// resolved in - so the comparison is against that formatting, not a literal.
    @Test("the goal body carries the formatted goal, and the goal-free body carries no number")
    func notificationBodyStatesTheGoal() {
        #expect(WalkRemindersFeature.notificationBody(goal: 4_800).contains(4_800.formatted()))
        #expect(WalkRemindersFeature.notificationBody(goal: 4_800) != WalkRemindersFeature.notificationBody(goal: 0))
        #expect(!WalkRemindersFeature.notificationBody(goal: 0).contains { $0.isNumber })
    }

    @Test("addReminderTapped (not authorized): no-op")
    func addReminderUnauthorizedNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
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
            initialState: makeState(reminders: [Fixtures.reminder1], authorization: .authorized)
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.timeChanged(id: Fixtures.id1, hour: 14, minute: 30)) {
            $0.$reminders.withLock {
                $0 = [WalkReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .walkRemindersTimeChanged, properties: [.hour: .int(14)]))])
    }

    /// The schedule is three reminders with two switched on, so the three asserted values
    /// are three DIFFERENT things - 3, 1, and false. A single enabled reminder would make
    /// `reminder_count` and `enabled_count` both read 1, and the assertion would pass with
    /// the two wired to one source.
    ///
    /// It also pins the direction of the count: `enabled_count` is the state the flip lands
    /// on, so it agrees with `enabled` rather than sitting one step behind it. It used to be
    /// read pre-base, which left the event's two halves describing different instants - the
    /// flag the result and the count what came before it - for no gain, since the result is
    /// derivable either way. The off -> on case is its own test below, because a signed
    /// delta and a fixed decrement are indistinguishable from this direction alone.
    @Test("toggleTapped (on -> off): flips isEnabled, reschedules, and reports the schedule the flip lands on")
    func toggleFlipsAndReschedules() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.toggleTapped(id: Fixtures.id1)) {
            $0.$reminders.withLock {
                $0 = [
                    WalkReminder(id: Fixtures.id1, hour: 9, minute: 0, isEnabled: false),
                    Fixtures.reminder2,
                    Fixtures.reminder3,
                ]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .walkRemindersToggled,
            properties: [
                .reminderCount: .int(3),
                // The count the flip LANDS ON, so it agrees with `enabled` rather than
                // disagreeing with it by one: two of the three were on, this switches one
                // off, one is left on.
                .enabledCount:  .int(1),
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
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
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
        // The schedule the delete LEAVES. Pre-base this read 2 / 2 - the schedule
        // including the reminder being removed - which walked the count the wrong way.
        #expect(recorded == [.track(.init(id: .walkRemindersDeleted, properties: [.reminderCount: .int(1), .enabledCount: .int(1)]))])
    }

    @Test("toggleTapped (off -> on): enabled_count counts UP to the state the tap lands on")
    func toggleOnReportsResultingEnabledCount() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder2, Fixtures.reminder3],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // reminder3 is the switched-off one, so this is the direction the on -> off test
        // above cannot cover: the delta has to be signed, not a fixed decrement.
        await store.send(.toggleTapped(id: Fixtures.id3)) {
            $0.$reminders.withLock {
                $0 = [
                    Fixtures.reminder1,
                    Fixtures.reminder2,
                    WalkReminder(id: Fixtures.id3, hour: 21, minute: 0, isEnabled: true),
                ]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .walkRemindersToggled,
            properties: [
                .reminderCount: .int(3),
                .enabledCount:  .int(3),
                .enabled:       .bool(true),
            ]
        ))])
    }

    @Test("deleteSwiped (disabled reminder): reminder_count falls, enabled_count does not")
    func deleteDisabledLeavesEnabledCount() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1, Fixtures.reminder3],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.deleteSwiped(id: Fixtures.id3)) {
            $0.$reminders.withLock {
                $0 = [Fixtures.reminder1]
            }
        }
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        // Deleting a switched-off reminder must not move `enabled_count`. A flat
        // decrement would read as the user turning one off as well as removing it,
        // which is the exact confusion the two properties exist to prevent.
        #expect(recorded == [.track(.init(id: .walkRemindersDeleted, properties: [.reminderCount: .int(1), .enabledCount: .int(1)]))])
    }

    @Test("deleteSwiped (unknown id): removes nothing and tracks nothing")
    func deleteUnknownIDTracksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: makeState(
                reminders: [Fixtures.reminder1],
                authorization: .authorized
            )
        ) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.date = .constant(Fixtures.now)
            $0.notificationsService = StubNotificationsService(status: .authorized)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The base reducer's `removeAll` is a no-op for an id that isn't there, so the
        // schedule is re-sent unchanged. A delete that removed nothing is not a delete,
        // and reporting one would put a phantom step in the schedule's history.
        await store.send(.deleteSwiped(id: Fixtures.id2))
        await store.receive(\.scheduleSucceeded)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Schedule failure

    @Test("scheduleFailed: surfaces error alert")
    func scheduleFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState(authorization: .authorized)) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(
                status: .authorized,
                scheduleResult: .failure(.boom)
            )
            $0.uuid = UUIDGenerator { Fixtures.id1 }
            $0.date = .constant(Fixtures.now)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.addReminderTapped) {
            $0.$reminders.withLock {
                $0 = [WalkReminder(id: Fixtures.id1, hour: 14, minute: 30, isEnabled: true)]
            }
        }
        await store.receive(\.scheduleFailed)
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: WalkRemindersFeature.errorTitle,
                message: WalkRemindersFeature.scheduleFailedMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .walkRemindersAdded, properties: [.reminderCount: .int(1), .enabledCount: .int(1)])),
            // Same 1 / 1 as the add above, from the other direction: the add reports the
            // schedule it produces and the schedule attempt reports the one that failed,
            // which is the same schedule. `scheduleFailed` mutates nothing, so it reads
            // state as it stands and needs no delta.
            .track(.init(id: .walkRemindersScheduleFailed, properties: [.reminderCount: .int(1), .enabledCount: .int(1)])),
        ])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate.dismissed")
    func closeEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: makeState()) {
            WalkRemindersFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .walkRemindersDismissed, properties: [.reminderCount: .int(0), .enabledCount: .int(0)]))])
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

    static let reminder1 = WalkReminder(
        id: id1, hour: 9, minute: 0, isEnabled: true
    )
    static let reminder2 = WalkReminder(
        id: id2, hour: 18, minute: 0, isEnabled: true
    )
    /// Switched OFF, so a schedule built from all three has a `reminder_count` and an
    /// `enabled_count` that differ. The toggle test needs that: with one enabled reminder
    /// the two properties read the same number and could both be wired to one source
    /// without any assertion noticing.
    static let reminder3 = WalkReminder(
        id: id3, hour: 21, minute: 0, isEnabled: false
    )
}

extension WalkRemindersFeatureTests {

    /// Builds a fresh State with an in-memory `Shared` so each test sees an
    /// isolated reminders list and TCA's expected-state diff matches the
    /// `reminders:` argument.
    fileprivate func makeState(
        reminders: [WalkReminder] = [],
        dailyWalkGoal: Int = 0,
        authorization: NotificationAuthorization = .notDetermined,
        isCheckingAuth: Bool = false,
        isRequestingAuth: Bool = false
    ) -> WalkRemindersFeature.State {
        WalkRemindersFeature.State(
            reminders: Shared(value: reminders),
            dailyWalkGoal: Shared(value: dailyWalkGoal),
            authorization: authorization,
            isCheckingAuth: isCheckingAuth,
            isRequestingAuth: isRequestingAuth
        )
    }
}

// MARK: - Stubs

/// Models all three authorization states, not the yes / no the protocol's default
/// `authorizationStatus()` would derive from `isAuthorized()` - that default can never
/// answer `.denied`, which is the state the Settings route exists for.
private struct StubNotificationsService: NotificationsService {

    let status: NotificationAuthorization
    let authResult: Result<Bool, StubError>
    let scheduleResult: Result<Void, StubError>

    init(
        status: NotificationAuthorization = .notDetermined,
        authResult: Result<Bool, StubError> = .success(true),
        scheduleResult: Result<Void, StubError> = .success(())
    ) {
        self.status = status
        self.authResult = authResult
        self.scheduleResult = scheduleResult
    }

    func requestAuthorization() async throws -> Bool {
        switch authResult {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }

    func isAuthorized() async -> Bool { status == .authorized }

    func authorizationStatus() async -> NotificationAuthorization { status }

    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        switch scheduleResult {
        case .success: return
        case .failure(let error): throw error
        }
    }

    func cancelAllReminders() async {}
}

private actor CapturingNotificationsService: NotificationsService {

    private(set) var lastScheduledIDs: [UUID] = []
    private(set) var lastTitle: String?
    private(set) var lastBody: String?

    func requestAuthorization() async throws -> Bool { true }

    func isAuthorized() async -> Bool { true }

    /// A reminder is queued as one request per day, so the IDs are the reminders the requests
    /// belong to, each once, and the words are the first request's.
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        var seen = Set<UUID>()
        lastScheduledIDs = requests.map(\.reminderID).filter { seen.insert($0).inserted }
        lastTitle = requests.first?.title
        lastBody = requests.first?.body
    }

    func cancelAllReminders() async {
        lastScheduledIDs = []
    }

}
