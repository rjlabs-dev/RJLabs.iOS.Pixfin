import Models
import SharedUI
import XCTest

/// App Store screenshot capture via fastlane `snapshot` — companion-first order: lead with the
/// creature, demote stats to depth. A launch-day app can't out-authority a stats-led rival
/// (awards / press / embedded-review wall it doesn't have yet), so it wins frame 1 on the
/// maturing creature such a rival structurally can't show.
///
/// Each test seats a polished, deterministic state with a `screenshot*` launch flag (seeded
/// app-side in `AppLaunch.seedScreenshotStateIfRequested`), navigates to the target screen, and
/// calls `snapshot(_:)`. One independent test per XCUITest-reachable App Store screen. Run with
/// `fastlane screenshots`, which drives these once per device — iPhone 16 Pro Max (6.9") + iPad Pro
/// 13-inch (M4) (13") — in en-US per `fastlane/Snapfile`; `snapshot(_:)` is a harmless no-op
/// outside fastlane. The tests are device-agnostic: they navigate by accessibility id and snapshot,
/// so the same six functions produce both the iPhone and iPad sets with no per-device branching.
///
/// Frame order (companion-first):
///   01_Hero      — the mature creature in a hero pose (frozen centered via `screenshotPose`)
///   02_Meet      — the "meet your fish" naming step of the new-tank flow
///   03_Completed — the "Tank complete!" celebration scene (creature frozen via `screenshotPose`)
///   04_Reef      — premium creature variety (the octopus reef, frozen via `screenshotPose`)
///   05_Gallery   — the creature roster grid + lifetime-stats header
///   06_Stats     — weekly steps + water charts (depth, demoted from the lead)
///
/// Two frames are produced OUTSIDE this suite — neither is reachable by XCUITest (the widget is a
/// separate extension; the watch is a separate watchOS target with no XCUITest/snapshot capture
/// path). Capture each manually and drop it into `fastlane/screenshots/en-US/`; note that
/// `clear_previous_screenshots` wipes that directory on every run, so re-add both after each run:
///   07_Watch     — run the PixfinWatch app on the Apple Watch Series 11 (46mm) / watchOS 26 sim
///                  with `-uitest-screenshot-watch` in the scheme's Run arguments (the sim has no
///                  phone sync, so this seeds a demo tank glance — see `WatchLaunch`); capture and
///                  save as `en-US-07_Watch.png`.
///   08_Widget    — run the Pixfin app scheme with `-uitest-screenshot-widget` (seeds the Goldie
///                  hero tank so the widget the app writes renders it — see `AppLaunch`), add the
///                  widget to the home screen, capture, save as `en-US-08_Widget.png`.
///
/// Needs `SnapshotHelper.swift` in this target (provides `setupSnapshot` / `snapshot`).
final class ScreenshotUITests: PixfinUITestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        // fastlane snapshot: configure the shared `app` so `snapshot(_:)` saves into the capture
        // directory. MUST run before `app.launch()`.
        //
        // SnapshotHelper (v1.30+) marks `setupSnapshot`/`snapshot` `@MainActor`, but this UI-test
        // target is nonisolated by default (Swift 5, no MainActor default isolation) — like every
        // other suite here. XCUITest runs its lifecycle + test bodies on the main thread, so
        // bridge to the main actor with `MainActor.assumeIsolated` rather than annotating the
        // class/methods `@MainActor` (which would be the only isolated suite in the target and
        // would change the isolation of this `setUpWithError` override).
        MainActor.assumeIsolated {
            setupSnapshot(app)
        }
    }

    /// 01_Hero — the companion-first lead: the mature tank-#3+ goldfish, both progress bars, the
    /// named pills. `screenshotPose` freezes the creature centered + upright so the frame is a
    /// deterministic, flattering hero shot rather than a random point in the perpetual swim.
    func testScreenshot01Hero() {
        launchScreenshot(.screenshotHome, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        MainActor.assumeIsolated { snapshot("01_Hero") }
    }

    /// 02_Meet — the "meet your fish" naming moment. Walks the new-tank flow (Tropical Reef →
    /// Sunset Reef → blue tang) to the CreatureNaming step, where the species hero + name + Confirm
    /// read as meeting the creature. `premiumEntitlement` unlocks the Tropical Reef theme + Sunset
    /// Reef journey (both premium) so the walk advances rather than hitting the paywall.
    /// `screenshotMeet` seeds the empty-tank baseline (so the create-tank entry is present to walk
    /// from), names the creature "Azure" (app-side, DEBUG), AND suppresses the field auto-focus so
    /// no keyboard crowds the frame.
    func testScreenshot02Meet() {
        launchScreenshot(.screenshotMeet, .premiumEntitlement)
        // Walk entry → theme (Tropical Reef, premium) → journey (Sunset Reef) → species (blue tang) → naming.
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey("sunset-reef"))
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species("blue-tang"))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 15),
                      "naming step never appeared")
        MainActor.assumeIsolated { snapshot("02_Meet") }
    }

    /// 03_Completed — the "Tank complete!" celebration scene (creature name, stats grid,
    /// Start-a-new-tank). `screenshotPose` freezes the still-mounted creature centered AND
    /// suppresses the on-appearance bloom replay, so the celebration is a deterministic hero
    /// frame rather than a mid-bloom animation.
    func testScreenshot03Completed() {
        launchScreenshot(.screenshotCompleted, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 15),
                      "completed-tank scene never appeared")
        MainActor.assumeIsolated { snapshot("03_Completed") }
    }

    /// 04_Reef — premium creature variety: the octopus reef. `premiumEntitlement` keeps the
    /// entitlement through the async StoreKit reconcile so the premium tank renders;
    /// `screenshotPose` freezes the octopus centered for a clean hero frame.
    func testScreenshot04Reef() {
        launchScreenshot(.screenshotReef, .premiumEntitlement, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "reef tank scene never appeared")
        MainActor.assumeIsolated { snapshot("04_Reef") }
    }

    /// 05_Gallery — the creature roster grid + lifetime-stats header. `premiumEntitlement` unlocks
    /// the full roster (the free tier caps at 3 and overlays a "Subscribe to keep" paywall).
    func testScreenshot05Gallery() {
        launchScreenshot(.screenshotGallery, .premiumEntitlement)
        openTab(AccessibilityID.Tab.gallery, label: "Gallery")
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        MainActor.assumeIsolated { snapshot("05_Gallery") }
    }

    /// 06_Stats — weekly steps + water charts, opened from the Days-active pill (depth, demoted
    /// from the lead). `premiumEntitlement` unlocks the advanced cards (otherwise they render
    /// locked "Unlock every graph with Pixfin Premium" placeholders instead of the charts).
    func testScreenshot06Stats() {
        launchScreenshot(.screenshotStats, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        tapAny(AccessibilityID.Tank.daysPill)
        XCTAssertTrue(element(AccessibilityID.Stats.root).waitForExistence(timeout: 15),
                      "stats sheet never appeared")
        MainActor.assumeIsolated { snapshot("06_Stats") }
    }

    // MARK: - Launch

    /// Launches with the always-on `uiTestRun` clean-slate reset + `completeOnboarding` (land on
    /// the main UI) plus the given screenshot seed flags. **Appends** to `app.launchArguments`
    /// (rather than replacing, as the base `launch()` does) so the fastlane arguments that
    /// `setupSnapshot` added in `setUp` survive.
    private func launchScreenshot(_ flags: UITestLaunchArgument...) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        for flag in flags { args += flag.launchArguments }
        app.launchArguments += args
        app.launch()
    }
}
