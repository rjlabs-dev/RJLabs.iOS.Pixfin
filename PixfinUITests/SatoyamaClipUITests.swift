import Models
import SharedUI
import XCTest

/// The **Satoyama creator B-roll set** - five separate silent clips, recorded in **Spanish**,
/// handed to an outside creator to cut into her own footage.
///
/// Named for the biome rather than the creator because the biome is what the seeds pin: every take
/// here is a koi on Satoyama's default journey, and a second creator wanting Amazon or Deep Sea
/// footage gets a sibling file rather than a flag on this one.
///
/// Distinct from `VideoUITests`, which is one continuous promoter reel: these are *not* a reel and
/// must not be concatenated. She narrates over them in Spanish, on her own timeline, so each clip
/// is one self-contained idea with slack at both ends for her to cut into.
///
/// | Clip | File stem                | What it shows                                  | Species |
/// | ---- | ------------------------ | ---------------------------------------------- | ------- |
/// | 1    | `1-elegir-criatura`      | Theme → scene → species pickers                | koi     |
/// | 2    | `2-poner-nombre`         | The naming step, a name being typed            | koi     |
/// | 3    | `3-registrar-agua`       | One tap of water; **Chigyo → Tosai**           | koi     |
/// | 4    | `4-acuario-completo`     | Full steps + one tap; bloom and celebration    | koi     |
/// | 5    | `5-galeria-y-satoyama`   | The roster, scrolled to the Satoyama biome     | none    |
///
/// **Five clips, four takes.** Clips 1 and 2 are one continuous recording, trimmed in two: the
/// naming step is only reachable by walking the pickers, so shooting them apart means shooting the
/// same picker walk twice. Everything else is one take per clip.
///
/// ## Why koi, and why Satoyama throughout
///
/// Her channel teaches Japanese to Spanish speakers through anime. The koi's growth ladder is the
/// one in the catalog whose stage names are **real Japanese vocabulary** - chigyo, tosai, nisai,
/// sansai - and the Latin-script locales keep the romanization the international nishikigoi hobby
/// already uses, so a Spanish build renders those four words verbatim. The creature is her subject,
/// not merely a fish. Satoyama is also premium content, which the brief requires: she cannot unlock
/// the app herself, so the footage has to carry the paid tier.
///
/// Clips 3-5 seed their own tank and therefore render Satoyama's **default** journey, `dragon-gate`
/// - the 登竜門 legend, a carp climbing the falls to become a dragon, which is the most on-theme
/// water in the app for a koi. There is no journey override flag, so clip 1's BY HAND steps pick
/// Dragon Gate too; picking anything else there breaks continuity with the three seeded clips.
///
/// ## Continuity across the set
///
/// The creature is **Luna** in every clip that names one (`VideoShot.creatureName(for:)`), matching
/// the name clip 2 is filmed typing. Clips 3 and 4 both sit on **tank #3**, so the budgets read 30
/// logs and 60,000 steps rather than jumping between ramp steps, and they take two different
/// crossings: chigyo becoming tosai at 14→15/30, then nisai becoming sansai at 29→30/30, where the
/// full steps bar turns that last one into the tank completing. Used in order they tell one
/// creature's story; used apart, neither contradicts the other.
///
/// A third tap take sat between them and was cut: a plain terminal morph, seeded exactly as clip 4
/// is but with a partial steps bar, so the tap grew the koi without tripping the gate. It opened on
/// the same state and took the same crossing as clip 4, which made its first seconds near-identical
/// footage - a clip that could not be cut anywhere near the one it duplicated. The completion take
/// already contains that transformation, so nothing was lost with it.
///
/// ## Recording - BY HAND, on a phone
///
/// Same route as `VideoUITests` and for the same reason: the simulator drops frames on exactly the
/// animation-heavy moments these clips exist to show, and `xcrun simctl io recordVideo` only talks
/// to simulators. So each take is recorded with iOS screen recording on a real device:
///
/// 1. Select that clip's argument block below and copy it. Each uses a `/** */` doc comment rather
///    than `///` so the argument lines sit unprefixed at column 0 and copy verbatim.
/// 2. Paste into **Xcode → Edit Scheme → Run → Arguments → "Arguments Passed On Launch"**, one line
///    per row.
/// 3. Run on the device, start the screen recording, follow the "BY HAND" steps.
/// 4. Keep the untrimmed take as `marketing/clips/satoyama-es/raw/<stem>.mov` and save the trimmed
///    cut alongside it as `marketing/clips/satoyama-es/<stem>.mov`, using the stems in the table
///    above - the same raw-beside-cut arrangement the promoter reel uses. The first take yields
///    two cuts from one raw file; every other take is one to one.
/// 5. **Remove the arguments afterwards** - `-uitest-run` wipes persisted state on every launch, so
///    a forgotten row keeps resetting the dev app. (Debug installs under the `.dev` bundle id, so
///    it can never touch a real Pixfin's tank.)
///
/// **Two consequences of recording on a device, both worth telling her.** There is no status-bar
/// override: `override_status_bar` is `simctl status_bar` and does not exist off-simulator, so the
/// real clock and battery are in frame. Put the phone on Do Not Disturb, charge it past 90%, and
/// prefer a tidy round time. And the capture is the **device's** native size, not 9:16 - a 6.9"
/// iPhone records 1290 × 2796, roughly 9:19.5, so she has about 900 rows of vertical slack to crop.
/// Bias that crop toward the top: centred, it cuts the "Día N · Etapa" caption, which is the one
/// on-screen label naming the growth stage clips 3 and 4 are about.
///
/// Every block carries `-uitest-premium-entitlement`, and that is not optional: without it the
/// launch StoreKit reconcile overwrites the seeded entitlement and the footage shows the free
/// 3-creature gallery cap and locked biomes - the paywall rather than the product. It also means
/// the send has to say "free to play, premium unlocks the rest".
///
/// ## Locale - Spanish, both halves, in every block
///
/// Every block ends with `-AppleLanguages (es)` / `-AppleLocale es_ES`, and both rows matter.
/// The language picks the String Catalog; the region drives number grouping, date order and the
/// clock, all of which read `Locale.autoupdatingCurrent`. Stating only the language would put
/// Spanish copy over the device's own number formatting - the first English reel shipped with
/// Lithuanian grouping throughout for exactly that reason.
///
/// Spanish coverage was audited across all 20 String Catalogs before these clips were specced and
/// is complete on every surface they touch: all 32 species names, all 46 growth-stage names, all 17
/// journeys, all 5 themes, and the full Encyclopedia prose. Nothing here needs filming around.
///
/// Recorded audio is silent by design (ambient audio is suppressed under `uiTestRun`); her voice
/// and music go on in her edit.
final class SatoyamaClipUITests: PixfinUITestCase {

