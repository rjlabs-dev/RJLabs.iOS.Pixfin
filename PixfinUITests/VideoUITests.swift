import Models
import SharedUI
import XCTest

/// Marketing video "shots" — scripted, deterministic screen-recordings of the real app, driven the
/// same way as `ScreenshotUITests` but PACED for video. XCUITest doesn't record video itself; the
/// fastlane `clips` lane wraps each of these functions with `xcrun simctl io … recordVideo`, so the
/// captured `.mov` is exactly what plays on screen while the shot runs. Unlike the stills, video
/// captures the live SpriteKit scene (the swimming creature, the drop-ripple, the stage-up morph,
/// the completion bloom) — the accessibility tree is only used to *drive* the app, never to assert
/// on the scene.
///
/// Each function seeds a deterministic state via a launch flag, waits for the target UI, then
/// `hold`s (a plain sleep) so the animation is watchable — no assertions on timing, no waiting on
/// the perpetual scene to settle. The only assertions are existence checks, so a broken seed fails
/// the shot loudly instead of recording an empty tank.
///
/// Run one shot: `fastlane clips shot:stage-up`. Run all: `fastlane clips`. Output lands in
/// `marketing/clips/<shot>.mov` (gitignored). Recorded audio is silent by design (ambient audio is
/// suppressed under `uiTestRun`) — the trending track + app SFX are layered in the edit.
///
/// The recording starts a beat before the app launches, so every `.mov` opens on a springboard /
/// launch flash — trim the head in the edit.
final class VideoUITests: PixfinUITestCase {

    // MARK: - Shots

    /// Hero b-roll: the mature "Goldie" goldfish swimming in a full, thriving tank. Reuses the App
    /// Store hero seed (`screenshotHome`) but WITHOUT `screenshotPose`, so the creature drifts and
    /// swims freely instead of freezing. The creature-lead scroll-stopper — no interaction, just the
    /// fish. ~7s of clean footage to trim to taste.
    func testShotHeroSwim() {
        launchVideo(.screenshotHome)
        waitForActiveTank()
        hold(7)
    }

    /// The "watch it grow" payoff: a goldfish one water log short of MATURE. After a beat to
    /// establish the not-yet-grown fish, a single quick-add water crosses the final water segment,
    /// so the creature morphs to its mature form on camera (the ~1.5s glow + bubble + sprite
    /// cross-fade). The tank stays open (steps partial by seed), so no completion screen cuts in.
    func testShotStageUp() {
        launchVideo(.videoGoldfishStageUp)
        waitForActiveTank()
        hold(3)                                          // establish the pre-morph creature
        tapButton(AccessibilityID.Tank.quickAddWater)    // water 14 → 15 → mature morph
        hold(5)                                          // the morph + settle on the mature fish
    }

    /// The climax: a goldfish tank one log short of completion (steps already terminal). A single
    /// quick-add water trips the AND-gate — the completion bloom plays over the scene and the
    /// celebration screen archives the creature. The biggest reward moment in the loop; a strong
    /// tail / CTA surface (the completion screen carries the Share pill + "Start a new tank").
    func testShotCompletionBloom() {
        launchVideo(.videoCompletionBloom)
        waitForActiveTank()
        hold(2)                                          // establish the near-full tank
        tapButton(AccessibilityID.Tank.quickAddWater)    // trips the AND-gate → bloom + archive
        _ = element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 8)
        hold(6)                                          // the bloom + sustained celebration aura
    }

    // MARK: - Launch

    /// Launches with the always-on clean-slate reset + `completeOnboarding` (land on the main UI)
    /// plus the given seed flags. Mirrors `ScreenshotUITests.launchScreenshot`, minus the fastlane
    /// `snapshot` setup (video capture is driven by the `clips` lane's `recordVideo`, not `snapshot`).
    private func launchVideo(_ flags: UITestLaunchArgument...) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        for flag in flags { args += flag.launchArguments }
        app.launchArguments = args
        app.launch()
    }

    // MARK: - Pacing

    /// Waits for the active-tank scene, failing the shot clearly if the seed never produced one
    /// (so a recording is never a blank tank).
    private func waitForActiveTank(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared — check the shot's seed flag",
                      file: file, line: line)
    }

    /// Holds the current screen for `seconds` so the live scene animates on camera. A deliberate
    /// sleep (not a condition wait): the SpriteKit scene animates continuously, so this is just
    /// "let it play for the shot," not "wait for it to settle."
    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
