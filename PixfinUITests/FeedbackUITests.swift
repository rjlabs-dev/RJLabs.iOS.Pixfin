import SharedUI
import XCTest

/// End-to-end tests for the **Feedback form** (reached from Settings → Send feedback). Send rides
/// the system mail composer / mailto fallback, which isn't deterministic in a UI test (the
/// simulator has no Mail account) — its outcomes (sent / cancelled / failed) are covered by reducer
/// tests, so the e2e drives the deterministic form behavior: the message field and the Send-enabled
/// gate. Open + close from Settings is covered by `SettingsUITests`.
final class FeedbackUITests: PixfinUITestCase {

    /// The feedback sheet shows its message field and Send button.
    func testFeedbackFormShowsControls() {
        openFeedback()
        XCTAssertTrue(element(AccessibilityID.Feedback.messageField).waitForExistence(timeout: 5),
                      "Message field missing")
        XCTAssertTrue(app.buttons[AccessibilityID.Feedback.sendButton].exists, "Send button missing")
    }

    /// Send is disabled with an empty message and enables once non-whitespace text is entered.
    func testSendDisabledUntilMessageEntered() {
        openFeedback()

        let send = app.buttons[AccessibilityID.Feedback.sendButton]
        XCTAssertTrue(send.waitForExistence(timeout: 5), "Send button missing")
        XCTAssertFalse(send.isEnabled, "Send should be disabled with an empty message")

        let field = element(AccessibilityID.Feedback.messageField)
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Message field missing")
        field.tap()
        field.typeText("Love the app, thanks!")

        // The TextField binds to store.message, so canSend flips and the button enables.
        let enabled = NSPredicate(format: "isEnabled == true")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: send)],
                                      timeout: 5)
        XCTAssertEqual(result, .completed, "Send should enable after entering a message")
    }

    // MARK: - Helpers

    /// Opens the feedback sheet via Settings → Send feedback and asserts it appeared.
    @discardableResult
    private func openFeedback(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true)
        openTab(AccessibilityID.Tab.settings, label: "Settings", file: file, line: line)
        tapButton(AccessibilityID.Settings.feedbackRow, file: file, line: line)
        let feedback = element(AccessibilityID.Feedback.root)
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "Feedback sheet did not open", file: file, line: line)
        return feedback
    }
}
