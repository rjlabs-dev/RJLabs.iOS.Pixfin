import SharedUI
import XCTest

/// Base case for Pixfin XCUITests — owns the `XCUIApplication`, the deterministic launch, and
/// the repetitive element plumbing so individual suites stay declarative.
///
/// Lives in the UI-test target (not a shared module): XCUITest helpers only need `XCTest` and
/// the `AccessibilityID`/`UITestLaunchArgument` contract from `SharedUI` — never the app's
/// in-process service layer (that's `AppTesting`, for `withDependencies` unit/snapshot tests).
class PixfinUITestCase: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// Launches with deterministic state. `onboardingSeen` forces `hasSeenOnboarding` for the
    /// run (omit to leave it persisted); `resetTankState` clears the persisted tank slices so
    /// create-tank starts from the empty Tank; `premium` seeds a `.lifetime` entitlement; and
    /// `freeTierSubscription` starts free with the in-process subscription mock (so a paywall
    /// purchase completes without a StoreKit sheet). All via the DEBUG launch hooks.
    @discardableResult
    func launch(onboardingSeen: Bool? = nil, resetTankState: Bool = false,
                premium: Bool = false, freeTierSubscription: Bool = false) -> XCUIApplication {
        var arguments: [String] = []
        if let onboardingSeen {
            // `true` is forced app-side (the argument domain won't coerce a Bool true through
            // @Shared(.appStorage)); `false` rides the argument domain, which resolves to the
            // `false` default reliably.
            arguments += onboardingSeen
                ? UITestLaunchArgument.completeOnboarding.launchArguments
                : ["-hasSeenOnboarding", "NO"]
        }
        if resetTankState {
            arguments += UITestLaunchArgument.resetTankState.launchArguments
        }
        if premium {
            arguments += UITestLaunchArgument.premiumEntitlement.launchArguments
        }
        if freeTierSubscription {
            arguments += UITestLaunchArgument.freeTierSubscriptionMock.launchArguments
        }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    // MARK: - Element conveniences

    /// Waits for the button with `id`, fails clearly if it never appears, scrolls it into view
    /// (a no-op when already on screen), then taps it.
    func tapButton(_ id: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "\(id) not visible", file: file, line: line)
        scrollIntoView(button)
        button.tap()
    }

    /// Swipes up until `element` is hittable (for rows below the fold).
    func scrollIntoView(_ element: XCUIElement, maxSwipes: Int = 6) {
        var swipes = 0
        while !element.isHittable && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    /// Clears an already-focused text `field` and types `text`.
    func clearAndType(_ field: XCUIElement, _ text: String) {
        let existing = (field.value as? String) ?? ""
        if !existing.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        field.typeText(text)
    }
}
