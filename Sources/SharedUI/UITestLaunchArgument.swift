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
///
/// A flag can also be set BY HAND in a scheme's Run arguments, to drive the app the way a test
/// would without running one. Type it as one row - `-uitest-empty-gallery`, or the pair
/// `-uitest-empty-gallery YES` - and `isEnabled` accepts either, plus the bare `uitest-empty-gallery`
/// the scheme editor invites by not showing a dash. See `isEnabled` for why all three are read.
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

    /// Seed a fresh ACTIVE tank (freshwater betta, day 1, no steps, ordinal 1) into `currentTank`
    /// so the Home tab opens straight onto the active-tank layout — lets Tank e2e tests exercise
    /// the "tank exists" state directly, without walking the create flow first.
    case seedActiveTank = "uitest-seed-active-tank"

    /// Seed an active tank one step short of completion, and have the DEBUG HealthKit mock
    /// deliver the last step a few seconds after launch - so the tank completes on its own, the
    /// way a real one does when a step delivery fills its bar. Defaults to tank #1 (40,000
    /// steps); `nearCompleteTankOrdinal` selects another.
    ///
    /// A tank completes on steps alone, so there is no tap to make: a test launches, waits, and
    /// asserts what the completion put on screen.
    case seedNearCompleteTank = "uitest-seed-near-complete-tank"

    /// Seed an all-but-**unwalked** tank - started a fortnight ago, one step against it - and have
    /// the DEBUG HealthKit mock deliver its whole budget in one go a few seconds after launch.
    /// (One step rather than none because steps-read access is inferred from whether a read
    /// returns anything; `AppLaunch`'s delivery helper spells that out.)
    ///
    /// The app opened after days or weeks away: the walk is all there at once, as a single
    /// observer tick carrying the cumulative total rather than a climb. So one delivery takes the
    /// bar from empty to full, crossing every growth line on the way, and the tank completes at
    /// the end of it. That is the longest travel the bar can make and the one with the most to
    /// show - the bar stopping at each of four lines while the betta changes there, and the
    /// celebration held until it has matured on the full bar. Budget about thirteen seconds
    /// from the delivery to the celebration.
    ///
    /// Distinct from `seedNearCompleteTank`, which starts one step short and moves the bar by a
    /// single step: that one proves a completion happens, this one proves what the user watches
    /// on the way to it.
    case seedWholeWalkOnOpen = "uitest-seed-whole-walk-on-open"

    /// Fill the tank you ALREADY have to one step short of its terminal budget, then deliver that
    /// step a few seconds after launch, keeping its creature, theme, journey, name and ordinal
    /// exactly as they are.
    ///
    /// The hand-set counterpart to `seedNearCompleteTank`, and the differences are the whole
    /// reason it exists. That flag *constructs* a tank (always a freshwater betta called Goldie)
    /// and sits behind `uiTestRun`, which wipes every persisted slice first and leaves onboarding
    /// to be re-cleared - three rows, a creature you didn't pick, and your own tank gone. Right
    /// for a deterministic e2e run, useless for looking at the tank you were already raising.
    ///
    /// So this one seeds nothing, resets nothing, and is read in `AppLaunch.bootstrap` OUTSIDE the
    /// `uiTestRun` gate. One row, by hand, no value:
    /// `-uitest-fill-tank`. It is a no-op when there is no active tank, or when that tank has
    /// already completed.
    ///
    /// Idempotent - it sets the tank's steps TO the target rather than adding to them. It stops
    /// one step short of the budget deliberately: a full bar is the completion condition, and
    /// completing during launch would swap the tank for the celebration screen before you had
    /// looked at it. The final step lands a few seconds later, so you watch the creature reach
    /// its last stage and the tank complete.
    case fillCurrentTank = "uitest-fill-tank"

    /// DEBUG: let UI tests tap (open the creature's details) or start a bubble hold without
    /// hitting the moving creature node.
    case creatureTouchAnywhere = "uitest-creature-touch-anywhere"

    /// Skip the DEBUG gallery seed so the Gallery tab opens onto its empty-roster state. The
    /// dev roster (`MockGalleryRepository.seed`) is otherwise written on every DEBUG launch;
    /// this lets a UI test exercise the "no archived creatures" branch deterministically.
    case emptyGallery = "uitest-empty-gallery"

    /// Count one tank as started (`lifetimeTanksStarted = 1`) on a launch that seeds no tank of its
    /// own: a reader who has raised a creature before, so the free first tank is spent and the
    /// launch gate shuts for a free user with no tank. Without it the clean slate reads as a fresh
    /// install, whose first tank is free, and the gate lets them through.
    case firstTankSpent = "uitest-first-tank-spent"

    /// Keep a tank named in the new-tank flow and stopped at the paywall (a betta called Pip in
    /// Quiet Pond): the one thing a launch shuts the hard gate on for a free user past their
    /// first tank. Without it a launch opens the app as it was left.
    case newTankKept = "uitest-new-tank-kept"

    /// Record a changelog version below the whole catalog, so the app behaves as it does on
    /// the first launch after a feature update: the What's New sheet auto-presents with every
    /// release marked.
    ///
    /// The launch reset leaves the recorded version empty, which deliberately means *nothing
    /// is new* - the quiet state a fresh install gets - so without this flag neither the sheet
    /// nor the badge is reachable from a test. Also the fastest way to look at either by hand:
    /// put it on the Pixfin scheme's Run arguments.
    case seedUnseenChangelog = "uitest-seed-unseen-changelog"

    /// Seed a premium entitlement (`.lifetime`) so the hard paywall lets the run in without a
    /// real purchase.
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

    /// Cancel every purchase in-process, the special offer's own included: each cancel opens
    /// the offer, and a cancel on it leaves it up.
    case cancelledPurchaseSubscriptionMock = "uitest-cancelled-purchase-subscription-mock"

    /// Cancel the paywall's plans, but complete the special offer's discounted yearly plan,
    /// to exercise claiming the offer.
    case specialOfferPurchaseSubscriptionMock = "uitest-special-offer-purchase-subscription-mock"

    /// Start free with an in-process subscription mock whose price fetch fails on the first call
    /// then succeeds — for the paywall price-load failure → retry → recovery path (the retry
    /// control appears, the tap reloads the prices, the control disappears).
    case failingProductLoadSubscriptionMock = "uitest-failing-product-load-subscription-mock"

    /// A free trial the reader has cancelled, 55 hours from its end: premium, with the tank's
    /// resubscribe banner up. Claiming the special offer resubscribes in-process and takes the
    /// banner down; every other purchase is cancelled.
    case cancelledTrialSubscriptionMock = "uitest-cancelled-trial-subscription-mock"

    /// Make the DEBUG permission mocks report permissions as denied, surfacing the
    /// denied-permission UI: the Progress tab's "Connect Apple Health" prompt, Settings' "Not connected" /
    /// "Disabled" rows, the walk-reminders card's "Open Settings" route, and onboarding's
    /// blocked Health page, its weather page's and its reminders page's Open Settings and Not
    /// now (location reads declined from the start). The mocks read this
    /// flag's raw key from `UserDefaults.standard` (the launch arg's NSArgumentDomain) since
    /// `AppDependencies` can't import this enum - keep the key in sync.
    case denyPermissions = "uitest-deny-permissions"

    /// Make the DEBUG notifications mock report `.notDetermined` (never asked) so the
    /// walk-reminders schedule shows its "Allow" prompt card, and onboarding's reminders page
    /// asks rather than setting the reminder at once. Without it the mock defaults to
    /// `.authorized`, which renders the schedule as already usable. Distinct from
    /// `denyPermissions`, which reports `.denied`. Read via its raw key from
    /// `UserDefaults.standard` by `MockNotificationsService` (which can't import this enum).
    ///
    /// The mock's request answers yes without a dialog, so the prompt path runs to a grant.
    case notificationsNotDetermined = "uitest-notifications-not-determined"

    /// Make the DEBUG HealthKit mock's `requestAuthorization()` **throw**, reproducing a sheet
    /// that never presents rather than one the user declines.
    ///
    /// Distinct from `denyPermissions`, and the difference is the whole point: a decline returns
    /// normally and is a perfectly ordinary outcome, while a throw means the request never
    /// happened at all. The onboarding Health screen is the one step with no skip affordance, so
    /// that second case is the one that can strand a user, and it is exactly what App Review hit.
    /// Read via its raw key from `UserDefaults.standard` by `MockHealthKitService` (which can't
    /// import this enum), so keep the string in sync.
    case healthRequestFails = "uitest-health-request-fails"

    // MARK: - Screenshot capture (fastlane snapshot)

    /// Seed 01_Walk, the first App Store screenshot: **Goldie the goldfish** on Day 4 of a first
    /// tank in Freshwater, a sub-adult a day's walk from growing up, today's walk under the bar.
    /// The capture pins clear daytime weather so the sunny sky is visible above the tank.
    /// Today's walk reads the curated week the Progress frame reads, so it is a met goal with a
    /// line under it saying Goldie finishes growing tomorrow. Captured by
    /// `ScreenshotUITests.testScreenshot01Walk`, paired with `screenshotPose`, which holds the
    /// creature still where the capture can record its frame, and `premiumEntitlement`.
    case screenshotWalk = "uitest-screenshot-walk"

    /// Seed 03_Collect, the third App Store screenshot: the Gallery with 12 of the 32 species
    /// collected - every biome represented, Bubbles the betta among them - and no tank running.
    /// The preview video's Gallery take scrolls the same collection. Captured by
    /// `ScreenshotUITests.testScreenshot03Collect`, paired with `premiumEntitlement`.
    ///
    /// 07_Facts, the seventh, opens the moon jellyfish's encyclopedia entry over the same
    /// collection (`testScreenshot07Facts`), so the entry's line about the species' place in the
    /// reader's collection agrees with the Gallery the deck shows: raised once, as Luna.
    case screenshotCollect = "uitest-screenshot-collect"

    /// Seed 04_GrowUp, the fourth App Store screenshot: **Goldie the goldfish grown up**, the first
    /// tank finished on Day 5 at 40,000 steps, with its archived record, and the five days of
    /// walking behind it in the HealthKit mock - a stage reached on each of them, so the Progress
    /// tab's Your companion card, which the screenshot lifts out beside the finished tank, dates
    /// every stage on a day of its own. Captured by `ScreenshotUITests.testScreenshot04GrowUp`,
    /// paired with `screenshotPose`, which holds the grown goldfish still and skips the bloom
    /// replay, and `premiumEntitlement`, since a finished tank is no running tank to the
    /// launch gate.
    case screenshotGrowUp = "uitest-screenshot-grow-up"

    /// Seed 05_NoStreaks, the fifth App Store screenshot: the onboarding tour's answers up to its
    /// page on how Pixfin works differently - a **genji firefly named Hotaru** chosen in the
    /// firefly-dusk tank the carousel draws it in, and *"I broke my streak and gave up"* as the
    /// reason another app was dropped, so the streak pair leads both of that page's cards. Opened
    /// on that page with `UITestLaunchValue.onboardingPage`. Captured by
    /// `ScreenshotUITests.testScreenshot05NoStreaks`.
    ///
    /// Also read (DEBUG) by the page's cards, which while it is set expose each of their lines as
    /// an element of its own, so the capture can record where the streak line sits: VoiceOver
    /// reads a card as one element, and nothing inside it has a frame of its own otherwise.
    case screenshotNoStreaks = "uitest-screenshot-no-streaks"

    /// Seed 06_Glance, the sixth App Store screenshot: **Sunny the clownfish** on Day 10 of a
    /// fifteenth tank, a sub-adult a day's walk from growing up, with today's walk three
    /// quarters of the way to its goal - the tank the frame's widget and watch show too, from
    /// one definition (`GlanceShowcaseFixture`). The HealthKit mock holds the walking behind it,
    /// dated, so that the tank reads that walk for today. Captured by
    /// `ScreenshotUITests.testScreenshot06Glance`, paired with `screenshotPose` and
    /// `premiumEntitlement`; the test then relaunches with `screenshotGlances` for the widget
    /// and the watch.
    case screenshotGlance = "uitest-screenshot-glance"

    /// Seed 02_Plan, the second App Store screenshot, which is the Progress tab: a plan started six
    /// weeks ago and a running tank behind it, **Bubbles the betta** a week in, whose steps are the
    /// steps the curated history holds since it started. Also read by `MockHealthKitService` (via
    /// its raw key, since `AppDependencies` can't import this enum), which then reads that curated
    /// history: walking that rose over those six weeks, so the plan's goal went from 4,800 a day to
    /// 6,400, half the way to 8,000. Every card on the tab is a slice of it, and so is today's walk
    /// under the tank. Captured by `ScreenshotUITests.testScreenshot02Plan`, and passed by the
    /// onboarding and Progress UI tests that want readable steps.
    case screenshotProgress = "uitest-screenshot-progress"

    /// Freeze the tank creature in a resting hero pose — centered, upright, resting scale — so a
    /// grabbed frame lands the creature deterministically instead of a random swim phase.
    /// On the completed scene it also suppresses the on-appearance bloom replay, which would
    /// otherwise set `activeStageTransition` and block the freeze. Read (DEBUG) by `TankScene`
    /// (the pose) + `TankFeature` (the bloom skip); passed by the tank frames' tests, 01, 03 and 06.
    ///
    /// While posed, the scene also reports where it draws the creature, and the wrapper view lays
    /// an invisible accessibility element over it (`AccessibilityID.Tank.creature`): SpriteKit
    /// draws the creature, the accessibility tree cannot see into the scene, and the capture
    /// records the creature's frame for the studio to draw it swimming out of the phone.
    case screenshotPose = "uitest-screenshot-pose"

    /// With `screenshotPose`, center the creature in the active tank's visible water band
    /// for the web capture. The App Store capture uses the scene-centered pose.
    case screenshotWebTank = "uitest-screenshot-web-tank"

    /// The second screen of 06_Glance: the home-screen widget and an Apple Watch on black, both
    /// starring the tank the frame's phone shows (`GlanceShowcaseFixture`), for the studio to cut
    /// out and lay over that phone. The widget takes the family the device actually offers -
    /// medium on a phone, extra-large on iPad.
    ///
    /// Unlike every other `screenshot*` flag this seeds no state and navigates nowhere. It swaps
    /// the whole root screen for `GlanceShowcaseView` (DEBUG, in `RootView`), because neither
    /// surface is reachable from the app: the widget is a separate extension process and the watch
    /// is a separate device. The screen renders the real `TankWidgetView` and the real
    /// `TankGlancePage` rather than mock-ups of them, so it can't advertise a widget the app
    /// doesn't ship. `testScreenshot06Glance` relaunches with it after capturing the tank.
    case screenshotGlances = "uitest-screenshot-glances"

    /// The `-<key> YES` pair to append to `XCUIApplication.launchArguments` (test side).
    public var launchArguments: [String] { ["-\(rawValue)", "YES"] }

    /// Whether this flag was set for the current process (app side, DEBUG).
    ///
    /// Three spellings count, because two different mechanisms set these flags and only one of
    /// them can produce a value `UserDefaults` will parse. `XCUIApplication` appends the
    /// `-key YES` pair from `launchArguments`, which lands in `NSArgumentDomain` and reads back
    /// as a Bool. A flag set BY HAND in a scheme's Run arguments is usually neither: the field
    /// takes one token per row, so what actually gets typed is a lone `-key`, or a bare `key`,
    /// since the leading dash looks like punctuation rather than the thing that makes the
    /// argument parse at all. Neither carries a value, so both used to read back as `false`
    /// while looking perfectly correct in the scheme editor, and the flag silently did nothing.
    public var isEnabled: Bool {
        Self.isEnabled(rawValue, arguments: ProcessInfo.processInfo.arguments, defaults: .standard)
    }

    /// The spelling rule behind `isEnabled`, split out so it can be tested against an argument
    /// list rather than the process's own.
    ///
    /// The argument domain is consulted first and wins outright when it says `true`; the two
    /// presence spellings are the fallback. Presence is only ever read as *enabling* because no
    /// flag is ever passed `NO` - `launchArguments` always emits `YES`, and a hand-typed flag
    /// carries no value to negate.
    static func isEnabled(_ key: String, arguments: [String], defaults: UserDefaults) -> Bool {
        if defaults.bool(forKey: key) { return true }
        return arguments.contains("-\(key)") || arguments.contains(key)
    }
}

