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

    /// Launches with deterministic state. EVERY launch first wipes all persisted `@Shared` slices
    /// to their defaults (app-side, via the always-on `uiTestRun` flag) so nothing leaks between
    /// runs — create-tank therefore always starts from the empty Tank without an explicit reset.
    /// The parameters then layer positive state on top: `onboardingSeen` forces `hasSeenOnboarding`
    /// (omit → false, onboarding shows); `premium` seeds a `.lifetime` entitlement;
    /// `freeTierSubscription` starts free with the in-process subscription mock (so a paywall
    /// purchase completes without a StoreKit sheet); `restorePremium` starts free but lets
    /// "Restore Purchases" recover premium in-process; `failingPurchase` starts free with a mock
    /// whose purchase always throws (the paywall error path); `seedActiveTank` seats a fresh active
    /// tank; `seedWaterLog` mocks the hydration history. All via the DEBUG launch hooks. The
    /// subscription-mock flags are mutually exclusive — pass at most one.
    @discardableResult
    func launch(onboardingSeen: Bool? = nil,
                premium: Bool = false, freeTierSubscription: Bool = false,
                restorePremium: Bool = false, failingPurchase: Bool = false,
                seedActiveTank: Bool = false, creatureLongPressAnywhere: Bool = false,
                seedWaterLog: Bool = false) -> XCUIApplication {
        // Always on: marks the run so the app resets every persisted @Shared slice to its default
        // before applying the seeds below — no e2e test depends on a prior run's state.
        var arguments: [String] = UITestLaunchArgument.uiTestRun.launchArguments
        if let onboardingSeen {
            // `true` is forced app-side (the argument domain won't coerce a Bool true through
            // @Shared(.appStorage)); `false` rides the argument domain, which resolves to the
            // `false` default reliably.
            arguments += onboardingSeen
                ? UITestLaunchArgument.completeOnboarding.launchArguments
                : ["-hasSeenOnboarding", "NO"]
        }
        if premium {
            arguments += UITestLaunchArgument.premiumEntitlement.launchArguments
        }
        if freeTierSubscription {
            arguments += UITestLaunchArgument.freeTierSubscriptionMock.launchArguments
        }
        if restorePremium {
            arguments += UITestLaunchArgument.restorePremiumSubscriptionMock.launchArguments
        }
        if failingPurchase {
            arguments += UITestLaunchArgument.failingPurchaseSubscriptionMock.launchArguments
        }
        if seedActiveTank {
            arguments += UITestLaunchArgument.seedActiveTank.launchArguments
        }
        if creatureLongPressAnywhere {
            arguments += UITestLaunchArgument.creatureLongPressAnywhere.launchArguments
        }
        if seedWaterLog {
            arguments += UITestLaunchArgument.seedWaterLog.launchArguments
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

    /// An element by identifier, type-agnostic — combined accessibility elements (a bar or pill
    /// that merges its children) don't always surface as `.buttons`/`.staticTexts`, and root
    /// anchors often sit on a `ScrollView`.
    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Taps an element by id regardless of its type, scrolling it into view first. Use for
    /// non-button targets (`tapButton` only resolves `.buttons`).
    func tapAny(_ id: String, timeout: TimeInterval = 5,
                file: StaticString = #filePath, line: UInt = #line) {
        let el = element(id)
        XCTAssertTrue(el.waitForExistence(timeout: timeout), "\(id) not found", file: file, line: line)
        scrollIntoView(el)
        el.tap()
    }

    /// Waits until `element`'s label differs from `old` — for controls that re-label
    /// asynchronously after a tap (a progress readout, a toggle).
    func assertLabelChanges(_ element: XCUIElement, from old: String, timeout: TimeInterval = 5,
                            file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label != %@", old)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "label never changed from \"\(old)\"", file: file, line: line)
    }

    /// Waits until `query` matches exactly `count` elements — for List-row assertions where the
    /// rows load (or change) asynchronously.
    func assertCount(_ query: XCUIElementQuery, equals count: Int, timeout: TimeInterval = 5,
                     file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "count == %d", count)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: query)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "expected \(count) elements, got \(query.count)",
                       file: file, line: line)
    }
}
