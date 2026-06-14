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
        if UITestLaunchArgument.premiumEntitlement.isEnabled {
            prepareDependencies { $0.subscriptionService = MockSubscriptionServicePaidLifetimeTier.shared }
        } else if UITestLaunchArgument.freeTierSubscriptionMock.isEnabled {
            // Free-tier mock whose `purchase` completes in-process (no StoreKit sheet), so the
            // paywall purchase flow is deterministic.
            prepareDependencies { $0.subscriptionService = MockSubscriptionServiceFreeTier.shared }
        } else if UITestLaunchArgument.restorePremiumSubscriptionMock.isEnabled {
            // Free-tier mock whose `restorePurchases` recovers premium in-process — the paywall
            // restore-success path.
            prepareDependencies { $0.subscriptionService = MockSubscriptionServiceRestoreToPremium.shared }
        } else if UITestLaunchArgument.failingPurchaseSubscriptionMock.isEnabled {
            // Mock whose `purchase` always throws — the paywall purchase-failure path.
            prepareDependencies { $0.subscriptionService = MockSubscriptionServiceFailingPurchase.shared }
        }
    }

    /// XCUITest state overrides — the `@Shared` writes the argument domain can't reach.
    /// `completeOnboarding` forces `hasSeenOnboarding` (a Bool the argument domain won't coerce
    /// *true* through `@Shared(.appStorage)`); `resetTankState` clears the App-Group tank slices;
    /// `premiumEntitlement` seeds `.lifetime` immediately so there's no "not premium" frame
    /// before the reconcile lands on the same value.
    private static func applyUITestOverrides() {
        if UITestLaunchArgument.completeOnboarding.isEnabled {
            Shared(wrappedValue: false, .appStorage("hasSeenOnboarding")).withLock { $0 = true }
        }
        if UITestLaunchArgument.resetTankState.isEnabled {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = nil }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = 0 }
        }
        // Seat a fresh active tank so Tank e2e tests land straight on the active-tank layout.
        // Runs after the reset above so it wins if both flags are set.
        if UITestLaunchArgument.seedActiveTank.isEnabled, let tank = seededActiveTank() {
            Shared<Tank?>(wrappedValue: nil, .currentTank).withLock { $0 = tank }
            Shared(wrappedValue: 0, .lifetimeTanksStarted).withLock { $0 = tank.tankOrdinal }
            Shared(wrappedValue: 0, .currentLifetimeSteps).withLock { $0 = 0 }
            // Ambient sound is off by default — reset it so a persisted ON (from a prior run
            // or a manual toggle) doesn't leak into the seeded test tank.
            Shared(wrappedValue: false, .soundEnabled).withLock { $0 = false }
        }
        // Mock the WaterLog history: 3 entries dated now, replacing any persisted log; and clear
        // persisted reminders so the Reminders list starts empty (otherwise they accumulate across
        // runs and scroll, and on-screen `app.switches` counts go stale).
        if UITestLaunchArgument.seedWaterLog.isEnabled {
            let now = Date()
            let entries = (0..<3).map { _ in HydrationEntry(loggedAt: now) }
            Shared(wrappedValue: [], .hydrationLog).withLock { $0 = entries }
            // This path must match WaterRemindersFeature's `URL.waterReminders` (that constant
            // lives in the WaterLog target, not reachable from here — keep the two in sync).
            let remindersURL = AppGroup.containerURL.appending(component: "water-reminders.json")
            Shared<[HydrationReminder]>(wrappedValue: [], .fileStorage(remindersURL)).withLock { $0 = [] }
        }
        if UITestLaunchArgument.premiumEntitlement.isEnabled {
            Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .lifetime }
        }
        if UITestLaunchArgument.freeTierSubscriptionMock.isEnabled
            || UITestLaunchArgument.restorePremiumSubscriptionMock.isEnabled
            || UITestLaunchArgument.failingPurchaseSubscriptionMock.isEnabled {
            // Reset to the free tier so the purchase / restore flow starts un-entitled, regardless
            // of any entitlement a previous run persisted.
            Shared(wrappedValue: .notSubscribed, .iapEntitlements).withLock { $0 = .notSubscribed }
        }
    }

    /// Dev only: the gallery slice is in-memory in DEBUG (resets each launch),
    /// so seed it with the 14-creature roster at launch so the gallery always
    /// opens onto a full set of sprites. Writing the value (rather than baking
    /// the seed into the key's `default`) keeps every binding consistent — the
    /// gallery repo and Tank's archive view read the same written slice, so
    /// completing a tank extends the roster instead of replacing it — and keeps
    /// reducer tests (which never call `bootstrap`) on the empty default.
    private static func seedGalleryIfEmpty() {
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
    #endif
}