    // MARK: - Locale

    /// **Spanish**, deliberately, and separate from `VideoUITests.recordingLocale` so flipping one
    /// deliverable's language can never silently re-record the other's.
    private let recordingLocale: VideoLocale = .spanish

    /// The name filmed being typed in clip 2, and the one `VideoShot.creatureName(for: "koi")`
    /// seeds into clips 3 and 4 so the creature is the same animal throughout.
    private let creatureName = "Luna"

    // MARK: - 1 + 2 · Nuevo acuario (ONE take, cut into two clips)

    /**
     The whole new-tank flow in one continuous take: five themes, Satoyama's scenes, its seven
     species, then the naming step with the name actually being typed.

     **One shot, two delivered clips.** These were specced as two and are recorded as one, because
     the naming step is only reachable by walking the pickers - so shooting them separately means
     shooting the same picker walk twice and throwing one of them away. Record the take once and
     trim it in two at the moment the naming step slides in:

       raw/1-2-nuevo-acuario.mov   the untrimmed take
       1-elegir-criatura.mov       empty Home → theme → scene → species (koi selected)
       2-poner-nombre.mov          the naming step → "Luna" typed → keyboard down

     This is the take that carries the premium tier. The theme step alone shows four paid biomes,
     the scene step shows Satoyama's five journeys, and the species step shows a roster of seven
     against the free tier's three - all without a paywall in frame, because the entitlement is
     seeded.

     `new-tank` seeds *less* than the launch reset leaves rather than more: no tank at all, so the
     Home tab opens on its empty state and the flow is walkable from the top. `screenshotMeet`
     reaches the same naming step and is wrong for video in precisely the way it is right for a
     still: it suppresses the field's auto-focus and prefills a name, so the frame is keyboard-free.
     `new-tank` sets neither, so the field arrives focused and prefilled with the species' own
     localized name ("Koi") - which is what the human clears before typing.

     The name is **Luna**: unmistakably Spanish, short enough to read on the tank's top row, the
     widget and the watch complication, and the same name `VideoShot.creatureName(for: "koi")`
     seeds into clips 3 and 4.

     SCHEME ARGUMENTS - copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot new-tank
-AppleLanguages (es)
-AppleLocale es_ES

     BY HAND, one continuous recording: from the empty Home, tap "Crea tu primer acuario". Hold ~2s
     on the five theme cards, tap **Satoyama 里山**, hold ~1s, tap "Continuar". Hold ~2s on the scene
     cards, tap **Puerta del Dragón**, "Continuar". On the species step scroll the seven Satoyama
     creatures slowly once, tap **Koi**, hold ~3s on the selected card - *this is where clip 1 ends*
     - then tap "Continuar". On the naming step hold ~2s, clear the prefilled "Koi", type **Luna** at
     a readable pace, tap the keyboard's **Done** key so it drops and "Crear acuario" is visible
     again, and hold ~4s. ~32s of footage, cut into ~20s and ~14s with a second of overlap each side.

     Two things not to do. **Dragon Gate is not a free pick** - clips 3 and 4 seed Satoyama's default
     journey, which is this one, so choosing another scene makes the water here disagree with the
     next three. And **do not tap "Crear acuario" on camera**: it creates a tank #1, whose 15-log
     and 40,000-step budgets contradict the tank #3 numbers clips 3 and 4 are seeded with.

     Tapping through it off camera is safe, though, and worth doing once to check the flow end to
     end. The tank it lands on reads **0 / 40.000 pasos**, which is what a fresh tank shows on a
     real device, and it raises no "Pixfin no recibe tus pasos" prompt: `newTank` fills the step
     mock so the readable-steps probe passes, while the per-tank stream returns zero for this shot
     so the bar stays honest.
     */
    func testClips1NewTankFlow() {
        launchClip(.newTank)

        // Satoyama and Dragon Gate are fixed rather than parameterized: every clip in this set is a
        // koi on Satoyama's default journey, and a picker walk landing anywhere else would put
        // different water in this take than clips 3 and 4 render.
        tapButton(AccessibilityID.CreateTank.entry, timeout: 15)
        tapButton(AccessibilityID.CreateTank.theme(.satoyama))
        hold(1)
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey("dragon-gate"))
        hold(1)
        tapButton(AccessibilityID.CreateTank.journeyContinue)

