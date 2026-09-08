import Models
import SharedUI
import XCTest

/// The promoter journey video — **one continuous ~35s walk through the app**, recorded as ten
/// numbered beats that `montage.py` concatenates in order.
///
/// One asset goes to every promoter, and it has to sell the app, not merely document it. That
/// shapes the running order: one creature's whole life, then five more species in quick
/// succession, then the payoff, the collection, the biology, and the tracking. Goldfish appears
/// once, at the open. Nothing repeats.
///
/// | Beat | Shot | Species | Length |
/// | ---- | ---- | ------- | ------ |
/// | 1  | `ladder`       | goldfish     | 8.0s |
/// | 2  | `water-morph`  | octopus      | 2.5s |
/// | 3  | `water-morph`  | jellyfish    | 2.5s |
/// | 4  | `water-morph`  | seahorse     | 2.5s |
/// | 5  | `water-morph`  | giant-squid  | 2.5s |
/// | 6  | `water-morph`  | blue-tang    | 2.5s |
/// | 7  | `completion`   | clownfish    | 4.0s |
/// | 8  | `gallery`      | —            | 4.0s |
/// | 9  | `encyclopedia` | —            | 4.0s |
/// | 10 | `stats`        | —            | 4.0s |
///
/// **A shot is not a beat** — beats 2-6 are one shot with five different species, which is why
/// `VideoShot` carries no index. The running order lives in `montage.py`'s beat map and in the
/// recorded filenames.
///
/// **`montage.py` does not trim.** The lengths above are the target *cut*; record generously and
/// the trimming happens at edit time.
///
/// ## Recording on a real device (the only way)
///
/// The simulator drops frames on exactly the animation-heavy moments this video is made of — the
/// stage-up morph, the completion bloom, the creature's swim — and `xcrun simctl io … recordVideo`
/// only talks to simulators. There is deliberately **no fastlane lane**: an automated one could
/// only ever produce footage too choppy to send. So each beat is recorded BY HAND:
///
/// 1. Select that beat's argument block below and copy it. Each uses a `/** */` doc comment rather
///    than `///` for exactly this reason — the argument lines sit unprefixed at column 0, so a
///    plain selection copies them verbatim with no comment markers to strip.
/// 2. Paste into **Xcode → Edit Scheme → Run → Arguments → "Arguments Passed On Launch"**. One
///    line per row (Xcode also splits a single row on spaces, so either paste style works).
/// 3. Run on the device, start iOS screen recording, follow the "BY HAND" steps.
/// 4. Save as `marketing/clips/<locale>/<beat>.mov`, then `python3 marketing/clips/src/montage.py`.
/// 5. **Remove the arguments when you're done** — `-uitest-run` wipes persisted state on *every*
///    launch, so a forgotten row keeps resetting your dev app. (Debug installs under the `.dev`
///    bundle id, so it can never touch a real Pixfin's tank.)
///
/// Every block carries `-uitest-premium-entitlement`, and that is not optional: without it the
/// launch StoreKit reconcile overwrites the seeded entitlement and the footage shows locked stats
/// cards, the free 3-creature gallery cap and locked encyclopedia sections — the paywall rather
/// than the product. It also means the send has to say "free to play, premium unlocks the rest".
///
/// ## Locale — already in every block, including English
///
/// Every block above ends with `-AppleLanguages (en)` / `-AppleLocale en_US`. **English is not the
/// default — it has to be stated.** Language and region are separate axes: the language picks the
/// String Catalog, while every number, date and weekday reads `Locale.autoupdatingCurrent`, which
/// follows the *region*. Omit the rows and the app inherits whatever the **device** is set to, so a
/// phone on a European region renders `1 550 000` and `5 Aug` where an en-US promoter asset needs
/// `1,550,000` and `Aug 5`. That is not hypothetical: the first full device recording of this video
/// shipped with Lithuanian number grouping throughout because these two rows were filed under an
/// "another locale" heading and read as optional.
///
/// `recordingLocale` below does the same job, but ONLY when the XCUITest drives the app. A by-hand
/// recording never runs `launchVideo`, so the paste block is its only source of arguments — which
/// is why the rows live in the blocks rather than only in code.
///
/// To record a different locale, swap those two rows for the pair below:
///
/// | Localization         | -AppleLanguages | -AppleLocale |
/// | -------------------- | --------------- | ------------ |
/// | English              | `(en)`          | `en_US`      |
/// | German               | `(de)`          | `de_DE`      |
/// | Spanish              | `(es)`          | `es_ES`      |
/// | French               | `(fr)`          | `fr_FR`      |
/// | Italian              | `(it)`          | `it_IT`      |
/// | Portuguese           | `(pt)`          | `pt_BR`      |
/// | Japanese             | `(ja)`          | `ja_JP`      |
/// | Simplified Chinese   | `(zh-Hans)`     | `zh_SG`      |
/// | Traditional Chinese  | `(zh-Hant)`     | `zh_TW`      |
///
/// Two regions are deliberately not the obvious pick: Simplified Chinese uses **`zh_SG`**, not
/// `zh_CN`, because China mainland is outside Pixfin's App Store availability; and Portuguese uses
/// **`pt_BR`** because the bare `pt` catalog is Brazilian by decision. `VideoLocale` owns the
/// table — the parentheses on `-AppleLanguages` are load-bearing, since the value must be a plist
/// *array* literal and a bare `es` is parsed as a string and silently ignored.
///
/// …and set `recordingLocale` below to match, so the two paths can't disagree.
///
/// Recorded audio is silent by design (ambient audio is suppressed under `uiTestRun`) — music or
/// voiceover goes on in the edit.
final class VideoUITests: PixfinUITestCase {

