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

    /// Make the DEBUG permission mocks report `isAuthorized() == false`, surfacing the
    /// denied-permission UI: Stats' "Connect Apple Health" prompt and Settings' "Not connected" /
    /// "Disabled" rows. The mocks read this flag's raw key from `UserDefaults.standard` (the launch
    /// arg's NSArgumentDomain) since `AppDependencies` can't import this enum — keep the key in sync.
    case denyPermissions = "uitest-deny-permissions"

    /// The `-<key> YES` pair to append to `XCUIApplication.launchArguments` (test side).
    public var launchArguments: [String] { ["-\(rawValue)", "YES"] }

    /// Whether this flag was set for the current process (app side, DEBUG).
    public var isEnabled: Bool { UserDefaults.standard.bool(forKey: rawValue) }
}
