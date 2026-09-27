import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import WatchUI

@MainActor
struct WatchAppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("snapshotReceived (newer): adopted, and it is what the wrist draws")
    func newerSnapshotAdopted() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            // Adopting reports the glance, and that effect resolves the
            // analytics dependency; an empty-provider service satisfies it
            // without asserting on what it emitted (covered below).
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let fresher = Self.snapshot(at: 200)
        await store.send(.watchEvent(.snapshotReceived(fresher))) {
            $0.snapshot = fresher
            $0.hasReportedGlance = true
        }
        // The first adopted snapshot is what the wrist actually draws, so it is
        // also where the glance gets reported.
        await store.receive(\.glanceRendered)
    }

    @Test("snapshotReceived (stale): ignored, no state change")
    func staleSnapshotIgnored() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(at: 200))
        ) {
            WatchAppFeature()
        }

        // Older `generatedAt` than the current snapshot → guarded out, no change.
        await store.send(.watchEvent(.snapshotReceived(Self.snapshot(at: 100))))
    }

    // MARK: - Milestone haptics

    @Test("snapshotReceived: a growth-stage advance buzzes the stage haptic")
    func stageAdvanceBuzzesStageHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(steps: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let advanced = Self.tankSnapshot(steps: 10_000, at: 200)   // stage 0 → 1
        await store.send(.watchEvent(.snapshotReceived(advanced))) {
            $0.snapshot = advanced
            $0.hasReportedGlance = true
            // The watch bundles no art, so the new stage's sprite has to be
            // asked for; the key is recorded so it is asked for once.
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
    }

    @Test("snapshotReceived: tank completion buzzes the celebrate haptic")
    func completionBuzzesCelebrate() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(steps: 10_000, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let completed = Self.tankSnapshot(steps: 10_000, completed: true, at: 200)
        await store.send(.watchEvent(.snapshotReceived(completed))) {
            $0.snapshot = completed
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [.celebrate])
    }

    @Test("snapshotReceived: same stage, not completed → no haptic")
    func noStageChangeNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(steps: 10_000, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let same = Self.tankSnapshot(steps: 10_000, at: 200)
        await store.send(.watchEvent(.snapshotReceived(same))) {
            $0.snapshot = same
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [])
    }

    @Test("snapshotReceived: first snapshot (no prior tank) never buzzes")
    func firstTankSnapshotNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State()   // .empty — prior tank is nil
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let first = Self.tankSnapshot(steps: 10_000, at: 200)
        await store.send(.watchEvent(.snapshotReceived(first))) {
            $0.snapshot = first
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [])
    }

    // MARK: - Today's ring

    /// The two ways a delivery closes today's ring on an open app. Named rather than a
    /// Bool so a failing case says which broke.
    enum Closing: String, CaseIterable, Sendable {
        /// The ring the glance was showing, 4,000 of 4,800, and the delivery says
        /// 5,100 on the same day.
        case sameDay
        /// The phone last pushed on the tank's first day, and the app opened on its
        /// second: the glance has carried yesterday's ring onto today, empty, so the
        /// delivery that first shows today's goal met is what closes it. The phone
        /// cheers a walk met while the app was away on the first look that day in
        /// the same way.
        case carriedOntoToday
    }

    @Test("a delivery that closes today's ring buzzes the goal-met haptic", arguments: Closing.allCases)
    func closingTodaysRingBuzzes(_ closing: Closing) async {
        let haptics = RecordingHapticsService()
        let glanceNow = closing == .sameDay ? Self.firstDay : Self.secondDay
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100),
                glanceNow: glanceNow,
                isFrontmost: true
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let closed = Self.tankSnapshot(steps: 10_000, walk: Self.walk(5_100, on: glanceNow), at: 200)
        await store.send(.watchEvent(.snapshotReceived(closed))) {
            $0.snapshot = closed
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [.dailyWalkMet])
    }

    /// The deliveries that show a met goal without closing a ring. Named rather than
    /// a Bool pair so a failing case says which broke.
    enum NotClosing: String, CaseIterable, Sendable {
        /// Met before the delivery and still met after it: nothing closed.
        case alreadyMet
        /// Today's walk met, landing on a glance still on yesterday's clock - the
        /// app had not read the clock again yet - which has no today to draw it on.
        case newDayOnYesterdaysClock
        /// The same, on a glance that has read no clock at all: the two walks are
        /// compared as they came, and yesterday's ring and today's are two rings.
        case newDayWithNoClock
        /// A met walk on a tank the wrist was not showing.
        case newTank
    }

    @Test("a met goal that closes no ring buzzes nothing", arguments: NotClosing.allCases)
    func metGoalWithoutAClosedRingIsSilent(_ notClosing: NotClosing) async {
        let haptics = RecordingHapticsService()
        let initial: WatchAppFeature.State
        let delivery: WatchTankSnapshot
        switch notClosing {
        case .alreadyMet:
            initial = .init(
                snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(5_000), at: 100),
                glanceNow: Self.firstDay,
                isFrontmost: true
            )
            delivery = Self.tankSnapshot(steps: 10_000, walk: Self.walk(6_000), at: 200)
        case .newDayOnYesterdaysClock:
            initial = .init(
                snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100),
                glanceNow: Self.firstDay,
                isFrontmost: true
            )
            delivery = Self.tankSnapshot(steps: 10_000, walk: Self.walk(5_100, on: Self.secondDay), at: 200)
        case .newDayWithNoClock:
            initial = .init(snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100))
            delivery = Self.tankSnapshot(steps: 10_000, walk: Self.walk(5_100, on: Self.secondDay), at: 200)
        case .newTank:
            initial = .init(
                snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100),
                glanceNow: Self.firstDay,
                isFrontmost: true
            )
            delivery = Self.tankSnapshot(
                steps: 10_000,
                walk: Self.walk(5_100),
                tankID: Self.otherTankID,
                at: 200
            )
        }
        let store = TestStore(initialState: initial) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.watchEvent(.snapshotReceived(delivery))) {
            $0.snapshot = delivery
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [])
    }

    /// The heavier events a delivery can carry beside a closed ring.
    enum Heavier: String, CaseIterable, Sendable {
        case stageAdvance, completion
    }

    /// One buzz a delivery, and the heavier event's: completion, then a stage, then
    /// today's ring. The glance reads no clock here, so the walks are compared as
    /// they came - the phone never sends a walk with a finished tank, and one
    /// written into the fixture is what puts the ring in the running at all.
    @Test("a delivery that also advances a stage or completes the tank buzzes for that alone", arguments: Heavier.allCases)
    func heavierMilestoneOutranksTheRing(_ heavier: Heavier) async {
        let haptics = RecordingHapticsService()
        let before: WatchTankSnapshot
        let delivery: WatchTankSnapshot
        switch heavier {
        case .stageAdvance:
            before = Self.tankSnapshot(steps: 0, walk: Self.walk(4_000), at: 100)
            delivery = Self.tankSnapshot(steps: 10_000, walk: Self.walk(5_100), at: 200)   // stage 0 → 1
        case .completion:
            before = Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100)
            delivery = Self.tankSnapshot(steps: 10_000, completed: true, walk: Self.walk(5_100), at: 200)
        }
        let store = TestStore(initialState: WatchAppFeature.State(snapshot: before)) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.watchEvent(.snapshotReceived(delivery))) {
            $0.snapshot = delivery
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        let heaviest: RecordingHapticsService.Call = heavier == .completion ? .celebrate : .stageAdvanced
        #expect(await haptics.calls == [heaviest])
    }

    @Test("a walk closes the ring only from short to met, on the same day")
    func closingTheRing() {
        let short = Self.walk(4_000)
        let met = Self.walk(5_100)
        #expect(met.closesRing(openIn: short))
        #expect(!met.closesRing(openIn: met), "already met: nothing was open")
        #expect(!met.closesRing(openIn: nil), "no ring before it")
        #expect(!short.closesRing(openIn: short), "still short")
        #expect(!Self.walk(5_100, on: Self.secondDay).closesRing(openIn: short), "yesterday's ring and today's are two")
    }

    // MARK: - The wrist's clock

    @Test("without a clock the glance is the phone's snapshot as it came, and with one it keeps the phone's timestamp")
    func glanceProjection() {
        let pushed = Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100)
        #expect(WatchAppFeature.State(snapshot: pushed).glance == pushed)

        let carried = WatchAppFeature.State(snapshot: pushed, glanceNow: Self.secondDay).glance
        #expect(carried.dayNumber == 2)
        #expect(carried.dailyWalk == DailyWalk(day: DayKey(Self.secondDay), steps: 0, goal: 4_800))
        // What `adopt` keeps the newer delivery by. The glance is never compared,
        // but a projection stamped with the wrist's clock would read as a newer push.
        #expect(carried.generatedAt == pushed.generatedAt)
    }

    /// The case the clock exists for. The phone pushes on a change, never at
    /// midnight, so the wrist opened in the morning is holding what the phone sent
    /// last night: day 1, and 4,000 of yesterday's 4,800.
    @Test("becoming active carries the glance onto the wrist's clock: the new day, and an empty ring")
    func becomingActiveReprojectsTheGlance() async {
        let pushed = Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100)
        let store = TestStore(initialState: WatchAppFeature.State(snapshot: pushed)) {
            WatchAppFeature()
        } withDependencies: {
            $0.date.now = Self.secondDay
            // The midnight tick sleeps on this and wakes at once, finds the day
            // unchanged, and reports nothing.
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.scenePhaseChanged(.active)) {
            $0.glanceNow = Self.secondDay
            $0.isFrontmost = true
        }
        #expect(store.state.glance.dayNumber == 2)
        #expect(store.state.glance.dailyWalk == DailyWalk(day: DayKey(Self.secondDay), steps: 0, goal: 4_800))
        // The phone's snapshot is kept as it came; only what is drawn moves.
        #expect(store.state.snapshot == pushed)
        await store.finish()
    }

    /// Midnight while the app is open: nothing arrives from the phone, so without the
    /// tick a glance left up across it keeps yesterday's day and yesterday's ring.
    /// Lowering the wrist in between leaves the glance on the display, dimmed, and it
    /// turns over all the same.
    @Test("the glance turns over at local midnight while the app is open, the wrist lowered included")
    func midnightTurnsTheGlanceOver() async {
        let calendar = Calendar.current
        // 23:30 on the tank's first day, with half an hour of it left.
        let lateEvening = Self.tankStart.addingTimeInterval(23.5 * 3600)
        // `startOfDay` over the added day rather than +86,400, as the tick finds it.
        let nextMidnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: Self.tankStart)!
        )
        let afterMidnight = nextMidnight.addingTimeInterval(6 * 60)

        // The clock the glance reads, moved by hand beside the `TestClock`: the tick
        // reports a boundary only when the day it wakes on is not the day it armed on.
        let wallClock = LockIsolated(lateEvening)
        let clock = TestClock()
        let pushed = Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100)
        let store = TestStore(initialState: WatchAppFeature.State(snapshot: pushed)) {
            WatchAppFeature()
        } withDependencies: {
            $0.date = DateGenerator { wallClock.value }
            $0.continuousClock = clock
        }

        await store.send(.scenePhaseChanged(.active)) {
            $0.glanceNow = lateEvening
            $0.isFrontmost = true
        }
        #expect(store.state.glance.dayNumber == 1)
        #expect(store.state.glance.dailyWalk == Self.walk(4_000))

        // The wrist lowered: no state moves, and the tick armed above keeps running.
        await store.send(.scenePhaseChanged(.inactive))

        wallClock.setValue(afterMidnight)
        await clock.advance(by: .seconds(nextMidnight.timeIntervalSince(lateEvening) + 1))
        await store.receive(\.dayChanged) {
            $0.glanceNow = afterMidnight
        }
        #expect(store.state.glance.dayNumber == 2)
        #expect(store.state.glance.dailyWalk == DailyWalk(day: DayKey(afterMidnight), steps: 0, goal: 4_800))

        // A second night in the same session is what the re-arm buys.
        let secondMidnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: nextMidnight)!
        )
        let secondMorning = secondMidnight.addingTimeInterval(6 * 60)
        wallClock.setValue(secondMorning)
        await clock.advance(by: .seconds(secondMidnight.timeIntervalSince(afterMidnight) + 1))
        await store.receive(\.dayChanged) {
            $0.glanceNow = secondMorning
        }
        #expect(store.state.glance.dayNumber == 3)

        // Still armed for a third. Going to the background is what stops it, and
        // `finish()` is the proof: a tick still sleeping would be an effect in flight.
        await store.send(.scenePhaseChanged(.background)) {
            $0.isFrontmost = false
        }
        await store.finish()
    }

    @Test("going to the background stops the tick, and a tick that lands after it changes nothing")
    func backgroundStopsTheTick() async {
        let clock = TestClock()
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 100)
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.date.now = Self.firstDay
            $0.continuousClock = clock
        }

        await store.send(.scenePhaseChanged(.active)) {
            $0.glanceNow = Self.firstDay
            $0.isFrontmost = true
        }
        await store.send(.scenePhaseChanged(.background)) {
            $0.isFrontmost = false
        }
        // The tick sleeps on a clock nothing advances, so a tick left running would
        // still be in flight here, and `finish()` would fail on it.
        await store.finish()

        // A tick that fired as the app left, landing after the cancel: no glance
        // left in front of anyone to turn over, so no clock read and no re-arm.
        await store.send(.dayChanged)
        await store.finish()
    }

    @Test("the glance report carries the day the glance draws, on the wrist's clock")
    func glanceReportCarriesTheWristsDay() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(glanceNow: Self.secondDay, isFrontmost: true)
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Pushed on the tank's first day and delivered on its second: the phone
        // worked out day 1, and the wrist draws, and reports, day 2.
        let pushed = Self.tankSnapshot(steps: 10_000, walk: Self.walk(4_000), at: 200)
        await store.send(.watchEvent(.snapshotReceived(pushed))) {
            $0.snapshot = pushed
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .watchTankViewed,
                properties: [
                    .tankId:             .string(Self.tankID.uuidString),
                    .speciesId:          .string("goldfish"),
                    .journeyId:          .string("freshwater-drift"),
                    .creatureStage:      .string("fry"),
                    .creatureStageIndex: .int(1),
                    .dayNumber:          .int(2),
                ]
            )),
        ])
    }

    // MARK: - Creature sprite

    /// Regression guard for the launch path, not for a feature.
    ///
    /// Both App Group reads must happen inside an effect. `AppGroup.containerURL`
    /// is a *computed* property, so every access runs a fresh
    /// `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`
    /// syscall - and the reducer runs on the main actor during launch. Doing
    /// this inline is the same class of mistake as activating the `WCSession`
    /// in the launch window, which froze the tank on device (see
    /// `WatchSyncFeatureTests.startDefersActivation` for the phone-side half).
    /// A `send` with no mutation closure is the assertion: move either read
    /// back into the reducer and `.onLoad` starts mutating state, failing here.
    @Test("onLoad reads the App Group in an effect, sprite key before snapshot")
    func onLoadReadsAppGroupOffTheReducer() async {
        // Seed both slices so the reads are deterministic rather than picking up
        // whatever a previous run left in the container. The sprite key is one
        // no fixture uses, so a file left behind can never satisfy another
        // test's lookup, and the bytes are deliberately not a real PNG - only
        // the key is under test here, and an undecodable sprite makes
        // `image(for:)` fall through to the placeholder as it should.
        WatchSnapshotStore.save(.empty)
        CreatureSpriteCache.save(pngData: Data([0x00]), key: Self.seededSpriteKey)

        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            // `events()` finishes immediately, so the launch subscription does
            // not outlive the test.
            $0.watchSyncService = QueuingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.onLoad)

        // Sprite key first, and the order is load-bearing: `snapshotLoaded` asks
        // the phone for any sprite the cache is missing, so arriving second is
        // what lets it see one an earlier session already received and skip a
        // redundant request.
        await store.receive(\.spriteCacheLoaded) {
            $0.cachedSpriteKey = Self.seededSpriteKey
        }
        await store.receive(\.snapshotLoaded) {
            $0.hasReportedGlance = true
        }
        await store.receive(\.glanceRendered)
        await store.finish()
    }

    @Test("adopting a tank snapshot asks the phone for the creature sprite the watch can't bundle")
    func missingSpriteIsRequested() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let snapshot = Self.tankSnapshot(steps: 10_000, at: 200)
        await store.send(.watchEvent(.snapshotReceived(snapshot))) {
            $0.snapshot = snapshot
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // Without this the wrist has no remedy for a missing sprite: it links no
        // art catalog, and the phone's outbox records what it *sent*, so after a
        // watch reinstall it would believe the art is already there.
        #expect(sync.calls.contains(.requestSprite(key: "goldfish-fry")))
    }

    @Test("a sprite is asked for once, not once per snapshot the phone pushes")
    func spriteRequestedOncePerKey() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Snapshots land on every step delivery; re-asking on each would pile
        // up queued transfers for a sprite already in flight.
        for seconds in [200.0, 300.0, 400.0] {
            await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(steps: 10_000, at: seconds))))
        }
        await store.finish()

        let requests = sync.calls.filter { $0 == .requestSprite(key: "goldfish-fry") }
        #expect(requests.count == 1)
    }

    @Test("a received sprite is adopted, and its arrival is what re-renders the glance")
    func receivedSpriteUpdatesState() async {
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        }

        // The cache is a file on disk, invisible to SwiftUI, so the key landing
        // in state is what makes the wrist redraw rather than sit on the
        // placeholder until some later snapshot changes something else.
        await store.send(.watchEvent(.spriteReceived(key: "goldfish-fry"))) {
            $0.cachedSpriteKey = "goldfish-fry"
        }
    }

    @Test("reachability returning allows one more request for a sprite still missing")
    func reachabilityRetriesSpriteRequest() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(steps: 10_000, at: 200),
                requestedSpriteKey: "goldfish-fry"
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
        }

        // A request sent while the phone was unreachable may never have been
        // answered; without this retry the wrist stays on the placeholder until
        // the next stage advance, days away on a steady-state tank.
        //
        // No state assertion: the marker is cleared and then immediately re-set
        // by the fresh request, in the same reducer run, so the net value is
        // unchanged. What the retry produces is the *call* below.
        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        #expect(sync.calls.contains(.requestSprite(key: "goldfish-fry")))
    }

    // MARK: - Glance report

    @Test("the first adopted snapshot reports the wrist glance, with the creature it drew")
    func firstAdoptedSnapshotReportsGlance() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 10,000 steps of tank #1's 40,000 over this fixture's 4-segment bar is
        // segment 1 - mid-ladder, so a payload reporting a constant stage rather
        // than the snapshot's own fails here.
        let snapshot = Self.tankSnapshot(steps: 10_000, at: 200)
        await store.send(.watchEvent(.snapshotReceived(snapshot))) {
            $0.snapshot = snapshot
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // Same shape the phone's `tank_viewed` reports, so the two devices'
        // glances are comparable - plus the day number, which the wrist is
        // handed precomputed and the phone derives.
        #expect(await recorder.commands == [
            .track(.init(
                id: .watchTankViewed,
                properties: [
                    .tankId:             .string(snapshot.tank!.id.uuidString),
                    .speciesId:          .string("goldfish"),
                    .journeyId:          .string("freshwater-drift"),
                    .creatureStage:      .string("fry"),
                    .creatureStageIndex: .int(1),
                    .dayNumber:          .int(1),
                ]
            )),
        ])
    }

    @Test("the glance is reported once per launch, not on every snapshot the phone pushes")
    func glanceReportedOncePerLaunch() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The phone fans a snapshot on every shared-state change, so a wrist
        // worn through a day of walking adopts dozens - one glance each would
        // make the event a step-delivery counter rather than a view count.
        for seconds in [200.0, 300.0, 400.0] {
            await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(steps: 10_000, at: seconds))))
        }
        await store.finish()

        let recorded = await recorder.commands
        let glances = recorded.filter { command in
            if case let .track(event) = command { return event.id == .watchTankViewed }
            return false
        }
        #expect(glances.count == 1)
    }

    @Test("a stale snapshot reports no glance - the wrist never drew it")
    func staleSnapshotReportsNoGlance() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(steps: 10_000, at: 200))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(steps: 0, at: 100)))) {
            // The stale snapshot is rejected, so the wrist still shows the
            // 10,000-step creature - and it is that one whose sprite gets asked
            // for, not the stale one's.
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.finish()

        #expect(await recorder.commands == [])
    }

    @Test("a wrist with no tank still reports a glance, with no creature to name")
    func tanklessGlanceReportsBareEvent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let tankless = Self.snapshot(at: 200)
        await store.send(.snapshotLoaded(tankless)) {
            $0.snapshot = tankless
            $0.hasReportedGlance = true
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // The "start a tank on your iPhone" empty state is still a glance, but
        // blank ids would show up as their own species in a breakdown.
        #expect(await recorder.commands == [.track(.init(id: .watchTankViewed))])
    }
}