/// Launch arguments that carry a **value** rather than mere presence — the same
/// `NSArgumentDomain` mechanism as `UITestLaunchArgument`, just read as a string instead of a
/// Bool (`-uitest-screenshot-watch-page glance` rather than `-uitest-screenshot-glances YES`).
///
/// The screenshot captures use it where a flag can't say enough: which watch page the watch deck
/// mounts, which screenshot's water to draw, which onboarding page to open on.
public enum UITestLaunchValue: String {
    /// clear, partlyCloudy, cloudy, rain, snow, thunderstorm, fog, or failed.
    case weatherCondition = "uitest-weather-condition"
    /// day, dusk or night, held still for weather captures.
    case weatherTime = "uitest-weather-time"


    /// Ordinal for `seedNearCompleteTank`, so completion tests can exercise the
    /// first and every-third paywall cadence with the real progression budgets.
    case nearCompleteTankOrdinal = "uitest-near-complete-tank-ordinal"

    /// Which watch page the App Store **watch deck** frame renders - `glance`, the one raw value of
    /// `WatchShowcaseView.Page`.
    ///
    /// Its presence is what arms the watch showcase at all; there is no separate Bool flag. `RootView` swaps the whole app for `WatchShowcaseView` when it
    /// parses, so like `screenshotGlances` this seeds no state and navigates nowhere - the page is
    /// mounted from a fixture, not from the live `@Shared` slices.
    ///
    /// watchOS has no XCUITest, so the frame is rendered inside a real watch point canvas on the
    /// phone and cropped out of the capture to the exact watch pixel size by `fastlane screenshots`
    /// - see `WatchShowcaseView` for the geometry.
    case screenshotWatchPage = "uitest-screenshot-watch-page"

