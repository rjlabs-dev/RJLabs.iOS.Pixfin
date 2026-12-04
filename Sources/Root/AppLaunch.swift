import AppDependencies
import Dependencies
import Foundation
#if os(iOS)
import ImageIO
#endif
import Models
// `TrialReminder`'s launch-time withdrawal.
import Paywall
import Progression
import SharedUI
import Sharing
// `WalkRemindersFeature`'s notification copy and `URL.walkReminders`.
import WalkReminders
import WhatsNew

/// Launch-time bootstrap invoked once from the iOS `UIApplicationDelegate`.
///
/// Lives in `Root` — the only package product the app target links — so the
/// thin `EntryPoint` can trigger launch setup without importing the service
/// layer (or any SDK) directly. Currently starts crash reporting; further
/// launch-time bootstrapping belongs here too.
public enum AppLaunch {

    public static func bootstrap() {
        #if DEBUG
        prepareUITestDependencies()
        #endif
        CrashReporter.start()
        // Without this, iOS drops any notification that comes due while the app
        // is on screen — a walk reminder would just never appear.
        NotificationPresenter.install()
        rescheduleWalkReminders()
        withdrawObsoleteTrialReminder()
        normalizeCurrentTankStepsSnapshot()
        recordChangelogVersionIfUnrecorded()
        recordFreeTanksStartedIfStarted()
        #if DEBUG
        applyUITestOverrides()
        seedGalleryIfEmpty()
        seedGalleryMemories()
        fillCurrentTankIfRequested()
        #endif
    }

    /// Records the current changelog version for a reader who has never had one.
    ///
    /// Runs once, at launch, and only over an empty value. It is what makes the
    /// "New" badge work at all: without it a reader who never opens the What's
    /// New screen keeps an empty record forever, and since an empty record
    /// deliberately means *nothing is new* (a fresh install has missed nothing,
    /// and a wrong guess the other way would badge all six releases at once),
    /// they would never be told about a release again.
    ///
    /// Seeding on the build that introduces the screen therefore shows nobody a
    /// badge today - correct, since nobody has missed anything on the build they
    /// are already running - and makes the *next* release the first thing that
    /// can be unseen.
    ///
    /// At launch rather than in `SettingsFeature.onLoad`, which is the other
    /// obvious home: a write there runs inside the reducer, and every existing
    /// `.onLoad` test would start depending on whatever the ambient
    /// `UserDefaults` happened to hold.
    private static func recordChangelogVersionIfUnrecorded() {
        let lastSeen = Shared(wrappedValue: "", .lastSeenChangelogVersion)
        guard lastSeen.wrappedValue.isEmpty else { return }
        lastSeen.withLock { $0 = Changelog.latestVersion }
    }

    /// Re-queues the walk reminders with freshly-resolved copy.
    ///
    /// Reminder requests carry their title and body as plain text, resolved when
    /// they were scheduled, and a repeating calendar trigger keeps them in the
    /// system queue indefinitely. So a user who switched language kept getting
    /// the old language until they next edited a reminder.
    ///
    /// Deferring the lookup to delivery is not an option: iOS resolves
    /// notification keys against the *system* language and ignores the per-app
    /// Preferred Language override (see the note on
    /// `WalkRemindersFeature.notificationTitle`). Rescheduling at launch works
    /// because changing that override always restarts the app, so this runs in
    /// the language the user just picked.
    ///
    /// Two more things ride on it. The text states the day's goal, which moves as the
    /// user's week does, so each launch re-states it (`@Shared(.dailyWalkGoal)`, the
    /// goal the tank last worked out - the tank re-queues too, the moment it moves). And
    /// the first launch after the update is what turns water reminders into walk
    /// reminders: the same schedule, re-queued with walk copy, while the cancel clears
    /// the water requests an older build left repeating in the system queue.
    ///
    /// It is also what keeps the reminders' window moving. They are queued as dated
    /// reminders a few weeks ahead rather than one repeating each (`WalkReminderPlan`), so
    /// each launch - a background one on a step delivery included - lays the window out
    /// again from today, naming the running tank's creature and what today's walk buys it.
    /// The first launch after that change clears the repeating ones an older build left,
    /// which share the walk reminders' identifier prefix.
    ///
    /// Cheap and idempotent: it cancels and re-adds the same requests, and does
    /// nothing at all when no reminders are set.
    private static func rescheduleWalkReminders() {
        #if DEBUG
        // A UI-test launch wipes the reminders a moment later in
        // `applyUITestOverrides`, so anything left from a prior run is noise.
        guard !UITestLaunchArgument.uiTestRun.isEnabled else { return }
        #endif
        let reminders = Shared<[WalkReminder]>(
            wrappedValue: [],
            .fileStorage(URL.walkReminders)
        ).wrappedValue
        guard !reminders.isEmpty else { return }
        let goal = Shared(wrappedValue: 0, .dailyWalkGoal).wrappedValue
        let walk = Shared<DailyWalk?>(wrappedValue: nil, .dailyWalk).wrappedValue
        let companion = WalkReminderCompanion(
            tank: Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue,
            lifetimeSteps: Shared(wrappedValue: 0, .currentLifetimeSteps).wrappedValue
        )
        @Dependency(\.notificationsService) var notificationsService
        Task {
            try? await WalkRemindersFeature.schedule(
                reminders,
                goal: goal,
                walk: walk,
                companion: companion,
                now: Date(),
                using: notificationsService
            )
        }
    }