// MARK: - Fixtures

extension WatchAppFeatureTests {

    /// A tankless snapshot — the wrist before a first tank exists. `seconds` is
    /// the phone's `generatedAt`, which is all the freshness guard reads.
    fileprivate static func snapshot(at seconds: TimeInterval) -> WatchTankSnapshot {
        WatchTankSnapshot(
            tank: nil,
            currentLifetimeSteps: 0,
            dayNumber: 0,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }

    fileprivate static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!

    /// A sprite key no other fixture produces, so seeding it into the shared
    /// App Group container cannot satisfy another test's cache lookup.
    fileprivate static let seededSpriteKey = "watch-app-feature-tests-seeded-key"

    /// The tank every fixture shows, unless a test says it is another one.
    fileprivate static let tankID = UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!
    /// A second tank, for a delivery that is not the one the wrist was showing.
    fileprivate static let otherTankID = UUID(uuidString: "00000000-0000-0000-0000-0000000000BB")!

    /// The first instant of the fixture tank's first day, in whatever zone the
    /// suite runs in: 21 September 2026, an ordinary night with no clock change
    /// on either side of it. Built from components rather than a timestamp so it
    /// is midnight here, which is what the day arithmetic below assumes.
    nonisolated static let tankStart: Date = Calendar.current.date(
        from: DateComponents(year: 2026, month: 9, day: 21)
    )!
    /// Mid-morning on the tank's first day, for a glance whose clock reads it.
    nonisolated static let firstDay = tankStart.addingTimeInterval(10 * 3600)
    /// Mid-morning on the tank's second day.
    nonisolated static let secondDay = Calendar.current.date(byAdding: .day, value: 1, to: firstDay)!

    /// Today's walk against a 4,800-step goal, on the tank's first day unless a
    /// test says otherwise: short of the goal below 4,800 steps, met at or above it.
    nonisolated static func walk(_ steps: Int, on day: Date = firstDay) -> DailyWalk {
        DailyWalk(day: DayKey(day), steps: steps, goal: 4_800)
    }

    /// A goldfish tank at a stage controlled by `steps` — the steps bar IS the
    /// growth bar, and at tank-ordinal 1 the budget is 40,000 steps over 4
    /// segments, so 0 steps → stage 0 and 10,000 → stage 1. `completed` sets
    /// `completedAt`, and `walk` is today's walk as the phone read it. The `id`
    /// is constant across calls unless `tankID` says otherwise, so the milestone
    /// check sees one continuous tank rather than a switch. `dayNumber` is what
    /// the phone worked out when it pushed: day 1, the tank's first.
    fileprivate static func tankSnapshot(
        steps: Int,
        completed: Bool = false,
        walk: DailyWalk? = nil,
        tankID: UUID = WatchAppFeatureTests.tankID,
        at seconds: TimeInterval
    ) -> WatchTankSnapshot {
        let tank = Tank(
            id: tankID,
            startedAt: tankStart,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            completedAt: completed ? tankStart.addingTimeInterval(500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dailyWalk: walk,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }
}

// A watch sync stub whose every call is inert, so the launch subscription
// finishes immediately rather than outliving the test.
private struct QueuingWatchSyncService: WatchSyncService {
    func activate() async {}
    func pushSnapshot(_ snapshot: WatchTankSnapshot) async {}
    func pushSprite(_ pngData: Data, key: String) async -> Bool { false }
    func requestSprite(key: String) async {}
    func isWatchPaired() async -> Bool { false }
    func events() -> AsyncStream<WatchSyncEvent> { AsyncStream { $0.finish() } }
}