    // MARK: - Locale

    /// **Set this to record another locale, then run the beat.** Applies both halves — the language
    /// (which String Catalog) and the region (which number, date and clock formats) — via
    /// `VideoLocale`, so there is no way to set one and forget the other.
    ///
    /// `.english` · `.german` · `.spanish` · `.french` · `.italian` · `.portuguese` ·
    /// `.japanese` · `.simplifiedChinese` · `.traditionalChinese`
    private let recordingLocale: VideoLocale = .english

    // MARK: - 1 · One creature's whole life

    /**
     The opener, and the shot the outreach email promises: a goldfish from hatchling to mature, all
     four transformations, one continuous take. `ladder` seeds 3 of the 15-log budget — still stage
     1, since the first segment doesn't cross until log 4 — so twelve taps walk the whole ladder,
     and the first of them morphs immediately rather than making the viewer wait through a tap
     that visibly does nothing.

     Opening here rather than on the new-tank flow is deliberate: the decision window is the first
     three seconds, and four screens of tapping Continue is the worst available use of it. A
     translucent larva turning into a full goldfish is the best.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot ladder
-uitest-video-days-active 15
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: hold ~2s on the hatchling, tap "Log water" 12 times at a steady ~1s pace, then hold
     ~3s on the mature fish. Roughly 18s of footage; the cut keeps the four morphs. Before the
     first tap the bar reads 3 / 15 and the caption "Hatchling".
     */
    func testBeat1GoldfishLadder() {
        launchVideo(.ladder, daysActive: 15)
        waitForActiveTank()
        hold(2)                              // establish the hatchling
        for _ in 1...12 {
            logWater()
            hold(1)                          // steady pace; morphs land on taps 1, 5, 9 and 12
        }
        hold(3)                              // settle on the mature fish
    }

    // MARK: - 2 · Octopus

    /**
     One water log crosses the final segment and the octopus morphs — the same sentence as beat 1
     ("log water, it grows"), widened to a second species rather than interrupting it.

     Five of these run back to back at 2.5s each. 2.5s is a floor, not a preference: the
     stage-transition animation is ~1.2s, so a shorter beat cannot contain the morph, only its tail.

     Tank #1, and the only one of the five still on the opening budgets — the run walks up the
     difficulty ramp from here so the bars do not read the same twice.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species octopus
-uitest-video-tank-ordinal 1
-uitest-video-steps 37200
-uitest-video-today-water 2
-uitest-video-days-active 6
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~3s while it transforms. Before the tap the
     bars read 14 / 15 and 9,600 / 40,000, and the caption "Juvenile".
     */
    func testBeat2OctopusMorph() {
        driveMorph(species: "octopus", tankOrdinal: 1, steps: 37_200, todayWater: 2, daysActive: 6)
    }

    // MARK: - 3 · Jellyfish

    /**
     The jellyfish, and the one beat that does NOT take the shot's default final morph.

     Its 6-stage ladder ends sub-adult medusa → medusa, the two most alike sprites in the roster —
     the default seed would spend a showcase slot on a change you can barely see. Seeding short of
     the third crossing puts the tap on young medusa → sub-adult medusa instead: a real shape
     change.

     A second tank, so the bars read 23 logs and 50,000 steps rather than repeating beat 2's. The
     aim moves with the budget: the 5-segment bar crosses at a fifth of it each time, so on a
     23-log budget the third crossing lands at log 19 rather than log 12.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species jellyfish
-uitest-video-water-logs 18
-uitest-video-tank-ordinal 2
-uitest-video-steps 24300
-uitest-video-today-water 4
-uitest-video-days-active 19
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~3s. Before the tap the bar should read 18 / 23
     and the caption "Young medusa" — if it says "Sub-adult medusa", the override didn't land.
     */
    func testBeat3JellyfishMorph() {
        driveMorph(
            species: "jellyfish", waterLogs: 18, tankOrdinal: 2,
            steps: 24_300, todayWater: 4, daysActive: 19
        )
    }

