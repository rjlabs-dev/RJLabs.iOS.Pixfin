import Foundation

/// Launch-argument flags that **DEBUG** builds honour to make XCUITest runs deterministic.
///
/// Shared between the app — which reads them in `AppLaunch.bootstrap()` under `#if DEBUG` —
/// and the `PixfinUITests` target, which sets them via `XCUIApplication.launchArguments`, so
/// the contract can't drift. Each flag is a `UserDefaults` key passed as `-<key> YES`, so it
/// lands in `NSArgumentDomain` (highest-precedence, per-launch) — the same mechanism the
/// onboarding suite uses for `hasSeenOnboarding`.
///
/// This covers the state the argument domain *can't* reach on its own: the App-Group file
/// slices (`currentTank`, `lifetimeTanksStarted`, …) that survive a plain relaunch.
public enum UITestLaunchArgument: String {

    /// Marks the process as an XCUITest run. `PixfinUITestCase` sets it on *every* launch, and
    /// `AppLaunch` keys its clean-slate reset off it: all persisted `@Shared` slices are wiped to
    /// their defaults before any seed flag below is applied, so no state leaks between runs. A
    /// normal dev launch (no flag) is left untouched.
    case uiTestRun = "uitest-run"

    /// Force `hasSeenOnboarding = true` so the app lands on the main Tank screen, bypassing the
    /// first-run pager. A reliable app-side write — the argument domain can't coerce a Bool
    /// *true* through `@Shared(.appStorage)` (a string `YES` doesn't round-trip into a Bool).
    case completeOnboarding = "uitest-complete-onboarding"

    /// Seed a fresh ACTIVE tank (freshwater betta, day 1, 0 logs, ordinal 1) into `currentTank`
    /// so the Home tab opens straight onto the active-tank layout — lets Tank e2e tests exercise
    /// the "tank exists" state directly, without walking the create flow first.
    case seedActiveTank = "uitest-seed-active-tank"

    /// Seed an active tank one water log short of completion, with steps already at the tank-#1
    /// terminal (50,000), so a single quick-add water trips the AND-gate and completes the tank —
    /// for the tank-completion-flow e2e.
    case seedNearCompleteTank = "uitest-seed-near-complete-tank"

    /// DEBUG: make a long-press *anywhere* on the creature scene present the creature-detail
    /// sheet. The scene's normal hit-test requires landing on the drifting creature node, which a
    /// fixed-coordinate UI-test press can't reliably hit; this flag relaxes it for the test.
    case creatureLongPressAnywhere = "uitest-creature-long-press-anywhere"

    /// Seed the lifetime hydration log with 3 entries dated today, so the WaterLog sheet's
    /// history shows mocked entries deterministically (clears any persisted log first).
    case seedWaterLog = "uitest-seed-water-log"

    /// Skip the DEBUG gallery seed so the Gallery tab opens onto its empty-roster state. The
    /// dev roster (`MockGalleryRepository.seed`) is otherwise written on every DEBUG launch;
    /// this lets a UI test exercise the "no archived creatures" branch deterministically.
    case emptyGallery = "uitest-empty-gallery"

    /// Seed a premium entitlement (`.lifetime`) so premium themes/journeys are unlocked
    /// without a real purchase.
    case premiumEntitlement = "uitest-premium-entitlement"

    /// Start on the free tier with the in-process subscription mock, so the paywall purchase
    /// flow completes deterministically (no system StoreKit sheet).
    case freeTierSubscriptionMock = "uitest-free-tier-subscription-mock"

    /// Start free, but the in-process subscription mock's "Restore Purchases" recovers a
    /// premium (lifetime) entitlement — for the paywall restore-success path (no App Store sync).
    case restorePremiumSubscriptionMock = "uitest-restore-premium-subscription-mock"

    /// Start free with an in-process subscription mock whose `purchase` always throws — for the
    /// paywall purchase-failure path (error message shown, sheet stays). No StoreKit sheet.
    case failingPurchaseSubscriptionMock = "uitest-failing-purchase-subscription-mock"

    /// Start free with an in-process subscription mock whose price fetch fails on the first call
    /// then succeeds — for the paywall price-load failure → retry → recovery path (the retry
    /// control appears, the tap reloads the prices, the control disappears).
    case failingProductLoadSubscriptionMock = "uitest-failing-product-load-subscription-mock"

    /// Make the DEBUG permission mocks report permissions as denied, surfacing the
    /// denied-permission UI: Stats' "Connect Apple Health" prompt and Settings' "Not connected" /
    /// "Disabled" rows. The mocks read this flag's raw key from `UserDefaults.standard` (the launch
    /// arg's NSArgumentDomain) since `AppDependencies` can't import this enum — keep the key in sync.
    case denyPermissions = "uitest-deny-permissions"

    /// Make the DEBUG notifications mock report `.notDetermined` (never asked) so onboarding shows
    /// the "Allow" prompt CTA. Without it the mock defaults to `.authorized` (which onboarding now
    /// renders as the "already on" confirmation). Distinct from `denyPermissions`, which reports
    /// `.denied` and drives onboarding's "Open Settings" CTA. Read via its raw key from
    /// `UserDefaults.standard` by `MockNotificationsService` (which can't import this enum).
    case notificationsNotDetermined = "uitest-notifications-not-determined"

    // MARK: - Screenshot capture (fastlane snapshot)

    /// Seed the App Store hero state: a mature tank-#3+ goldfish (ordinal 15 → 60k / 30 budgets),
    /// water bar full (30 logs → mature), steps ~4/5, "Day 10", 132 days active. Captured by
    /// `ScreenshotUITests.testScreenshot01Hero`, paired with `screenshotPose` so the creature
    /// lands centered and vibrant rather than mid-drift.
    case screenshotHome = "uitest-screenshot-home"

