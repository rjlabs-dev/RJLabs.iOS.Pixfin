import Models
import SharedUI
import XCTest

/// The app footage for the official account's first TikTok — *"walking and drinking water so my
/// fish could grow up"* — as **two takes**. Everything else in that video is generated footage of a
/// person; these two are the only shots of the real app, so they are the only ones recorded here.
///
/// | Take | Shot          | Used as                         | Before the tap           | After the tap        |
/// | ---- | ------------- | ------------------------------- | ------------------------ | -------------------- |
/// | 1    | `water-morph` | the screen of the phone she holds | 11 / 15 · 27,300 / 40,000 | juvenile → sub-adult |
/// | 2    | `completion`  | the full-frame payoff            | 14 / 15 · 40,000 / 40,000 | tank complete        |
///
/// **Take 1 is never shown as itself.** The marketing repo's `bin/phone-composite` tracks the dark
/// screen of a generated phone plate and places this recording on it, so it has to be the whole
/// screen at native resolution: no zoom, no crop, no caption burned in. It shows both bars part
/// filled — she has been walking and drinking — then one water log turns the goldfish from olive
/// brown to gold, the biggest colour change in its ladder and the one that still reads on a phone
/// held in someone's hands. **Take 2 runs full-frame** and closes the video: the last log trips the
/// completion, and the card's days, steps and water totals prove the caption with real numbers.
///
/// **The goldfish and tank #1 are both deliberate.** The goldfish is free tier (Freshwater), so the
/// video shows what a download actually gets rather than a premium creature. Tank #1 carries the
/// budgets a new user starts on, so the card reads **5 days · 40,000 steps · 15 water logs** — a
/// pace a viewer believes. The seed always seats a first tank and defaults to the goldfish, which
/// is why neither block names either; another star is one added row, `-uitest-video-species <id>`,
/// and its name on the card comes from `VideoShot.creatureName(for:)` ("Goldie" here).
///
/// ## Recording on a real device (the only way)
///
/// The simulator drops frames on exactly the moments these takes are for — the stage-up morph and
/// the completion bloom — and `xcrun simctl io … recordVideo` only talks to simulators, so there is
/// deliberately **no fastlane lane**. Each take is recorded BY HAND:
///
/// 1. Select the take's argument block below and copy it. Each uses a `/** */` doc comment rather
///    than `///` for exactly this reason — the argument lines sit unprefixed at column 0, so a
///    plain selection copies them verbatim with no comment markers to strip.
/// 2. Paste into **Xcode → Edit Scheme → Run → Arguments → "Arguments Passed On Launch"**. One
///    line per row (Xcode also splits a single row on spaces, so either paste style works).
/// 3. Run on the device, start iOS screen recording once the tank is up, follow the "BY HAND"
///    steps, and check the "before the tap" values in the viewfinder before tapping.
/// 4. Save as `marketing/clips/<locale>/take-<n>.mov` (gitignored — recordings stay local).
/// 5. **Remove the arguments when you're done** — `-uitest-run` wipes persisted state on *every*
///    launch, so a forgotten row keeps resetting your dev app. (Debug installs under the `.dev`
///    bundle id, so it can never touch a real Pixfin's tank.)
///
/// Both blocks carry `-uitest-premium-entitlement`, and on take 2 that is not optional: a first
/// tank completing on the free tier opens the guided completion paywall straight over the
/// celebration. The flag swaps in the lifetime subscription mock before any dependency resolves,
/// so the launch StoreKit reconcile cannot overwrite the seeded entitlement either.
///
/// ## Locale — already in both blocks, including English
///
/// Both blocks end with `-AppleLanguages (en)` / `-AppleLocale en_US`. **English is not the default —
/// it has to be stated.** Language and region are separate axes: the language picks the String
/// Catalog, while every number reads `Locale.autoupdatingCurrent`, which follows the *region*. Omit
/// the rows and the app inherits whatever the **device** is set to, so a phone on a European region
/// renders `27 300` where the take needs `27,300` — the first device recording of the old promoter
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

    // MARK: - 1 · The screen in her hands

    /**
     Both bars part filled, then one water log crosses into sub-adult. `water-morph` seeds half the
     steps and one log short of the budget by default; both are moved here. Eleven logs put the tap
     on the third crossing (the 4-segment bar over 15 logs crosses at 4, 8, 12 and 15), which is
     juvenile → sub-adult rather than the terminal morph take 2 ends on. 27,300 steps reads as a lot
     of walking without looking finished — and stays clear of the 40,000 target, since both bars
     full is the completion AND-gate and would swap the tank for the celebration mid-take.

     Two logs are re-timed into today so the Water pill reads 2 and ticks to 3 on the tap, rather
     than whatever the even spread across the tank's five days happens to leave inside today.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-water-logs 11
-uitest-video-steps 27300
-uitest-video-today-water 2
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: hold ~3s, tap "Log water" once, hold ~4s while the goldfish turns from olive brown to
     gold. Keep the phone still and touch nothing else — the whole screen ends up on the plate.
     Before the tap the bars read 11 / 15 and 27,300 / 40,000, the Water pill 2, and the caption
     "Juvenile"; if it says "Sub-adult", the water-logs row didn't land.
     */
    func testTake1PhoneScreen() {
        launchVideo(.waterMorph, waterLogs: 11, steps: 27_300, todayWater: 2)
        waitForActiveTank()
        hold(3)                              // establish both bars and the juvenile
        logWater()
        hold(4)                              // the ~1.5s morph, then settle on the sub-adult
    }

    // MARK: - 2 · The payoff

    /**
     One log trips the AND-gate: the bloom plays over the scene and the celebration card lands —
     "Tank complete! / Goldie / Your goldfish has fully matured", with 5 days, 40,000 steps and 15
     water logs beneath it. `completion` seeds the terminal step count and one log short of the
     water budget by definition, so the tap that completes the tank needs no aiming.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot completion
-uitest-video-today-water 2
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~6s through the bloom and the card. Before the
     tap the bars read 14 / 15 and 40,000 / 40,000 — the steps bar is already full, which is what
     makes the water log the one that completes the tank.
     */
    func testTake2Completion() {
        launchVideo(.completion, todayWater: 2)
        waitForActiveTank()
        hold(2)
        logWater()
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 10),
                      "tank never completed — check the seed's terminal steps and water budget")
        hold(5)                              // the bloom + the celebration card
    }

    // MARK: - Launch

    /// Launches with the always-on clean-slate reset + `completeOnboarding`, premium, the take's
    /// shot and its overrides — the same list each take's doc block quotes, so the driven path and
    /// the by-hand path cannot disagree.
    private func launchVideo(
        _ shot: VideoShot,
        waterLogs: Int? = nil,
        steps: Int? = nil,
        todayWater: Int? = nil
    ) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        // Premium on both takes. The FLAG is what matters, not just seeding the value: it swaps in
        // the lifetime subscription mock before any dependency resolves, so `AppFeature`'s launch
        // reconcile re-derives `.lifetime` instead of overwriting the seed with the device's empty
        // `currentEntitlements` — and a completed free first tank opens the paywall.
        args += UITestLaunchArgument.premiumEntitlement.launchArguments
        args += UITestLaunchValue.videoShot.launchArguments(shot.rawValue)
        if let waterLogs {
            args += UITestLaunchValue.videoWaterLogs.launchArguments(String(waterLogs))
        }
        if let steps {
            args += UITestLaunchValue.videoSteps.launchArguments(String(steps))
        }
        if let todayWater {
            args += UITestLaunchValue.videoTodayWater.launchArguments(String(todayWater))
        }

        // Language AND region. `-AppleLanguages` alone would give, say, Japanese copy over US
        // number grouping — every number reads `Locale.autoupdatingCurrent`, which follows the
        // region. Both land in NSArgumentDomain, and because a UI test drives the real app process
        // they apply to eagerly-resolved strings and formatters too, not just to `Text`.
        args += recordingLocale.launchArguments

        app.launchArguments = args
        app.launch()
    }

    // MARK: - Driving

    /// Taps the quick-add water CTA. Deliberately NOT `tapButton`, whose `scrollIntoView` fallback
    /// would swipe the tank view if the control ever reported un-hittable — harmless in a
    /// functional test, but it would jerk the scene mid-take. The CTA is a fixed bottom FAB, on
    /// screen for the whole active-tank phase, so a direct tap is safe here.
    private func logWater(file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[AccessibilityID.Tank.quickAddWater]
        XCTAssertTrue(button.waitForExistence(timeout: 5),
                      "quick-add water CTA not visible", file: file, line: line)
        button.tap()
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