    // MARK: - 4 · Seahorse

    /**
     Distinctive silhouette, high charm — and one of the four species the outreach email names.

     A third tank, the steady state: 30 logs and 60,000 steps, the numbers a returning player
     actually lives with. The default aim still works because it is relative — one short of the
     budget, whatever the budget is — so only the bars change, not the crossing.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species seahorse
-uitest-video-tank-ordinal 3
-uitest-video-steps 58800
-uitest-video-today-water 1
-uitest-video-days-active 34
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~3s. Before the tap the bars read 29 / 30 and
     39,800 / 60,000, and the caption "Sub-adult".
     */
    func testBeat4SeahorseMorph() {
        driveMorph(
            species: "seahorse", tankOrdinal: 3,
            steps: 58_800, todayWater: 1, daysActive: 34
        )
    }

    // MARK: - 5 · Giant squid

    /**
     Spectacle, and the roster's proof that this goes well past "fish".

     Aimed at paralarva → juvenile rather than the shot's default final morph. Its 4-stage ladder
     (paralarva · juvenile · sub-adult · adult) gives a 3-segment bar, so the FIRST crossing is the
     one that matters — the earliest of any beat in the showcase, and the biggest change in this
     species' ladder.

     Back to a second tank, and deliberately the most-walked of the five at 87% of its step target:
     a creature at the very start of its ladder beside a nearly-finished steps bar is the
     "walk to complete this tank" state the spec describes, which no other beat shows.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species giant-squid
-uitest-video-water-logs 7
-uitest-video-tank-ordinal 2
-uitest-video-steps 18500
-uitest-video-today-water 3
-uitest-video-days-active 22
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~3s. Before the tap the bar should read 7 / 23
     and the caption "Paralarva" — if it says "Juvenile", the override didn't land.
     */
    func testBeat5GiantSquidMorph() {
        driveMorph(
            species: "giant-squid", waterLogs: 7, tankOrdinal: 2,
            steps: 18_500, todayWater: 3, daysActive: 22
        )
    }

    // MARK: - 6 · Blue tang

    /**
     The recognisable one, closing the run before the payoff. It took the slot clownfish used to
     have, because clownfish now stars the completion — morphing it here would show the same
     creature reaching the same stage twice, one beat apart.

     Aimed at juvenile → sub-adult rather than the shot's default final morph — the yellow-to-blue
     change, the most dramatic in the roster. Its ladder is the 5-stage larval one (hatchling ·
     larva · juvenile · sub-adult · mature), so its 4-segment bar puts that at the third crossing.

     A third tank again, but barely walked at 29% — the mirror of beat 5, and the pair is the
     point: a well-walked tank early in its ladder there, a barely-walked one late in its ladder
     here, so the two bars are visibly independent rather than moving together.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species blue-tang
-uitest-video-water-logs 22
-uitest-video-tank-ordinal 3
-uitest-video-steps 40200
-uitest-video-today-water 5
-uitest-video-days-active 41
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~3s. Before the tap the bar should read 22 / 30
     and the caption "Juvenile" — if it says "Sub-adult", the override didn't land.
     */
    func testBeat6BlueTangMorph() {
        driveMorph(
            species: "blue-tang", waterLogs: 22, tankOrdinal: 3,
            steps: 40_200, todayWater: 5, daysActive: 41
        )
    }

    // MARK: - 7 · The payoff

