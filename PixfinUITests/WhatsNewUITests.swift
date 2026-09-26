import SharedUI
import XCTest

/// End-to-end tests for the **What's New changelog** - specifically the half of it that is not a
/// Settings behaviour: the sheet that presents itself on the first launch after an update.
///
/// The row that pushes the same screen from Settings → About is navigation *from Settings*, so it
/// stays in `SettingsUITests`, the way Feedback's open-from-Settings case does.
///
/// Two behaviours here are deliberately uncovered, because neither is reachable through the UI:
///
/// - **A hotfix badging without presenting.** The shipped catalog holds no two releases differing
///   only in their patch number, so no recorded version can put the app in that state.
///   `ChangelogCatalogTests` covers the rule against synthetic versions, and an `AppFeature` test
///   pins that the reducer gates on it rather than on the looser badge rule.
/// - **A background relaunch not spending the update.** XCUITest cannot drive one at all. Such a
///   relaunch loads the app screen with nobody looking, so the reducer holds the decision until the
///   screen has loaded AND the scene has been active, in either order - which is reducer-tested.
final class WhatsNewUITests: PixfinUITestCase {

    /// A feature update presents the changelog on launch, marked, and spends itself doing so.
    ///
    /// The seed records a version below the whole catalog, which is a major-and-minor step behind,
    /// so this is the update path rather than the hotfix one.
    func testChangelogAutoPresentsAfterFeatureUpdate() {
        launch(onboardingSeen: true, unseenChangelog: true)

        let changelog = element(AccessibilityID.WhatsNew.root)
        XCTAssertTrue(changelog.waitForExistence(timeout: 10),
                      "A feature update should present the changelog on launch")
        XCTAssertTrue(app.staticTexts.matching(identifier: AccessibilityID.WhatsNew.newBadge).count > 0,
                      "Releases above the recorded version should be marked")

        tapButton(AccessibilityID.WhatsNew.close)
        XCTAssertTrue(changelog.waitForNonExistence(timeout: 5), "Close did not dismiss the sheet")

        // Presenting records the newest version, so the row behind it is quiet - the sheet and the
        // badge draw on one record, and the sheet already spent it.
        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 3)
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.whatsNewRow].waitForExistence(timeout: 5),
                      "What's New row missing")
        XCTAssertFalse(element(AccessibilityID.WhatsNew.newBadge).exists,
                       "Auto-presenting records the newest version, so nothing should still badge")
    }

    /// A launch with no recorded version is silent on both surfaces - the fresh-install guarantee,
    /// and the loudest regression this suite can catch: onboarding already ends by presenting the
    /// guided paywall, so a changelog on top would be a third modal in a row for someone who has
    /// missed nothing.
    func testChangelogStaysQuietWithoutAnUpdate() {
        launch(onboardingSeen: true)

        // Reaching Settings is what makes the absences below mean something: it proves the app is
        // up, and a sheet would have covered the tab bar and blocked this tap. Asserting straight
        // after launch would pass simply because nothing had rendered yet.
        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 3)
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.whatsNewRow].waitForExistence(timeout: 10),
                      "Settings did not appear")

        XCTAssertFalse(element(AccessibilityID.WhatsNew.root).exists,
                       "A reader with no recorded version must not be auto-presented the changelog")
        XCTAssertFalse(element(AccessibilityID.WhatsNew.newBadge).exists,
                       "…nor badged, having missed nothing")
    }
}
