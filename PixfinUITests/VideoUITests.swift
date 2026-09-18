import Models
import SharedUI
import XCTest

/// The app footage for the official account's second TikTok, *"getting my steps in"*: she rides a
/// pink river dolphin down a jungle river while her steps bar fills. Everything else in that video is
/// generated footage; this one take is the only shot of the real app.
///
/// | Shot               | Star                     | Before the climb                      | On camera                              |
/// | ------------------ | ------------------------ | ------------------------------------- | -------------------------------------- |
/// | `steps-completion` | river dolphin, "Pinky"   | water 15 / 15 · steps 20,000 / 40,000 | steps climb to 40,000 → tank complete |
///
/// **One take feeds two shots.** The marketing repo's `bin/phone-composite` places the first part -
/// the steps bar filling and the bloom starting - on the black screen of the phone she holds as she
/// rides, so the take has to be the whole screen at native resolution: no zoom, no crop, no caption
/// burned in. The celebration card that follows runs full-frame and closes the video with the app's
/// own numbers: 5 days · 40,000 steps · 15 water logs.
///
/// **No tap.** Water is seeded full, so the steps bar is the one left to fill. The seed schedules the
/// HealthKit mock to hold for 8 s after launch and then count from 20,000 to 40,000 over 3 s; the
/// last step trips the completion AND-gate by itself. Nothing on screen gets touched - she is riding
/// a dolphin, not walking.
///
/// **The river dolphin on tank #1.** It lives in the Amazon tank, and the video's code (DOLPHIN, a
/// month of Premium) is what lets a viewer get the same creature. Tank #1 carries the budgets a new
/// user starts on, so the card reads a believable 5 days; its name on the card comes from
/// `VideoShot.creatureName(for:)`.
///
/// ## Recording on a real device (the only way)
///
/// The simulator drops frames on exactly the moments this take is for - the bar climbing and the
/// completion bloom - and `xcrun simctl io … recordVideo` only talks to simulators, so there is
/// deliberately **no fastlane lane**. The take is recorded BY HAND:
///
/// 1. Select the argument block below and copy it. It uses a `/** */` doc comment rather than `///`
///    for exactly this reason — the argument lines sit unprefixed at column 0, so a plain selection
///    copies them verbatim with no comment markers to strip.
/// 2. Paste into **Xcode → Edit Scheme → Run → Arguments → "Arguments Passed On Launch"**. One line
///    per row (Xcode also splits a single row on spaces, so either paste style works).
/// 3. Run on the device and start iOS screen recording as soon as the tank is up - the climb starts
///    8 seconds after launch, which is enough time, but not much more. Touch nothing.
/// 4. Save the take to the marketing repo's `clips/` folder, which is gitignored there.
/// 5. **Remove the arguments when you're done** — `-uitest-run` wipes persisted state on *every*
///    launch, so a forgotten row keeps resetting your dev app. (Debug installs under the `.dev`
///    bundle id, so it can never touch a real Pixfin's tank.)
///
/// The block carries `-uitest-premium-entitlement`, and it is needed twice over: the Amazon tank is
/// premium, and a first tank completing on the free tier opens the guided completion paywall
/// straight over the celebration. The flag swaps in the lifetime subscription mock before any
/// dependency resolves, so the launch StoreKit reconcile cannot overwrite the seeded entitlement.
///
/// ## Locale — already in the block, including English
///
/// The block ends with `-AppleLanguages (en)` / `-AppleLocale en_US`. **English is not the default —
/// it has to be stated.** Language and region are separate axes: the language picks the String
/// Catalog, while every number reads `Locale.autoupdatingCurrent`, which follows the *region*. Omit
/// the rows and the app inherits whatever the **device** is set to, so a phone on a European region
/// renders `20 000` where the take needs `20,000` — the first device recording of an old promoter
/// reel shipped with Lithuanian number grouping for exactly this reason.
///
/// To record another locale, swap those two rows for the pair `VideoLocale` gives it (Japanese is
/// `-AppleLanguages (ja)` / `-AppleLocale ja_JP`; the full table is in README Part IV §2), and set
/// `recordingLocale` below to match, so the driven path and the by-hand path can't disagree. The
/// parentheses on `-AppleLanguages` are load-bearing: the value must be a plist *array* literal,
/// and a bare `ja` is parsed as a string and silently ignored.
///
/// Recorded audio is silent by design (ambient audio is suppressed under `uiTestRun`) — sound goes
/// on in the edit.
final class VideoUITests: PixfinUITestCase {