    /// Which screenshot's water to draw - a `ScreenshotWater` raw value. Its presence swaps the
    /// whole app for `WaterShowcaseView`: the water alone, full screen, with no chrome and no
    /// status bar, for the studio to draw that screenshot over. Like `screenshotWatchPage` it
    /// seeds no state and navigates nowhere.
    case screenshotWater = "uitest-screenshot-water"

    /// The onboarding tour's page to open on, by the page's name in accessibility ids
    /// (`different`, `other-apps-reason`), for an App Store screenshot of a page deep in the
    /// tour that walking there would make slow and fragile: the companion page's carousel drifts
    /// under the tap that chooses a creature. Read by `RootFeature` (DEBUG) on a launch that shows
    /// the tour, and only under `uiTestRun`. The page reads its answers from the profile, so the
    /// screenshot's seed writes them first (`screenshotNoStreaks`); a name no page has opens the
    /// tour on its first page as usual.
    case onboardingPage = "uitest-onboarding-page"

    /// The `-<key> <value>` pair to append to `XCUIApplication.launchArguments` (test side).
    public func launchArguments(_ value: String) -> [String] { ["-\(rawValue)", value] }

    /// The value set for the current process, or `nil` (app side, DEBUG).
    public var stringValue: String? { UserDefaults.standard.string(forKey: rawValue) }
}

