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

    /// DEBUG: make a long-press *anywhere* on the creature scene present the creature-detail
    /// sheet. The scene's normal hit-test requires landing on the drifting creature node, which a
    /// fixed-coordinate UI-test press can't reliably hit; this flag relaxes it for the test.
    case creatureLongPressAnywhere = "uitest-creature-long-press-anywhere"

    /// Skip the DEBUG gallery seed so the Gallery tab opens onto its empty-roster state. The
    /// dev roster (`MockGalleryRepository.seed`) is otherwise written on every DEBUG launch;
    /// this lets a UI test exercise the "no archived creatures" branch deterministically.
    case emptyGallery = "uitest-empty-gallery"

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

    /// A free week the reader has cancelled, 55 hours from its end: premium, with the tank's
    /// resubscribe banner up. Claiming the special offer resubscribes in-process and takes the
    /// banner down; every other purchase is cancelled.
    case cancelledTrialSubscriptionMock = "uitest-cancelled-trial-subscription-mock"

    /// Make the DEBUG permission mocks report permissions as denied, surfacing the
    /// denied-permission UI: the Progress tab's "Connect Apple Health" prompt, Settings' "Not connected" /
    /// "Disabled" rows, the walk-reminders card's "Open Settings" route, and onboarding's
    /// blocked Health page and its reminders page's Open Settings and Not now. The mocks read this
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

    /// Seed 01_Walk, the first App Store screenshot: **Bubbles the betta** on Day 4 of a first
    /// tank in Freshwater, a sub-adult a day's walk from growing up, today's walk under the bar.
    /// Bubbles is the star of the preview video as well, and the grown betta is the app icon.
    /// Today's walk reads the curated week the Progress frame reads, so it is a met goal with a
    /// line under it saying Bubbles finishes growing tomorrow. Captured by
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

    /// Seed 04_GrowUp, the fourth App Store screenshot: **Bubbles the betta grown up**, the first
    /// tank finished on Day 5 at 40,000 steps, with its archived record, and the five days of
    /// walking behind it in the HealthKit mock - a stage reached on each of them, so the Progress
    /// tab's Your companion card, which the screenshot lifts out beside the finished tank, dates
    /// every stage on a day of its own. Captured by `ScreenshotUITests.testScreenshot04GrowUp`,
    /// paired with `screenshotPose`, which holds the grown betta still and skips the bloom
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

    // MARK: - Marketing video capture (fastlane clips)

    // The marketing-video seeds are NOT here — they carry a value (which species, which shot)
    // rather than mere presence, so they live in `UITestLaunchValue` below. The one flag here is
    // the take recorder's own, which says how the launch is filmed rather than what it shows.

    /// The launch is being recorded as a take for the App Store preview, by the studio's take
    /// recorder rather than a test: the app opens on the clap - its window solid magenta for a
    /// moment - and writes the moments the edit cuts on into its own container (`TakeMarks`),
    /// timed from the clap coming down. Read only under `uiTestRun`.
    case recordTake = "uitest-record-take"

    /// The tank's creature leaves the app at its next stage-up, for the App Store search asset: the
    /// scene hides it at the flourish's swap, the trough of the fade where the old stage is all but
    /// gone, and keeps it hidden for the rest of the take, writing `TakeMark.creatureHidden` with
    /// where it was. The glow ring and the bubbles still play; the studio draws the new stage
    /// swimming out of the phone from that spot. Read by `TankScene`, only under `recordTake`.
    case videoCreatureLeaves = "uitest-video-creature-leaves"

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
/// Bool (`-uitest-video-species octopus` rather than `-uitest-video-shot YES`).
///
/// Both marketing captures use it. The video needs it because a shot takes overrides (species,
/// steps) rather than a flag per state, and `Species.theme` means the species id alone resolves the
/// theme, the journey and the growth-stage count. The watch deck needs it to say which page it
/// mounts.
public enum UITestLaunchValue: String {

    /// Ordinal for `seedNearCompleteTank`, so completion tests can exercise the
    /// first and every-third paywall cadence with the real progression budgets.
    case nearCompleteTankOrdinal = "uitest-near-complete-tank-ordinal"

    /// Which watch page the App Store **watch deck** frame renders - `glance`, the one raw value of
    /// `WatchShowcaseView.Page`.
    ///
    /// Its presence is what arms the watch showcase at all; there is no separate Bool flag, the
    /// same shape `videoShot` uses. `RootView` swaps the whole app for `WatchShowcaseView` when it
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