    /// Seed a completed goldfish tank plus its archived gallery record, so the "Tank complete!"
    /// celebration scene shows with 10 days-to-complete / 60k steps / 30 logs and 15 creatures raised.
    case screenshotCompleted = "uitest-screenshot-completed"

    /// Seed a mature premium octopus (Tropical Reef) tank for the premium-variety screenshot.
    /// Pair with `premiumEntitlement` so the entitlement survives the StoreKit reconcile.
    case screenshotReef = "uitest-screenshot-reef"

    /// Seed the lifetime-stats header (132 days active, big step + water totals) atop the default
    /// 14-creature roster for the Gallery screenshot.
    case screenshotGallery = "uitest-screenshot-gallery"

    /// Seed a week of water history + an active tank for the Stats screenshot. Also read by
    /// `MockHealthKitService.dailySteps` (via its raw key, since `AppDependencies` can't import this
    /// enum) so it returns a varied 7-day step series and the weekly chart renders full bars.
    case screenshotStats = "uitest-screenshot-stats"

    /// Seed the "meet your fish" naming baseline: an experienced-user lifetime baseline (132 days
    /// active) with NO active tank, so the Home tab shows the create-tank entry and
    /// `ScreenshotUITests.testScreenshot02Meet` can walk the new-tank flow to the CreatureNaming
    /// step. Also read (DEBUG) by `CreatureNamingScreenContent` to suppress the field auto-focus,
    /// so the captured frame is keyboard-free — a clean hero + name + Confirm shot.
    case screenshotMeet = "uitest-screenshot-meet"

    /// Freeze the tank creature in a resting hero pose — centered, upright, resting scale — so a
    /// grabbed frame lands the mature creature deterministically instead of a random swim phase.
    /// On the completed scene it also suppresses the on-appearance bloom replay, which would
    /// otherwise set `activeStageTransition` and block the freeze. Read (DEBUG) by `TankScene`
    /// (the pose) + `TankFeature` (the bloom skip); passed by `testScreenshot01Hero`,
    /// `testScreenshot03Completed`, and `testScreenshot04Reef`.
    case screenshotPose = "uitest-screenshot-pose"

    /// Manual watch-screenshot capture (07_Watch). WCSession doesn't sync in the simulator, so a
    /// standalone watch sim has no cached snapshot and `TankGlancePage` shows its empty state.
    /// Passing this seeds a curated active-tank `WatchTankSnapshot` into the App Group file the
    /// watch reads on launch (`WatchLaunch`, DEBUG), so the glance renders a real tank. Unlike the
    /// iOS flags (which `XCUIApplication` appends as the two-token `-key YES` argument-domain
    /// form), this is set BY HAND in the PixfinWatch scheme and read as a single-token presence
    /// flag — add one Run-argument row `-uitest-screenshot-watch` (no `YES`).
    case screenshotWatch = "uitest-screenshot-watch"

    /// Manual widget-screenshot capture (08_Widget). The home-screen widget renders a static
    /// snapshot from the App Group file `widget-snapshot.json`, which the *app* writes from
    /// `currentTank` (`WatchSyncFeature`) — the widget extension is spawned by the OS and can't be
    /// seeded directly. So this seeds the Goldie hero `currentTank` state on the *app* (Pixfin)
    /// scheme; `WatchSyncFeature` then writes the matching snapshot and a placed widget renders it.
    /// Like `screenshotWatch`, it's set by hand and read as a single-token presence flag — add one
    /// Run-argument row `-uitest-screenshot-widget`. (It writes `currentTank` locally, so run it on
    /// a throwaway screenshot sim.)
    case screenshotWidget = "uitest-screenshot-widget"

    // MARK: - Marketing video capture (fastlane clips)

    /// Seed a LIVE goldfish stage-up shot for `VideoUITests` + the fastlane `clips` lane: a
    /// tank-#1 goldfish at 14 of its 15-log water budget (water bar one segment short of MATURE)
    /// with PARTIAL steps (20k of the 40k tank-#1 budget). A single scripted quick-add water
    /// crosses the final water segment, so the creature morphs to its mature form on camera —
    /// while the AND-gate holds the tank open (steps not full), so no completion screen interrupts
    /// the growth shot. Unlike the `screenshot*` seeds it does NOT freeze the pose (no
    /// `screenshotPose`), so the goldfish keeps swimming through the morph. Read app-side in
    /// `AppLaunch.seedVideoStateIfRequested`; passed test-side by `VideoUITests.testShotStageUp`.
    case videoGoldfishStageUp = "uitest-video-goldfish-stage-up"

    /// Seed a LIVE goldfish completion-bloom shot for `VideoUITests` + the `clips` lane: a tank-#1
    /// goldfish at 14 of its 15-log water budget WITH steps already terminal (40k of 40k), so a
    /// single scripted quick-add water trips the AND-gate — the completion bloom plays over the
    /// scene and the tank archives on camera. A brand-consistent (goldfish "Goldie", sound toggle
    /// lit) sibling to the functional `seedNearCompleteTank` seed, kept separate so the completion
    /// e2e's seed stays untouched. Read app-side in `AppLaunch.seedVideoStateIfRequested`; passed
    /// test-side by `VideoUITests.testShotCompletionBloom`.
    case videoCompletionBloom = "uitest-video-completion-bloom"

    /// The `-<key> YES` pair to append to `XCUIApplication.launchArguments` (test side).
    public var launchArguments: [String] { ["-\(rawValue)", "YES"] }

    /// Whether this flag was set for the current process (app side, DEBUG).
    public var isEnabled: Bool { UserDefaults.standard.bool(forKey: rawValue) }
}
