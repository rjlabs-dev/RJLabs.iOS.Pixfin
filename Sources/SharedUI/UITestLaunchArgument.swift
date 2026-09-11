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

    /// Seed a fresh ACTIVE tank (freshwater betta, day 1, 0 logs, ordinal 1) into `currentTank`
    /// so the Home tab opens straight onto the active-tank layout — lets Tank e2e tests exercise
    /// the "tank exists" state directly, without walking the create flow first.
    case seedActiveTank = "uitest-seed-active-tank"

    /// Seed an active tank one water log short of completion with terminal steps.
    /// Defaults to tank #1 (40,000 steps); `nearCompleteTankOrdinal` selects another.
    case seedNearCompleteTank = "uitest-seed-near-complete-tank"

    /// Fill the tank you ALREADY have - steps to its terminal budget, water to one log short of
    /// its budget - keeping its creature, theme, journey, name and ordinal exactly as they are.
    ///
    /// The hand-set counterpart to `seedNearCompleteTank`, and the differences are the whole
    /// reason it exists. That flag *constructs* a tank (always a freshwater betta called Goldie)
    /// and sits behind `uiTestRun`, which wipes every persisted slice first and leaves onboarding
    /// to be re-cleared - three rows, a creature you didn't pick, and your own tank gone. Right
    /// for a deterministic e2e run, useless for looking at the tank you were already raising.
    ///
    /// So this one seeds nothing, resets nothing, and is read in `AppLaunch.bootstrap` OUTSIDE the
    /// `uiTestRun` gate, like `screenshotWidget`. One row, by hand, no value:
    /// `-uitest-fill-tank`. It is a no-op when there is no active tank, or when that tank has
    /// already completed.
    ///
    /// Idempotent - it tops the tank up TO the target rather than adding to it - so leaving the
    /// row on the scheme parks every launch one water tap short of completion rather than piling
    /// logs up. Water stops one short deliberately: full steps plus full water is the completion
    /// AND-gate, and tripping it during launch would swap the tank for the celebration screen
    /// before you had looked at it.
    case fillCurrentTank = "uitest-fill-tank"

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

    /// Record a changelog version below the whole catalog, so the app behaves as it does on
    /// the first launch after a feature update: the What's New sheet auto-presents with every
    /// release marked.
    ///
    /// The launch reset leaves the recorded version empty, which deliberately means *nothing
    /// is new* - the quiet state a fresh install gets - so without this flag neither the sheet
    /// nor the badge is reachable from a test. Also the fastest way to look at either by hand:
    /// put it on the Pixfin scheme's Run arguments.
    case seedUnseenChangelog = "uitest-seed-unseen-changelog"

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

    /// Cancel every purchase in-process, including the recovery offer's monthly purchase.
    case cancelledPurchaseSubscriptionMock = "uitest-cancelled-purchase-subscription-mock"

    /// Cancel yearly purchases, but complete monthly purchases to exercise recovery success.
    case recoveryPurchaseSubscriptionMock = "uitest-recovery-purchase-subscription-mock"

    /// Start free with an in-process subscription mock whose price fetch fails on the first call
    /// then succeeds — for the paywall price-load failure → retry → recovery path (the retry
    /// control appears, the tap reloads the prices, the control disappears).
    case failingProductLoadSubscriptionMock = "uitest-failing-product-load-subscription-mock"

    /// Start free with an in-process morph mock whose price fetch always throws - for the offer
    /// sheet's price-load failure path (the CTA becomes a retry, with a line saying why).
    ///
    /// The morph service is mocked on **every** UI-test launch, flag or no flag, for the reason
    /// the subscription service is: the real one reconciles from `Transaction.unfinished`, which
    /// lives in the *simulator* rather than the app container, so no reset this app performs can
    /// reach it and a morph bought by hand in a dev run would hand a free credit to an unrelated
    /// test. This flag only picks *which* mock.
    case failingMorphPriceMock = "uitest-failing-morph-price-mock"

    /// Seed an unspent morph credit, so the offer sheet opens already free and its CTA reads as
    /// an apply rather than a purchase. Reaches the state a completed purchase leaves behind
    /// without going through one.
    case morphCreditInHand = "uitest-morph-credit-in-hand"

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

    /// Seed the App Store hero state: a mature tank-#3+ **clownfish on the Tropical Reef**
    /// (ordinal 15 → 60k / 30 budgets), water bar full (30 logs → mature), steps ~4/5, "Day 10",
    /// 340 days active. Captured by `ScreenshotUITests.testScreenshot01Hero`, paired with
    /// `screenshotPose` so the creature lands centered and vibrant rather than mid-drift.
    ///
    /// Clownfish-on-reef rather than the goldfish this used to seed, on two counts that both
    /// belong to frame 1 specifically: it is the most widely recognised fish there is, so it
    /// reads at listing-thumbnail size, and the reef's dedicated turquoise palette is vivid where
    /// the freshwater stops render a pale wash in Light mode — the lead frame was the palest tile
    /// in the deck. Pair with `premiumEntitlement`: the tank is seeded rather than created, but
    /// the entitlement has to survive the StoreKit reconcile for the premium theme to keep
    /// rendering.
    case screenshotHome = "uitest-screenshot-home"

    /// Seed a completed **moon jellyfish (Deep Sea)** tank plus its archived gallery record, so the
    /// "Tank complete!" celebration scene shows with 10 days-to-complete / 60k steps / 30 logs.
    /// Pair with `premiumEntitlement`: Deep Sea is a premium theme, and the guided completion
    /// paywall fires for a free user at ordinal 1 and every third after - which the seeded 15 is.
    ///
    /// A non-fish is deliberate on the frame that renders the creature's own name and its archived
    /// stats: a medusa says *creature* where a fish only says another fish, which is the whole
    /// claim the deck's collection pitch rests on. It is also the deck's one dark tile, and the
    /// completion aura over deep-sea-descent's navy is the best that flourish looks anywhere in
    /// the app. This seeded a Freshwater betta and then an Amazon angelfish before it.
    case screenshotCompleted = "uitest-screenshot-completed"

    /// Seed a mature premium **angelfish (Amazon)** tank for the premium-variety screenshot, which
    /// renders over `flooded-forest`'s igapó green. Pair with `premiumEntitlement` so the
    /// entitlement survives the StoreKit reconcile and the premium theme keeps rendering.
    ///
    /// The angelfish is the catalog's most recognisable freshwater-aquarium silhouette, so it
    /// carries a "there is more to unlock" frame without needing the caption to explain what it is
    /// looking at - and its near-white body with black bars is the highest-contrast creature the
    /// catalog has against green water. It seeded a Deep Sea jellyfish until that creature took
    /// the completion frame, and a Tropical Reef octopus before that.
    case screenshotFloodedForest = "uitest-screenshot-flooded-forest"

    /// Seed the lifetime-stats header (340 days active, 938 water logs, ~3.4M steps) atop the
    /// **full 32-species roster** for the Gallery screenshot, ordered so the most striking
    /// creatures occupy the visible rows (see `AppLaunch`'s screenshot-roster helper).
    case screenshotGallery = "uitest-screenshot-gallery"

    /// Seed a week of water history + an active tank for the Stats screenshot. Also read by
    /// `MockHealthKitService.dailySteps` (via its raw key, since `AppDependencies` can't import this
    /// enum) so it returns a varied 7-day step series and the weekly chart renders full bars.
    case screenshotStats = "uitest-screenshot-stats"

    /// Seed the "meet your fish" naming baseline: an experienced-user lifetime baseline (340 days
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

    /// 07_WidgetAndWatch — the glance-showcase frame: a home-screen widget above an Apple Watch
    /// mock, both starring the same mature guppy, over the empty tank's Still Water scene. The
    /// widget takes the family the device actually offers — medium on a phone, extra-large on iPad.
    ///
    /// Unlike every other `screenshot*` flag this seeds no state and navigates nowhere. It swaps
    /// the whole root screen for `GlanceShowcaseView` (DEBUG, in `RootView`), because neither
    /// surface is reachable from the app: the widget is a separate extension process and the watch
    /// is a separate device. The frame renders the real `TankWidgetView` and the real
    /// `TankGlancePage` rather than mock-ups of them, so it can't advertise a widget the app
    /// doesn't ship — the creature state is a fixture inside the showcase, not the user's tank.
    ///
    /// Supersedes the two hand-captured frames (`screenshotWatch` / `screenshotWidget`) for the
    /// deck; those flags stay because they capture the real watch sim and the real home screen,
    /// which is a different (and slower) kind of truth.
    case screenshotGlances = "uitest-screenshot-glances"

    // MARK: - Marketing video capture (fastlane clips)

    // The marketing-video seeds are NOT here — they carry a value (which species, which shot)
    // rather than mere presence, so they live in `UITestLaunchValue` below.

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
/// Both marketing captures use it. The video needs it because one parameterized shot recorded
/// once per species beats fourteen near-identical flags, and `Species.theme` means the species id
/// alone resolves the theme, the journey and the growth-stage count. The watch deck needs it
/// because its two frames differ only in which page they mount.
public enum UITestLaunchValue: String {