    /// Takes the free trial's reminder down once it has nothing to warn about - the trial was
    /// cancelled, refunded or is already over - so a reader who cancelled on day two is not
    /// told on day eleven to cancel. See `TrialReminder.withdrawIfObsolete`, which asks StoreKit
    /// only when a reminder is queued and leaves it in place on any answer short of a "no".
    ///
    /// On every launch, background ones included: a queued reminder does not need the app
    /// opened to come due, so the chance to take it down should not either. It never touches
    /// the walk reminders, whose re-schedule above cannot touch it either - the two are kept
    /// under different identifier prefixes for exactly that.
    ///
    /// TODO: Remove with `TrialReminder` once no reminder an older build queued can still be
    /// pending - nothing has queued one since the paywall's reminder page went (2026-11-20).
    private static func withdrawObsoleteTrialReminder() {
        @Dependency(\.notificationsService) var notificationsService
        @Dependency(\.subscriptionService) var subscriptionService
        Task {
            await TrialReminder.withdrawIfObsolete(
                notificationsService: notificationsService,
                subscriptionService: subscriptionService
            )
        }
    }

    /// Records in the Keychain the free tanks already started, for anybody who started them
    /// before the Keychain flags existed (`firstTankStarted`, `secondTankStarted`): a tank on
    /// the device or a count above nought for the first, a count above one for the second.
    /// Without it, an existing user who deleted and reinstalled the app would be handed a free
    /// tank again whenever iCloud could not bring their count back. Idempotent, and a no-op on
    /// a fresh install or a reinstall before the launch restore (which records them itself
    /// when it brings a count back).
    private static func recordFreeTanksStartedIfStarted() {
        let count = Shared(wrappedValue: 0, .lifetimeTanksStarted).wrappedValue
        let firstTankStarted = Shared(wrappedValue: false, .firstTankStarted)
        if !firstTankStarted.wrappedValue,
           count > 0 || Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue != nil {
            firstTankStarted.withLock { $0 = true }
        }
        let secondTankStarted = Shared(wrappedValue: false, .secondTankStarted)
        if !secondTankStarted.wrappedValue, count > 1 {
            secondTankStarted.withLock { $0 = true }
        }
    }

    /// One-time normalization now that steps are counted per-tank. Older tanks
    /// captured a non-zero `tankStartStepsSnapshot` (a since-`startOfDay`
    /// baseline, or on one broken build the device-lifetime total). HealthSync
    /// now anchors the step observer at the tank's `startedAt`, so
    /// `currentLifetimeSteps` already means "steps since this tank" and the
    /// snapshot must be 0 — otherwise the per-tank steps bar subtracts a stale
    /// baseline and reads 0. Zero it for any in-flight tank. Idempotent (no-op
    /// once the snapshot is 0, which is what new tanks write).
    private static func normalizeCurrentTankStepsSnapshot() {
        let tank = Shared<Tank?>(wrappedValue: nil, .currentTank)
        guard var value = tank.wrappedValue, value.tankStartStepsSnapshot != 0 else { return }
        value.tankStartStepsSnapshot = 0
        tank.withLock { $0 = value }
    }