/// The water behind each App Store screenshot: the vocabulary of
/// `UITestLaunchValue.screenshotWater`, shared by the screenshot suite and the app.
///
/// **A background belongs to its screenshot**, so each raw value is the name of the frame
/// it sits behind, and the capture is filed under it (`fastlane/water/<deck>/01_Walk.png`):
/// the studio finds a frame's water by the frame's own name. The water is the water of the
/// screen in that frame's phone, which is why the app decides what each one draws next to
/// the seed that frame launches with (`AppLaunch.screenshotWater(_:)`).
///
/// Captured once per device in a run rather than once per language, since water has no
/// words: the frame's test skips it when an earlier pass has it already.
public enum ScreenshotWater: String, CaseIterable, Sendable {

    /// Behind 01_Walk: Goldie's Freshwater journey, at the keyframe the seeded tank draws.
    case walk = "01_Walk"

    /// Behind 03_Collect: the Gallery's Open Water.
    case collect = "03_Collect"

    /// Behind 04_GrowUp: Goldie's Freshwater journey at its last keyframe, the water a
    /// finished tank draws.
    case growUp = "04_GrowUp"

    /// Behind 02_Plan: Quiet Pond, Freshwater's calm scene, at its first keyframe - the calm
    /// teal of the set.
    case plan = "02_Plan"

    /// Behind 05_NoStreaks: firefly dusk, the water of the tour's chosen companion, which the
    /// tour draws behind its pages.
    case noStreaks = "05_NoStreaks"

    /// Behind 06_Glance: Still Water, the app's own water for a screen that belongs to no
    /// biome - the frame's three surfaces each draw the tank's.
    case glance = "06_Glance"

    /// Behind 07_Facts: the Encyclopedia's Kelp Garden, the water behind the shelf the
    /// species entry in the phone is pushed from.
    case facts = "07_Facts"
}
