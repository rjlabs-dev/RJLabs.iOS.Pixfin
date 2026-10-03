import AppDependencies
import Dependencies
import Foundation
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
        #if DEBUG
        applyUITestOverrides()
        seedGalleryIfEmpty()
        seedWidgetScreenshotIfRequested()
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

    /// Takes the free week's reminder down once it has nothing to warn about - the week was
    /// cancelled, refunded or is already over - so a reader who cancelled on day two is not
    /// told on day five to cancel. See `TrialReminder.withdrawIfObsolete`, which asks StoreKit
    /// only when a reminder is queued and leaves it in place on any answer short of a "no".
    ///
    /// On every launch, background ones included: a queued reminder does not need the app
    /// opened to come due, so the chance to take it down should not either. It never touches
    /// the walk reminders, whose re-schedule above cannot touch it either - the two are kept
    /// under different identifier prefixes for exactly that.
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
        // A take recorded in slow motion (`TimeScale`): the mock's step climbs stretch with it,
        // before any seed below schedules one.
        if TimeScale.isSlowed {
            MockHealthKitService.slowDown(by: TimeScale.factor)
        }
        prepareDependencies {
            // Slow motion again: every timer a reducer runs sleeps on this clock, so the bar's
            // travel, a stage-up's hold and the celebration's beats last as much longer as the
            // animations they wait out.
            if TimeScale.isSlowed {
                $0.continuousClock = TimeScaledClock(factor: TimeScale.factor)
            }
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
            // No rating dialog under test. A development build shows Apple's on every request
            // - onboarding's rating page asks on every run - and it would sit over the app and
            // over every tap the test makes after it. A normal development run keeps it.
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
        seedVideoStateIfRequested()
    }

    /// Seed the polished, deterministic states the App Store screenshots capture
    /// (`ScreenshotUITests` + fastlane snapshot). Each `screenshot*` flag seats a full
    /// tank / gallery / stats state in the App-Group slices so the captured screen needs no
    /// manual setup — mirroring a real experienced-user state (tank #3+ → the 60k budget, a
    /// 54-creature roster, 580 active days). Runs only under `uiTestRun`, after the clean-slate
    /// reset, so a normal dev launch is untouched.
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
        // Light the in-scene speaker toggle for the frames that render it (01_Hero, 03_Completed,
        // 04_FloodedForest) - a lit speaker signals the ambient-soundscape feature. Playback is
        // suppressed for UI-test runs (TankFeature.updateAmbientAudio), so capture stays silent.
        func setSound(_ on: Bool) { Shared(wrappedValue: false, .soundEnabled).withLock { $0 = on } }

        // 01_Walk - Bubbles the betta on Day 4 of a first tank, a sub-adult a day's walk from
        // growing up (`walkTank`, which the screenshot's water is drawn from as well). Paired
        // test-side with `screenshotPose`, which holds the creature still where the capture can
        // record its frame, and `premiumEntitlement`.
        //
        // Today's walk reads the curated week, as the hero frames' did: the mock's own count sits
        // whole on today, so without it the line under the bar would read the tank's 34,420 as
        // today's steps. With it, today is a met goal and the line under it says Bubbles finishes
        // growing tomorrow - a word that does not date the capture the way a weekday would.
        // The mock cannot read this flag itself, so the seed asks for the history.
        if UITestLaunchArgument.screenshotWalk.isEnabled, let tank = walkTank(now: now, calendar: cal) {
            setTank(tank); setOrdinal(tank.tankOrdinal)
            setSteps(walkSteps)
            setDays(daysActive(4))
            setSound(true)
            MockHealthKitService.useCuratedHistory()
        }

        // 02_Collect - the Gallery with 12 of the 32 species collected, and no tank running
        // (`screenshotCollection`). Its tanks ran back to back, so the days active are their
        // days, which is every day since the first of them started.
        if UITestLaunchArgument.screenshotCollect.isEnabled {
            let collection = screenshotCollection(now: now, calendar: cal)
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords).withLock { $0 = collection }
            setOrdinal(collection.count)
            setDays(daysActive(collection.reduce(0) { $0 + $1.daysToComplete }))
        }

        // 03_GrowUp - Bubbles grown up: 01_Walk's tank a day on, finished on Day 5 at its whole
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
            setSound(true)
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
        // A genji firefly called Hotaru, chosen in the firefly-dusk tank the companion page's
        // carousel draws it in - the water the tour then draws behind its pages, and the
        // screenshot's background - and "I broke my streak and gave up" as the reason another
        // app was dropped, so the streak pair leads both of the page's cards. Hotaru is the name
        // 02_Collect's collection gives its firefly. The answers after that page stay unasked.
        if UITestLaunchArgument.screenshotNoStreaks.isEnabled {
            Shared(wrappedValue: OnboardingProfile(), .onboardingProfile).withLock {
                $0 = OnboardingProfile(
                    companionSpeciesID: "genji-firefly",
                    companionJourneyID: BundledJourneyRepository.JourneyID.fireflyDusk,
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
            setSound(true)
        }

        // 01_Hero — the companion-first lead: a tank-#3+ clownfish on the Tropical Reef, steps 4/5
        // of 60k, Day 10. 48,000 steps is the third of the clownfish's four growth segments, so it
        // is a sub-adult one walk from maturing - the most grown a running tank's creature can be,
        // since it matures on the step that completes the tank. Paired test-side with
        // `screenshotPose`, which freezes the creature centered, and with `premiumEntitlement` so
        // the premium theme keeps rendering through the StoreKit reconcile.
        //
        // The clownfish is the most recognisable fish in the catalog and the reef's dedicated
        // turquoise palette is its most saturated water, which is what frame 1 needs — the
        // goldfish-on-freshwater this replaced was the palest, plainest tile in the deck.
        //
        // "Sunny" matches the dev roster's clownfish, the same name the video pipeline's
        // `creatureName(for:)` uses. This comment used to call that purely fixture bookkeeping on
        // the grounds that the active tank renders no creature name - it does now, as the button
        // on the top row that opens the detail sheet, so every tank frame in the deck puts its
        // creature's name on camera and the roster match is visible rather than incidental.
        if UITestLaunchArgument.screenshotHome.isEnabled,
           let tank = makeTank("clownfish", .tropicalReef, ordinal: 15, startedDaysAgo: 9, completed: false, name: "Sunny") {
            setTank(tank); setOrdinal(15)
            setSteps(48_000)
            setDays(daysActive(340))
            setSound(true)
        }

        // 03_Completed - Tank complete!: a completed **moon jellyfish in the Deep Sea** + its
        // archived record (so the celebration shows record-frozen stats). The completed screen
        // renders no creature count, so appending to the full roster here only matters for the
        // stats it freezes. Paired test-side with `screenshotPose`, which freezes the still-mounted
        // creature centered and skips the bloom replay, and with `premiumEntitlement`, which Deep
        // Sea being a premium theme requires. It is now load-bearing for a second reason as well:
        // the hard paywall covers the app for anybody the launch gate finds without a running
        // tank, and a seeded *completed* tank is exactly that - so without the entitlement this
        // frame would capture the paywall.
        //
        // `makeTank` takes the theme's default journey, and Deep Sea's is `deep-sea-descent` - so
        // the descent scene comes from passing `.deepSea` rather than from anything named here.
        // Changing Deep Sea's default journey would silently re-water this frame.
        //
        // The jellyfish is a 6-stage species, so its steps bar carries 5 segments against the
        // 4 a fish gets; the 60,000 steps below fill it either way, since the budget is per
        // ordinal rather than per species. "Luna" matches the dev roster's jellyfish, the same
        // fixture-bookkeeping rule that puts "Sunny" on the clownfish above.
        if UITestLaunchArgument.screenshotCompleted.isEnabled,
           let tank = makeTank("jellyfish", .deepSea, ordinal: 15, startedDaysAgo: 10, completed: true, name: "Luna") {
            setTank(tank); setOrdinal(15)
            setSteps(60_000)
            setDays(daysActive(340))
            setSound(true)
            let luna = GalleryRecord(
                tankID: tank.id, tankOrdinal: 15, creatureName: "Luna",
                species: tank.companionSpecies, theme: .deepSea, journeyID: tank.journeyID,
                growthSegmentsPerBar: tank.growthSegmentsPerBar, stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                startedAt: tank.startedAt, completedAt: now, daysToComplete: 10,
                totalSteps: 60_000, seed: 1
            )
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords)
                .withLock { $0 = screenshotRoster() + [luna] }
        }

        // 04_FloodedForest - Premium variety: an **angelfish in the Amazon**, swimming over
        // `flooded-forest`'s igapó green. The test pairs this with `premiumEntitlement` (so the
        // hard paywall stays down through the StoreKit reconcile) and `screenshotPose` (the fish is
        // frozen centered for a clean hero frame).
        //
        // `makeTank` takes the theme's default journey, and Amazon's is `flooded-forest` - so the
        // scene comes from passing `.amazon` rather than from anything named here, and changing
        // Amazon's default journey would silently re-water this frame.
        //
        // The angelfish is the catalog's most recognisable freshwater-aquarium silhouette, and its
        // near-white body with black bars is the highest-contrast creature the catalog has against
        // green water. It took this frame when the jellyfish moved to the completion scene above;
        // before that it was a Tropical Reef octopus, until frame 1 took the reef.
        //
        // "Seraph" matches the dev roster's angelfish. Unlike the clownfish above, that is not
        // only bookkeeping any more: the creature's name is rendered on the ACTIVE tank too, as
        // the button on the top row that opens the detail sheet, so this one is on camera.
        if UITestLaunchArgument.screenshotFloodedForest.isEnabled,
           let tank = makeTank("angelfish", .amazon, ordinal: 15, startedDaysAgo: 9, completed: false, name: "Seraph") {
            setTank(tank); setOrdinal(15)
            setSteps(48_000)
            setDays(daysActive(340))
            setSound(true)
        }

        // 05_Gallery — the collection header atop the FULL 32-species grid. The header's numbers
        // are chosen to agree with each other rather than picked independently: the seed's
        // 54 records sum to 549 days-to-complete and 5,608,200 steps, so the baseline is 580 days
        // active (549 plus slack for gaps). Steps needs no seeding here — the header sums it off
        // the records. Note the two counts differ on purpose: 32 species collected, 54 creatures
        // raised, because ten species are in there more than once. At ~10 days a tank that is
        // precisely the §3.7.1 steady-state pace, so "54 creatures raised in 580 days" is a claim
        // the app's own ramp supports. Seeded explicitly rather than left to `seedGalleryIfEmpty`
        // (which runs after this and skips a non-empty slice), for a reason that has changed
        // since this branch was written: it used to filter out the species whose sprites hadn't
        // shipped, and now every species in the catalog has art, so the filter is gone and the
        // curation is about ORDER instead — see `screenshotRoster()`.
        if UITestLaunchArgument.screenshotGallery.isEnabled {
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords)
                .withLock { $0 = screenshotRoster() }
            setDays(daysActive(580))
        }

        // 04_Plan - the Progress tab, over a plan six weeks old. Every card's steps come from
        // `MockHealthKitService`'s curated history (reading the `screenshotProgress` raw key),
        // which the tab reads once and slices: walking that rose over those weeks, so the plan's
        // goal went from 4,800 a day to today's 6,400, half the way to 8,000, with this week
        // mostly met and today's goal met. It seeded the retired 06_Progress frame before.
        //
        // The plan starts on the day the history's walking starts to rise
        // (`MockHealthKitService.curatedPlanStart`) - seated on any other day it would not start
        // from 4,800 - and stays: the launch seats a plan's first day only while none is set.
        //
        // Behind it Bubbles the betta, a week into tank #15, started at half past seven six days
        // ago, whose live count is exactly the steps the history holds since then
        // (`MockHealthKitService.curatedSteps(since:)`). So the tank, the days Your companion
        // dates its stages from and the history agree: a juvenile reached yesterday, the fry two
        // days after the tank started, and the sub-adult due tomorrow. It was a goldfish called
        // Goldie while it seeded 06_Progress; the betta is the set's star. `ProgressUITests` looks
        // for Bubbles on Your companion.
        if UITestLaunchArgument.screenshotProgress.isEnabled,
           let tank = makeTank("betta", .freshwater, ordinal: 15, startedDaysAgo: 6, at: (7, 30),
                               completed: false, name: "Bubbles") {
            setTank(tank); setOrdinal(15)
            setSteps(MockHealthKitService.curatedSteps(since: tank.startedAt))
            setDays(daysActive(340))
            Shared<DayKey?>(wrappedValue: nil, .planStartedOn)
                .withLock { $0 = MockHealthKitService.curatedPlanStart() }
        }

        // 02_Meet — Meet your fish: the CreatureNaming step of the new-tank flow. The test walks
        // Freshwater → Quiet Pond → betta → naming, so `currentTank` is intentionally left nil
        // (the reset default) - that's what roots the Home tab on the theme step the walk starts
        // from. There is no CTA in front of it: the empty state is gone. Only the experienced-user lifetime baseline is seeded (invisible on
        // the pushed naming screen, but keeps the framing consistent with the other captures).
        //
        // The test's `premiumEntitlement` flag does two jobs here. Starting a tank needs premium,
        // so it is what lets the walk into the new-tank flow at all; and a subscriber's morph is
        // free, so the colour-morph row carries no price rather than the mock's hardcoded `$0.99`,
        // which would otherwise sit in the middle of eight non-US frames.
        if UITestLaunchArgument.screenshotMeet.isEnabled {
            setDays(daysActive(340))
        }
    }

    /// A tank for a screenshot seed: `speciesID` in its theme's default journey, started
    /// `startedDaysAgo` days before `now`.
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
        now: Date,
        calendar: Calendar
    ) -> Tank? {
        guard let species = BundledSpeciesRepository().species(id: speciesID) else { return nil }
        let journey = BundledJourneyRepository().defaultJourney(for: theme)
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

    /// 01_Walk's tank: Bubbles the betta, in Freshwater's default journey, on Day 4 of a first
    /// tank. Bubbles stars in the preview video too, whose first tank grows up on Day 5, and the
    /// grown betta is the app icon.
    ///
    /// Shared by the seed and by the screenshot's water, which is this tank's water at the
    /// keyframe its steps reach, so the background and the phone in front of it cannot drift.
    private static func walkTank(now: Date, calendar: Calendar) -> Tank? {
        screenshotTank(
            "betta", .freshwater, ordinal: 1, startedDaysAgo: 3, at: (8, 30),
            completed: false, name: "Bubbles", now: now, calendar: calendar
        )
    }

    /// The steps 01_Walk's tank has walked: past the sub-adult line, three quarters of a first
    /// tank's budget, and within a day's goal of the last line, so the walk under the bar can
    /// say Bubbles finishes growing tomorrow. Not round, as a real count never is.
    private static let walkSteps = 34_420

    /// 03_GrowUp's tank: 01_Walk's a day on, Bubbles grown up. Started four days ago at half past
    /// eight, as 01_Walk's was three, and finished now, on Day 5 - the day the preview video's
    /// Bubbles grows up on too.
    ///
    /// Shared by the seed and by the screenshot's water, which is the water a finished tank draws.
    private static func grownTank(now: Date, calendar: Calendar) -> Tank? {
        screenshotTank(
            "betta", .freshwater, ordinal: 1, startedDaysAgo: 4, at: (8, 30),
            completed: true, name: "Bubbles", now: now, calendar: calendar
        )
    }

    /// The steps a first tank finishes at: its whole budget.
    private static let walkStepsAtCompletion = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)

    /// The steps 03_GrowUp's tank walked on each of its days, its first day first: 01_Walk's
    /// 34,420 by the end of Day 4, and the rest of the budget on Day 5. Each day after the first
    /// crosses one of the betta's growth lines - 10,000, 20,000, 30,000, 40,000 - so Your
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

    /// 02_Collect's Gallery: 12 of the 32 species collected, across every biome, with Bubbles
    /// the betta among them - the first tank, as 01_Walk and the preview video have it.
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
            ("goldfish", "Nugget", 6),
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

    /// The dev gallery roster, re-ordered for the App Store capture so the most striking creatures
    /// land in the rows the frame actually shows.
    ///
    /// **Why any curation at all.** The gallery renders `sortedRecords`, newest-matured first, so
    /// the visible cells are decided by each seed record's `completedDaysAgo` — not by the seed's
    /// array order and not by anything a caller passes. Those dates were assigned as each species
    /// was added, so the five most recently added species are the five most recent completions,
    /// and the visible rows had drifted to whatever shipped last rather than to whatever looks
    /// best. That is a poor trade on the one frame whose whole pitch is "collect them all": it was
    /// opening on a grey blobfish, a beige sea pig and a grey reef shark.
    ///
    /// **What this does.** Every species in the catalog is included — the headline number is the
    /// point, so nothing is filtered out — and `leadOrder` names only the creatures that must
    /// occupy the visible rows. Everything else keeps its existing relative order behind them.
    /// Completion dates are then re-stamped one day apart down that order, with each record's
    /// `startedAt` shifted by the same delta so `daysToComplete` (which the cell caption prints)
    /// stays the number it was authored as.
    ///
    /// This is deliberately local to the screenshot path: `MockGalleryRepository.seed` keeps its
    /// own dates, so the dev roster, the snapshot fixtures and the video beats are all untouched.
    private static func screenshotRoster() -> [GalleryRecord] {
        // Ranked on the terminal-stage sprite each cell renders — saturation, contrast against the
        // theme tint, and how recognisable the animal is at ~80pt.
        //
        // **This no longer decides which cells the gallery frame shows.** The grid became a
        // species collection, and it renders in catalog order (Freshwater, then Tropical Reef, …)
        // rather than newest-matured first, so what leads the frame is now goldfish / betta /
        // guppy whatever this says. What the order still drives is the record list itself: the
        // roster share card draws it in this order, and the re-stamped dates below follow it, so
        // the striking creatures carry the most recent dates on a species roster's rows.
        //
        // Left in place rather than deleted because both of those still matter; keep the ranking
        // honest, just don't reach for it to choose what the grid leads with.
        let leadOrder = [
            "clownfish", "betta", "koi", "poison-frog", "jellyfish", "blue-tang",
            "mantis-shrimp", "octopus", "piranha", "giant-squid", "genji-firefly", "seahorse",
            "rosy-bitterling", "angelfish", "anglerfish", "goldfish",
        ]
        var rank: [String: Int] = [:]
        for (index, speciesID) in leadOrder.enumerated() { rank[speciesID] = index }
        let ordered = MockGalleryRepository.seed.enumerated().sorted { a, b in
            // Unranked species fall behind every ranked one, keeping their seed order among
            // themselves. The seed index is the second key rather than being folded into the
            // first, which makes this a strict total order, so the result is deterministic
            // without relying on `sorted(by:)` being stable — it isn't guaranteed to be. The
            // second key also has to carry ties among *ranked* records now that goldfish
            // appears five times; the old arithmetic only broke ties for unranked ones.
            let ra = (rank[a.element.species.id] ?? leadOrder.count, a.offset)
            let rb = (rank[b.element.species.id] ?? leadOrder.count, b.offset)
            return ra < rb
        }.map { $0.element }   // not `map(\.element)`: Swift has no key paths into tuples

        let now = Date()
        let day: TimeInterval = 24 * 60 * 60
        return ordered.enumerated().map { index, record in
            let completedAt = now.addingTimeInterval(-Double(index + 1) * day)
            let delta = completedAt.timeIntervalSince(record.completedAt)
            return GalleryRecord(
                id: record.id,
                tankID: record.tankID,
                tankOrdinal: record.tankOrdinal,
                creatureName: record.creatureName,
                species: record.species,
                theme: record.theme,
                journeyID: record.journeyID,
                growthSegmentsPerBar: record.growthSegmentsPerBar,
                stepsSegmentsPerBar: record.stepsSegmentsPerBar,
                startedAt: record.startedAt.addingTimeInterval(delta),
                completedAt: completedAt,
                daysToComplete: record.daysToComplete,
                totalSteps: record.totalSteps,
                decorPlacements: record.decorPlacements,
                seed: record.seed,
                dailyEffort: record.dailyEffort
            )
        }
    }

    /// Seed the deterministic states the marketing VIDEO takes capture: the TikTok take
    /// (`VideoUITests`, recorded by hand on a real device) and the App Store preview's, which the
    /// studio's take recorder films on the simulators. Unlike the screenshot seeds (frozen hero
    /// poses), these seat a LIVE, swimming creature, and the DEBUG HealthKit mock then counts its
    /// steps up on camera so the walk itself triggers what the take is about - a stage-up, the
    /// completion bloom, or today's goal met and cheered. There is no tap in any of them: walking
    /// is the only thing that grows a creature. The Gallery's shot seats nothing; it opens the
    /// Gallery, which scrolls itself.
    ///
    /// Parameterized by launch VALUES rather than a flag per shot: `videoShot` picks the setup,
    /// `videoSpecies` picks the star, `videoSteps` moves where the climb starts, `videoHold` and
    /// `videoClimb` say when the walk arrives and how fast, and `videoJourney` puts the tank in
    /// another of its theme's journeys. The tank is always a first tank - the budgets a new user
    /// starts on. `Species.theme` resolves the biome and therefore the journey, so one species id
    /// drives the whole scene. Runs only under `uiTestRun`, after the clean-slate reset.
    private static func seedVideoStateIfRequested() {
        guard let shot = VideoShot.launched else { return }

        // Premium for EVERY video shot. Without it the take would open on the hard paywall - the
        // launch gate shuts on anybody who is not paying.
        //
        // This write alone is NOT enough, and that is the trap: the launch reconcile
        // calls the subscription service, and the real one re-derives the simulator's empty
        // `currentEntitlements` and clobbers this a moment later. The callers therefore also pass
        // `premiumEntitlement`, which swaps in the lifetime mock before any dependency resolves.
        // Seeding here as well just removes the un-premium first frame before that lands.
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }

        // Sound on. Actual playback stays suppressed under `uiTestRun`, so this is only the in-scene
        // speaker toggle's rendered state - on camera in every take, and sound OFF reads as a muted
        // app in a video about it.
        Shared(wrappedValue: false, .soundEnabled).withLock { $0 = true }

        // The Gallery's shot runs no tank: its take pairs it with `screenshotCollect`, the
        // collection the second screenshot shows, and the app opens on the Gallery and scrolls
        // it (`AppFeature.State`, `GalleryListView`).
        guard shot.seatsTank else { return }

        let now = Date()
        let cal = Calendar.current
        let speciesID = UITestLaunchValue.videoSpecies.stringValue ?? "goldfish"
        guard let species = BundledSpeciesRepository().species(id: speciesID) else { return }
        let journeys = BundledJourneyRepository()
        // The theme's default journey, unless the launch names another of the same theme's.
        let journey = UITestLaunchValue.videoJourney.stringValue
            .flatMap { journeys.journey(id: $0) }
            .flatMap { $0.theme == species.theme ? $0 : nil }
            ?? journeys.defaultJourney(for: species.theme)

        // A first tank, so the takes show the budgets a new user starts on.
        let ordinal = 1
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: ordinal)
        let segments = max(1, species.stageCount - 1)
        // The first step count at which growth segment `k` is lit - the inverse of
        // `ProgressionBudgets.stepsSegment`, which floors `delta * segments / budget`, so the
        // threshold is the ceiling of `k * budget / segments`.
        func boundary(_ k: Int) -> Int { (k * stepsBudget + segments - 1) / segments }
        // The last crossing short of the terminal one. The terminal crossing completes the tank.
        let lastMorph = max(1, segments - 1)

        // When the walk arrives, from the launch, and how long it takes to: seconds of the take,
        // which the mock stretches by a slow-motion take's time scale. Eight seconds of stillness
        // by default, the time a take recorded by hand needs to start the screen recording once
        // the tank is up, then a three-second climb, about how long the phone in the ride plate
        // holds the screen before the bloom. The preview's takes are filmed from before the
        // launch, and pass a beat and a walk that arrives at once.
        func seconds(_ value: UITestLaunchValue, default fallback: Double) -> Double {
            guard let seconds = value.stringValue.flatMap(Double.init), seconds.isFinite, seconds >= 0 else {
                return fallback
            }
            return seconds
        }
        let hold = seconds(.videoHold, default: 8)
        let climb = seconds(.videoClimb, default: 3)

        // Where the climb starts and where it ends. `videoSteps` moves the start; the end always
        // follows from the shot, so an override can never turn one shot into the other.
        let requestedSteps = UITestLaunchValue.videoSteps.stringValue.flatMap(Int.init)
        let seededSteps: Int
        let climbTarget: Int
        // `steps-goal`'s walk, which dates its own week; every other shot walks what it seeds now.
        var goalWalk: GoalWalk?
        switch shot {
        case .stepsMorph:
            // Clamped below the last morph's line, so a climb never has to reach the terminal line
            // and complete the tank. By default a quarter of a segment short of it: long enough to
            // watch the bar move before the creature changes, short enough not to cross a second
            // line on the way.
            let ceiling = boundary(lastMorph) - 1
            let start = min(max(requestedSteps ?? (boundary(lastMorph) - stepsBudget / (segments * 4)), 0), ceiling)
            // The next line above the start, which is the crossing the take shows.
            let crossing = (1...lastMorph).first(where: { boundary($0) > start }) ?? lastMorph
            seededSteps = start
            // On past the line as far as the line under the bar needs to keep saying the next
            // stage comes tomorrow, within a day's goal of it, rather than naming a weekday, which
            // would date the take. The goal is the curated week's, which the shot reads. Never as
            // far as the next line, so the take still crosses exactly one.
            let goal = DailyWalkGoal.steps(forAverage: MockHealthKitService.curatedWeekAverage)
            climbTarget = max(boundary(crossing), boundary(crossing + 1) - goal)
        case .stepsCompletion:
            // Halfway through the last segment by default, so the creature is one stage short of
            // mature and the climb crosses exactly one line - the terminal one, which matures it
            // and completes the tank in the same step. Clamped below the budget: a full bar at
            // launch would complete the tank before the take has even started.
            let lastSegmentStart = segments > 1 ? boundary(segments - 1) : 0
            seededSteps = min(max(requestedSteps ?? (lastSegmentStart + stepsBudget) / 2, 0), stepsBudget - 1)
            climbTarget = stepsBudget
        case .stepsGoal:
            // Placed by the walk itself (`GoalWalk`): `videoSteps` would move the line's crossing
            // off its moment of the climb, so it is not read here.
            let walk = GoalWalk(budget: stepsBudget, segments: segments)
            seededSteps = walk.tankBefore
            climbTarget = walk.tankAfter
            goalWalk = walk
        case .galleryScroll:
            return
        }

        // Back-dated so the day counter reads "Day 5" and, for `steps-completion`, the celebration
        // archives a believable "5 days" — the target pace for a first tank. `daysToComplete` is
        // the day counter (calendar-day delta + 1) read at the moment of completion, so a tank
        // started today archives as "1 day", which looks like a bug on camera.
        //
        // `steps-goal` is Day 3, the day Bubbles' walk reaches 20,000 steps, from half past eight
        // two days ago, as the screenshots' tank started: its first day is a short one.
        let startedAt = goalWalk == nil
            ? cal.date(byAdding: .day, value: -4, to: now) ?? now
            : cal.date(byAdding: .day, value: -2, to: now)
                .flatMap { cal.date(bySettingHour: 8, minute: 30, second: 0, of: $0) } ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: segments,
            stepsSegmentsPerBar: journey.segmentsPerBar,
            // A pet name for the species the video actually stars, so the completion card reads
            // as somebody's creature rather than a label — "Sunny" beats "Clownfish" above the
            // line "Your clownfish has fully matured." Anything else takes the name its species
            // suggests (`defaultCompanionName`, the name a tank nobody named starts under), which
            // is a pet name too, and localized, so a non-English recording stays correct where an
            // id-capitalizing fallback would render "Snowflake Moray" inside Japanese chrome.
            companionName: VideoShot.creatureName(for: species.id) ?? species.defaultCompanionName
        )
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }

        // Deliberately never 1. Completing a tank fires `SKStoreReviewController.requestReview()`
        // when `lifetimeTanksStarted == 1` AND at least 3 days are active — so with the active
        // days seeded below, the `steps-completion` shot would pop the App Store rating dialog
        // straight over the completion bloom and ruin the take. Kept at or above the tank's own ordinal
        // too, since you cannot be on your third tank having started two.
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = max(2, ordinal) }

        // Set the shared counter AND the mock so HealthSync's observer re-derives the same value
        // rather than overwriting it toward 0 — otherwise the steps bar would render empty behind
        // the creature for the whole take.
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = seededSteps }
        // The climb's target is the whole of what the mock will have walked: the tank's steps,
        // or, for a walk that dates its own week, that week as well.
        let walkTarget: Int
        if let goalWalk {
            let walks = goalWalk.walks(now: now, calendar: cal)
            MockHealthKitService.setWalks(walks)
            walkTarget = walks.reduce(0) { $0 + $1.count } + (climbTarget - seededSteps)
        } else {
            MockHealthKitService.setSteps(seededSteps)
            walkTarget = climbTarget
        }

        // A walk that arrives at once, as a walk taken away from the app does on a return, leaves
        // the bar to travel to it at its own pace; a climb counts it up as the take runs.
        if climb > 0 {
            MockHealthKitService.rampSteps(to: walkTarget, after: .seconds(hold), over: .seconds(climb))
        } else {
            MockHealthKitService.deliverSteps(walkTarget, after: .seconds(hold))
        }

        // Comfortably more than the tank's 5-day life, so the lifetime days-active count is a real
        // number rather than the 1 the launch reset leaves behind, and never fewer days than the
        // celebration's "days to complete".
        let activeDays = 12
        let days = Set((0..<activeDays).compactMap {
            cal.date(byAdding: .day, value: -$0, to: now).map { DayKey($0, calendar: cal) }
        })
        Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = days }
    }

    /// `steps-goal`'s walk (`VideoShot.stepsGoal`): where the tank and today's walk stand before
    /// it, the goal it meets, and the week before today that sets that goal.
    ///
    /// **Everything is placed along the climb**, which counts the walk up eased at both ends.
    /// It crosses the creature's second growth line three tenths of the way through its time,
    /// and today's goal five sixths of the way, so by the time the ring closes the bar has
    /// stopped for the stage-up and set off again; the bar then comes to rest, which is when the
    /// goal is cheered. For Bubbles' first tank and a three-second climb: 19,352 steps to
    /// 22,352, crossing 20,000 at 0.9 s, and today's 5,122 to 8,122, crossing the goal of 7,900
    /// at 2.5 s.
    ///
    /// **The goal is the least that keeps the line under the bar off weekdays.** It reads
    /// "today" while the line is ahead. Once the walk is past it the next line is a segment on,
    /// and until the goal is met, what is left of that segment once today's goal is walked stays
    /// the same at every count: a segment, plus the climb before the line, less the climb before
    /// the goal. A goal of at least that has the next stage "tomorrow" from the line on, where
    /// one short of it names a weekday, which would date the take.
    private struct GoalWalk {

        /// The walk itself: three tenths of a growth segment, half an hour of walking on a
        /// first tank.
        let climb: Int
        /// The tank's steps before the walk, and after it.
        let tankBefore: Int
        var tankAfter: Int { tankBefore + climb }
        /// Today's steps before the walk.
        let todayBefore: Int
        /// The day's goal, which the week before today sets (`DailyWalkGoal`).
        let goal: Int

        init(budget: Int, segments: Int) {
            func line(_ k: Int) -> Int { (k * budget + segments - 1) / segments }
            // The second growth line, or the first on a ladder with no second short of the
            // terminal one, which would complete the tank.
            let crossing = min(2, max(1, segments - 1))
            let climb = budget / segments * 3 / 10
            func walked(atTimeFraction fraction: Double) -> Int {
                Int((MockHealthKitService.climbProgress(atTimeFraction: fraction) * Double(climb)).rounded())
            }
            let beforeLine = walked(atTimeFraction: 0.3)
            let beforeGoal = walked(atTimeFraction: 5.0 / 6.0)
            let least = line(crossing + 1) - line(crossing) + beforeLine - beforeGoal
            // A goal the week sets is its average to the nearest hundred, plus the stretch.
            let goal = (least + 99) / 100 * 100
            self.climb = climb
            self.tankBefore = line(crossing) - beforeLine
            self.goal = goal
            self.todayBefore = goal - beforeGoal
        }

        /// The walking before the climb, dated: the five days before the tank, its two days -
        /// the first a short one, from the half past eight it started - and today so far. The
        /// seven days before today average the goal less its stretch, so the goal they set is
        /// `goal`, and the tank's days and today come to `tankBefore`.
        func walks(now: Date, calendar: Calendar) -> [(date: Date, count: Int)] {
            let today = calendar.startOfDay(for: now)
            func evening(daysAgo: Int) -> Date {
                let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
                return calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
            }
            let tankDays = tankBefore - todayBefore
            let firstDay = tankDays * 43 / 100
            let earlier = 7 * (goal - DailyWalkGoal.stretchSteps) - tankDays
            // Around their average, as a real week is: the shape sums to nothing, and the last day
            // takes the remainder.
            let shape = [350, -470, 200, 610, -690]
            var earlierDays = shape.map { earlier / shape.count + $0 }
            earlierDays[earlierDays.count - 1] += earlier - earlierDays.reduce(0, +)
            var walks = earlierDays.enumerated().map { index, steps in
                (date: evening(daysAgo: 7 - index), count: steps)
            }
            walks.append((date: evening(daysAgo: 2), count: firstDay))
            walks.append((date: evening(daysAgo: 1), count: tankDays - firstDay))
            walks.append((date: now, count: todayBefore))
            return walks
        }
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
        Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = [] }
        // Reset to nil, so the app seats the run's own day once the launch restore answers,
        // exactly as it does on a fresh install.
        Shared<DayKey?>(wrappedValue: nil, .planStartedOn).withLock { $0 = nil }
        Shared(wrappedValue: false, .soundEnabled).withLock { $0 = false }
        Shared(wrappedValue: .system, .appearanceMode).withLock { $0 = .system }
        Shared(wrappedValue: "", .lastSeenChangelogVersion).withLock { $0 = "" }
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .notSubscribed }
        Shared(wrappedValue: false, .entitlementResolved).withLock { $0 = false }
        Shared<DailyWalk?>(wrappedValue: nil, .dailyWalk).withLock { $0 = nil }
        Shared(wrappedValue: 0, .dailyWalkGoal).withLock { $0 = 0 }
        Shared(wrappedValue: 0, .dailyWalkCheeredDay).withLock { $0 = 0 }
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
        gallery.withLock { $0 = MockGalleryRepository.seed }
    }


    /// Manual App Store widget-screenshot capture (08_Widget). The home-screen widget renders a
    /// static snapshot from the App Group file `widget-snapshot.json`, which the app writes from
    /// `currentTank` via `WatchSyncFeature` (a plain cross-process file write — no WCSession). The
    /// widget extension is spawned by the OS, so it can't be seeded directly; instead this seeds
    /// the "Sunny" clownfish hero `currentTank` state (same as `screenshotHome`/01_Hero) on the app, and
    /// `WatchSyncFeature` then writes the matching snapshot on launch — so a widget placed on the
    /// home screen renders Sunny rather than the `.empty` placeholder. Seeding `currentTank` (vs.
    /// writing the widget file directly) is deliberate: it's what stops `WatchSyncFeature`'s launch
    /// push from immediately overwriting a hand-written file with the real tank's state.
    ///
    /// The widget draws today's walk under the tank's bar, and the tank reads that walk from the
    /// DEBUG HealthKit mock, whose one cumulative count sits on today - so without a week behind it
    /// the frame would say "Today 48,000 / 5,000". It reads the curated history 01_Hero reads
    /// instead, which makes today just under 7,000 steps against a 6,400 goal: met, as the hero's
    /// is.
    ///
    /// Keep the species and theme in step with `screenshotHome` — the widget frame sits beside the
    /// hero frame in the listing, so a mismatch reads as two different tanks.
    ///
    /// Set by hand on the Pixfin scheme rather than appended by an `XCUIApplication`, so it is
    /// typed as the single-token `-uitest-screenshot-widget`; `isEnabled` accepts that spelling
    /// alongside the `-key YES` pair. NOT gated on `uiTestRun` - the capture is a normal app
    /// launch, not an XCUITest run. During `fastlane screenshots` the flag isn't passed, so this
    /// no-ops there.
    ///
    /// Capture: Pixfin scheme → Run → Arguments → add `-uitest-screenshot-widget`; run on the iOS
    /// sim; add the Pixfin widget to the home screen; capture the home screen; save
    /// `en-US-08_Widget.png`. NOTE: this writes `currentTank` locally — use a screenshot sim.
    private static func seedWidgetScreenshotIfRequested() {
        guard UITestLaunchArgument.screenshotWidget.isEnabled,
              let clownfish = BundledSpeciesRepository().species(id: "clownfish") else { return }

        let journey = BundledJourneyRepository().defaultJourney(for: .tropicalReef)
        let now = Date()
        let startedAt = Calendar.current.date(byAdding: .day, value: -9, to: now) ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 15,
            companionSpecies: clownfish,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, clownfish.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Sunny"
        )
        // Hero state matching 01_Hero: steps ~4/5 of 60k (a sub-adult one walk from maturing),
        // "Day 10". `WatchSyncFeature` derives the widget snapshot from these on launch.
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 15 }
        // Set the shared counter AND the mock so HealthSync's observer re-derives the same value
        // rather than overwriting it toward 0 (which would empty the widget's steps bar).
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 48_000 }
        MockHealthKitService.setSteps(48_000)
        // Today's walk from the curated week rather than the mock's whole count on today. The mock
        // can't read this flag itself: it is typed by hand as a lone token.
        MockHealthKitService.useCuratedHistory()
    }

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
