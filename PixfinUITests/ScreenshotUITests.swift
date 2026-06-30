import SharedUI
import XCTest

/// App Store screenshot capture via fastlane `snapshot`.
///
/// Each test seats a polished, deterministic state with a `screenshot*` launch flag (seeded
/// app-side in `AppLaunch.seedScreenshotStateIfRequested`), navigates to the target screen, and
/// calls `snapshot(_:)`. One independent test per App Store screen — the home-screen widget is
/// captured manually. Run with `fastlane screenshots`, which drives these on iPhone 16 Pro Max
/// (6.9") / en-US per `fastlane/Snapfile`; `snapshot(_:)` is a harmless no-op outside fastlane.
///
/// Needs `SnapshotHelper.swift` in this target (provides `setupSnapshot` / `snapshot`).
final class ScreenshotUITests: PixfinUITestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        // fastlane snapshot: configure the shared `app` so `snapshot(_:)` saves into the capture
        // directory. MUST run before `app.launch()`.
        setupSnapshot(app)
    }

    /// Screen 1 — Home hero: the mature tank-#3+ goldfish, both progress bars, the named pills.
    func testScreenshot01Home() {
        launchScreenshot(.screenshotHome)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        snapshot("01_Home")
    }

    /// Screen 2 — "Tank complete!" celebration scene (creature name, stats grid, Start-a-new-tank).
    func testScreenshot02Completed() {
        launchScreenshot(.screenshotCompleted)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 15),
                      "completed-tank scene never appeared")
        snapshot("02_Completed")
    }

    /// Screen 3 — Premium variety: the octopus reef. `premiumEntitlement` keeps the entitlement
    /// through the async StoreKit reconcile so the premium tank renders.
    func testScreenshot03Reef() {
        launchScreenshot(.screenshotReef, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "reef tank scene never appeared")
        snapshot("03_Reef")
    }

    /// Screen 4 — Gallery: the creature roster grid + lifetime-stats header. `premiumEntitlement`
    /// unlocks the full roster (the free tier caps at 3 and overlays a "Subscribe to keep" paywall).
    func testScreenshot04Gallery() {
        launchScreenshot(.screenshotGallery, .premiumEntitlement)
        openTab(AccessibilityID.Tab.gallery, label: "Gallery")
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        snapshot("04_Gallery")
    }

    /// Screen 5 — Stats: weekly steps + water charts, opened from the Days-active pill.
    /// `premiumEntitlement` unlocks the advanced cards (otherwise they render locked "Unlock every
    /// graph with Pixfin Premium" placeholders instead of the charts).
    func testScreenshot05Stats() {
        launchScreenshot(.screenshotStats, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        tapAny(AccessibilityID.Tank.daysPill)
        XCTAssertTrue(element(AccessibilityID.Stats.root).waitForExistence(timeout: 15),
                      "stats sheet never appeared")
        snapshot("05_Stats")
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
