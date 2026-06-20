import AppDependencies
import Dependencies
import Foundation
import Models
import SharedUI
import Sharing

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
        normalizeCurrentTankStepsSnapshot()
        #if DEBUG
        applyUITestOverrides()
        seedGalleryIfEmpty()
        #endif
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
    /// first in `bootstrap`). With `premiumEntitlement` set, swap in the lifetime subscription
    /// mock so AppFeature's async StoreKit reconcile re-derives `.lifetime`; the real service
    /// would re-derive the simulator's empty `currentEntitlements` and overwrite the seed below.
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
            // Swap in the subscription mock for the active paywall/entitlement flag — the real
            // service would re-derive the simulator's empty `currentEntitlements`, clobbering the
            // seeded entitlement.
            if UITestLaunchArgument.premiumEntitlement.isEnabled {
                $0.subscriptionService = MockSubscriptionServicePaidLifetimeTier.shared
            } else if UITestLaunchArgument.freeTierSubscriptionMock.isEnabled {
                // Free-tier mock whose `purchase` completes in-process (no StoreKit sheet).
                $0.subscriptionService = MockSubscriptionServiceFreeTier.shared
            } else if UITestLaunchArgument.restorePremiumSubscriptionMock.isEnabled {
                // Free-tier mock whose `restorePurchases` recovers premium in-process.
                $0.subscriptionService = MockSubscriptionServiceRestoreToPremium.shared
            } else if UITestLaunchArgument.failingPurchaseSubscriptionMock.isEnabled {
                // Mock whose `purchase` always throws — the paywall purchase-failure path.
                $0.subscriptionService = MockSubscriptionServiceFailingPurchase.shared
            } else if UITestLaunchArgument.failingProductLoadSubscriptionMock.isEnabled {
                // Mock whose price fetch fails once then recovers — the paywall price-load
                // failure → retry path.
                $0.subscriptionService = MockSubscriptionServiceFailingProductLoad.shared
            }
        }
    }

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
    private static func applyUITestOverrides() {
        guard UITestLaunchArgument.uiTestRun.isEnabled else { return }
        resetPersistedSharedState()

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
            // Steps at the tank-#1 terminal (5/5). Set the shared counter AND the mock so
            // HealthSync's observer re-derives the same value rather than overwriting it toward 0.
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 50_000 }
            MockHealthKitService.shared.setSteps(50_000)
        }
        // Mock the WaterLog history with 3 entries dated now (reminders already start empty from
        // the reset above, so the Reminders list is deterministic).
        if UITestLaunchArgument.seedWaterLog.isEnabled {
            let now = Date()
            let entries = (0..<3).map { _ in HydrationEntry(loggedAt: now) }
            Shared(wrappedValue: [], .hydrationLog).withLock { $0 = entries }
        }
        if UITestLaunchArgument.premiumEntitlement.isEnabled {
            Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }
        }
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
        Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .notSubscribed }
        Shared(wrappedValue: false, .entitlementResolved).withLock { $0 = false }
        Shared<[HydrationEntry]>(wrappedValue: [], .hydrationLog).withLock { $0 = [] }
        // Reminders aren't in `SharedKeys.swift` — the key is defined inline in
        // `WaterRemindersFeature` as `.fileStorage(URL.waterReminders)`. Keep this path in sync.
        let remindersURL = AppGroup.containerURL.appending(component: "water-reminders.json")
        Shared<[HydrationReminder]>(wrappedValue: [], .fileStorage(remindersURL)).withLock { $0 = [] }
    }

    /// Dev only: the gallery slice is in-memory in DEBUG (resets each launch),
    /// so seed it with the 14-creature roster at launch so the gallery always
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

    /// A fresh, active (un-completed) tank for the `seedActiveTank` UI-test hook —
    /// freshwater betta, day 1, no logs. Mirrors `TankFeature.beginNewTank`'s
    /// construction (ordinal 1, water segments = stageCount − 1, steps segments =
    /// the journey's). Returns nil only if the betta species isn't in the bundled
    /// catalog (never in practice — defensive).
    private static func seededActiveTank() -> Tank? {
        guard let species = BundledSpeciesRepository.shared.species(id: "betta") else { return nil }
        let journey = BundledJourneyRepository.shared.defaultJourney(for: .freshwater)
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

    /// A tank-#1 freshwater betta with 14 of its 15-log water budget already logged — the water
    /// bar sits at segment 3, so one more quick-add reaches the terminal segment. Paired with
    /// seeded 50k steps (terminal steps segment), that final log trips the AND-gate and completes
    /// the tank. Returns nil only if the betta species isn't bundled (never in practice).
    private static func seededNearCompleteTank() -> (tank: Tank, logs: [HydrationEntry])? {
        guard let species = BundledSpeciesRepository.shared.species(id: "betta") else { return nil }
        let journey = BundledJourneyRepository.shared.defaultJourney(for: .freshwater)
        let now = Date()
        // 14 of the 15-log budget already logged. Water logs live in the lifetime
        // hydration log; the per-tank bar derives from entries logged at/after the
        // tank's startedAt, so date them at `now` (== the tank's startedAt).
        let logs = (0..<14).map { _ in HydrationEntry(loggedAt: now) }
        let tank = Tank(
            startedAt: now,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journey.id,
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
        return (tank, logs)
    }
    #endif
}
