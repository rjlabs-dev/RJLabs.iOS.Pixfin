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
    /// runs - create-tank therefore always starts with no tank, which roots the Tank tab on the
    /// new-tank flow's theme step, without an explicit reset.
    /// The same flag also swaps the real StoreKit service for a mock on every launch, so the
    /// simulator's persistent transaction store (which no app-side reset can reach) can't decide a
    /// test's entitlement: omit every subscription flag below and the run is free tier, always.
    /// The parameters then layer positive state on top: `onboardingSeen` forces `hasSeenOnboarding`
    /// (omit → false, onboarding shows); `premium` seeds a `.lifetime` entitlement;
    /// `freeTierSubscription` names the free-tier mock explicitly — same tier as the default, and
    /// worth passing where a test's point is the purchase path (it completes in-process, with no
    /// StoreKit sheet); `restorePremium` starts free but lets "Restore Purchases" recover premium
    /// in-process; `failingPurchase` starts free with a mock whose purchase always throws (the
    /// paywall error path); `cancelledPurchase` cancels every purchase; `specialOfferPurchase`
    /// cancels the paywall's plans but completes the special offer's (claiming the offer);
    /// `failingProductLoad` starts free with a mock whose price fetch fails
    /// once then recovers (the paywall retry path);
    /// `seedActiveTank` seats a fresh active tank;
    /// `seedNearCompleteTank` seats a tank one step short of its budget and has the HealthKit mock
    /// deliver that step about four seconds after launch, so the tank completes with nothing
    /// tapped (`nearCompleteTankOrdinal` picks which lifetime tank it is);
    /// `seedWholeWalkOnOpen` seats an UNWALKED tank instead and delivers its whole budget in one
    /// tick a few seconds in - the app opened after days away, so the bar travels its entire
    /// length and completes at the end of it;
    /// `unseenChangelog` records an old changelog
    /// version so the What's New row badges; `emptyGallery` skips the dev gallery seed
    /// so the roster opens empty (it's otherwise seeded with 14 creatures on every DEBUG launch);
    /// `freeTanksSpent` counts two tanks as started, so the free tanks are spent;
    /// `newTankKept` keeps a tank named and stopped at the paywall, which is what a launch shuts
    /// the gate on - with both, a free launch meets the launch gate;
    /// `denyPermissions` makes the HealthKit + Notifications mocks report unauthorized, surfacing the
    /// denied-permission UI (the Progress tab's "Connect Apple Health" prompt, Settings' "Not connected" rows,
    /// the reminders card's "Open Settings" route); `notificationsNotDetermined` makes the
    /// Notifications mock report never-asked instead, so that card offers "Allow";
    /// `screenshotProgress` seats the 02_Plan screenshot's plan, six weeks old, and its
    /// running tank, and gives the HealthKit mock the readable, varied history shaped for them,
    /// so a week of steps comes back wherever the app reads one (onboarding's plan page among
    /// them).
    /// All via the DEBUG launch hooks. The subscription-mock flags are mutually exclusive — pass at
    /// most one.
    ///
    /// **`premium` defaults to a subscription, and that is the hard paywall's doing.**
    /// The app is premium-only past the first tank: the gate covers it at launch for anybody
    /// without one, without a tank still running and with a tank started before
    /// (`PremiumGate`), so a test about
    /// anything else has to be a subscriber's to reach the screen it is about.
    /// Naming another subscription mock opts out - those tests are about the
    /// purchase itself - and `premium: false` forces the free tier for a test
    /// that is about the gate.
    @discardableResult
    func launch(onboardingSeen: Bool? = nil,
                premium: Bool? = nil, freeTierSubscription: Bool = false,
                restorePremium: Bool = false, failingPurchase: Bool = false,
                cancelledPurchase: Bool = false, specialOfferPurchase: Bool = false,
                failingProductLoad: Bool = false,
                seedActiveTank: Bool = false, creatureTouchAnywhere: Bool = false,
                emptyGallery: Bool = false,
                freeTanksSpent: Bool = false,
                newTankKept: Bool = false,
                unseenChangelog: Bool = false,
                seedNearCompleteTank: Bool = false, nearCompleteTankOrdinal: Int = 1,
                seedWholeWalkOnOpen: Bool = false,
                denyPermissions: Bool = false,
                notificationsNotDetermined: Bool = false,
                healthRequestFails: Bool = false,
                screenshotProgress: Bool = false,
                weatherCondition: String? = nil, weatherTime: String = "day") -> XCUIApplication {
        // Always on: marks the run so the app resets every persisted @Shared slice to its default
        // before applying the seeds below — no e2e test depends on a prior run's state.
        var arguments: [String] = UITestLaunchArgument.uiTestRun.launchArguments
        // `onboardingSeen: true` forces `hasSeenOnboarding = true` app-side; `false`/omitted shows
        // onboarding via the wiped UITest appStorage suite (which defaults `hasSeenOnboarding` to
        // `false`) plus the launch reset. The old `-hasSeenOnboarding NO` argument-domain override
        // is gone — appStorage is now an isolated suite, not `.standard`, so it wouldn't reach it.
        if let weatherCondition {
            arguments += UITestLaunchValue.weatherCondition.launchArguments(weatherCondition)
            arguments += UITestLaunchValue.weatherTime.launchArguments(weatherTime)
        }
        if onboardingSeen == true {
            arguments += UITestLaunchArgument.completeOnboarding.launchArguments
        }
        // Another subscription mock means the test drives a purchase, so it must
        // start free whatever the default would say.
        let namesAnotherMock = freeTierSubscription || restorePremium || failingPurchase
            || cancelledPurchase || specialOfferPurchase || failingProductLoad
        if premium ?? !namesAnotherMock {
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
        if cancelledPurchase {
            arguments += UITestLaunchArgument.cancelledPurchaseSubscriptionMock.launchArguments
        }
        if specialOfferPurchase {
            arguments += UITestLaunchArgument.specialOfferPurchaseSubscriptionMock.launchArguments
        }
        if failingProductLoad {
            arguments += UITestLaunchArgument.failingProductLoadSubscriptionMock.launchArguments
        }
        if seedActiveTank {
            arguments += UITestLaunchArgument.seedActiveTank.launchArguments
        }
        if creatureTouchAnywhere {
            arguments += UITestLaunchArgument.creatureTouchAnywhere.launchArguments
        }
        // Record a version below the whole catalog, so the What's New row badges. The reset
        // leaves it empty, which deliberately means "nothing is new", so the badge is otherwise
        // unreachable from a test.
        if unseenChangelog {
            arguments += UITestLaunchArgument.seedUnseenChangelog.launchArguments
        }
        if emptyGallery {
            arguments += UITestLaunchArgument.emptyGallery.launchArguments
        }
        if freeTanksSpent {
            arguments += UITestLaunchArgument.freeTanksSpent.launchArguments
        }
        if newTankKept {
            arguments += UITestLaunchArgument.newTankKept.launchArguments
        }
        if seedNearCompleteTank {
            arguments += UITestLaunchArgument.seedNearCompleteTank.launchArguments
        }
        if seedWholeWalkOnOpen {
            arguments += UITestLaunchArgument.seedWholeWalkOnOpen.launchArguments
        }
        // Both seeds build their tank from the same ordinal.
        if seedNearCompleteTank || seedWholeWalkOnOpen {
            arguments += UITestLaunchValue.nearCompleteTankOrdinal.launchArguments(String(nearCompleteTankOrdinal))
        }
        if denyPermissions {
            arguments += UITestLaunchArgument.denyPermissions.launchArguments
        }
        if notificationsNotDetermined {
            arguments += UITestLaunchArgument.notificationsNotDetermined.launchArguments
        }
        if healthRequestFails {
            arguments += UITestLaunchArgument.healthRequestFails.launchArguments
        }
        if screenshotProgress {
            arguments += UITestLaunchArgument.screenshotProgress.launchArguments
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

    /// All elements carrying `id`, type-agnostic — for ids shared across many views (e.g. every
    /// gallery cell) where a suite counts them or targets one via `boundBy:`.
    func elements(_ id: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: id)
    }

    /// The first element by identifier, type-agnostic — combined accessibility elements (a bar or
    /// pill that merges its children) don't always surface as `.buttons`/`.staticTexts`, and root
    /// anchors often sit on a `ScrollView`.
    func element(_ id: String) -> XCUIElement {
        elements(id).firstMatch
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

    /// Switches `TabView` tabs. Prefers the type-safe `id` (`AccessibilityID.Tab.*`) tagged on the
    /// `.tabItem`, but SwiftUI doesn't reliably propagate a tab item's `accessibilityIdentifier`
    /// onto the underlying tab-bar button across iOS versions — so this needs a fallback, and this
    /// is the one chokepoint for that uncertainty.
    ///
    /// `fallbackIndex` is the **locale-independent** fallback (tab bar order: 0 Tank, 1 Progress,
    /// 2 Gallery, 3 Settings) and is tried first when supplied. Pass it from any run that isn't in English:
    /// the `label` fallback below matches the tab's *visible* title, so it silently stops working
    /// the moment the app is launched with `-AppleLanguages` — which is exactly what the marketing
    /// video capture does for its six non-English locales.
    func openTab(_ id: String, label: String, fallbackIndex: Int? = nil, timeout: TimeInterval = 5,
                 file: StaticString = #filePath, line: UInt = #line) {
        let byId = element(id)
        if byId.waitForExistence(timeout: 2) {
            scrollIntoView(byId)
            byId.tap()
            return
        }
        if let fallbackIndex {
            // A folded iPhone Duo's tab bar is no `tabBar` to XCUITest: it stands down the right
            // side in a toolbar, its buttons a column with no ids. Reached by its place in that
            // column, as a phone's is by its place in the bar.
            if !app.tabBars.firstMatch.waitForExistence(timeout: 2), let upright = uprightTab(at: fallbackIndex, timeout: timeout) {
                upright.tap()
                return
            }
            let byIndex = app.tabBars.buttons.element(boundBy: fallbackIndex)
            XCTAssertTrue(byIndex.waitForExistence(timeout: timeout),
                          "tab '\(id)' not found at index \(fallbackIndex)", file: file, line: line)
            byIndex.tap()
            return
        }
        let byLabel = app.tabBars.buttons[label]
        XCTAssertTrue(byLabel.waitForExistence(timeout: timeout),
                      "tab '\(id)' / '\(label)' not found", file: file, line: line)
        byLabel.tap()
    }

    /// The app's tabs: Tank, Progress, Gallery and Settings. A column of fewer toolbar buttons is no tab bar.
    private static let tabCount = 4

    /// The tab at `index` in a tab bar standing upright in a toolbar - a folded iPhone Duo's - by
    /// its place down the column: the toolbar buttons sharing one column, top to bottom. Nil when
    /// no toolbar holds such a column within `timeout`.
    private func uprightTab(at index: Int, timeout: TimeInterval) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let buttons = app.toolbars.buttons.allElementsBoundByIndex.filter { $0.exists && !$0.frame.isEmpty }
            let columns = Dictionary(grouping: buttons) { Int($0.frame.minX.rounded()) }
            if let column = columns.values.filter({ $0.count >= Self.tabCount && $0.count > index }).max(by: { $0.count < $1.count }) {
                return column.sorted { $0.frame.minY < $1.frame.minY }[index]
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        return nil
    }

    /// Taps the leading navigation-bar button — the system back chevron on a pushed screen —
    /// to pop the current destination off the stack.
    func tapBackButton(timeout: TimeInterval = 5,
                       file: StaticString = #filePath, line: UInt = #line) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: timeout), "back button not found", file: file, line: line)
        back.tap()
    }

    /// Waits until `element`'s label contains `substring` — for status text that resolves
    /// asynchronously (e.g. a permission row settling on "Not connected" once `isAuthorized()` lands).
    func assertLabel(_ element: XCUIElement, contains substring: String, timeout: TimeInterval = 5,
                     file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label CONTAINS %@", substring)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed,
                       "label \"\(element.label)\" never contained \"\(substring)\"", file: file, line: line)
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

    /// Waits until `element` can be tapped: on screen and not covered. For a control on a page
    /// that slides in, which a paged `TabView` keeps in the tree - so it exists - well before the
    /// page arrives.
    ///
    /// `exists` is checked first: asking a missing element whether it is hittable is answered
    /// with a test failure rather than `false`, and the compound predicate stops at the first
    /// clause that fails.
    func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until `element` takes a tap: there and enabled. For controls the app fades in
    /// (Pixfin's offer buttons, "Start a new tank" after its talk), which it disables while faded.
    /// `hittable` says nothing either way over the tank: a faded glass button stays in the
    /// accessibility tree and reads as hittable, while a shown answer button standing over one
    /// reads as not hittable although a tap on its middle lands (`tapCentre`).
    func waitUntilTappable(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND enabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Taps the middle of `element`, whatever XCUITest thinks covers it there. Pixfin's answer
    /// buttons stand over the steps panel or the "Start a new tank" row, which fade out for them
    /// but stay in the accessibility tree, so XCUITest calls the button's middle covered and
    /// `tap()` falls back to a corner outside its capsule, where the touch misses. A real touch
    /// in the middle reaches the button.
    func tapCentre(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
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

extension XCUIElement {

    /// The label, or nil when the element is not on screen - resolved once, from one snapshot.
    ///
    /// For an element that can leave while a test is reading it. `exists` followed by `label`
    /// resolves the element twice, and one that leaves between the two fails the test on the
    /// second read ("Failed to get matching snapshot") instead of reading as gone: XCUITest
    /// answers the label of an element it cannot find with a test failure, not an empty string.
    /// `snapshot()` reports a missing element by throwing, which is an answer rather than a
    /// failure.
    var labelIfOnScreen: String? {
        (try? snapshot())?.label
    }

    /// The element's accessibility value as text, read the same way: one snapshot, or `nil`
    /// when the element is not on screen.
    var valueIfOnScreen: String? {
        (try? snapshot())?.value as? String
    }
}
