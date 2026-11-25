import AppDependencies
import Dependencies
import Foundation
#if os(iOS)
import ImageIO
#endif
// `WaterShowcaseView`, the water behind an App Store screenshot, which the seeds decide.
import GlanceShowcase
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
        recordFirstTankStartedIfStarted()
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

    /// Records in the Keychain that a tank was started, for anybody who started one before
    /// the Keychain flag existed (`firstTankStarted`): a tank on the device, or a count above
    /// nought. Without it, an existing user who deleted and reinstalled the app would be handed
    /// the free first tank again whenever iCloud could not bring their count back. Idempotent,
    /// and a no-op on a fresh install or a reinstall before the launch restore (which records
    /// it itself when it brings a count back).
    private static func recordFirstTankStartedIfStarted() {
        let firstTankStarted = Shared(wrappedValue: false, .firstTankStarted)
        guard !firstTankStarted.wrappedValue else { return }
        let started = Shared(wrappedValue: 0, .lifetimeTanksStarted).wrappedValue > 0
            || Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue != nil
        guard started else { return }
        firstTankStarted.withLock { $0 = true }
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
        // A tank started before, so the free first tank is spent; a tank seed below writes its
        // own ordinal over it.
        if UITestLaunchArgument.firstTankSpent.isEnabled {
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 1 }
            Shared(wrappedValue: false, .firstTankStarted).withLock { $0 = true }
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

        // 01_Walk - Goldie the goldfish on Day 4 of a first tank, a sub-adult a day's walk from
        // growing up (`walkTank`, which the screenshot's water is drawn from as well). Paired
        // test-side with `screenshotPose`, which holds the creature still where the capture can
        // record its frame, and `premiumEntitlement`.
        //
        // Today's walk reads the curated week, as 02_Plan's does: the mock's own count sits
        // whole on today, so without it the line under the bar would read the tank's 34,420 as
        // today's steps. With it, today is a met goal and the line under it says Goldie finishes
        // growing tomorrow - a word that does not date the capture the way a weekday would.
        // The mock cannot read this flag itself, so the seed asks for the history.
        if UITestLaunchArgument.screenshotWalk.isEnabled, let tank = walkTank(now: now, calendar: cal) {
            setTank(tank); setOrdinal(tank.tankOrdinal)
            setSteps(walkSteps)
            setDays(daysActive(4))
            MockHealthKitService.useCuratedHistory()
        }

        // 03_Collect - the Gallery with 12 of the 32 species collected, and no tank running
        // (`screenshotCollection`). Its tanks ran back to back, so the days active are their
        // days, which is every day since the first of them started.
        if UITestLaunchArgument.screenshotCollect.isEnabled {
            let collection = screenshotCollection(now: now, calendar: cal)
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords).withLock { $0 = collection }
            setOrdinal(collection.count)
            setDays(daysActive(collection.reduce(0) { $0 + $1.daysToComplete }))
        }

        // 04_GrowUp - Goldie grown up: 01_Walk's tank a day on, finished on Day 5 at its whole
        // 40,000 steps (`grownTank`), with the record it archived, so the completed screen reads
        // its frozen days and steps. The HealthKit mock holds those five days of walking
        // (`grownWalks`), which is what the Progress tab's Your companion card dates its stages
        // from - the second screen this frame lifts out beside the finished tank. Paired test-side
        // with `screenshotPose` and `premiumEntitlement`.
        //
        // The only creature raised, as a first tank's is: the gallery holds its record alone.
        if UITestLaunchArgument.screenshotGrowUp.isEnabled, let tank = grownTank(now: now, calendar: cal) {
            setTank(tank); setOrdinal(tank.tankOrdinal)
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = walkStepsAtCompletion }
            MockHealthKitService.setWalks(grownWalks(for: tank, now: now, calendar: cal))
            setDays(daysActive(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now, calendar: cal)))
            let record = GalleryRecord(
                tankID: tank.id, tankOrdinal: tank.tankOrdinal, creatureName: tank.companionName,
                species: tank.companionSpecies, theme: tank.companionSpecies.theme, journeyID: tank.journeyID,
                growthSegmentsPerBar: tank.growthSegmentsPerBar, stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                startedAt: tank.startedAt, completedAt: tank.completedAt ?? now,
                daysToComplete: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now, calendar: cal),
                totalSteps: walkStepsAtCompletion, seed: 1
            )
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords).withLock { $0 = [record] }
        }

        // 05_NoStreaks - the onboarding tour's answers up to its page on how Pixfin works
        // differently, which the test opens the tour on (`UITestLaunchValue.onboardingPage`).
        // A genji firefly called Hotaru, chosen in Still Water - the water the tour then draws
        // behind its pages, the teal every screenshot's phone shows - and "I broke my streak and
        // gave up" as the reason another app was dropped, so the streak pair leads both of the
        // page's cards. Hotaru is the name
        // 03_Collect's collection gives its firefly. The answers after that page stay unasked.
        if UITestLaunchArgument.screenshotNoStreaks.isEnabled {
            Shared(wrappedValue: OnboardingProfile(), .onboardingProfile).withLock {
                $0 = OnboardingProfile(
                    companionSpeciesID: "genji-firefly",
                    companionJourneyID: BundledJourneyRepository.JourneyID.stillWater,
                    companionName: "Hotaru",
                    goals: [.energy, .habit],
                    activity: .someWalking,
                    obstacles: [.forget, .motivation],
                    triedOtherApps: .yes,
                    otherAppsReasons: [.streak]
                )
            }
        }

        // 06_Glance - Sunny the clownfish on Day 10 of a fifteenth tank, a sub-adult a day's walk
        // from growing up: the tank the frame's widget and watch show too, all three from
        // `GlanceShowcaseFixture`. The HealthKit mock holds the walking behind it, dated
        // (`glanceWalks`), so the tank reads the fixture's walk for today - three quarters of the
        // way to a 6,400-step goal - where the curated history would read a met one. Paired
        // test-side with `screenshotPose` and `premiumEntitlement`.
        if UITestLaunchArgument.screenshotGlance.isEnabled,
           let tank = GlanceShowcaseFixture.tank(now: now, calendar: cal) {
            setTank(tank); setOrdinal(tank.tankOrdinal)
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = GlanceShowcaseFixture.lifetimeSteps }
            MockHealthKitService.setWalks(glanceWalks(for: tank, now: now, calendar: cal))
            setDays(daysActive(GlanceShowcaseFixture.daysActive))
        }

        // 02_Plan - the Progress tab, over a plan six weeks old. Every card's steps come from
        // `MockHealthKitService`'s curated history (reading the `screenshotProgress` raw key),
        // which the tab reads once and slices: walking that rose over those weeks, so the plan's
        // goal went from 4,800 a day to today's 6,400, half the way to 8,000, with this week
        // mostly met and today's goal met.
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

    /// 01_Walk's tank: Goldie the goldfish, in Still Water, on Day 4 of a first tank. Still Water
    /// is the app's teal, which reads against the screenshots' bright reef backdrop where
    /// Freshwater's default journey reads pale. Its sunny sky is enabled by the capture's
    /// clear/day weather launch values.
    ///
    /// Shared by the seed and by the screenshot's water, which is this tank's water at the
    /// keyframe its steps reach, so the background and the phone in front of it cannot drift.
    ///
    private static func walkTank(now: Date, calendar: Calendar) -> Tank? {
        return screenshotTank(
            "goldfish", .freshwater, ordinal: 1, startedDaysAgo: 3, at: (8, 30),
            completed: false, name: "Goldie", journeyID: BundledJourneyRepository.JourneyID.stillWater,
            now: now, calendar: calendar
        )
    }

    /// The steps 01_Walk's tank has walked: past the sub-adult line, three quarters of a first
    /// tank's budget, and within a day's goal of the last line, so the walk under the bar can
    /// say Goldie finishes growing tomorrow. Not round, as a real count never is.
    private static let walkSteps = 34_420

    /// 04_GrowUp's tank: 01_Walk's a day on, Goldie grown up. Started four days ago at half past
    /// eight, as 01_Walk's was three, and finished now, on Day 5.
    ///
    /// Shared by the seed and by the screenshot's water, which is the water a finished tank draws.
    private static func grownTank(now: Date, calendar: Calendar) -> Tank? {
        screenshotTank(
            "goldfish", .freshwater, ordinal: 1, startedDaysAgo: 4, at: (8, 30),
            completed: true, name: "Goldie", journeyID: BundledJourneyRepository.JourneyID.stillWater,
            now: now, calendar: calendar
        )
    }

    /// The steps a first tank finishes at: its whole budget.
    private static let walkStepsAtCompletion = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)

    /// The steps 04_GrowUp's tank walked on each of its days, its first day first: 01_Walk's
    /// 34,420 by the end of Day 4, and the rest of the budget on Day 5. Each day after the first
    /// crosses one of the goldfish's growth lines - 10,000, 20,000, 30,000, 40,000 - so Your
    /// companion dates every stage on a day of its own: the hatchling on the day the tank
    /// started, mature on Day 5.
    private static let grownDailySteps = [6_180, 9_040, 8_760, 10_440, 5_580]

    /// `grownDailySteps` as the walks the HealthKit mock holds, each dated on its own day: in the
    /// evening, after the tank's half-past-eight start, and today's now, which is when it finished.
    private static func grownWalks(for tank: Tank, now: Date, calendar: Calendar) -> [(date: Date, count: Int)] {
        let firstDay = calendar.startOfDay(for: tank.startedAt)
        return grownDailySteps.enumerated().map { index, steps in
            let day = calendar.date(byAdding: .day, value: index, to: firstDay) ?? firstDay
            let evening = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
            return (date: calendar.isDate(day, inSameDayAs: now) ? now : evening, count: steps)
        }
    }

    /// The walking behind 06_Glance's tank, as the HealthKit mock holds it: each batch on the day
    /// it was walked, together the fixture's steps since the tank started, so the tank's bar reads
    /// what the widget's and the watch's do.
    ///
    /// The week before today is what sets the goal, so it averages the fixture's goal less the
    /// stretch a goal adds (`DailyWalkGoal.stretchSteps`): 5,900 a day, varied as a real week is.
    /// Today is the fixture's walk so far, dated now. The tank's first two days, before that week,
    /// walk the rest - its first a short one, from the half past eight it started.
    private static func glanceWalks(for tank: Tank, now: Date, calendar: Calendar) -> [(date: Date, count: Int)] {
        let today = GlanceShowcaseFixture.dailyWalk(on: DayKey(now, calendar: calendar))
        let average = today.goal - DailyWalkGoal.stretchSteps
        // Seven days, oldest first, around that average: they sum to exactly seven of it.
        let week = [-660, 280, -940, 820, -490, 1_130, -140].map { average + $0 }
        let rest = GlanceShowcaseFixture.lifetimeSteps - week.reduce(0, +) - today.steps
        let firstDays = [rest * 2 / 5, rest - rest * 2 / 5]
        let firstDay = calendar.startOfDay(for: tank.startedAt)
        let daily = firstDays + week
        var walks: [(date: Date, count: Int)] = daily.enumerated().map { index, steps in
            let day = calendar.date(byAdding: .day, value: index, to: firstDay) ?? firstDay
            let evening = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
            return (date: evening, count: steps)
        }
        walks.append((date: now, count: today.steps))
        return walks
    }

    /// What each App Store screenshot's background draws: the water of the screen in that
    /// frame's phone, decided here beside the seed the frame launches with.
    static func screenshotWater(_ water: ScreenshotWater) -> WaterShowcaseView.Water {
        switch water {
        case .walk:
            // The tank's journey at the keyframe the tank itself draws, by the rule the glances
            // use for it (`WatchTankSnapshot.glanceWater`), so the background is the water in the
            // phone. Freshwater's journey has no light of its own, and the app's twilight shafts
            // go over it: a background is a wide field of water with a headline on it, and the
            // shafts give it the depth the creature gives the tank.
            return tankWater(walkTank(now: Date(), calendar: .current), steps: walkSteps)
        case .collect:
            return .ambient(.openWater)
        case .growUp:
            // The finished tank's water, by the same rule: its journey's last keyframe, the water
            // the completed screen in the phone draws. The same shafts as 01_Walk's, over the
            // same journey.
            return tankWater(grownTank(now: Date(), calendar: .current), steps: walkStepsAtCompletion)
        case .plan:
            // No water in the phone: the Progress tab is drawn on the plain ground. The calm teal
            // the set wants here is Quiet Pond, Freshwater's still scene, at its first keyframe -
            // its tealest, and a pond with nobody walking in it yet - under the twilight shafts
            // 01_Walk's water carries, since Freshwater's journeys have none of their own.
            let scene = BundledJourneyRepository().scene(
                journeyID: BundledJourneyRepository.JourneyID.quietPond, theme: .freshwater, progress: 0
            )
            return .journey(scene, theme: .freshwater, addingRays: .twilight)
        case .noStreaks:
            // The tour's water behind its pages (`OnboardingBackdrop`): the chosen companion's
            // journey on a just-started tank's keyframe. Firefly dusk carries its own moonlight.
            let scene = BundledJourneyRepository().scene(
                journeyID: BundledJourneyRepository.JourneyID.fireflyDusk, theme: .satoyama, progress: 0
            )
            return .journey(scene, theme: .satoyama)
        case .glance:
            // The phone, the widget and the watch each draw Sunny's reef water, so the field they
            // sit in is the app's water for a screen that belongs to no biome.
            return .ambient(.stillWater)
        case .facts:
            // The Encyclopedia's water, behind the shelf the entry in the phone is pushed from.
            return .ambient(.kelpGarden)
        }
    }

    /// `tank`'s water at the keyframe it draws with `steps` walked - by the rule the glances use
    /// (`WatchTankSnapshot.glanceWater`), so a background is the water in the phone - under the
    /// app's twilight shafts where its journey has no light of its own.
    private static func tankWater(_ tank: Tank?, steps: Int) -> WaterShowcaseView.Water {
        guard let tank else { return .ambient(.stillWater) }
        let snapshot = WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dayNumber: 0,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date()
        )
        switch snapshot.glanceWater {
        case let .journey(scene, theme): return .journey(scene, theme: theme, addingRays: .twilight)
        case .stillWater: return .ambient(.stillWater)
        }
    }

    /// 03_Collect's Gallery: 12 of the 32 species collected, across every biome, with Goldie
    /// the goldfish and Bubbles the betta among them.
    ///
    /// The grid draws the catalog in biome order, so which tiles the first screen shows is fixed
    /// by the layout rather than by this list. What the list decides is which of them are
    /// collected: the screenshot pops three collected tiles out of the first screen
    /// (`ScreenshotUITests.collectTiles`), and those have to be in here. Two species are raised
    /// twice, so the grid carries a badge or two beside the ones; a grid of ones looks staged.
    ///
    /// The tanks run back to back up to yesterday, each on its theme's default journey, each its
    /// ordinal's whole budget. The preview video's Gallery take scrolls the same collection.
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
        // A development build keeps the Keychain's flag in the App Group container
        // (`MockKeychain`); cleared with the rest all the same.
        Shared(wrappedValue: false, .firstTankStarted).withLock { $0 = false }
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
        Shared(wrappedValue: false, .diverWeatherTipSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverRemindersTipSaid).withLock { $0 = false }
        Shared(wrappedValue: false, .diverReviewOfferMade).withLock { $0 = false }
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