        hold(2)                              // let the Satoyama roster read before moving
        app.swipeUp()                        // browse the seven species
        hold(1.5)
        tapButton(AccessibilityID.CreateTank.species("koi"), timeout: 15)
        hold(3)                              // settle on the selected koi - the clip 1 / clip 2 cut

        tapButton(AccessibilityID.CreateTank.speciesContinue)
        let field = app.textFields[AccessibilityID.CreateTank.nameField]
        XCTAssertTrue(field.waitForExistence(timeout: 15), "naming step never appeared")
        hold(2)                              // the prefilled name, before it is replaced
        clearAndType(field, creatureName)    // the field auto-focuses, so this types straight in
        hold(4)                              // settle on the named koi
    }

    // MARK: - 3 · Registrar el agua

    /**
     One tap of "Añadir vaso", and it lands on a crossing: the bar moves 14 → 15 of 30, the water
     pill counts 2 → 3, and the koi goes **Chigyo → Tosai**.

     Aimed at the second of the four crossings. Koi has five stages and therefore a four-segment
     bar, so on tank #3's 30-log budget they land at logs 8 / 15 / 23 / 30 (`waterSegment` is
     integer division, `(logCount * 4) / 30`); seeding 14 puts the tap on the 15th log. Re-aim this
     whenever the ordinal changes - the thresholds are a fraction of the budget, so they move with
     it.

     **Chigyo → Tosai IS "fry → juvenile".** 稚魚 chigyo is literally the word for fry, and tosai
     is the fish in its first year. The koi ladder simply names those two stages the way the
     nishikigoi hobby does rather than the way a generic fish catalog would - which is the whole
     reason this species was picked for a channel that teaches Japanese.

     **One tap, not three, and it is meant to grow the creature.** An earlier cut aimed between
     crossings so that nothing morphed here, keeping every transformation for a later clip. That was
     the wrong trade twice over: it left this take demonstrating a number going up by one, which is
     a weak answer to "what does logging water do", and it spent three taps saying it. One tap that
     visibly changes the creature is the tighter, more honest demonstration, and if she only ever
     uses this clip she still gets the whole cause and effect.

     It takes the *early* crossing on purpose, where a fry becomes a recognisable young koi. Clip 4
     takes the terminal one, and the two are different footage as a result: this is the change, that
     is the payoff.

     The pill is seeded to **two for today** rather than left on the even spread: it is one of the
     numbers the clip is about, and an even spread across a five-day tank leaves almost nothing
     inside today. Two going to three also reads as "the third glass today", where an empty pill
     ticking to one reads as a feature that has not started yet. The tank is uncapped (the video
     seed passes no `dailyWaterLogCap`), so no daily-allowance notice appears.

     SCHEME ARGUMENTS - copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot water-morph
-uitest-video-species koi
-uitest-video-water-logs 14
-uitest-video-tank-ordinal 3
-uitest-video-steps 34500
-uitest-video-today-water 2
-uitest-video-days-active 26
-AppleLanguages (es)
-AppleLocale es_ES

     BY HAND: hold ~3s so the "Agua 14 / 30" bar, the "2" on the water pill and the caption
     "Día 5 · Chigyo" all read, tap "Añadir vaso" ONCE, then hold ~5s through the transformation and
     the settle. ~9s of footage. After the tap the bar reads 15 / 30, the pill 3, and the caption
     "Día 5 · Tosai". If the caption does not change, the tap missed the FAB - re-shoot rather than
     trimming around it.

     Shoot this one twice, as with clip 4. The state is spent the moment the tap lands, so a take
     with a fumbled tap in it cannot be salvaged by trimming - only by relaunching.
     */
    func testClip2LogWater() {
        launchClip(.waterMorph, species: "koi", waterLogs: 14, tankOrdinal: 3,
                   steps: 34_500, todayWater: 2, daysActive: 26)
        waitForActiveTank()
        let bar = element(AccessibilityID.Tank.waterBar)
        let before = bar.label
        hold(3)                              // establish the chigyo and the starting count
        logWater()
        assertLabelChanges(bar, from: before, timeout: 10)
        hold(5)                              // the ~1.2s transformation, then the young koi
    }

    // MARK: - 4 · Acuario completo

    /**
     The payoff. The tank opens **walked out** - 60,000 / 60,000 steps against 29 / 30 logs - so one
     tap of "Añadir vaso" trips the completion AND-gate: the bloom sweeps the whole scene and the
     celebration card lands, "¡Acuario completo!" over Luna, the days to complete, the total steps
     and the water logs.

     **Its opening seconds are the steps-and-stage shot**, which is what this clip was specced as
     and still delivers. Before the tap the screen carries everything that beat needed - the step
     count against its target, the growth stage in words ("Día 5 · Nisai"), the creature at that
     stage - and a *full* steps bar reads that story better than the partial one this clip used to
     hold on, because it is the state the tank spends its last stretch in: walked out, waiting on
     water. Trim the head of this take if she wants the quiet version as its own clip.

     `completion` seeds both halves of the gate by definition - terminal steps and one log short of
     the water budget - so the ordinal alone places it, and **no `-uitest-video-steps` row belongs
     in the block below**: a partial step count would leave the gate untripped and the tap would
     merely morph the creature.

     Tank #3, so the card reads the steady-state 60,000 steps and 30 logs rather than an opening
     tank's. Two things that would otherwise ruin the take are already handled by the seed: the
     lifetime tank count is held at or above 3, so `SKStoreReviewController` does not pop the App
     Store rating dialog over the bloom, and the premium entitlement suppresses the guided paywall
     that a *free* user's 3rd completion would present.

     SCHEME ARGUMENTS - copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot completion
-uitest-video-species koi
-uitest-video-tank-ordinal 3
-uitest-video-today-water 3
-uitest-video-days-active 34
-AppleLanguages (es)
-AppleLocale es_ES

     BY HAND: hold ~4s so the full "Pasos 60.000 / 60.000" bar, the "Agua 29 / 30" bar and the
     caption "Día 5 · Nisai" all read - that stretch is the steps-and-stage shot. Then tap
     "Añadir vaso" ONCE and hold ~7s through the bloom, the card and the settle. ~12s of footage.

     Shoot this one twice, as with clip 3. The state is spent the moment the tap lands, and this
     take has the most to lose: a fumbled tap costs the bloom, which is the single best frame
     in the whole set.
     */
    func testClip3TankComplete() {
        launchClip(.completion, species: "koi", tankOrdinal: 3,
                   todayWater: 3, daysActive: 34)
        waitForActiveTank()
        hold(4)                              // the steps-and-stage shot, before the tap
        logWater()
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 15),
                      "tank never completed - check the seed's terminal steps and water budget")
        hold(7)                              // the bloom, then the celebration card
    }

    // MARK: - 5 · Galería y satoyama

    /**
     The roster, scrolled from the lifetime header down to the **Satoyama** block - koi, medaka,
     luciérnaga genji, salamandra gigante and the rest of the biome, in one moss-tinted section.

     Both halves the brief asks for are one screen, which is why this is one clip rather than two.
     The grid is the bundled catalog grouped by biome, so scrolling past Freshwater, Tropical Reef
     and Deep Sea to reach Satoyama is itself the "everything there is to collect" shot, and the
     stop is the four Japanese species she named.

     `screenshot-gallery` seeds the full 32-species roster behind a 340-day lifetime header, and
     re-stamps the completion dates so the striking creatures lead rather than whichever species
     shipped most recently.

     SCHEME ARGUMENTS - copy the block below:

-uitest-run YES
-uitest-complete-onboarding YES
-uitest-premium-entitlement YES
-uitest-video-shot gallery
-uitest-screenshot-gallery YES
-AppleLanguages (es)
-AppleLocale es_ES

     BY HAND: open the **Galería** tab. Start recording there - the seeded state has no active tank,
     so the app lands on the empty Home first and that is not what this clip is about. Hold ~3s on
     the collection header, then scroll slowly down to the **Satoyama 里山** section and hold ~5s on
     it. ~14s of footage. Scroll in short paused drags, not flicks: a flick snaps the grid past the
     camera and reads as a glitch.
     */
    func testClip4GalleryAndSatoyama() {
        launchClip(.gallery)
        // `fallbackIndex` is mandatory, not defensive: `openTab`'s last resort matches the tab's
        // VISIBLE title, which is "Galería" here, so the English label would never resolve.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 1)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        hold(3)                              // the lifetime-stats header reads first
        let satoyama = element(AccessibilityID.Gallery.section(.satoyama))
        scrollIntoView(satoyama, maxSwipes: 8)
        XCTAssertTrue(satoyama.exists, "satoyama section never came into view")
        hold(5)                              // hold on the four Japanese species
    }

    // MARK: - Launch

    /// Assembles the same argument list each clip's doc block quotes, so the driven path and the
    /// by-hand path cannot disagree.
    ///
    /// Deliberately a near-copy of `VideoUITests.launchVideo` rather than a shared helper. These
    /// are two independent capture specs with different locales, different shots and different
    /// audiences, and the promoter reel is a shipped asset - coupling the creator set to it means
    /// a change made for her can silently re-cut a video already sent to somebody else.
    private func launchClip(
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
        // Premium on EVERY clip. The FLAG is what matters, not just seeding the value: it swaps in
        // the lifetime subscription mock before any dependency resolves, so `AppFeature`'s launch
        // reconcile re-derives `.lifetime` instead of overwriting the seed with the simulator's
        // empty `currentEntitlements`.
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
        if shot == .gallery {
            // The full 32-species grid behind a 340-day lifetime header, so it is worth scrolling.
            args += UITestLaunchArgument.screenshotGallery.launchArguments
        }
        // Language AND region - see the locale note on the class.
        args += recordingLocale.launchArguments

        app.launchArguments = args
        app.launch()
    }

    // MARK: - Driving

    /// Taps the quick-add water CTA. Deliberately NOT `tapButton`, whose `scrollIntoView` fallback
    /// would swipe the tank view if the control ever reported un-hittable - harmless in a
    /// functional test, but it would jerk the camera mid-take. The CTA is a fixed bottom FAB, on
    /// screen for the whole active-tank phase, so a direct tap is safe here.
    private func logWater(file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[AccessibilityID.Tank.quickAddWater]
        XCTAssertTrue(button.waitForExistence(timeout: 5),
                      "quick-add water CTA not visible", file: file, line: line)
        button.tap()
    }

    // MARK: - Pacing

    /// Waits for the active-tank scene, failing the clip clearly if the seed never produced one, so
    /// a recording is never a blank tank.
    private func waitForActiveTank(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared - check the clip's seed",
                      file: file, line: line)
    }

    /// Holds the current screen for `seconds` so the live scene animates on camera. A deliberate
    /// sleep, not a condition wait: the SpriteKit scene animates continuously, so this is "let it
    /// play for the shot", not "wait for it to settle".
    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