    /**
     One log trips the AND-gate: the bloom plays over the scene and the celebration card lands —
     "Tank complete! / Sunny / Your clownfish has fully matured", with days-to-complete, total
     steps and water logs beneath it.

     The clownfish is named **Sunny** app-side (`VideoShot.creatureName(for:)`) to match the dev
     gallery roster, so the creature that completes here is the same one the gallery shows in beat
     8 — the raise-then-collect loop demonstrated across two beats rather than asserted.

     A third tank, so the celebration card reads **60,000 total steps and 30 water logs** — the
     steady-state numbers rather than the opening tank's. Nothing else has to move for it: the
     completion shot seeds the terminal step count and one log short of the water budget by
     definition, whatever those happen to be, so the ordinal alone carries it and the AND-gate
     still trips on the first tap.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot completion
-uitest-video-species clownfish
-uitest-video-tank-ordinal 3
-uitest-video-today-water 3
-uitest-video-days-active 37
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: wait ~2s, tap "Log water" once, hold ~5s through the bloom and the card. Before the
     tap the bars read 29 / 30 and 60,000 / 60,000 — the steps bar is already full, which is what
     makes the water log the one that completes the tank. The cut starts almost on the bloom: the
     pre-tap sub-adult is a transformation beat 1 already showed.
     */
    func testBeat7ClownfishCompletion() {
        launchVideo(
            .completion, species: "clownfish", tankOrdinal: 3,
            todayWater: 3, daysActive: 37
        )
        waitForActiveTank()
        hold(1.5)
        logWater()
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 10),
                      "tank never completed — check the seed's terminal steps and water budget")
        hold(4)                              // the bloom + the celebration card
    }

    // MARK: - 8 · Every creature you raise

    /**
     The roster, slow-scrolled — the collection, and the pillar no competitor holds.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot gallery
-uitest-screenshot-gallery YES
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: open the Gallery tab, pause on the lifetime stats, then scroll slowly once. Start
     recording once the Gallery is already up — the seeded state has no active tank, so the app
     lands on the empty Home first, and that is not what this beat is about.
     */
    func testBeat8Gallery() {
        launchVideo(.gallery)
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 1)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        hold(1.5)                            // let the lifetime-stats header read before moving
        scroll(times: 2)
        hold(2)
    }

    // MARK: - 9 · Real species, real facts

    /**
     The species catalog over the Kelp Garden scene — a wall of real marine species with scientific
     names and conservation status.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot encyclopedia
-uitest-screenshot-gallery YES
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: Gallery tab → "Browse all species" → scroll slowly. Start recording once the
     encyclopedia is up; scrolling the gallery to reach it is beat 8's content, not this beat's.
     */
    func testBeat9Encyclopedia() {
        launchVideo(.encyclopedia)
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 1)
        tapButton(AccessibilityID.Gallery.browseAllSpecies, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.root).waitForExistence(timeout: 15),
                      "encyclopedia never appeared")
        hold(1.2)
        scroll(times: 2)
        hold(2)
    }

    // MARK: - 10 · And it tracks all of it

    /**
     The Stats sheet, opened and given **one long swipe**. The closing beat: the only screen that
     answers "does it actually track anything", and it earns the last word better than another shot
     of a creature.

     One firm swipe rather than several small ones, deliberately. The cards that sell are the
     activity heatmap and Personal bests, and momentum from a single gesture travels far enough to
     reach them — where a short scroll only moves from one bar chart to another that looks much the
     same. At 4s and 1x the screen is also readable, which a faster sweep through six cards is not.

     SCHEME ARGUMENTS — copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot stats
-uitest-screenshot-stats YES
-AppleLanguages (en)
-AppleLocale en_US

     BY HAND: tap the "Days active" pill, let the sheet settle ~1s on the weekly charts, then ONE
     firm swipe up and let it come to rest. ~6s of footage.
     */
    func testBeat10Stats() {
        launchVideo(.stats)
        waitForActiveTank()
        hold(0.8)
        tapAny(AccessibilityID.Tank.daysPill)
        XCTAssertTrue(element(AccessibilityID.Stats.root).waitForExistence(timeout: 15),
                      "stats sheet never appeared")
        hold(1.2)             // the free weekly card reads first
        scroll(times: 2)      // two swipes
        hold(2)               // let it come to rest
    }

    // MARK: - Launch

    /// Launches with the always-on clean-slate reset + `completeOnboarding`, premium, the beat's
    /// shot, an optional species override, and — for the shots that don't seat their own tank —
    /// the paired `screenshot*` seed. Kept in step with `VideoShot.schemeArgumentLines(species:)`,
    /// which is the by-hand equivalent quoted in each doc comment above.
    private func launchVideo(
        _ shot: VideoShot,
        species: String? = nil,
        waterLogs: Int? = nil,
        tankOrdinal: Int? = nil,
        steps: Int? = nil,
        todayWater: Int? = nil,
        daysActive: Int? = nil
    ) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        // Premium on EVERY beat — the footage must show the product, not the paywall. The FLAG is
        // what matters, not just seeding the value: it swaps in the lifetime subscription mock
        // before any dependency resolves, so `AppFeature`'s launch reconcile re-derives `.lifetime`
        // instead of overwriting the seed with the simulator's empty `currentEntitlements`.
        args += UITestLaunchArgument.premiumEntitlement.launchArguments
        args += UITestLaunchValue.videoShot.launchArguments(shot.rawValue)
        if let species {
            args += UITestLaunchValue.videoSpecies.launchArguments(species)
        }
        if let waterLogs {
            args += UITestLaunchValue.videoWaterLogs.launchArguments(String(waterLogs))
        }
        if let tankOrdinal {
            args += UITestLaunchValue.videoTankOrdinal.launchArguments(String(tankOrdinal))
        }
        if let steps {
            args += UITestLaunchValue.videoSteps.launchArguments(String(steps))
        }
        if let todayWater {
            args += UITestLaunchValue.videoTodayWater.launchArguments(String(todayWater))
        }
        if let daysActive {
            args += UITestLaunchValue.videoDaysActive.launchArguments(String(daysActive))
        }

        switch shot {
        case .gallery, .encyclopedia:
            // The full 32-species grid + a 132-day lifetime header, so it is worth scrolling.
            args += UITestLaunchArgument.screenshotGallery.launchArguments
        case .stats:
            // A week of water history, a varied 7-day step series and an active tank to open the
            // sheet from, so every card renders populated instead of empty.
            args += UITestLaunchArgument.screenshotStats.launchArguments
        case .ladder, .waterMorph, .completion:
            break                            // the video seed handles these entirely
        case .newTank:
            // Belongs to the Satoyama creator clip set (`SatoyamaClipUITests`), not to this
            // reel, whose opener deliberately skips the new-tank flow. Listed rather than
            // folded into a `default:` so a shot added later still fails this switch instead
            // of silently launching with no seed of its own.
            break
        }

        // Language AND region. `-AppleLanguages` alone would give, say, Japanese copy over US
        // dates and US number grouping — every number, date and weekday reads
        // `Locale.autoupdatingCurrent`, which follows the region. Both land in NSArgumentDomain,
        // and because a UI test drives the real app process they apply to eagerly-resolved strings
        // and formatters too, not just to `Text`.
        args += recordingLocale.launchArguments

        app.launchArguments = args
        app.launch()
    }

    // MARK: - Driving

    /// The five showcase beats: establish, one log, watch it morph. They differ by species, and
    /// by where on the difficulty ramp their tank sits — the ordinal and step count vary so five
    /// consecutive shots do not all read the same two numbers on the bars.
    private func driveMorph(
        species: String,
        waterLogs: Int? = nil,
        tankOrdinal: Int? = nil,
        steps: Int? = nil,
        todayWater: Int? = nil,
        daysActive: Int? = nil
    ) {
        launchVideo(
            .waterMorph,
            species: species,
            waterLogs: waterLogs,
            tankOrdinal: tankOrdinal,
            steps: steps,
            todayWater: todayWater,
            daysActive: daysActive
        )
        waitForActiveTank()
        hold(2)                              // establish the pre-morph creature
        logWater()
        hold(3)                              // the ~1.5s morph, then settle on the grown creature
    }

    /// Taps the quick-add water CTA. Deliberately NOT `tapButton`, whose `scrollIntoView` fallback
    /// would swipe the tank view if the control ever reported un-hittable — harmless in a
    /// functional test, but it would jerk the camera mid-take. The CTA is a fixed bottom FAB,
    /// on screen for the whole active-tank phase, so a direct tap is safe here.
    private func logWater(file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[AccessibilityID.Tank.quickAddWater]
        XCTAssertTrue(button.waitForExistence(timeout: 5),
                      "quick-add water CTA not visible", file: file, line: line)
        button.tap()
    }

    /// Scrolls in slow, paused increments — for the gallery and encyclopedia, where the content is
    /// the thing being read. `velocity: .slow` matters: the default flick snaps content past the
    /// camera and reads as a glitch on video. (Beat 10 deliberately does the opposite and uses one
    /// full-velocity swipe.)
    private func scroll(times: Int) {
        for _ in 0..<times {
            app.swipeUp()
        }
    }

    // MARK: - Pacing

    /// Waits for the active-tank scene, failing the beat clearly if the seed never produced one
    /// (so a recording is never a blank tank).
    private func waitForActiveTank(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared — check the beat's seed",
                      file: file, line: line)
    }

    /// Holds the current screen for `seconds` so the live scene animates on camera. A deliberate
    /// sleep (not a condition wait): the SpriteKit scene animates continuously, so this is just
    /// "let it play for the shot," not "wait for it to settle."
    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