    /// The App Store header's water, rendered offscreen and written as a PNG to the path this
    /// names (a path on the Mac, which the simulator's processes write to directly). Its presence
    /// swaps the whole app for `HeaderWaterExport`, which renders the water `AppLaunch.headerWater()`
    /// decides at the header's exact pixel size, writes it, and says so in its one element's label.
    /// Like `screenshotWater` it seeds nothing and navigates nowhere.
    case headerWater = "uitest-header-water"

    /// The onboarding tour's page to open on, by the page's name in accessibility ids
    /// (`different`, `other-apps-reason`), for an App Store screenshot of a page deep in the
    /// tour that walking there would make slow and fragile: the companion page's carousel drifts
    /// under the tap that chooses a creature. Read by `RootFeature` (DEBUG) on a launch that shows
    /// the tour, and only under `uiTestRun`. The page reads its answers from the profile, so the
    /// screenshot's seed writes them first (`screenshotNoStreaks`); a name no page has opens the
    /// tour on its first page as usual.
    case onboardingPage = "uitest-onboarding-page"

    /// Which species stars in the shot (a `Species.id`, e.g. `octopus`, `snowflake-moray`).
    /// Defaults to `goldfish` app-side when absent.
    case videoSpecies = "uitest-video-species"

    /// The name the shot's creature carries, in place of `VideoShot.creatureName(for:)` and its
    /// species' suggested name: the App Store search asset names its three creatures itself, so
    /// its betta is not the screenshots' Bubbles. Unlocalized, as those names are.
    case videoName = "uitest-video-name"

    /// Which `VideoShot` to set up. Its presence is what arms the video seeding at all — there
    /// is no separate Bool flag.
    case videoShot = "uitest-video-shot"

    /// Steps to seed for the tank, overriding the shot's default - a real tank is rarely at a tidy
    /// 50%. It is where the on-camera climb starts. The seed clamps it below the target: a full
    /// steps bar is the completion condition, and a full bar at launch would complete the tank
    /// before the take begins.
    case videoSteps = "uitest-video-steps"

    /// Seconds before the walk arrives, counted from the launch: how long the tank is on screen
    /// before its steps move. 8 when absent - the time a take recorded by hand needs to start
    /// the screen recording once the tank is up. The studio's take recorder films from before
    /// the launch, so its takes need only a beat, and pass a short one. Seconds of the take: a
    /// take in slow motion (`timeScale`) waits as many times longer.
    case videoHold = "uitest-video-hold"

    /// Seconds the walk takes to arrive once it starts: the HealthKit mock counts the steps up
    /// over this long, eased at both ends. `0` delivers the whole walk at once, the way a walk
    /// taken away from the app arrives on a return, and the steps bar then travels to it at its
    /// own pace, two seconds a growth segment. 3 when absent: about how long the phone in the
    /// dolphin-ride plate holds the screen before the bloom.
    case videoClimb = "uitest-video-climb"

    /// The journey the shot's tank swims, by id, in place of its theme's default, for a creature
    /// whose own water is another of its theme's journeys - the genji firefly's is firefly
    /// dusk. An id that is not one of the species' own theme's journeys leaves the default.
    case videoJourney = "uitest-video-journey"

    /// How many times slower than real time the app runs, for a take recorded in slow motion
    /// and sped back up: `8` is the App Store preview's. Read by `TimeScale`, and only under
    /// `uiTestRun`, since the slowed clock it installs is a UI-test dependency; a value under 1,
    /// or one that is not a number, runs the app at real time.
    case timeScale = "uitest-time-scale"

    /// Seconds of the take, from the clap coming down, the tank's creature stays hidden for, for
    /// the App Store search asset: the studio's copy of the sprite swims in from the edge of the
    /// frame and lands where the app draws it, and the scene shows its own at that moment, writing
    /// `TakeMark.creatureShown` with where. While hidden the creature holds still at the pose it
    /// will be shown in, so the hand-over has nothing to match but a place. Read by `TankScene`,
    /// only under `UITestLaunchArgument.recordTake`.
    case videoCreatureArrives = "uitest-video-creature-arrives"