    #if DEBUG
    /// XCUITest dependency overrides — MUST run before any `@Dependency` is resolved (hence
    /// first in `bootstrap`). Every UI-test launch gets a subscription mock, flagged or not, so
    /// the run never reads real StoreKit: with `premiumEntitlement` set it's the lifetime mock, so
    /// the async launch reconcile re-derives `.lifetime` instead of overwriting the seed below;
    /// with no flag it's the free-tier mock, so the simulator's persistent transaction store can't
    /// publish a stale entitlement over the clean-slate reset (see the `else` branch). It gets a
    /// rating prompt that shows nothing as well (`MockReviewPromptService`).
    private static func prepareUITestDependencies() {
        guard UITestLaunchArgument.uiTestRun.isEnabled else { return }
        prepareDependencies {
            // Isolate appStorage to an ephemeral, wiped-each-run suite so preference writes
            // (`hasSeenOnboarding`, `soundEnabled`, the lifetime-steps cache) never leak into a
            // normal dev launch, which reads `UserDefaults.standard`. Mirrors the file-container
            // isolation in `AppGroup`. The wiped suite also means `hasSeenOnboarding` defaults to
            // `false`, so onboarding shows without the old `-hasSeenOnboarding NO` argument-domain
            // override (which targeted `.standard` and no longer applies here).
            let suiteName = "pixfin-uitest"
            if let defaults = UserDefaults(suiteName: suiteName) {
                defaults.removePersistentDomain(forName: suiteName)
                $0.defaultAppStorage = defaults
            }
            // No rating dialog under test. A development build shows Apple's on every request,
            // and it would sit over the app and over every tap the test makes after it. A normal
            // development run keeps it.
            $0.reviewPromptService = MockReviewPromptService()
            // Pick the subscription mock for the active paywall/entitlement flag. The real
            // service is never used under test: it re-derives from the simulator-wide StoreKit
            // transaction store, which would clobber the seeded entitlement — with `.notSubscribed`
            // when that store is empty, and with a stale premium/trial when it is not.
            if UITestLaunchArgument.premiumEntitlement.isEnabled {
                $0.subscriptionService = MockSubscriptionServicePaidLifetimeTier()
            } else if UITestLaunchArgument.freeTierSubscriptionMock.isEnabled {
                // Free-tier mock whose `purchase` completes in-process (no StoreKit sheet).
                $0.subscriptionService = MockSubscriptionServiceFreeTier()
            } else if UITestLaunchArgument.restorePremiumSubscriptionMock.isEnabled {
                // Free-tier mock whose `restorePurchases` recovers premium in-process.
                $0.subscriptionService = MockSubscriptionServiceRestoreToPremium()
            } else if UITestLaunchArgument.failingPurchaseSubscriptionMock.isEnabled {
                // Mock whose `purchase` always throws — the paywall purchase-failure path.
                $0.subscriptionService = MockSubscriptionServiceFailingPurchase()
            } else if UITestLaunchArgument.cancelledPurchaseSubscriptionMock.isEnabled {
                $0.subscriptionService = MockSubscriptionServiceCancelledPurchase()
            } else if UITestLaunchArgument.specialOfferPurchaseSubscriptionMock.isEnabled {
                $0.subscriptionService = MockSubscriptionServiceCancelledPurchase(specialOfferPurchaseSucceeds: true)
            } else if UITestLaunchArgument.failingProductLoadSubscriptionMock.isEnabled {
                // Mock whose price fetch fails once then recovers — the paywall price-load
                // failure → retry path.
                $0.subscriptionService = MockSubscriptionServiceFailingProductLoad()
            } else {
                // No subscription flag → free tier, explicitly. NOT the real service: StoreKit's
                // transaction store lives in the *simulator*, not the app container, so neither
                // the clean-slate reset below nor the isolated App-Group/appStorage containers can
                // reach it. Any transaction left there — a purchase made by hand in a dev run, or
                // one seeded through Xcode's StoreKit configuration — survives every relaunch and
                // reinstall, and the launch reconcile would publish it over the `.notSubscribed`
                // the reset just wrote. That is what once made Settings' subscription row read
                // "Trial active" on a free-tier test and open Apple's manage-subscriptions sheet
                // instead of the paywall. No e2e test wants the real StoreKit environment —
                // the flagged branches above all mock it — so the unflagged default mocks it too,
                // and the suite is isolated from whatever the simulator remembers.
                $0.subscriptionService = MockSubscriptionServiceFreeTier()
            }
        }
    }

