import Dependencies
import Foundation

/// A file attached to an outgoing email, e.g. a diagnostics report.
public struct MailAttachment: Equatable, Sendable {
    public var data: Data
    public var mimeType: String
    public var fileName: String

    public init(data: Data, mimeType: String, fileName: String) {
        self.data = data
        self.mimeType = mimeType
        self.fileName = fileName
    }
}

/// A pre-filled outgoing email handed to the system mail composer.
public struct MailMessage: Equatable, Sendable {
    public var recipients: [String]
    public var subject: String
    public var body: String
    public var attachments: [MailAttachment]

    public init(
        recipients: [String],
        subject: String,
        body: String,
        attachments: [MailAttachment] = []
    ) {
        self.recipients = recipients
        self.subject = subject
        self.body = body
        self.attachments = attachments
    }
}

/// Outcome of presenting the mail composer. Mirrors `MFMailComposeResult`,
/// plus a `.failed` catch-all for the "couldn't even present" case.
public enum MailComposeResult: Equatable, Sendable {
    case sent
    case saved
    case cancelled
    case failed
}

/// Presents Apple's mail composer pre-filled to a recipient/subject/body and
/// reports the outcome. Pixfin has no backend — feedback rides the user's own
/// mail account — so this is the delivery path. Shaped like `SubscriptionService`
/// (a service that drives a system sheet and returns a result) so reducers stay
/// out of UIKit and tests stub it deterministically.
public protocol MailComposeService: Sendable {
    /// Whether the device can present the system mail composer (an Apple Mail
    /// account is configured). When `false`, callers fall back to a `mailto:` URL.
    func canSendMail() async -> Bool
    /// Presents the composer and suspends until the user sends/cancels.
    func compose(_ message: MailMessage) async -> MailComposeResult
}

#if canImport(MessageUI)
import MessageUI
import UIKit

public struct MailComposeServiceImpl: MailComposeService {

    public init() {}

    public func canSendMail() async -> Bool {
        await MainActor.run { MFMailComposeViewController.canSendMail() }
    }

    public func compose(_ message: MailMessage) async -> MailComposeResult {
        await MailComposePresenter.present(message)
    }
}

@MainActor
private enum MailComposePresenter {

    static func present(_ message: MailMessage) async -> MailComposeResult {
        guard MFMailComposeViewController.canSendMail(),
              let presenter = topViewController()
        else { return .failed }

        return await withCheckedContinuation { continuation in
            let controller = MFMailComposeViewController()
            let coordinator = MailComposeCoordinator(continuation: continuation)
            controller.mailComposeDelegate = coordinator
            controller.setToRecipients(message.recipients)
            controller.setSubject(message.subject)
            controller.setMessageBody(message.body, isHTML: false)
            for attachment in message.attachments {
                controller.addAttachmentData(
                    attachment.data,
                    mimeType: attachment.mimeType,
                    fileName: attachment.fileName
                )
            }
            presenter.present(controller, animated: true)
        }
    }

    static func topViewController() -> UIViewController? {
        let windowScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first

        guard let window = windowScene?.windows.first(where: \.isKeyWindow)
            ?? windowScene?.windows.first
        else { return nil }

        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

// Deliberately NOT `@MainActor`: `MFMailComposeViewControllerDelegate`'s
// requirement is `nonisolated`, and a main-actor-isolated class (its inferred
// `@objc` witness included) can't satisfy it. The class is `@unchecked Sendable`
// instead — sound because every access (init, the single delegate callback)
// happens on the main thread, where UIKit invokes the delegate.
private final class MailComposeCoordinator: NSObject, MFMailComposeViewControllerDelegate, @unchecked Sendable {

    private let continuation: CheckedContinuation<MailComposeResult, Never>
    // `mailComposeDelegate` is a weak reference, so without a strong hold the
    // coordinator deallocates the moment `present` returns and the finish
    // callback never fires. Self-retain until the callback resumes.
    private var selfRetain: MailComposeCoordinator?

    init(continuation: CheckedContinuation<MailComposeResult, Never>) {
        self.continuation = continuation
        super.init()
        self.selfRetain = self
    }

    func mailComposeController(
        _ controller: MFMailComposeViewController,
        didFinishWith result: MFMailComposeResult,
        error: Error?
    ) {
        let mapped: MailComposeResult
        if error != nil {
            mapped = .failed
        } else {
            switch result {
            case .sent:       mapped = .sent
            case .saved:      mapped = .saved
            case .cancelled:  mapped = .cancelled
            case .failed:     mapped = .failed
            @unknown default: mapped = .failed
            }
        }

        // UIKit invokes this on the main thread; re-enter main-actor isolation
        // to dismiss the controller and resume the awaiting caller.
        MainActor.assumeIsolated {
            controller.dismiss(animated: true)
            self.continuation.resume(returning: mapped)
            self.selfRetain = nil
        }
    }
}

#else

/// Non-iOS platforms (watchOS) compile this package but never present mail.
public struct MailComposeServiceImpl: MailComposeService {
    public init() {}
    public func canSendMail() async -> Bool { false }
    public func compose(_ message: MailMessage) async -> MailComposeResult { .failed }
}

#endif

extension DependencyValues {

    public var mailComposeService: any MailComposeService & Sendable {
        get { self[MailComposeServiceKey.self] }
        set { self[MailComposeServiceKey.self] = newValue }
    }

    public enum MailComposeServiceKey: DependencyKey {
        public static let liveValue: any MailComposeService & Sendable = MailComposeServiceImpl()
    }
}