    /// Ordinal for `seedNearCompleteTank`, so completion tests can exercise the
    /// first and every-third paywall cadence with the real progression budgets.
    case nearCompleteTankOrdinal = "uitest-near-complete-tank-ordinal"

    /// Which watch page the App Store **watch deck** frame renders - `glance` or `water`, the raw
    /// values of `WatchShowcaseView.Page`.
    ///
    /// Its presence is what arms the watch showcase at all; there is no separate Bool flag, the
    /// same shape `videoShot` uses. `RootView` swaps the whole app for `WatchShowcaseView` when it
    /// parses, so like `screenshotGlances` this seeds no state and navigates nowhere - the two
    /// pages are mounted from a fixture, not from the live `@Shared` slices.
    ///
    /// watchOS has no XCUITest, so the frames are rendered inside a real watch point canvas on the
    /// phone and cropped out of the capture to the exact watch pixel size by `fastlane screenshots`
    /// - see `WatchShowcaseView` for the geometry.
    case screenshotWatchPage = "uitest-screenshot-watch-page"

    /// Which species stars in the shot (a `Species.id`, e.g. `octopus`, `snowflake-moray`).
    /// Defaults to `goldfish` app-side when absent.
    case videoSpecies = "uitest-video-species"

    /// Overrides how many water logs a creature beat is seeded with, so a shot can be aimed at a
    /// specific stage transition instead of the shot's default.
    ///
    /// `waterMorph` normally seeds `budget − 1`, which makes one tap trigger the creature's FINAL
    /// morph. That is the right default — it works for any species regardless of stage count — but
    /// the last transition isn't always the most legible one. A jellyfish's sub-adult medusa and
    /// medusa look much alike, while young medusa → sub-adult medusa is a real change; seeding 11
    /// puts the tap on that crossing instead (segments cross at logs 3/6/9/12/15 for its 5-segment
    /// bar, so the 12th log is the one that matters).
    case videoWaterLogs = "uitest-video-water-logs"