    /// XCUITest state overrides. Every UI-test launch starts from a clean slate: all persisted
    /// `@Shared` slices are wiped to their defaults (`resetPersistedSharedState`) so nothing leaks
    /// between runs — the simulator keeps the App-Group container + UserDefaults across launches,
    /// so an e2e test must never depend on what a prior run left behind. The seed branches then
    /// layer deterministic positive state on top: `completeOnboarding` forces `hasSeenOnboarding`
    /// (a Bool the argument domain won't coerce *true* through `@Shared(.appStorage)`);
    /// `seedActiveTank` seats a tank; `premiumEntitlement`
    /// seeds `.lifetime` immediately so there's no "not premium" frame before the StoreKit
    /// reconcile lands on the same value. Gated on `uiTestRun` (always set by `PixfinUITestCase`)
    /// so a normal dev launch is untouched.
    ///
    /// State that lives OUTSIDE the app — the simulator's StoreKit transaction store — can't be
    /// wiped from here at all; `prepareUITestDependencies` mocks it out of reach instead.
    private static func applyUITestOverrides() {
        guard UITestLaunchArgument.uiTestRun.isEnabled else { return }
        resetPersistedSharedState()

        // A version below the whole catalog, so every release is marked and the Settings row
        // badges. Deliberately not a real one: pinning it to an actual version would make the
        // test's expectations shift each time a release is prepended.
        if UITestLaunchArgument.seedUnseenChangelog.isEnabled {
            Shared(wrappedValue: "", .lastSeenChangelogVersion).withLock { $0 = "0.0.1" }
        }
        if UITestLaunchArgument.completeOnboarding.isEnabled {
            Shared(wrappedValue: false, .appStorage("hasSeenOnboarding")).withLock { $0 = true }
        }
        // Two tanks started before, so the free tanks are spent; a tank seed below writes its
        // own ordinal over the count.
        if UITestLaunchArgument.freeTanksSpent.isEnabled {
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 2 }
            Shared(wrappedValue: false, .firstTankStarted).withLock { $0 = true }
            Shared(wrappedValue: false, .secondTankStarted).withLock { $0 = true }
        }
        // A tank named and stopped at the paywall, which is what a launch shuts the gate on.
        if UITestLaunchArgument.newTankKept.isEnabled,
           let betta = BundledSpeciesRepository().species(id: "betta") {
            Shared<NewTankDraft?>(wrappedValue: nil, .newTankDraft).withLock {
                $0 = NewTankDraft(species: betta, journeyID: "quiet-pond", name: "Pip", variantID: nil)
            }
        }
        // Seat a fresh active tank so Tank e2e tests land straight on the active-tank layout.
        if UITestLaunchArgument.seedActiveTank.isEnabled, let tank = seededActiveTank() {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = tank.tankOrdinal }
        }
        // Seat a tank one step short of completion, and have the mock deliver the last step a few
        // seconds in, so the tank completes on its own - exercises the completion-payoff e2e the
        // way a real step delivery would.
        if UITestLaunchArgument.seedNearCompleteTank.isEnabled, let tank = seededNearCompleteTank() {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = tank.tankOrdinal }
            deliverFinalStepSoon(for: tank)
        }
        // Seat a tank nobody has walked and deliver its whole budget in one go a few seconds in -
        // the app opened after days away, where the bar travels its entire length, crosses every
        // growth line and completes at the end of the same delivery.
        if UITestLaunchArgument.seedWholeWalkOnOpen.isEnabled,
           let tank = seededNearCompleteTank(startedDaysAgo: 14) {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = tank.tankOrdinal }
            deliverWholeWalkSoon(for: tank)
        }
        if UITestLaunchArgument.premiumEntitlement.isEnabled {
            Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }
        }
        seedScreenshotStateIfRequested()
    }

    /// Seed the polished, deterministic states the App Store screenshots capture
    /// (`ScreenshotUITests` + fastlane snapshot). Each `screenshot*` flag seats its frame's whole
    /// state - a tank and the walking behind it, a collection, the tour's answers - in the
    /// App-Group slices and the HealthKit mock, so the captured screen needs no manual setup.
    /// Runs only under `uiTestRun`, after the clean-slate reset, so a normal dev launch is
    /// untouched.
    private static func seedScreenshotStateIfRequested() {
        let now = Date()
        let cal = Calendar.current

        func daysActive(_ n: Int) -> Set<DayKey> {
            Set((0..<n).compactMap { cal.date(byAdding: .day, value: -$0, to: now).map { DayKey($0, calendar: cal) } })
        }
        func makeTank(_ speciesID: String, _ theme: SpeciesTheme, ordinal: Int, startedDaysAgo: Int,
                      at time: (hour: Int, minute: Int)? = nil, completed: Bool, name: String) -> Tank? {
            screenshotTank(speciesID, theme, ordinal: ordinal, startedDaysAgo: startedDaysAgo, at: time,
                           completed: completed, name: name, now: now, calendar: cal)
        }
        func setTank(_ t: Tank?) { Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = t } }
        func setDays(_ s: Set<DayKey>) { Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = s } }
        func setOrdinal(_ n: Int) { Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = n } }
        // Set both the shared counter AND the mock so HealthSync's observer re-derives the same
        // value rather than overwriting it toward 0.
        func setSteps(_ n: Int) {
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = n }
            MockHealthKitService.setSteps(n)
        }

        // 02_Grow - Goldie the goldfish on Day 4 of a first tank, a sub-adult a day's walk from
        // its next stage (`walkTank`). Paired test-side with `screenshotPose`, which holds the
        // creature still where the capture can record its frame, `screenshotDiverHello`, which
        // puts Pixfin's line up and raises the creature for it, and `premiumEntitlement`.
        //
        // Today's walk reads the curated week, as 03_Plan's does: the mock's own count sits whole
        // on today, so without it the line under the bar would read the tank's 34,420 as today's
        // steps. The mock cannot read this flag itself, so the seed asks for the history.
        if UITestLaunchArgument.screenshotGrow.isEnabled, let tank = walkTank(now: now, calendar: cal) {
            setTank(tank); setOrdinal(tank.tankOrdinal)
            setSteps(walkSteps)
            setDays(daysActive(4))
            MockHealthKitService.useCuratedHistory()
        }

        // 04_Collect - the Gallery with 12 of the 32 species collected, and no tank running
        // (`screenshotCollection`). Its tanks ran back to back, so the days active are their
        // days, which is every day since the first of them started.
        if UITestLaunchArgument.screenshotCollect.isEnabled {
            let collection = screenshotCollection(now: now, calendar: cal)
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords).withLock { $0 = collection }
            setOrdinal(collection.count)
            setDays(daysActive(collection.reduce(0) { $0 + $1.daysToComplete }))
        }

        // 03_Plan - the Progress tab, over a plan six weeks old. Every card's steps come from
        // `MockHealthKitService`'s curated history (reading the `screenshotProgress` raw key),
        // which the tab reads once and slices: walking that rose over those weeks, so the plan's
        // goal went from 4,800 a day to today's 6,400, half the way to 8,000, with this week
        // mostly met. Today is met too, unless the capture asks for it part walked
        // (`screenshotTodayPartWalked`, read by the mock), which 03_Plan does, so its ring is
        // caught mid-walk.
        //
        // The plan starts on the day the history's walking starts to rise
        // (`MockHealthKitService.curatedPlanStart`) - seated on any other day it would not start
        // from 4,800 - and stays: the launch seats a plan's first day only while none is set.
        //
        // Behind it Bubbles the betta, a week into tank #15, started at half past seven six days
        // ago, whose live count is exactly the steps the history holds since then
        // (`MockHealthKitService.curatedSteps(since:)`). So the tank, the days Your companion
        // dates its stages from and the history agree: a juvenile reached yesterday, the fry two
        // days after the tank started, and the sub-adult due tomorrow. `ProgressUITests` looks for
        // Bubbles on Your companion.
        if UITestLaunchArgument.screenshotProgress.isEnabled,
           let tank = makeTank("betta", .freshwater, ordinal: 15, startedDaysAgo: 6, at: (7, 30),
                               completed: false, name: "Bubbles") {
            setTank(tank); setOrdinal(15)
            setSteps(MockHealthKitService.curatedSteps(since: tank.startedAt))
            setDays(daysActive(340))
            Shared<DayKey?>(wrappedValue: nil, .planStartedOn)
                .withLock { $0 = MockHealthKitService.curatedPlanStart() }
        }
    }

    /// A tank for a screenshot seed: `speciesID` in `journeyID`, or its theme's default journey,
    /// started `startedDaysAgo` days before `now`.
    ///
    /// `time` pins the hour the tank started, which makes its first day a fixed share of a whole
    /// one wherever a capture reads that day's steps; without it the tank started at this
    /// moment's time of day, `startedDaysAgo` days back.
    private static func screenshotTank(
        _ speciesID: String,
        _ theme: SpeciesTheme,
        ordinal: Int,
        startedDaysAgo: Int,
        at time: (hour: Int, minute: Int)? = nil,
        completed: Bool,
        name: String,
        journeyID: Journey.ID? = nil,
        now: Date,
        calendar: Calendar
    ) -> Tank? {
        guard let species = BundledSpeciesRepository().species(id: speciesID) else { return nil }
        let journeys = BundledJourneyRepository()
        let journey = journeyID.flatMap { journeys.journey(id: $0) } ?? journeys.defaultJourney(for: theme)
        let day = calendar.date(byAdding: .day, value: -startedDaysAgo, to: now) ?? now
        let startedAt = time.flatMap {
            calendar.date(bySettingHour: $0.hour, minute: $0.minute, second: 0, of: day)
        } ?? day
        return Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: name,
            completedAt: completed ? now : nil
        )
    }

    /// 02_Grow's tank: Goldie the goldfish, in Still Water, on Day 4 of a first tank. Still Water
    /// is the app's teal, where Freshwater's default journey reads pale.
    private static func walkTank(now: Date, calendar: Calendar) -> Tank? {
        screenshotTank(
            "goldfish", .freshwater, ordinal: 1, startedDaysAgo: 3, at: (8, 30),
            completed: false, name: "Goldie", journeyID: BundledJourneyRepository.JourneyID.stillWater,
            now: now, calendar: calendar
        )
    }

    /// The steps 02_Grow's tank has walked: past the sub-adult line, three quarters of a first
    /// tank's budget, and within a day's goal of the next line, so Pixfin can say Goldie reaches
    /// the next stage tomorrow. Not round, as a real count never is.
    private static let walkSteps = 34_420

    /// 04_Collect's Gallery: 12 of the 32 species collected, across every biome, with Goldie
    /// the goldfish and Bubbles the betta among them.
    ///
    /// The grid draws the catalog in biome order, so which tiles the first screen shows is fixed
    /// by the layout rather than by this list. What the list decides is which of them are
    /// collected: the screenshot lifts the guppy, the river stingray and the river dolphin off
    /// the first screen (and four more on the iPad, `ScreenshotUITests.collectTilesPad`), and the
    /// product page header the Freshwater row's goldfish, betta and guppy, so those have to be
    /// in here. The goldfish and the clownfish are raised twice, so the grid carries an x2 badge
    /// or two beside the ones, the lifted goldfish's among them; a grid of ones looks staged.
    ///
    /// The tanks run back to back up to yesterday, each on its theme's default journey, each its
    /// ordinal's whole budget.
    static func screenshotCollection(now: Date, calendar: Calendar) -> [GalleryRecord] {
        // Oldest first: the ordinals count up from Bubbles' first tank.
        let raised: [(species: String, name: String, days: Int)] = [
            ("betta", "Bubbles", 5),
            ("goldfish", "Goldie", 7),
            ("clownfish", "Sunny", 8),
            ("river-dolphin", "Encantado", 9),
            ("koi", "Kohaku", 10),
            ("guppy", "Pip", 7),
            ("octopus", "Octavia", 9),
            ("poison-frog", "Varadero", 8),
            ("jellyfish", "Luna", 10),
            ("seahorse", "Pegasus", 8),
            ("genji-firefly", "Hotaru", 9),
            ("river-stingray", "Pérola", 8),
            ("clownfish", "Marmalade", 7),
            ("goldfish", "Goldie", 6),
        ]
        let species = BundledSpeciesRepository()
        let journeys = BundledJourneyRepository()
        var completedAt = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        var records: [GalleryRecord] = []
        // Newest first, walking back from yesterday, each tank started the day after the one
        // before it grew up. A tank's days are its day counter at completion, so it started
        // one day fewer than that before it completed.
        for (index, entry) in raised.enumerated().reversed() {
            guard let creature = species.species(id: entry.species) else { continue }
            let ordinal = index + 1
            let journey = journeys.defaultJourney(for: creature.theme)
            let startedAt = calendar.date(byAdding: .day, value: -(entry.days - 1), to: completedAt) ?? completedAt
            records.append(GalleryRecord(
                id: UUID(uuidString: String(format: "0c000000-0000-0000-0000-%012d", ordinal))!,
                tankID: UUID(uuidString: String(format: "0d000000-0000-0000-0000-%012d", ordinal))!,
                tankOrdinal: ordinal,
                creatureName: entry.name,
                species: creature,
                theme: creature.theme,
                journeyID: journey.id,
                growthSegmentsPerBar: max(1, creature.stageCount - 1),
                stepsSegmentsPerBar: journey.segmentsPerBar,
                startedAt: startedAt,
                completedAt: completedAt,
                daysToComplete: entry.days,
                totalSteps: ProgressionBudgets.stepsBudget(forTankOrdinal: ordinal),
                seed: UInt64(ordinal)
            ))
            completedAt = calendar.date(byAdding: .day, value: -1, to: startedAt) ?? startedAt
        }
        return records
    }

    /// Wipe every persisted `@Shared` slice back to its DEBUG default so no state survives from a
    /// prior XCUITest run. Mirrors the `default:` of each key in `SharedKeys.swift`. The in-memory
    /// `galleryRecords` slice resets itself each launch (re-seeded by `seedGalleryIfEmpty`), so it
    /// is intentionally absent. **Keep this list in step with `SharedKeys.swift`** — a newly added
    /// persisted slice must be reset here too, or it can leak across e2e runs.
    private static func resetPersistedSharedState() {
        Shared(wrappedValue: false, .appStorage("hasSeenOnboarding")).withLock { $0 = false }
        Shared(wrappedValue: OnboardingProfile(), .onboardingProfile).withLock { $0 = OnboardingProfile() }
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = nil }
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 0 }
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 0 }
        // A development build keeps the Keychain's flags in the App Group container
        // (`MockKeychain`); cleared with the rest all the same.
        Shared(wrappedValue: false, .firstTankStarted).withLock { $0 = false }
        Shared(wrappedValue: false, .secondTankStarted).withLock { $0 = false }
        Shared<NewTankDraft?>(wrappedValue: nil, .newTankDraft).withLock { $0 = nil }
        Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = [] }
        // Reset to nil, so the app seats the run's own day once the launch restore answers,
        // exactly as it does on a fresh install.
        Shared<DayKey?>(wrappedValue: nil, .planStartedOn).withLock { $0 = nil }
        Shared(wrappedValue: false, .soundEnabled).withLock { $0 = false }
        Shared(wrappedValue: true, .weatherEnabled).withLock { $0 = true }
        Shared(wrappedValue: .system, .appearanceMode).withLock { $0 = .system }
        Shared(wrappedValue: "", .lastSeenChangelogVersion).withLock { $0 = "" }
        Shared(wrappedValue: .collection, .gallerySegment).withLock { $0 = .collection }
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .notSubscribed }
        Shared(wrappedValue: false, .entitlementResolved).withLock { $0 = false }
        Shared<DailyWalk?>(wrappedValue: nil, .dailyWalk).withLock { $0 = nil }
        Shared(wrappedValue: 0, .dailyWalkGoal).withLock { $0 = 0 }
        Shared(wrappedValue: 0, .dailyWalkCheeredDay).withLock { $0 = 0 }
        Shared(wrappedValue: DiverLineHistory.fresh, .diverLineHistory).withLock { $0 = .fresh }
        Shared(wrappedValue: false, .diverTapTipSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverVoiceOfferAnswered).withLock { $0 = false }
        Shared(wrappedValue: false, .diverVoiceEnabled).withLock { $0 = false }
        Shared(wrappedValue: false, .diverSoundOfferAnswered).withLock { $0 = false }
        Shared(wrappedValue: false, .diverCreatureTapDemoShown).withLock { $0 = false }
        Shared(wrappedValue: 0, .diverTapDemoDay).withLock { $0 = 0 }
        Shared(wrappedValue: 0, .diverCreatureTouchesKnown).withLock { $0 = 0 }
        Shared(wrappedValue: false, .diverWeatherTipSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverRemindersTipSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverReviewOfferMade).withLock { $0 = false }
        Shared(wrappedValue: false, .diverCompletionReviewOfferSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverShareOfferMade).withLock { $0 = false }
        Shared<[TankMemory]>(wrappedValue: [], .tankMemories).withLock { $0 = [] }
        // The memories' photo files sit beside the slice in the run's own container, the
        // full-size ones iCloud has in its cache.
        try? FileManager.default.removeItem(at: MemoryPhotoFiles.directory)
        try? FileManager.default.removeItem(at: MemoryPhotoFiles.cacheDirectory)
        // Reminders aren't in `SharedKeys.swift` — the key is defined inline in
        // `WalkRemindersFeature` as `.fileStorage(URL.walkReminders)`, which still points at
        // the water-reminders file it inherited. Keep this path in sync.
        let remindersURL = AppGroup.containerURL.appending(component: "water-reminders.json")
        Shared<[WalkReminder]>(wrappedValue: [], .fileStorage(remindersURL)).withLock { $0 = [] }
    }

    /// Dev only: the gallery slice is in-memory in DEBUG (resets each launch),
    /// so seed it with the 54-creature roster at launch so the gallery always
    /// opens onto a full set of sprites. Writing the value (rather than baking
    /// the seed into the key's `default`) keeps every binding consistent — the
    /// gallery repo and Tank's archive view read the same written slice, so
    /// completing a tank extends the roster instead of replacing it — and keeps
    /// reducer tests (which never call `bootstrap`) on the empty default.
    private static func seedGalleryIfEmpty() {
        // A UI test exercising the empty-roster state opts out of the dev seed; the in-memory
        // slice then stays at its `[]` default for the run.
        if UITestLaunchArgument.emptyGallery.isEnabled { return }
        let gallery = Shared(wrappedValue: [], .galleryRecords)
        guard gallery.wrappedValue.isEmpty else { return }
        // Laid out as one reader's history behind the running tank (or today, with none): every
        // tank after the one before it, the newest finishing as the running one began, with the
        // app's own step budgets. The fixed-date seed stays for tests and snapshots.
        let currentTank = Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue
        let history = MockGalleryRepository.chronologicalSeed(
            endingBefore: currentTank?.startedAt ?? Date(),
            stepsBudget: ProgressionBudgets.stepsBudget(forTankOrdinal:)
        )
        gallery.withLock { $0 = history }
    }

    /// Dev only: the seeded tanks' memories (`MockGalleryRepository.memorySeed`), so the
    /// Gallery's Memories segment and the entries have a varied set to show. The roster is laid
    /// out afresh on every launch, relative to today, while `tankMemories` persists in DEBUG, so
    /// the seeded memories are replaced each launch (by their fixed ids) to keep their dates
    /// inside their tanks' runs. A memory the developer kept is never touched. Each seeded photo gets a drawn stand-in picture, written through the live
    /// repository (so it is a real HEIC pair, as a camera photo would be) the first time it is
    /// missing, off the main actor.
    ///
    /// Not in UI test runs: they start from an empty slice (`resetPersistedSharedState`) and
    /// seed what they need themselves.
    private static func seedGalleryMemories() {
        guard !UITestLaunchArgument.uiTestRun.isEnabled,
              !UITestLaunchArgument.emptyGallery.isEnabled
        else { return }
        let records = Shared(wrappedValue: [], .galleryRecords).wrappedValue
        let seeded = MockGalleryRepository.memorySeed(for: records)
        let seededIDs = MockGalleryRepository.memorySeedIDs
        let memories = Shared(wrappedValue: [], .tankMemories)
        memories.withLock { kept in
            kept.removeAll { seededIDs.contains($0.id) }
            for memory in seeded where kept.memory(tankID: memory.tankID, keptOnSameDayAs: memory.createdAt) == nil {
                kept.append(memory)
            }
        }
        #if os(iOS)
        // Missing, or drawn before thumbnails grew to their present size: redrawn, both files.
        // Each keeps its place in the seed as its picture's variant, so a redraw looks the same.
        let photos = MockGalleryRepository.memorySeedPhotoIDs.enumerated().filter { _, id in
            Self.thumbnailLongSide(MemoryPhotoFiles.thumbnailURL(id: id))
                .map { $0 < MemoryPhotoRepositoryImpl.thumbnailLongSide } ?? true
        }
        guard !photos.isEmpty else { return }
        Task.detached(priority: .utility) {
            let repository = MemoryPhotoRepositoryImpl()
            for (index, id) in photos {
                let picture = MemoryStandInPicture.draw(variant: index)
                try? await repository.save(CapturedPhoto(image: picture), id: id)
            }
        }
        #endif
    }

    #if os(iOS)
    /// The long side of the picture at `url`, in pixels, read from its header; `nil` when
    /// there is no readable picture there.
    private static func thumbnailLongSide(_ url: URL) -> CGFloat? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return CGFloat(max(width, height))
    }
    #endif

    /// A fresh, active (un-completed) tank for the `seedActiveTank` UI-test hook —
    /// freshwater betta, day 1, no steps. Mirrors `TankFeature.beginNewTank`'s
    /// construction (ordinal 1, growth segments = stageCount − 1, steps segments =
    /// the journey's). Returns nil only if the betta species isn't in the bundled
    /// catalog (never in practice — defensive).
    private static func seededActiveTank() -> Tank? {
        guard let species = BundledSpeciesRepository().species(id: "betta") else { return nil }
        let journey = BundledJourneyRepository().defaultJourney(for: .freshwater)
        return Tank(
            startedAt: .init(),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
    }

    /// A freshwater betta, started `startedDaysAgo` days ago, for the two completion UI-test
    /// hooks - `seedNearCompleteTank` and `seedWholeWalkOnOpen`. Defaults to tank #1; tests can
    /// select later completions to exercise the paywall cadence.
    ///
    /// The tank alone - its steps are seeded by whichever delivery helper the caller pairs it
    /// with, and each schedules the delivery that completes it. Started in the past rather than
    /// now so the completion archives a believable "days to complete" instead of "1 day"; a whole
    /// unwalked budget arriving at once wants a longer past than a single final step does, which
    /// is what the parameter is for.
    ///
    /// The betta's five stages give a four-segment bar, so a delivery spanning the whole budget
    /// crosses four growth lines - enough for the pacing to be worth watching rather than a
    /// single flourish at the end.
    private static func seededNearCompleteTank(startedDaysAgo: Int = 3) -> Tank? {
        guard let species = BundledSpeciesRepository().species(id: "betta") else { return nil }
        let journey = BundledJourneyRepository().defaultJourney(for: .freshwater)
        let now = Date()
        let ordinal = max(1, UITestLaunchValue.nearCompleteTankOrdinal.stringValue.flatMap(Int.init) ?? 1)
        return Tank(
            startedAt: Calendar.current.date(byAdding: .day, value: -startedDaysAgo, to: now) ?? now,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
    }

    /// Puts `tank` one step short of its budget now and delivers that last step `delay` later, so
    /// the tank completes on its own the way a real one does when a step delivery fills its bar.
    ///
    /// Sets the shared counter AND the mock: HealthSync's observer re-derives from the mock, and a
    /// counter the mock disagreed with would be overwritten back toward 0 - which would also make
    /// `stepsReadAccess()`, just "did a read return > 0", report the missing-steps notice under the
    /// bar. The step count is absolute, so it is offset by the tank's own snapshot.
    ///
    /// One step short rather than full, because a full bar is the completion condition: completing
    /// during launch would swap the tank for the celebration screen before anything had rendered
    /// it, and a test waiting on the transition would have nothing to see.
    private static func deliverFinalStepSoon(for tank: Tank, after delay: Duration = .seconds(4)) {
        let target = tank.tankStartStepsSnapshot + ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = target - 1 }
        MockHealthKitService.setSteps(target - 1)
        MockHealthKitService.rampSteps(to: target, after: delay, over: .seconds(1))
    }

    /// Leaves `tank` all but unwalked and delivers its whole budget `delay` later, in one tick.
    ///
    /// The counterpart to `deliverFinalStepSoon`, and the difference is the point: that one moves
    /// the bar by a single step, this one moves it from empty to full. A single delivery rather
    /// than a climb, because that is what a walk taken while the app was closed actually is - the
    /// observer's next tick carries the cumulative total. A climb would arrive as twenty
    /// deliveries a second, each nudging a travel already under way, which is a live walk instead.
    ///
    /// **One step rather than none**, and that single step is load-bearing rather than sloppy.
    /// `stepsReadAccess()` is "did a read return more than zero", so a tank at literally zero
    /// reads as *no Health access*: HealthSync would leave the step observer unarmed, the
    /// delivery below would never be picked up, and the connect-Health notice would sit under the
    /// bar instead. The mock cannot answer that question from its `denyPermissions` flag either -
    /// onboarding's grant-path tests launch unseeded and depend on an empty step store reading as
    /// not-connected. One step of a 40,000-step budget is 0.0025% of the bar.
    ///
    /// **Six seconds rather than the four a single final step gets**, and the extra two are
    /// bought deliberately: this seed's test asserts INSIDE the travel - that the bar was drawn
    /// carrying a moved count before the celebration took the screen - and that assertion is only
    /// honest if the launch has certainly settled before the delivery lands. A cold simulator can
    /// spend most of four seconds launching.
    private static func deliverWholeWalkSoon(for tank: Tank, after delay: Duration = .seconds(6)) {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        let start = tank.tankStartStepsSnapshot + 1
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = start }
        MockHealthKitService.setSteps(start)
        MockHealthKitService.deliverSteps(tank.tankStartStepsSnapshot + budget, after: delay)
    }

    /// Walks the ACTIVE tank to one step short of completion, then delivers the last step a few
    /// seconds later so you watch it complete.
    ///
    /// A fill, not a seed: it reads whatever `currentTank` already holds and moves only its steps,
    /// so the creature you have been raising stays that creature - species, theme, journey, name,
    /// colour morph and ordinal all untouched. The budget comes from the tank's own `tankOrdinal`,
    /// so a first tank lands on 39,999 of 40,000 steps and a third-or-later one on 59,999 of 60,000.
    /// One step short is the creature's second-to-last stage; the delivered step takes it to its
    /// last and completes the tank in the same moment.
    ///
    /// Runs OUTSIDE the `uiTestRun` gate - see the flag's own note - so it neither wipes state nor
    /// needs onboarding re-cleared. Idempotent: it sets the steps TO the target rather than adding
    /// to them, so relaunching with the row still on the scheme lands on the same state.
    private static func fillCurrentTankIfRequested() {
        guard UITestLaunchArgument.fillCurrentTank.isEnabled,
              let tank = Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue,
              !tank.isCompleted else { return }
        // Five seconds rather than the e2e seed's four: this one is run by hand, and the point of
        // it is to look at the tank before it completes.
        deliverFinalStepSoon(for: tank, after: .seconds(5))
    }
    #endif
}
