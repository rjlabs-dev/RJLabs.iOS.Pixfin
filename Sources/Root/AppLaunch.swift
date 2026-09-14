import AppDependencies
import Dependencies
import Foundation
import Models
import Progression
import SharedUI
import Sharing
import WaterLog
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
        // is on screen — a water reminder would just never appear.
        NotificationPresenter.install()
        rescheduleWaterReminders()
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

    /// Re-queues the water reminders with freshly-resolved copy.
    ///
    /// Reminder requests carry their title and body as plain text, resolved when
    /// they were scheduled, and a repeating calendar trigger keeps them in the
    /// system queue indefinitely. So a user who switched language kept getting
    /// the old language until they next edited a reminder.
    ///
    /// Deferring the lookup to delivery is not an option: iOS resolves
    /// notification keys against the *system* language and ignores the per-app
    /// Preferred Language override (see the note on
    /// `WaterRemindersFeature.notificationTitle`). Rescheduling at launch works
    /// because changing that override always restarts the app, so this runs in
    /// the language the user just picked.
    ///
    /// Cheap and idempotent: it cancels and re-adds the same requests, and does
    /// nothing at all when no reminders are set.
    private static func rescheduleWaterReminders() {
        #if DEBUG
        // A UI-test launch wipes the reminders a moment later in
        // `applyUITestOverrides`, so anything left from a prior run is noise.
        guard !UITestLaunchArgument.uiTestRun.isEnabled else { return }
        #endif
        let reminders = Shared<[HydrationReminder]>(
            wrappedValue: [],
            .fileStorage(URL.waterReminders)
        ).wrappedValue
        guard !reminders.isEmpty else { return }
        @Dependency(\.notificationsService) var notificationsService
        Task {
            try? await notificationsService.scheduleReminders(
                reminders,
                title: WaterRemindersFeature.notificationTitle,
                body: WaterRemindersFeature.notificationBody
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
    /// AppFeature's async reconcile re-derives `.lifetime` instead of overwriting the seed below;
    /// with no flag it's the free-tier mock, so the simulator's persistent transaction store can't
    /// publish a stale entitlement over the clean-slate reset (see the `else` branch).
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
            } else if UITestLaunchArgument.recoveryPurchaseSubscriptionMock.isEnabled {
                $0.subscriptionService = MockSubscriptionServiceCancelledPurchase(monthlyPurchaseSucceeds: true)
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
                // the reset just wrote. That is what made Settings read "Trial active" on a
                // free-tier test and route the subscription row to Apple's manage-subscriptions
                // sheet instead of the paywall. No e2e test wants the real StoreKit environment —
                // the flagged branches above all mock it — so the unflagged default mocks it too,
                // and the suite is isolated from whatever the simulator remembers.
                $0.subscriptionService = MockSubscriptionServiceFreeTier()
            }
            // Same argument, same reason, for the morph consumable. The real service
            // reconciles from `Transaction.unfinished`, which lives in the simulator rather
            // than in any container this app can reset - so a morph bought by hand in a dev
            // run would replay into an unrelated test as a free credit. Mocked whether or not
            // a flag is set; the flag only picks which mock.
            if UITestLaunchArgument.failingMorphPriceMock.isEnabled {
                $0.morphPurchaseService = MockMorphPurchaseService(error: StoreKitUnavailable())
            } else {
                // Grants in-process, so the offer's purchase path runs end to end with no
                // payment sheet - and no StoreKit configuration file in the loop.
                $0.morphPurchaseService = MockMorphPurchaseService()
            }
        }
    }

    /// Stands in for whatever StoreKit would have thrown when a price cannot be fetched. The
    /// sheet only reads that a fetch failed, never why, so a bare marker is the whole contract.
    private struct StoreKitUnavailable: Error {}

    /// XCUITest state overrides. Every UI-test launch starts from a clean slate: all persisted
    /// `@Shared` slices are wiped to their defaults (`resetPersistedSharedState`) so nothing leaks
    /// between runs — the simulator keeps the App-Group container + UserDefaults across launches,
    /// so an e2e test must never depend on what a prior run left behind. The seed branches then
    /// layer deterministic positive state on top: `completeOnboarding` forces `hasSeenOnboarding`
    /// (a Bool the argument domain won't coerce *true* through `@Shared(.appStorage)`);
    /// `seedActiveTank` seats a tank; `seedWaterLog` mocks the hydration log; `premiumEntitlement`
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
        // Seat a tank one water log short of completion (steps already terminal), so a single
        // quick-add water trips the AND-gate — exercises the completion-payoff e2e.
        if UITestLaunchArgument.seedNearCompleteTank.isEnabled, let seeded = seededNearCompleteTank() {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = seeded.tank }
            // Water logs live in the lifetime hydration log now, not on the tank; the
            // per-tank water bar derives from entries logged at/after the tank's startedAt.
            Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog).withLock { $0 = seeded.logs }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = seeded.tank.tankOrdinal }
            // Steps at this tank's terminal (5/5). Set the shared counter AND the mock so
            // HealthSync's observer re-derives the same value rather than overwriting it toward 0.
            let steps = ProgressionBudgets.stepsBudget(forTankOrdinal: seeded.tank.tankOrdinal)
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = steps }
            MockHealthKitService.setSteps(steps)
        }
        // Mock the WaterLog history with 3 entries from moments ago (reminders already start empty
        // from the reset above, so the Reminders list is deterministic). Floored at the start of
        // the day, because the sheet lists today's entries and nothing else.
        if UITestLaunchArgument.seedWaterLog.isEnabled {
            let now = Date()
            let loggedAt = seededLogDate(now: now, notBefore: Calendar.current.startOfDay(for: now))
            let entries = (0..<3).map { _ in HydrationEntry(loggedAt: loggedAt) }
            Shared(wrappedValue: [], .hydrationLog).withLock { $0 = entries }
        }
        if UITestLaunchArgument.premiumEntitlement.isEnabled {
            Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }
        }
        // An unspent morph credit, as a completed purchase leaves one. `variantID` is nil on
        // purpose: a credit says one morph is free and never which one, so seeding a specific
        // variety would be a state the app itself never writes.
        if UITestLaunchArgument.morphCreditInHand.isEnabled {
            Shared<PendingMorph?>(wrappedValue: nil, .pendingMorph)
                .withLock { $0 = PendingMorph(variantID: nil, transactionID: 1) }
        }
        seedScreenshotStateIfRequested()
        seedVideoStateIfRequested()
    }

    /// Seed the polished, deterministic states the App Store screenshots capture
    /// (`ScreenshotUITests` + fastlane snapshot). Each `screenshot*` flag seats a full
    /// tank / gallery / stats state in the App-Group slices so the captured screen needs no
    /// manual setup — mirroring a real experienced-user state (tank #3+ → 60k / 30 budgets, a
    /// 54-creature roster, 580 active days). Runs only under `uiTestRun`, after the clean-slate
    /// reset, so a normal dev launch is untouched.
    private static func seedScreenshotStateIfRequested() {
        let now = Date()
        let cal = Calendar.current

        func daysActive(_ n: Int) -> Set<DayKey> {
            Set((0..<n).compactMap { cal.date(byAdding: .day, value: -$0, to: now).map { DayKey($0, calendar: cal) } })
        }
        // `count` water logs spread evenly across [start, now] (all at/after the tank's
        // startedAt, so the per-tank water bar derives the full count).
        func logs(_ count: Int, since start: Date) -> [HydrationEntry] {
            guard count > 0 else { return [] }
            let span = now.timeIntervalSince(start)
            return (0..<count).map { i in
                HydrationEntry(loggedAt: start.addingTimeInterval(span * Double(i) / Double(max(1, count - 1))))
            }
        }
        // A trailing-12-month daily water series off the single hydration log, so BOTH the
        // weekly (last 7 days) and the premium monthly-average (12 months) water charts render
        // as populated, gently-varied bars — the water analogue of the mocked steps series
        // (water is log-derived, so it's seeded here rather than mocked at the source). Each
        // month's daily-average comes from `monthAvg` (oldest → newest); a weekday jitter that
        // sums to 0 over a week varies the weekly bars without shifting the monthly average.
        func statsWaterSeries() -> [HydrationEntry] {
            let monthAvg = [3, 2, 3, 4, 3, 2, 4, 3, 3, 4, 3, 3]   // logs/day per month, ~2–4
            let weekdayJitter = [0, 1, 0, -1, 0, 1, -1]           // Σ = 0 over a week
            let nowYM = cal.dateComponents([.year, .month], from: now)
            let startOfThisMonth = cal.dateInterval(of: .month, for: now)?.start ?? now
            // Start of the month 11 months back — matches the Stats monthly window exactly.
            let start = cal.date(byAdding: .month, value: -11, to: startOfThisMonth) ?? startOfThisMonth
            func monthIndex(_ date: Date) -> Int {
                let ym = cal.dateComponents([.year, .month], from: date)
                let monthsBack = ((nowYM.year ?? 0) - (ym.year ?? 0)) * 12 + ((nowYM.month ?? 0) - (ym.month ?? 0))
                return max(0, min(11, 11 - monthsBack))           // 0 = oldest month, 11 = current
            }
            var entries: [HydrationEntry] = []
            var cursor = cal.startOfDay(for: start)
            while cursor < now {
                let weekday = cal.component(.weekday, from: cursor) - 1   // 0 (Sun) … 6 (Sat)
                let count = max(0, monthAvg[monthIndex(cursor)] + weekdayJitter[weekday])
                for j in 0..<count {
                    entries.append(HydrationEntry(loggedAt: cursor.addingTimeInterval(Double(j) * 3_600)))
                }
                guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            return entries
        }
        /// Deliberately built with NO `dailyWaterLogCap` - a marketing seed is
        /// a picture of an idealized tank, and it puts a whole tank's water on
        /// one seeded day. A capped tank would render that as `4 / 30`, so the
        /// screenshot and video seeds stay uncapped on purpose. Don't "fix" them
        /// to match `beginNewTank`.
        func makeTank(_ speciesID: String, _ theme: SpeciesTheme, ordinal: Int, startedDaysAgo: Int,
                      completed: Bool, name: String) -> Tank? {
            guard let species = BundledSpeciesRepository().species(id: speciesID) else { return nil }
            let journey = BundledJourneyRepository().defaultJourney(for: theme)
            let startedAt = cal.date(byAdding: .day, value: -startedDaysAgo, to: now) ?? now
            return Tank(
                startedAt: startedAt,
                tankStartStepsSnapshot: 0,
                tankOrdinal: ordinal,
                companionSpecies: species,
                journeyID: journey.id,
                waterSegmentsPerBar: max(1, species.stageCount - 1),
                stepsSegmentsPerBar: journey.segmentsPerBar,
                companionName: name,
                completedAt: completed ? now : nil
            )
        }
        func setTank(_ t: Tank?) { Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = t } }
        func setLogs(_ e: [HydrationEntry]) { Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog).withLock { $0 = e } }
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

        // 01_Hero — the companion-first lead: mature tank-#3+ clownfish on the Tropical Reef,
        // water 30/30, steps 4/5 of 60k, Day 10. Paired test-side with `screenshotPose`, which
        // freezes the creature centered, and with `premiumEntitlement` so the premium theme keeps
        // rendering through the StoreKit reconcile.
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
            setLogs(logs(30, since: tank.startedAt))
            setSteps(48_000)
            setDays(daysActive(340))
            setSound(true)
        }

        // 03_Completed - Tank complete!: a completed **moon jellyfish in the Deep Sea** + its
        // archived record (so the celebration shows record-frozen stats). The completed screen
        // renders no creature count, so appending to the full roster here only matters for the
        // stats it freezes. Paired test-side with `screenshotPose`, which freezes the still-mounted
        // creature centered and skips the bloom replay, and with `premiumEntitlement` - which this
        // frame did not used to need. Two reasons, and the second is the load-bearing one: Deep Sea
        // is a premium theme, and `presentsTankCompletedPaywall` fires the guided paywall for a
        // free user at every third ordinal, which 15 is. Only a *detected* completion trips it and
        // this tank is seeded already-complete, so the capture was never actually landing on a
        // paywall - but a premium entitlement makes that true by construction rather than by
        // timing.
        //
        // `makeTank` takes the theme's default journey, and Deep Sea's is `deep-sea-descent` - so
        // the descent scene comes from passing `.deepSea` rather than from anything named here.
        // Changing Deep Sea's default journey would silently re-water this frame.
        //
        // The jellyfish is a 6-stage species, so its water bar carries 5 segments against the
        // 4 a fish gets; the 30 logs below fill it either way, since the budget is per ordinal
        // rather than per species. "Bubbles" matches the dev roster's jellyfish, the same
        // fixture-bookkeeping rule that puts "Sunny" on the clownfish above.
        if UITestLaunchArgument.screenshotCompleted.isEnabled,
           let tank = makeTank("jellyfish", .deepSea, ordinal: 15, startedDaysAgo: 10, completed: true, name: "Bubbles") {
            setTank(tank); setOrdinal(15)
            setLogs(logs(30, since: tank.startedAt))
            setSteps(60_000)
            setDays(daysActive(340))
            setSound(true)
            let bubbles = GalleryRecord(
                tankID: tank.id, tankOrdinal: 15, creatureName: "Bubbles",
                species: tank.companionSpecies, theme: .deepSea, journeyID: tank.journeyID,
                waterSegmentsPerBar: tank.waterSegmentsPerBar, stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                startedAt: tank.startedAt, completedAt: now, daysToComplete: 10,
                totalSteps: 60_000, totalWaterLogs: 30, seed: 1
            )
            Shared<[GalleryRecord]>(wrappedValue: [], .galleryRecords)
                .withLock { $0 = screenshotRoster() + [bubbles] }
        }

        // 04_FloodedForest - Premium variety: a mature **angelfish in the Amazon**, swimming over
        // `flooded-forest`'s igapó green. The test pairs this with `premiumEntitlement` (the theme
        // stays unlocked through the StoreKit reconcile) and `screenshotPose` (the fish is frozen
        // centered for a clean hero frame).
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
            setLogs(logs(30, since: tank.startedAt))
            setSteps(48_000)
            setDays(daysActive(340))
            setSound(true)
        }

        // 05_Gallery — the collection header atop the FULL 32-species grid. The header's numbers
        // are chosen to agree with each other rather than picked independently: the seed's
        // 54 records sum to 549 days-to-complete, 5,608,200 steps and 1,598 water logs, so the
        // baseline is 580 days active (549 plus slack for gaps) and the hydration log is seeded
        // with exactly those 1,598 logs. Steps needs no seeding here — the header sums it off the
        // records. Note the two counts differ on purpose: 32 species collected, 54 creatures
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
            setLogs(logs(1_598, since: cal.date(byAdding: .day, value: -580, to: now) ?? now))
        }

        // 06_Stats — a trailing-12-month water history + an active tank so the days pill opens the
        // sheet. The water series populates both the weekly and the premium monthly-average water
        // charts; the varied weekly + monthly step series come from `MockHealthKitService`'s
        // `dailySteps` (reading the `screenshotStats` raw key) + `monthlyAverageSteps`.
        if UITestLaunchArgument.screenshotStats.isEnabled,
           let tank = makeTank("goldfish", .freshwater, ordinal: 15, startedDaysAgo: 6, completed: false, name: "Goldie") {
            setTank(tank); setOrdinal(15)
            setLogs(statsWaterSeries())
            setSteps(9_500)
            setDays(daysActive(340))
        }

        // 02_Meet — Meet your fish: the CreatureNaming step of the new-tank flow. The test walks
        // entry → Freshwater → Quiet Pond → betta → naming, so `currentTank` is intentionally
        // left nil (the reset default) - that's what makes the Home tab show the create-tank entry
        // the walk starts from. Only the experienced-user lifetime baseline is seeded (invisible on
        // the pushed naming screen, but keeps the framing consistent with the other captures).
        //
        // Nothing on that walk is gated, so the test's `premiumEntitlement` flag is not buying
        // access here: it makes the colour-morph row read the localized "Included" instead of the
        // mock's hardcoded `$0.99`, which would otherwise sit in the middle of eight non-US frames.
        if UITestLaunchArgument.screenshotMeet.isEnabled {
            setDays(daysActive(340))
        }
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
                waterSegmentsPerBar: record.waterSegmentsPerBar,
                stepsSegmentsPerBar: record.stepsSegmentsPerBar,
                startedAt: record.startedAt.addingTimeInterval(delta),
                completedAt: completedAt,
                daysToComplete: record.daysToComplete,
                totalSteps: record.totalSteps,
                totalWaterLogs: record.totalWaterLogs,
                decorPlacements: record.decorPlacements,
                seed: record.seed,
                dailyEffort: record.dailyEffort
            )
        }
    }

    /// Seed the deterministic states the marketing VIDEO beats capture (`VideoUITests` — recorded
    /// by hand on a real device; there is no lane). Unlike the screenshot seeds (frozen hero
    /// poses), these seat a LIVE, swimming creature so a quick-add water tap triggers a visible
    /// stage-up on camera.
    ///
    /// Parameterized by launch VALUES rather than a flag per shot: `videoShot` picks the setup,
    /// `videoSpecies` picks the star, `videoWaterLogs` aims the tap at a specific crossing, and
    /// `videoTankOrdinal` + `videoSteps` place the tank somewhere real on the difficulty ramp
    /// instead of every beat sitting at tank #1, half-walked.
    ///
    /// Note the ordinal moves BOTH budgets together (steps 40k/50k/60k, water 15/23/30), so a
    /// beat aimed by `videoWaterLogs` has to be re-aimed alongside it — the segment thresholds
    /// are a fraction of the water budget, so they shift when it does.
    /// `Species.theme` resolves the biome and therefore the journey, so one species id drives the
    /// whole scene. Runs only under `uiTestRun`, after the clean-slate reset.
    private static func seedVideoStateIfRequested() {
        guard let raw = UITestLaunchValue.videoShot.stringValue,
              let shot = VideoShot(rawValue: raw) else { return }

        // Premium for EVERY video shot. Without it the Gallery shows the free 3-creature cap
        // overlay, the Encyclopedia locks its Reef + Deep Sea sections, and Stats renders
        // LockedStatCard placeholders — the footage would advertise the paywall rather than the
        // product.
        //
        // This write alone is NOT enough, and that is the trap: `AppFeature`'s launch reconcile
        // calls the subscription service, and the real one re-derives the simulator's empty
        // `currentEntitlements` and clobbers this a moment later. The callers therefore also pass
        // `premiumEntitlement`, which swaps in the lifetime mock before any dependency resolves.
        // Seeding here as well just removes the un-premium first frame before that lands.
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }

        // Sound on for EVERY beat, not just the tank ones. Actual playback stays suppressed under
        // `uiTestRun`, so this is only the in-scene speaker toggle's rendered state — but that
        // toggle appears in more beats than you'd expect: the ladder beat settles on the tank, and
        // the stats beat opens on the tank before the sheet covers it. Setting it only in the tank
        // branch left those two showing sound OFF, which flickers against the neighbouring beats
        // once the cut runs them back to back.
        Shared(wrappedValue: false, .soundEnabled).withLock { $0 = true }

        // `newTank` seats no tank, but the take that uses it ENDS by creating one, and a tank
        // created in a zero-step world renders the "Pixfin no recibe tus pasos" prompt under the
        // steps bar. `stepsReadAccess()` is readable only on a read that returns steps
        // (`cumulativeSteps > 0`), and the mock's store is only ever filled by the tank branch
        // below, which this shot returns before - so the world it hands the new-tank flow claims
        // Health is disconnected.
        //
        // The probe needs any positive total; 8,000 is chosen because a second reader takes this
        // same store at face value - the progress share card asks `cumulativeSteps(since:` start
        // of today `)` - so it should be a plausible day's walking rather than a bare `1`.
        //
        // It does NOT reach the steps bar. The tank this flow creates is created live, and
        // `MockHealthKitService.stepUpdates` returns 0 for this shot precisely so the bar reads
        // 0 / 40.000, which is what a real device shows on a fresh tank. See the note there for
        // why the two reads are allowed to disagree.
        //
        // Only the mock, deliberately: tank creation resets `currentLifetimeSteps` to 0 and
        // re-anchors the observer, so seeding the shared counter here would be overwritten.
        if shot == .newTank {
            MockHealthKitService.setSteps(8_000)
        }

        // The screen beats (gallery / encyclopedia / stats) take their state from the paired
        // `screenshot*` seed the test passes alongside — reusing proven fixtures instead of
        // duplicating them, and keeping two seeds from fighting over the same hydration log.
        guard shot.seedsTank else { return }

        let now = Date()
        let cal = Calendar.current
        let speciesID = UITestLaunchValue.videoSpecies.stringValue ?? "goldfish"
        guard let species = BundledSpeciesRepository().species(id: speciesID) else { return }
        let journey = BundledJourneyRepository().defaultJourney(for: species.theme)

        // Which tank in the user's lifetime this is. Drives BOTH budgets off the difficulty ramp,
        // so the showcase beats can each sit at a different point in it instead of all reading the
        // same two numbers.
        let ordinal = min(max(UITestLaunchValue.videoTankOrdinal.stringValue.flatMap(Int.init) ?? 1, 1), 3)

        // The ramp, hardcoded to match every other seed in this file rather than pulling
        // `Progression` into `Root` for two DEBUG constants — keep in step with
        // `ProgressionBudgets.waterLogsBudget(forTankOrdinal:)` and `stepsBudget(forTankOrdinal:)`.
        let waterBudget = [1: 15, 2: 23, 3: 30][ordinal] ?? 15
        let stepsTerminal = [1: 40_000, 2: 50_000, 3: 60_000][ordinal] ?? 40_000
        let stepsPartial = stepsTerminal / 2

        // Pre-seeded logs decide where in its ladder the creature starts, and the step count
        // decides whether the AND-gate can trip. Only `completion` seeds terminal steps, so every
        // other shot can log water freely without a completion screen cutting the take short.
        let defaultLogs: Int
        let defaultSteps: Int
        switch shot {
        case .ladder:      defaultLogs = 3;               defaultSteps = stepsPartial  // still stage 1; 12 taps walk the ladder, first morph on tap 1
        case .waterMorph:  defaultLogs = waterBudget - 1; defaultSteps = stepsPartial  // one tap → terminal stage
        case .completion:  defaultLogs = waterBudget - 1; defaultSteps = stepsTerminal // one tap → AND-gate → bloom
        case .newTank, .gallery, .encyclopedia, .stats: return                         // handled by the guard above
        }

        // `videoWaterLogs` aims the tap at a specific crossing when the shot's default one isn't
        // the most legible transition for that species — see the jellyfish note on the flag.
        // Clamped so a typo can't seed past the budget and complete the tank by accident.
        let seededLogs = min(
            max(UITestLaunchValue.videoWaterLogs.stringValue.flatMap(Int.init) ?? defaultLogs, 0),
            waterBudget
        )

        // `videoSteps` overrides the shot's default so the beats do not all sit at a tidy half.
        // Clamped to the target: seeding past it would fill the steps bar, and on a beat whose
        // water bar also fills that trips the completion AND-gate and swaps the tank for the
        // celebration screen mid-take.
        let seededSteps = min(
            max(UITestLaunchValue.videoSteps.stringValue.flatMap(Int.init) ?? defaultSteps, 0),
            stepsTerminal
        )

        // Back-dated so the day counter reads "Day 5" and, for `completion`, the celebration archives
        // a believable "5 days" — the spec's target pace for a first tank. `daysToComplete` is the
        // day counter (calendar-day delta + 1) read at the moment of completion, so a tank started
        // today archives as "1 day", which looks like a bug on camera.
        let startedAt = cal.date(byAdding: .day, value: -4, to: now) ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            journeyID: journey.id,
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            // A pet name for the species the video actually stars, so the completion card reads
            // as somebody's creature rather than a label — "Sunny" beats "Clownfish" above the
            // line "Your clownfish has fully matured." Anything else falls back to the localized
            // display name, which also keeps a non-English recording correct where an
            // id-capitalizing fallback would render "Snowflake Moray" inside Japanese chrome.
            companionName: VideoShot.creatureName(for: species.id) ?? species.displayName
        )
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }

        // Deliberately never 1. Completing a tank fires `SKStoreReviewController.requestReview()`
        // when `lifetimeTanksStarted == 1` AND at least 3 days are active — so with the active
        // days seeded below, the `completion` shot would pop the App Store rating dialog straight
        // over the completion bloom and ruin the take. Kept at or above the tank's own ordinal
        // too, since you cannot be on your third tank having started two.
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = max(2, ordinal) }

        // Spread across the tank's life (all at/after `startedAt`, so the per-tank bar counts
        // every one) rather than stacked on the final day, which would skew the archived
        // per-day effort breakdown the gallery entry shows.
        //
        // `videoTodayWater` splits that spread in two so the Water pill has something to show:
        // the pill counts only logs made TODAY, and an even spread across a five-day tank puts
        // almost none there, so every showcase beat rendered the same empty pill. The requested
        // number is placed inside today and the remainder across the days before it, which leaves
        // the per-tank TOTAL — and therefore the water bar the beat is aimed at — untouched.
        let span = now.timeIntervalSince(startedAt)
        let startOfToday = cal.startOfDay(for: now)
        let todayLogs = UITestLaunchValue.videoTodayWater.stringValue
            .flatMap(Int.init)
            .map { min(max($0, 0), seededLogs) }
        Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog).withLock {
            guard let todayLogs else {
                $0 = (0..<seededLogs).map {
                    HydrationEntry(loggedAt: startedAt.addingTimeInterval(span * Double($0) / Double(max(1, seededLogs))))
                }
                return
            }
            let earlierLogs = seededLogs - todayLogs
            let earlierSpan = max(0, startOfToday.timeIntervalSince(startedAt))
            // Floored so a run early in the day still spreads its logs over a real interval
            // rather than stacking them on the same instant.
            let todaySpan = max(3_600, now.timeIntervalSince(startOfToday))
            $0 = (0..<earlierLogs).map {
                HydrationEntry(loggedAt: startedAt.addingTimeInterval(earlierSpan * Double($0) / Double(max(1, earlierLogs))))
            } + (0..<todayLogs).map {
                HydrationEntry(loggedAt: startOfToday.addingTimeInterval(todaySpan * Double($0) / Double(max(1, todayLogs))))
            }
        }

        // Set the shared counter AND the mock so HealthSync's observer re-derives the same value
        // rather than overwriting it toward 0 — otherwise the steps bar would render empty behind
        // the creature for the whole take.
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = seededSteps }
        MockHealthKitService.setSteps(seededSteps)

        // Comfortably more than the tank's 5-day life, so the "Days active" pill reads a real
        // number instead of the 1 the launch reset leaves behind, and stays consistent with the
        // celebration's "days to complete". `videoDaysActive` varies it per beat — a flat 12
        // across every shot is the same tell as a flat step count, and it should track the tank
        // ordinal anyway, since somebody on their third tank has been at this for weeks.
        let activeDays = max(UITestLaunchValue.videoDaysActive.stringValue.flatMap(Int.init) ?? 12, 1)
        let days = Set((0..<activeDays).compactMap {
            cal.date(byAdding: .day, value: -$0, to: now).map { DayKey($0, calendar: cal) }
        })
        Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = days }
    }

    /// Wipe every persisted `@Shared` slice back to its DEBUG default so no state survives from a
    /// prior XCUITest run. Mirrors the `default:` of each key in `SharedKeys.swift`. The in-memory
    /// `galleryRecords` slice resets itself each launch (re-seeded by `seedGalleryIfEmpty`), so it
    /// is intentionally absent. **Keep this list in step with `SharedKeys.swift`** — a newly added
    /// persisted slice must be reset here too, or it can leak across e2e runs.
    private static func resetPersistedSharedState() {
        Shared(wrappedValue: false, .appStorage("hasSeenOnboarding")).withLock { $0 = false }
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = nil }
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 0 }
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 0 }
        Shared<Set<DayKey>>(wrappedValue: [], .daysActive).withLock { $0 = [] }
        Shared(wrappedValue: false, .soundEnabled).withLock { $0 = false }
        Shared(wrappedValue: .system, .appearanceMode).withLock { $0 = .system }
        Shared(wrappedValue: "", .lastSeenChangelogVersion).withLock { $0 = "" }
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .notSubscribed }
        Shared(wrappedValue: false, .entitlementResolved).withLock { $0 = false }
        Shared<PendingMorph?>(wrappedValue: nil, .pendingMorph).withLock { $0 = nil }
        Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog).withLock { $0 = [] }
        // Reminders aren't in `SharedKeys.swift` — the key is defined inline in
        // `WaterRemindersFeature` as `.fileStorage(URL.waterReminders)`. Keep this path in sync.
        let remindersURL = AppGroup.containerURL.appending(component: "water-reminders.json")
        Shared<[HydrationReminder]>(wrappedValue: [], .fileStorage(remindersURL)).withLock { $0 = [] }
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
    /// home screen renders Goldie rather than the `.empty` placeholder. Seeding `currentTank` (vs.
    /// writing the widget file directly) is deliberate: it's what stops `WatchSyncFeature`'s launch
    /// push from immediately overwriting a hand-written file with the real tank's state.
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
            waterSegmentsPerBar: max(1, clownfish.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Sunny"
        )
        // Hero state matching 01_Hero: water full (30 of the tank-#15 budget → mature), steps ~4/5
        // of 60k, "Day 10". `WatchSyncFeature` derives the widget snapshot from these on launch.
        Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
        Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 15 }
        Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog)
            .withLock { $0 = (0..<30).map { _ in HydrationEntry(loggedAt: now) } }
        // Set the shared counter AND the mock so HealthSync's observer re-derives the same value
        // rather than overwriting it toward 0 (which would empty the widget's steps bar).
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 48_000 }
        MockHealthKitService.setSteps(48_000)
    }

    /// A fresh, active (un-completed) tank for the `seedActiveTank` UI-test hook —
    /// freshwater betta, day 1, no logs. Mirrors `TankFeature.beginNewTank`'s
    /// construction (ordinal 1, water segments = stageCount − 1, steps segments =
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
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
    }

    /// A freshwater betta one water log short of its ordinal's budget, with
    /// terminal steps. Defaults to tank #1; tests can select later completions.
    ///
    /// Left uncapped (`dailyWaterLogCap` unset) on purpose: all seeded logs are
    /// dated today, so a capped tank would credit four of them and the e2e
    /// completion test could never reach the terminal segment in one tap.
    private static func seededNearCompleteTank() -> (tank: Tank, logs: [HydrationEntry])? {
        guard let species = BundledSpeciesRepository().species(id: "betta") else { return nil }
        let journey = BundledJourneyRepository().defaultJourney(for: .freshwater)
        let now = Date()
        let ordinal = max(1, UITestLaunchValue.nearCompleteTankOrdinal.stringValue.flatMap(Int.init) ?? 1)
        let waterBudget = ProgressionBudgets.waterLogsBudget(forTankOrdinal: ordinal)
        // All but the final log are already logged. Water logs live in the lifetime
        // hydration log; the per-tank bar derives from entries logged at/after the
        // tank's startedAt, so the logs and the tank's start share one date - and
        // that date is not `now`, see `seededLogDate`.
        let loggedAt = seededLogDate(now: now)
        let logs = (0..<(waterBudget - 1)).map { _ in HydrationEntry(loggedAt: loggedAt) }
        let tank = Tank(
            startedAt: loggedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            journeyID: journey.id,
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
        return (tank, logs)
    }

    /// The date a seed stamps on the water logs it writes: two `WaterLogCooldown` windows back
    /// from `now`, or `floor` when that is later.
    ///
    /// Never `now` itself. The cooldown guard reads the hydration log's newest entry, and a seed
    /// that writes logs does so for the tap that comes next - so logs stamped at launch refuse
    /// that tap, silently, for the first ten seconds of the run. That is the whole of an
    /// XCUITest's window, and it is how every `TankCompletionUITests` case came to fail: each
    /// launched one log short of completion, tapped, and waited on a completion whose log was
    /// never written. Two windows leaves margin however quickly a test reaches the button, and
    /// follows the interval if it ever changes.
    ///
    /// `floor` is for a seed whose logs must stay inside a boundary to be read at all - today's
    /// history, or a tank's own span. It wins only when that boundary is less than two windows
    /// old, where the two requirements cannot both hold.
    private static func seededLogDate(now: Date, notBefore floor: Date = .distantPast) -> Date {
        max(floor, now.addingTimeInterval(-2 * WaterLogCooldown.interval))
    }

    /// Tops the ACTIVE tank up to one water log short of completion, with its steps bar full.
    ///
    /// A fill, not a seed: it reads whatever `currentTank` already holds and moves only the two
    /// bars, so the creature you have been raising stays that creature - species, theme, journey,
    /// name, colour morph and ordinal all untouched. The budgets come from the tank's own
    /// `tankOrdinal`, so a first tank lands on 40,000 steps / 14 of 15 logs and a third-or-later
    /// one on 60,000 / 29 of 30.
    ///
    /// Water stops one short so the tank does not complete on launch: both bars full is the
    /// AND-gate, and tripping it here would swap the tank for the celebration screen before you
    /// had looked at it. The last tap is left for you.
    ///
    /// Runs OUTSIDE the `uiTestRun` gate - see the flag's own note - so it neither wipes state nor
    /// needs onboarding re-cleared, and it is idempotent: it adds the difference between what the
    /// tank already holds and the target, so relaunching with the row still on the scheme doesn't
    /// pile logs up.
    private static func fillCurrentTankIfRequested() {
        guard UITestLaunchArgument.fillCurrentTank.isEnabled else { return }
        let currentTank = Shared<Tank?>(wrappedValue: nil, .currentTank)
        guard let tank = currentTank.wrappedValue, !tank.isCompleted else { return }

        // Steps: this tank's terminal budget, offset by its own snapshot so the bar reads the
        // full budget whatever baseline the tank captured. The mock is set alongside the shared
        // counter so HealthSync's observer re-derives the same number rather than overwriting it
        // back toward 0 - and so `stepsReadAccess()`, which is just "did a read return > 0",
        // stops reporting the "Pixfin isn't getting your steps" notice under the bar.
        let steps = tank.tankStartStepsSnapshot
            + ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = steps }
        MockHealthKitService.setSteps(steps)

        // Water: top up to budget - 1. Counted RAW rather than credited, because the credited
        // count is clamped to the budget and so cannot tell 14 logs from 40 - which would make
        // every relaunch add another 14 on top.
        let target = max(0, ProgressionBudgets.waterLogsBudget(forTankOrdinal: tank.tankOrdinal) - 1)
        let hydrationLog = Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog)
        let existing = hydrationLog.wrappedValue.filter { $0.loggedAt >= tank.startedAt }.count
        if existing < target {
            // Floored at the tank's start, which the count above filters on: a log dated before
            // it would neither fill the bar nor be counted, so every relaunch would add another
            // batch.
            let loggedAt = seededLogDate(now: Date(), notBefore: tank.startedAt)
            let added = (0..<(target - existing)).map { _ in HydrationEntry(loggedAt: loggedAt) }
            hydrationLog.withLock { $0.append(contentsOf: added) }
        }

        // Every added log shares one date, so a capped tank would credit four of them and the bar
        // would barely move. The daily cap paces a tank being lived through day by day, which is
        // exactly what this flag skips, so it comes off - and only for this tank, since the cap is
        // a per-tank snapshot and the next tank is created capped as usual.
        if tank.dailyWaterLogCap != nil {
            currentTank.withLock { $0 = uncapped(tank) }
        }
    }

    /// `tank` with its daily water cap removed and every other field carried across.
    ///
    /// A copy rather than a field write because `dailyWaterLogCap` is `let` on purpose: it is a
    /// per-tank snapshot precisely so nothing can move it mid-life, and that rule is worth more
    /// than the convenience of a `var` for one DEBUG affordance. The `id` is carried too, so this
    /// stays the same tank - the SpriteKit scene is keyed on it, and a fresh id would remount the
    /// creature and lose its swim clock.
    ///
    /// It names every `Tank` field, so a field added later has to be added here as well and the
    /// compiler will not say so. It is DEBUG-only and it fails visibly - a dropped field shows up
    /// immediately as a creature that forgot its name or its colour morph.
    private static func uncapped(_ tank: Tank) -> Tank {
        Tank(
            id: tank.id,
            startedAt: tank.startedAt,
            tankStartStepsSnapshot: tank.tankStartStepsSnapshot,
            tankOrdinal: tank.tankOrdinal,
            companionSpecies: tank.companionSpecies,
            journeyID: tank.journeyID,
            waterSegmentsPerBar: tank.waterSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            dailyWaterLogCap: nil,
            companionName: tank.companionName,
            decorPlacements: tank.decorPlacements,
            completedAt: tank.completedAt,
            highestStageIndexReached: tank.highestStageIndexReached,
            variantID: tank.variantID,
            purchasedMorphs: tank.purchasedMorphs
        )
    }
    #endif
}