    /// A journey's water alone, for the App Store search asset's open water beside the phone: its
    /// presence swaps the whole app for `WaterTakeView`, the journey's live gradient and particles
    /// with no light rays and no chrome, laid out landscape on a portrait screen for the studio to
    /// turn back. A `Journey.ID`. Like `screenshotWater` it seeds nothing and navigates nowhere.
    case videoWater = "uitest-video-water"
    // (Or an `AmbientScene` by its raw value - `still-water` - for a scene that belongs to no journey.)

    /// How far along its journey `videoWater`'s water is, 0 to 1: the keyframe the tank it stands
    /// beside draws. 0 when absent.
    case videoWaterProgress = "uitest-video-water-progress"

    /// `videoWater`'s water laid out upright, filling the portrait screen as it is, for the
    /// studio's 9:16 social reel, where the search asset's is laid out landscape and turned.
    /// Any value but `NO` turns it on.
    case videoWaterPortrait = "uitest-video-water-portrait"

    /// `steps-goal`'s week before today, as the steps it averages a day, in place of the week the
    /// shot works out for itself: the plan reel's walker, whose 4,000 a day the app turns into its
    /// own goal of 4,500 (`DailyWalkGoal`). With it the shot sizes its walk to that goal rather
    /// than the goal to the walk, which leaves the line under the bar free to name a weekday, so
    /// a take setting it leaves the line out (`videoNoProjection`).
    case videoWeekAverage = "uitest-video-week-average"

    /// `steps-goal`'s steps walked today before the walk, with `videoWeekAverage`: where today's
    /// ring stands when the take opens. A sixth of the goal when absent.
    case videoTodaySteps = "uitest-video-today-steps"

    /// With `videoWeekAverage`, `last` has `steps-goal`'s walk cross the creature's terminal line:
    /// it grows into its last stage and the tank completes, its history running back as many days
    /// as a walk of that size takes at the week's average.
    case videoCrossing = "uitest-video-crossing"

    /// With `videoCrossing` `last`, how many growth lines the walk crosses, the terminal one last:
    /// `2` has it grow the creature twice, from two stages short of its last. One when absent.
    case videoCrossings = "uitest-video-crossings"

    /// The tank's daily-walk line under the bar left out (`DailyWalkView`'s projection nil, the
    /// app's own state for a stage more than six days out), for a take whose goal it would date
    /// with a weekday. Any value but `NO` turns it on.
    case videoNoProjection = "uitest-video-no-projection"

    /// The tank's top row - the creature's name, the day line and the pills - left undrawn but
    /// keeping its place, so the creature stays where it always is: the social reel lays its own
    /// headline there. On a completed tank, its pills and "Tank complete!" header the same way.
    /// Any value but `NO` turns it on.
    case videoNoTopRow = "uitest-video-no-top-row"

    /// A completed tank's stats and its "Start a new tank" button left undrawn but keeping their
    /// place, for the social reel, which ends on the grown creature alone. Any value but `NO`
    /// turns it on.
    case videoNoCompletionFooter = "uitest-video-no-completion-footer"

    /// The `-<key> <value>` pair to append to `XCUIApplication.launchArguments` (test side).
    public func launchArguments(_ value: String) -> [String] { ["-\(rawValue)", value] }

    /// The value set for the current process, or `nil` (app side, DEBUG).
    public var stringValue: String? { UserDefaults.standard.string(forKey: rawValue) }

    /// Whether a value that switches something on is set to anything but `NO` (app side, DEBUG).
    public var isOn: Bool { stringValue.map { $0.uppercased() != "NO" } ?? false }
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

    /// Behind 01_Walk: Bubbles' Freshwater journey, at the keyframe the seeded tank draws.
    case walk = "01_Walk"

    /// Behind 03_Collect: the Gallery's Open Water.
    case collect = "03_Collect"

    /// Behind 04_GrowUp: Bubbles' Freshwater journey at its last keyframe, the water a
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

/// The app states the marketing video takes are recorded from: the TikTok take recorded by hand
/// (`VideoUITests`), and the App Store preview's, which the studio's take recorder films. A shot
/// is a seeded starting state, not a take - one shot can feed several takes with different
/// overrides, so there is deliberately no `index` here. Three seat a live first tank whose steps
/// the DEBUG HealthKit mock counts up on camera: there is no tap in any of them, because walking
/// is the only thing that grows a creature now. The fourth seats nothing and scrolls the Gallery,
/// and the fifth opens the onboarding tour on its plan page, whose line draws itself in.
public enum VideoShot: String, CaseIterable, Sendable {