    /// Which `VideoShot` to set up. Its presence is what arms the video seeding at all — there
    /// is no separate Bool flag. Also read by `MockHealthKitService` (via this raw key, since
    /// `AppDependencies` can't import `SharedUI`) to arm the live step ramp for the `steps` shot.
    case videoShot = "uitest-video-shot"

    /// Which tank in the user's lifetime this is (1, 2, 3+), defaulting to 1.
    ///
    /// Exists for VARIETY across the showcase beats. Every one of them seeded tank #1, so five
    /// consecutive shots all read "20,000 / 40,000" on the steps bar and "x / 15" on the water
    /// bar — the same two numbers, five times, which makes the run look like one screenshot
    /// recoloured. The ordinal is what the difficulty ramp keys off, so moving it is also the
    /// only honest way to show the app's real range.
    ///
    /// It moves BOTH budgets, and that is the catch worth knowing before setting it: the steps
    /// target goes 40k / 50k / 60k and the water target goes 15 / 23 / 30 together. A beat aimed
    /// at a specific stage crossing via `videoWaterLogs` therefore has to be re-aimed whenever
    /// this changes, because the segment thresholds move with the budget.
    case videoTankOrdinal = "uitest-video-tank-ordinal"

    /// Steps to seed for the tank, overriding the shot's default.
    ///
    /// Also variety: the default was half the tank-#1 target, so every showcase beat sat at a
    /// tidy 50%. Real tanks are not at half. Keep it clear of the target on any beat whose water
    /// bar fills, though — both bars full is the completion AND-gate, and tripping it mid-shot
    /// swaps the tank for the celebration screen and ends the take.
    case videoSteps = "uitest-video-steps"

