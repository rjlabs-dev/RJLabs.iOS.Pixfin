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
struct WaterLogFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Load

    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// every event that follows. WaterLog announces itself from `.onLoad` only, so once the
    /// reminders sheet has announced its own screen, nothing re-announces WaterLog when that
    /// sheet closes and every later WaterLog event is attributed to the sheet.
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
    @Test("dismissing the reminders sheet re-announces the WaterLog screen, so later events stop reading `screen: water_reminders`",
          arguments: RemindersDismissal.allCases)
    func remindersDismissalRestoresScreenAttribution(dismissal: RemindersDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = WaterLogFeature.State()
        // Explicit `Shared(value:)` rather than the default, which is backed by real file
        // storage - the reminders tests avoid touching it for the same reason.
        //
        // Three reminders, two of them on, so the dismissal payload asserted at the end has
        // two DIFFERENT numbers in it: an equal pair would pass even if the two properties
        // were wired to the same source.
        initial.reminders = WaterRemindersFeature.State(reminders: Shared(value: [
            HydrationReminder(hour: 8, minute: 0, isEnabled: true),
            HydrationReminder(hour: 12, minute: 30, isEnabled: true),
            HydrationReminder(hour: 18, minute: 0, isEnabled: false),
        ]))
        let store = TestStore(initialState: initial) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            $0.reminders = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // `contains` rather than an exact list: the point is that the screen is announced
        // again, not that nothing else may be recorded alongside it.
        #expect(
            recorded.contains(.screen(.waterLog)),
            "WaterLog must re-announce its screen when the sheet closes (\(dismissal)); without it every later WaterLog event is misattributed to the sheet"
        )

        // The gesture half of the reminders sheet's dismissal EVENT, a separate question
        // from the screen above and missing until this. Its close button reaches
        // `WaterRemindersFeature.closeTapped` and is reported from inside that sheet, but a
        // swipe-down is absorbed by the `.ifLet` in the parent's body and never reaches it,
        // so the commoner gesture left a visit with no recorded outcome - which is the one
        // thing this event exists to say.
        //
        // Conditional in both directions: the close-button route must NOT record one here,
        // or every ✕ would be counted twice.
        let recordedDismissal = recorded.contains(.track(.init(
            id: .waterRemindersDismissed,
            properties: [.reminderCount: .int(3), .enabledCount: .int(2)]
        )))
        #expect(
            recordedDismissal == (dismissal == .swipeDown),
            "only the swipe owes a dismissal event from the parent (\(dismissal)): the ✕ is reported by the reminders sheet itself"
        )
    }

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
            // An hour after the newest entry, so the load finds no cooldown still
            // running and this case stays about the entries.
            $0.date.now = Self.noon.addingTimeInterval(3600)
        }

        await store.send(.onLoad) {
            $0.isLoading = true
        }
        await store.receive(\.loadComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = entries
            // Seeded so a log made at the FAB moments before the sheet was
            // opened still counts against the next tap here. The newest entry,
            // not the last element.
            $0.lastLoggedAt = Self.noon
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
            $0.date.now = Self.noon
            // Immediate, so the cooldown window opens and closes inside this
            // test rather than leaving a ten-second effect in flight.
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.logTapped) {
            $0.isLoading = true
        }
        await store.receive(\.logComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry]
            // The real clock, not `entry.loggedAt`: a sheet log is persisted at
            // the moment the sheet was OPENED, so every entry made in one
            // sitting shares a timestamp and the gap between two reads as zero.
            $0.lastLoggedAt = Self.noon
            $0.cooldownEndsAt = Self.noon.addingTimeInterval(WaterLogCooldown.interval)
        }
        await store.receive(\.delegate.logged, entry)
        // Cleared by a reducer effect, never by the view's animation clock —
        // that distinction is the whole fix for a button that stayed inert.
        await store.receive(\.cooldownFinished) {
            $0.cooldownEndsAt = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        // The tap is tracked here; the SUCCESS deliberately isn't. A sheet log
        // and a quick-add log are the same act, so both are counted once by
        // `water_logged`, emitted by the parent where they converge — the only
        // place that knows which tank the log belongs to. Asserting the tap
        // alone is what locks that division in place.
        #expect(recorded == [.track(.init(id: .waterLogLogTapped, properties: [.todayCount: .int(0)]))])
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
            // The tap's cooldown guard reads the clock even with no earlier log.
            $0.date.now = Self.noon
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
            .track(.init(id: .waterLogLogTapped, properties: [.todayCount: .int(0)])),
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
        // The swipe alone. The deletion itself is the parent's to record, by
        // `water_log_deleted`, which is the only event that can name the tank the entry
        // belonged to - so a success event here would have fired on the same act, one for
        // one, carrying nothing. Exact list, not `contains`: that duplicate is exactly what
        // this must keep out.
        #expect(recorded == [
            .track(.init(id: .waterLogDeleteSwiped, properties: [.todayCount: .int(2)])),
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
            // An hour after the newest entry, so the reverting reload finds no
            // cooldown still running.
            $0.date.now = Self.noon.addingTimeInterval(3600)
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
            $0.lastLoggedAt = Self.noon
        }

        await store.finish()
        let recorded = await recorder.commands
        // The failure path re-dispatches `.onLoad` to revert the optimistic remove,
        // which re-fires `.screen(.waterLog)` through the analytics modifier.
        #expect(recorded == [
            .track(.init(id: .waterLogDeleteSwiped, properties: [.todayCount: .int(2)])),
            .track(.init(id: .waterLogDeleteFailed)),
            .screen(.waterLog),
        ])
    }

    // MARK: - Cooldown

    /// The sheet persists its own logs rather than routing through the parent,
    /// so it needs its own copy of the ten-second guard — otherwise the FAB is
    /// throttled and the sheet becomes the surface to mash instead.
    @Test("logTapped inside the ten-second cooldown records nothing")
    func logTappedInsideCooldownIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = WaterLogFeature.State()
        initial.lastLoggedAt = Self.noon.addingTimeInterval(-2)
        let store = TestStore(initialState: initial) {
            WaterLogFeature()
        } withDependencies: {
            // Unimplemented: reaching the repository at all is the failure this
            // test is looking for.
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.date.now = Self.noon
        }

        await store.send(.logTapped)
        await store.finish()

        // The tap is still INTENT and still tracked — that is what makes a
        // throttled sheet tap visible at all, as an intent with no `water_logged`
        // and no `water_log_log_failed` behind it. The sheet holds no tank, so
        // it cannot carry the parent's `water_log_throttled` payload.
        #expect(await recorder.commands == [
            .track(.init(id: .waterLogLogTapped, properties: [.todayCount: .int(0)])),
        ])
    }

    /// Opening the sheet moments after a log made at the tank's FAB must show
    /// the window that is already running - otherwise the button looks ready and
    /// then silently refuses the tap, which is the "looks broken" the countdown
    /// exists to remove.
    ///
    /// The timer runs for the REMAINDER, not a fresh ten seconds: the window
    /// belongs to the log, not to the sheet that happened to open during it.
    @Test("opening the sheet during a running cooldown adopts what is left of it")
    func onLoadAdoptsARunningCooldown() async {
        let clock = TestClock()
        // Logged four seconds ago, so six remain.
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.noon.addingTimeInterval(-4))
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(loadResult: .success([entry]))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.date.now = Self.noon
            $0.continuousClock = clock
        }

        await store.send(.onLoad) { $0.isLoading = true }
        await store.receive(\.loadComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry]
            $0.lastLoggedAt = Self.noon.addingTimeInterval(-4)
            $0.cooldownEndsAt = Self.noon.addingTimeInterval(6)
        }

        // Not yet at six seconds: still waiting.
        await clock.advance(by: .seconds(5))
        #expect(store.state.cooldownEndsAt != nil)

        await clock.advance(by: .seconds(1))
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
    }

    /// The tank reports a log made elsewhere while the sheet is open - a wrist log,
    /// in practice. The sheet adopts what is left of that log's window, as a load
    /// does, so its button shows the wait and a tap inside it records nothing.
    @Test("a log reported from elsewhere closes the sheet's button for what is left of its window")
    func loggedElsewhereAdoptsItsWindow() async {
        let clock = TestClock()
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            // Unimplemented: a tap that reached the repository is the failure.
            $0.hydrationRepository = UnimplementedHydrationRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.date.now = Self.noon
            $0.continuousClock = clock
        }

        // Logged three seconds ago, so seven remain.
        await store.send(.loggedElsewhere(at: Self.noon.addingTimeInterval(-3))) {
            $0.lastLoggedAt = Self.noon.addingTimeInterval(-3)
            $0.cooldownEndsAt = Self.noon.addingTimeInterval(7)
        }

        // Refused: no loading, no request, no change at all.
        await store.send(.logTapped)

        await clock.advance(by: .seconds(7))
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
    }

    /// The presenter seeds the sheet with the last log it accepted, because a sheet
    /// reopened straight after logging cannot find that log in its entries: a sheet
    /// log carries the moment its own sheet opened. The load then shows that log's
    /// window, whatever the entries say.
    @Test("a sheet seeded with a recent log adopts that log's window on load")
    func seededLastLogIsAdoptedOnLoad() async {
        let clock = TestClock()
        // The earlier sheet's log, stamped when that sheet opened this morning.
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let store = TestStore(
            initialState: WaterLogFeature.State(
                entryDate: Self.noon,
                lastLoggedAt: Self.noon.addingTimeInterval(-4)
            )
        ) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(loadResult: .success([entry]))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.date.now = Self.noon
            $0.continuousClock = clock
        }

        await store.send(.onLoad) { $0.isLoading = true }
        // The seeded time survives the fold, so six of its ten seconds remain.
        await store.receive(\.loadComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry]
            $0.cooldownEndsAt = Self.noon.addingTimeInterval(6)
        }

        await clock.advance(by: .seconds(6))
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
    }

    /// `cancelInFlight` on the window's timer. The guard reads the wall clock and
    /// the timer runs on the monotonic one, so a second log can only land inside a
    /// running window when the wall clock jumps ahead - a time sync, or the user
    /// setting the clock. When it does, the new window has to run its full ten
    /// seconds: without `cancelInFlight` the first log's timer closes it early, so
    /// the button goes live while the reducer's guard is still refusing, which is
    /// the exact mismatch the countdown exists to prevent.
    ///
    /// Two logs seven seconds apart on both clocks, which is what this used to
    /// send, never reach the timer: the guard refuses the second.
    @Test("a second log restarts the window rather than inheriting the first one's timer")
    func secondLogRestartsTheWindow() async {
        let clock = TestClock()
        let first = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let second = HydrationEntry(id: Self.id2, loggedAt: Self.morning)
        let store = TestStore(initialState: WaterLogFeature.State()) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(addResult: .success(first))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.date.now = Self.noon
            $0.continuousClock = clock
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.logTapped)
        await store.receive(\.logComplete.success)
        #expect(store.state.cooldownEndsAt == Self.noon.addingTimeInterval(10))

        // Seven seconds on the timer's clock, ten on the wall clock: the guard
        // allows the second log while the first window's timer is still running.
        await clock.advance(by: .seconds(7))
        store.dependencies.date.now = Self.noon.addingTimeInterval(10)
        store.dependencies.hydrationRepository = StubHydrationRepository(addResult: .success(second))
        await store.send(.logTapped)
        await store.receive(\.logComplete.success)
        #expect(store.state.cooldownEndsAt == Self.noon.addingTimeInterval(20))

        // The first log's timer would have fired here. It was cancelled, so the
        // window is still open. Skipped first, so a `cooldownFinished` that did
        // arrive would show in `store.state` instead of hiding behind the last
        // action the store seated.
        await clock.advance(by: .seconds(3))
        await store.skipReceivedActions(strict: false)
        #expect(store.state.cooldownEndsAt == Self.noon.addingTimeInterval(20))

        await clock.advance(by: .seconds(7))
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
    }

    @Test("logTapped once the cooldown has elapsed logs normally")
    func logTappedAfterCooldownLogs() async {
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        var initial = WaterLogFeature.State()
        initial.lastLoggedAt = Self.noon.addingTimeInterval(-WaterLogCooldown.interval)
        let store = TestStore(initialState: initial) {
            WaterLogFeature()
        } withDependencies: {
            $0.hydrationRepository = StubHydrationRepository(addResult: .success(entry))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.date.now = Self.noon
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.logTapped) {
            $0.isLoading = true
        }
        await store.receive(\.logComplete.success) {
            $0.isLoading = false
            $0.todaysEntries = [entry]
            $0.lastLoggedAt = Self.noon
            $0.cooldownEndsAt = Self.noon.addingTimeInterval(WaterLogCooldown.interval)
        }
        await store.receive(\.delegate.logged, entry)
        await store.receive(\.cooldownFinished) {
            $0.cooldownEndsAt = nil
        }
        await store.finish()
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
        #expect(recorded == [.track(.init(id: .waterLogDismissed, properties: [.todayCount: .int(0)]))])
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
            // The tap's cooldown guard reads the clock even with no earlier log.
            $0.date.now = Self.noon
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
            .track(.init(id: .waterLogLogTapped, properties: [.todayCount: .int(0)])),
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

/// The two ways the reminders sheet can close, which reach the parent as different actions.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum RemindersDismissal: CaseIterable, Sendable {
    /// The sheet's close button, which the child reports as a delegate.
    case closeButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route.
    case swipeDown

    var action: WaterLogFeature.Action {
        switch self {
        case .closeButton: return .reminders(.presented(.delegate(.dismissed)))
        case .swipeDown:   return .reminders(.dismiss)
        }
    }
}