    /// A walk crosses one growth segment and the creature morphs. Seeds the steps just short of
    /// the creature's next segment and climbs them across it, so it works for ANY species whether
    /// it has 3 stages or 7; `videoSteps` aims the climb at a different crossing. The walk goes
    /// on past the line to within a day's goal of the next one, so the line under the bar says
    /// the next stage comes tomorrow rather than naming a weekday, which would date the take.
    case stepsMorph = "steps-morph"

    /// The payoff. Steps are seeded at half and the HealthKit mock counts them up to the target on
    /// camera, so the last of them fills the bar by itself: the creature reaches its final stage,
    /// the bloom plays and the celebration card lands. Made for footage of someone who is plainly
    /// not walking while their steps bar fills - the dolphin ride.
    case stepsCompletion = "steps-completion"

    /// One walk crosses a growth line and then the day's goal: the creature grows a stage, today's
    /// ring closes, and the creature loops the loop - the one shot whose goal is cheered on camera
    /// (`cheersDailyWalk`). Seeds Day 3 of a first tank a little short of the creature's second
    /// growth line, with today's walk about two thirds of the way to its goal and the week before
    /// it dated day by day, so the goal is that week's own and the walk can meet it.
    ///
    /// **The crossings are placed along the climb**, the line at three tenths of its time and the
    /// goal at five sixths, so the ring closes after the stage-up has played rather than over it:
    /// it needs a climb (`videoClimb` over 0) of about three seconds. The goal is the least that
    /// keeps the line under the bar on "today" and then "tomorrow" all the way up, never a
    /// weekday, which would date the take. Tuned for Bubbles the betta: its second line is
    /// 20,000 steps, Day 3 · Juvenile.
    case stepsGoal = "steps-goal"

    /// The Gallery on its own tab, scrolling itself from its header down through the whole
    /// collection: `galleryScrollHold` seconds after the take starts, over `galleryScrollSeconds`,
    /// eased at both ends. Seeds nothing of its own - the take pairs it with
    /// `UITestLaunchArgument.screenshotCollect`, the 12-of-32 collection the second screenshot
    /// shows - and runs no tank.
    case galleryScroll = "gallery-scroll"

    /// The onboarding tour's plan page, for the App Store preview: Bubbles the betta's plan,
    /// "Your plan: 4,800 steps a day" over a usual 4,300, its line holding for `planLineHold`
    /// seconds of the take and then climbing to 8,000 a day (`TakeMark.planLine`), with the words
    /// under the chart, which name a date, left undrawn (`OnboardingPlanLine.showsWords`). Seeds the
    /// tour's answers and a dated week of walking that averages 4,300, which sets that plan - the
    /// plan 02_Plan's Progress tab shows six weeks on - and runs no tank. The take opens the tour
    /// on the page with `UITestLaunchValue.onboardingPage` and leaves `completeOnboarding` off.
    case plan = "plan"

    /// The shot this launch names, if any.
    public static var launched: VideoShot? {
        UITestLaunchValue.videoShot.stringValue.flatMap(VideoShot.init(rawValue:))
    }

    /// Whether the shot seats a running tank: all but the Gallery's and the plan page's.
    public var seatsTank: Bool { self != .galleryScroll && self != .plan }

    /// Whether the day's goal is cheered on camera. Only `stepsGoal`'s walk meets it while the
    /// take runs. Every other tank shot reads the curated week, whose today is over its goal
    /// before the take starts, so a cheer would land at the top of the take.
    public var cheersDailyWalk: Bool { self == .stepsGoal }

    /// Seconds of the Gallery's take before it starts to scroll, counted from the clap coming
    /// down: a beat on its header, 12 of 32, before the grid moves.
    public static let galleryScrollHold: Double = 1

    /// Seconds the Gallery's scroll takes, top to bottom. About 1,900 points on a phone, so it
    /// passes a row of creatures in about a third of a second at its fastest - quick enough to
    /// say how many there are, slow enough to see which are raised and which are still to raise.
    /// An iPad's eight columns put the whole collection on one screen, and its scroll is short.
    public static let galleryScrollSeconds: Double = 6

    /// Seconds of the plan page's take before its line starts to climb, counted from the clap
    /// coming down: room for the preview's shot to start on the page at rest, which it does half
    /// a second before the line moves. The line arrives a second and a half after it starts.
    public static let planLineHold: Double = 2