    // MARK: - Locale

    /// **Set this to record another locale, then run the take.** Applies both halves — the language
    /// (which String Catalog) and the region (which number format) — via `VideoLocale`, so there is
    /// no way to set one and forget the other.
    ///
    /// `.english` · `.german` · `.spanish` · `.french` · `.italian` · `.portuguese` ·
    /// `.japanese` · `.simplifiedChinese` · `.traditionalChinese`
    private let recordingLocale: VideoLocale = .english

    // MARK: - The steps bar fills on a dolphin

    /**
     Water full, steps at half, and 8 seconds after launch the steps count up to 40,000 by
     themselves: the last one trips the AND-gate, the bloom plays over the Amazon scene, and the
     celebration card lands - "Tank complete!" for Pinky, with 5 days, 40,000 steps and 15 water
     logs beneath it. Two of the logs are re-timed into today so the Water pill reads 2 rather than
     an empty zero.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot steps-completion
-uitest-video-species river-dolphin
-uitest-video-today-water 2
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: start the screen recording once the tank is up and touch nothing. Before the climb
     the bars read 15 / 15 and 20,000 / 40,000 and the grown dolphin swims; then the steps count up
     for 3 seconds, the bloom plays and the card lands. Hold ~5 s after the card so the edit has
     room. If the steps never move, the shot row didn't land.
     */
    func testDolphinStepsCompletion() {
        launchVideo(.stepsCompletion, species: "river-dolphin", todayWater: 2)
        waitForActiveTank()
        // 8 s of stillness and a 3 s climb before the AND-gate can trip, with room to spare.
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 20),
                      "tank never completed — check that the seed scheduled the steps climb")
        hold(5)                              // the bloom + the celebration card
    }

    // MARK: - Launch

    /// Launches with the always-on clean-slate reset + `completeOnboarding`, premium, the take's
    /// shot and its overrides — the same list the take's doc block quotes, so the driven path and
    /// the by-hand path cannot disagree.
    private func launchVideo(_ shot: VideoShot, species: String, todayWater: Int) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        // Premium, and the FLAG is what matters, not just seeding the value: it swaps in the
        // lifetime subscription mock before any dependency resolves, so `AppFeature`'s launch
        // reconcile re-derives `.lifetime` instead of overwriting the seed with the device's empty
        // `currentEntitlements` — without it the Amazon tank is locked and a completed free first
        // tank opens the paywall.
        args += UITestLaunchArgument.premiumEntitlement.launchArguments
        args += UITestLaunchValue.videoShot.launchArguments(shot.rawValue)
        args += UITestLaunchValue.videoSpecies.launchArguments(species)
        args += UITestLaunchValue.videoTodayWater.launchArguments(String(todayWater))

        // Language AND region. `-AppleLanguages` alone would give, say, Japanese copy over US
        // number grouping — every number reads `Locale.autoupdatingCurrent`, which follows the
        // region. Both land in NSArgumentDomain, and because a UI test drives the real app process
        // they apply to eagerly-resolved strings and formatters too, not just to `Text`.
        args += recordingLocale.launchArguments

        app.launchArguments = args
        app.launch()
    }

    // MARK: - Pacing

    /// Waits for the active-tank scene, failing the take clearly if the seed never produced one
    /// (so a recording is never a blank tank).
    private func waitForActiveTank(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared — check the take's seed",
                      file: file, line: line)
    }

    /// Holds the current screen for `seconds` so the live scene animates on camera. A deliberate
    /// sleep (not a condition wait): the SpriteKit scene animates continuously, so this is just
    /// "let it play for the shot," not "wait for it to settle."
    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