    /// How many of the seeded water logs land on TODAY, which is what the Water pill counts.
    ///
    /// The seed spreads its logs evenly across the tank's life, and a tank several days old puts
    /// almost none of them inside today — so every showcase beat showed the same empty pill. This
    /// re-times that many of them into today without changing the total, so the pill varies while
    /// the bar underneath it stays exactly where the beat needs it.
    ///
    /// Absent, the logs keep the plain even spread.
    case videoTodayWater = "uitest-video-today-water"

    /// Lifetime days-active count behind that pill, defaulting to 12.
    ///
    /// Also variety, and worth keeping plausible against the tank ordinal: somebody on their third
    /// tank has been at this for weeks, somebody on their first has not. Keep it at or above the
    /// tank's own day counter, or the pill claims fewer active days than the tank has existed.
    case videoDaysActive = "uitest-video-days-active"

    /// The `-<key> <value>` pair to append to `XCUIApplication.launchArguments` (test side).
    public func launchArguments(_ value: String) -> [String] { ["-\(rawValue)", value] }

    /// The value set for the current process, or `nil` (app side, DEBUG).
    public var stringValue: String? { UserDefaults.standard.string(forKey: rawValue) }
}

/// The shots the promoter journey video is cut from — one continuous ~35s walk through the app.
///
/// **A shot is not a beat.** Five of the video's ten beats are the same `waterMorph` shot with a
/// different `videoSpecies`, so there is deliberately no `index` here: the running order lives in
/// `montage.py`'s bit map and in the recorded filenames, which is the only place it can stay
/// honest once one shot feeds several beats.
///
/// The split that matters is `seedsTank`: the shots that seat their own tank and hydration log,
/// versus the ones taking their state from the proven `screenshot*` seeds, so the two seeding
/// paths never fight over the same `@Shared` slices.
public enum VideoShot: String, CaseIterable, Sendable {

    /// No tank at all, so the Home tab opens on its empty state and the
    /// new-tank flow is walkable from the top: theme → journey → species →
    /// naming. The one shot that seeds *less* than the launch reset leaves,
    /// rather than more.
    ///
    /// It exists because the Satoyama creator clips (`SatoyamaClipUITests`)
    /// need the two picker screens the promoter reel deliberately cuts, and
    /// because the screenshot deck's `screenshotMeet` - which reaches the same
    /// flow - is wrong for video in exactly the way it is right for a still:
    /// that flag suppresses the name field's auto-focus and prefills a name,
    /// so the frame is keyboard-free.
    /// A video of somebody naming a creature is a video of the keyboard.
    case newTank = "new-tank"

    /// The opener — one creature's whole life. Seeds 2 of the 15-log budget, which is still
    /// stage 1 (the first segment doesn't cross until log 4), so tapping to 15 walks the complete
    /// visible ladder: hatchling → fry → juvenile → sub-adult → mature.
    case ladder

    /// One water log crosses the final segment and the creature morphs. Feeds five beats, one per
    /// showcase species — the variety run that answers "grows into what?" straight after the
    /// opener. Seeds budget−1, so a single tap triggers the terminal morph for ANY species,
    /// whether it has 3 stages or 7.
    case waterMorph = "water-morph"

    /// The payoff: one log trips the AND-gate, the bloom plays and the celebration card lands.
    case completion

    /// The creature roster, slow-scrolled — the collection.
    case gallery

    /// The species catalog, slow-scrolled.
    case encyclopedia

    /// The Stats sheet, opened and given a single long swipe. The closing beat: the only screen
    /// that answers "does it actually track anything".
    case stats