    /// The creature's on-screen name for a given species, used by the seeded tanks so the
    /// completion card reads as somebody's pet rather than a label.
    ///
    /// Only the species a take actually stars need an entry; anything else falls back to the
    /// pet name its species suggests (`Species.defaultCompanionName`), localized. "Sunny" matches
    /// the dev gallery roster's clownfish, so a clownfish
    /// take never introduces a second name for the creature the gallery already shows, and
    /// "Bubbles" is the betta the App Store screenshots raise, the App Store preview's star.
    public static func creatureName(for speciesID: String) -> String? {
        switch speciesID {
        case "goldfish":      return "Goldie"
        case "clownfish":     return "Sunny"
        case "betta":         return "Bubbles"
        case "river-dolphin": return "Pinky"
        default:              return nil
        }
    }
}

/// The locales the marketing video takes are recorded in — one per shipping localization.
///
/// **Language and region are separate axes and both matter.** `-AppleLanguages` picks the
/// String Catalog, but every number, date and weekday in the app comes from
/// `Locale.autoupdatingCurrent`, which follows the *region*. Setting only the language would
/// produce Japanese copy over US dates and US number grouping.
///
/// Both arguments land in `NSArgumentDomain` and are read by Foundation at launch, so a UI test —
/// which drives the real app process — gets the whole locale, not just part of it. That is why
/// video is the only surface that renders a locale completely correctly: snapshot tests can inject
/// the *environment* locale per view, so their eagerly-resolved strings and formatted numbers stay
/// in the process language, but here the process itself is the target locale.
///
/// The region for each language is chosen from where Pixfin actually sells, which is not always
/// the obvious default — see `localeIdentifier`.
public enum VideoLocale: String, CaseIterable, Sendable {

    case english = "en"
    /// British English: `en` with the en-GB spelling overrides on top, and the UK's
    /// day-month dates.
    case britishEnglish = "en-GB"
    /// Australian English: `en` with the en-AU spelling overrides on top (the British
    /// spelling, but program), and Australia's region.
    case australianEnglish = "en-AU"
    /// Canadian English: `en` with the en-CA spelling overrides on top (colour,
    /// centre, travelled, but recognize and program), and Canada's region.
    case canadianEnglish = "en-CA"
    case german = "de"
    case spanish = "es"
    case french = "fr"
    /// Canadian French: `fr` with the fr-CA overrides on top (no space before
    /// ? ! ;, iOS's own fr-CA system words), and Canada's region.
    case canadianFrench = "fr-CA"
    case italian = "it"
    case portuguese = "pt"
    case japanese = "ja"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"

    /// The `-AppleLanguages` value. Must be a plist ARRAY literal, hence the parentheses — a bare
    /// `es` is parsed as a string and silently ignored.
    public var languageArgumentValue: String { "(\(rawValue))" }

    /// The `-AppleLocale` value: what drives number grouping, date order and the 12/24h clock.
    ///
    /// Two of these are deliberately not the obvious choice. **Simplified Chinese uses `zh_SG`,
    /// not `zh_CN`** — China mainland is outside Pixfin's App Store availability, so Simplified
    /// serves Singapore and Malaysia. **Portuguese uses `pt_BR`** because the bare `pt` catalog is
    /// Brazilian by deliberate decision, not a neutral mid-Atlantic register. Traditional Chinese
    /// takes Taiwan, the largest Chinese-reading market Pixfin can sell to.
    public var localeIdentifier: String {
        switch self {
        case .english:            return "en_US"
        case .britishEnglish:     return "en_GB"
        case .australianEnglish:  return "en_AU"
        case .canadianEnglish:    return "en_CA"
        case .german:             return "de_DE"
        case .spanish:            return "es_ES"
        case .french:             return "fr_FR"
        case .canadianFrench:     return "fr_CA"
        case .italian:            return "it_IT"
        case .portuguese:         return "pt_BR"
        case .japanese:           return "ja_JP"
        case .simplifiedChinese:  return "zh_SG"
        case .traditionalChinese: return "zh_TW"
        }
    }

    /// The two launch arguments, ready to append to `XCUIApplication.launchArguments`. The
    /// `localeIdentifier` also names the recording folder, `marketing/clips/<localeIdentifier>/`,
    /// so the region stays visible in the path.
    public var launchArguments: [String] {
        ["-AppleLanguages", languageArgumentValue, "-AppleLocale", localeIdentifier]
    }
}
