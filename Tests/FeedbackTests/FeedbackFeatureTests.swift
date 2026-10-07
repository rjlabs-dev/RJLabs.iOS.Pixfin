import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Testing

@testable import Feedback

@MainActor
struct FeedbackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad tracks the feedback screen")
    func onLoadTracksScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: FeedbackFeature.State()) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.feedback)])
    }

    // MARK: - Typing

    @Test("typing a message updates state; does not track")
    func bindingUpdatesMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: FeedbackFeature.State()) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.message, "Hi"))) {
            $0.message = "Hi"
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Send: validation

    @Test("sendTapped with a whitespace-only message is a no-op; no compose, no tracking")
    func sendTappedBlankIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = FeedbackFeature.State()
        initial.message = "   \n  "
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            // Unimplemented: the guard must short-circuit before any mail work.
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sendTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Send: system composer path

    @Test("sendTapped with a usable composer sends the message as the body, diagnostics attached, and dismisses on .sent")
    func sendTappedComposesAndDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let stub = StubMailComposeService(canSend: true, result: .sent)
        var initial = FeedbackFeature.State()
        initial.message = "Love the app!"
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = stub
            $0.appInfo = Self.fixedAppInfo
            $0.openURL = OpenURLEffect { _ in
                Issue.record("openURL must not be used when the system composer is available")
                return false
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sendTapped) {
            $0.isSending = true
        }
        await store.receive(\.composeFinished) {
            $0.isSending = false
        }
        await store.receive(\.delegate.dismissed)

        await store.finish()
        #expect(stub.captured.value == [MailMessage(
            recipients: [FeedbackFeature.recipient],
            subject: FeedbackFeature.subject,
            body: "Love the app!",
            attachments: [MailAttachment(
                data: Data("""
                    App: Pixfin 1.2.0 (42)
                    iOS: 26.0.1
                    Device: \(Self.fixedAppInfo.deviceDescription)
                    Locale: en_US
                    """.utf8),
                mimeType: "text/plain",
                fileName: "pixfin-diagnostics.txt"
            )]
        )])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .feedbackSendTapped, properties: [.feedbackMessageLength: .int(13)])),
            .track(.init(id: .feedbackSent)),
        ])
    }

    @Test("composeFinished(.cancelled) clears isSending and stays on the form; tracks cancelled")
    func composeFinishedCancelledStays() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = FeedbackFeature.State()
        initial.message = "Some text"
        initial.isSending = true
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.composeFinished(.cancelled)) {
            $0.isSending = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .feedbackCancelled))])
    }

    @Test("composeFinished(.failed) clears isSending and surfaces the error alert; tracks failed")
    func composeFinishedFailedShowsAlert() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = FeedbackFeature.State()
        initial.message = "Some text"
        initial.isSending = true
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.composeFinished(.failed)) {
            $0.isSending = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: FeedbackFeature.errorTitle,
                message: FeedbackFeature.noMailMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .feedbackFailed))])
    }

    // MARK: - Send: mailto fallback (no Mail account)

    @Test("sendTapped with no Mail account opens a mailto: fallback that succeeds → sent + dismiss")
    func sendTappedFallbackOpensMailto() async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let stub = StubMailComposeService(canSend: false)
        var initial = FeedbackFeature.State()
        initial.message = "Great"
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = stub
            $0.appInfo = Self.fixedAppInfo
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sendTapped) {
            $0.isSending = true
        }
        await store.receive(\.composeFinished) {
            $0.isSending = false
        }
        await store.receive(\.delegate.dismissed)

        await store.finish()
        // A mailto: URL can't carry the attachment, so the diagnostics ride as a footer.
        let expectedBody = FeedbackFeature.mailtoBody(message: "Great", appInfo: Self.fixedAppInfo)
        #expect(expectedBody.hasPrefix("Great\n"))
        #expect(expectedBody.hasSuffix(FeedbackFeature.diagnostics(appInfo: Self.fixedAppInfo)))
        // The composer was never used — only the mailto fallback.
        #expect(stub.captured.value.isEmpty)
        #expect(opened.value == [
            FeedbackFeature.mailtoURL(subject: FeedbackFeature.subject, body: expectedBody)!
        ])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .feedbackSendTapped, properties: [.feedbackMessageLength: .int(5)])),
            .track(.init(id: .feedbackSent)),
        ])
    }

    @Test("sendTapped with no Mail account and an un-openable mailto → failed + error alert")
    func sendTappedFallbackFailsShowsAlert() async {
        let recorder = RecordingAnalyticsProvider()
        let stub = StubMailComposeService(canSend: false)
        var initial = FeedbackFeature.State()
        initial.message = "Great"
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = stub
            $0.appInfo = Self.fixedAppInfo
            $0.openURL = OpenURLEffect { _ in false }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sendTapped) {
            $0.isSending = true
        }
        await store.receive(\.composeFinished) {
            $0.isSending = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: FeedbackFeature.errorTitle,
                message: FeedbackFeature.noMailMessage
            )
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .feedbackSendTapped, properties: [.feedbackMessageLength: .int(5)])),
            .track(.init(id: .feedbackFailed)),
        ])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate.dismissed; tracks dismissed")
    func closeTappedDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: FeedbackFeature.State()) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .feedbackDismissed))])
    }

    // MARK: - Error alert OK

    @Test("OK on the error alert dismisses it")
    func errorAlertOKDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = FeedbackFeature.State()
        initial.message = "x"
        initial.isSending = true
        let store = TestStore(initialState: initial) {
            FeedbackFeature()
        } withDependencies: {
            $0.mailComposeService = UnimplementedMailComposeService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.composeFinished(.failed)) {
            $0.isSending = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: FeedbackFeature.errorTitle,
                message: FeedbackFeature.noMailMessage
            )
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .feedbackFailed))])
    }
}

// MARK: - Fixtures

extension FeedbackFeatureTests {

    fileprivate static let fixedAppInfo = AppInfo(
        version: "1.2.0",
        build: "42",
        osVersion: "26.0.1",
        deviceModel: "iPhone17,1",
        locale: "en_US"
    )
}

// MARK: - Stub

/// Captures the composed `MailMessage` and returns a scripted result so the
/// reducer's outgoing email contract can be asserted deterministically.
private final class StubMailComposeService: MailComposeService, @unchecked Sendable {

    let canSend: Bool
    let result: MailComposeResult
    let captured = LockIsolated<[MailMessage]>([])

    init(canSend: Bool = true, result: MailComposeResult = .sent) {
        self.canSend = canSend
        self.result = result
    }

    func canSendMail() async -> Bool { canSend }

    func compose(_ message: MailMessage) async -> MailComposeResult {
        captured.withValue { $0.append(message) }
        return result
    }
}