    /// The creature's on-screen name for a given species, used by the seeded tanks so the
    /// completion card reads as somebody's pet rather than a label.
    ///
    /// Only the species the video actually stars need an entry; anything else falls back to the
    /// localized display name. "Sunny" matches the dev gallery roster's clownfish, so the creature
    /// that completes in the payoff beat is the same one the gallery shows a beat later.
    public static func creatureName(for speciesID: String) -> String? {
        switch speciesID {
        case "goldfish":  return "Goldie"
        case "clownfish": return "Sunny"
        // The creator clips are recorded in Spanish and star a koi, so the
        // seeded tanks carry the same Spanish name the naming clip is filmed
        // typing - otherwise the creature is called "Luna" in one clip and
        // "Koi" in the next three, which is a continuity break in her cut.
        case "koi":       return "Luna"
        default:          return nil
        }
    }

    /// Whether the shot seats its own tank + hydration log. `false` for the ones whose state comes
    /// from the paired `screenshot*` flag the test passes alongside.
    public var seedsTank: Bool {
        switch self {
        case .ladder, .waterMorph, .completion:            return true
        case .newTank, .gallery, .encyclopedia, .stats:    return false
        }
    }

    /// The full launch-argument block for capturing this shot BY HAND on a real device — paste it
    /// as rows into Xcode → Edit Scheme → Run → Arguments → "Arguments Passed On Launch".
    /// Recording on device rather than in the simulator is the point: the simulator drops frames
    /// on exactly the animation-heavy moments this video is made of.
    ///
    /// `species` appends the `videoSpecies` override — required for the five showcase beats and
    /// the clownfish completion, omitted for the goldfish opener and the screen shots.
    public func schemeArgumentLines(
        species: String? = nil,
        waterLogs: Int? = nil,
        tankOrdinal: Int? = nil,
        steps: Int? = nil,
        todayWater: Int? = nil,
        daysActive: Int? = nil
    ) -> [String] {
        // `-uitest-premium-entitlement` is NOT optional: without it the launch StoreKit reconcile
        // overwrites the seeded entitlement and the footage shows locked stats cards, the free
        // 3-creature gallery cap and locked encyclopedia sections — the paywall, not the product.
        var lines = ["-uitest-run YES", "-uitest-complete-onboarding YES",
                     "-uitest-premium-entitlement YES",
                     "-uitest-video-shot \(rawValue)"]
        if let species { lines.append("-uitest-video-species \(species)") }
        if let waterLogs { lines.append("-uitest-video-water-logs \(waterLogs)") }
        if let tankOrdinal { lines.append("-uitest-video-tank-ordinal \(tankOrdinal)") }
        if let steps { lines.append("-uitest-video-steps \(steps)") }
        if let todayWater { lines.append("-uitest-video-today-water \(todayWater)") }
        if let daysActive { lines.append("-uitest-video-days-active \(daysActive)") }
        switch self {
        case .gallery, .encyclopedia: lines.append("-uitest-screenshot-gallery YES")
        case .stats:                  lines.append("-uitest-screenshot-stats YES")
        default:                      break
        }
        return lines
    }
}

/// The locales the promoter journey video is recorded in — one per shipping localization.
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
    case german = "de"
    case spanish = "es"
    case french = "fr"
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
        case .german:             return "de_DE"
        case .spanish:            return "es_ES"
        case .french:             return "fr_FR"
        case .italian:            return "it_IT"
        case .portuguese:         return "pt_BR"
        case .japanese:           return "ja_JP"
        case .simplifiedChinese:  return "zh_SG"
        case .traditionalChinese: return "zh_TW"
        }
    }

    /// The two launch arguments, ready to append to `XCUIApplication.launchArguments`. Also the
    /// name of the locale's recording folder — `marketing/clips/<localeIdentifier>/1.mov` — so the
    /// region stays visible in the path and in the assembled `pixfin-journey-<locale>.mp4`.
    public var launchArguments: [String] {
        ["-AppleLanguages", languageArgumentValue, "-AppleLocale", localeIdentifier]
    }
}
