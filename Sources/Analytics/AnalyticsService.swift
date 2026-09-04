import Dependencies
import Foundation
import Models
import Synchronization

public protocol AnalyticsService: Sendable {
    func track(_ event: AnalyticsEvent) async
    func screen(_ screen: AnalyticsScreen) async
    func identify(userId: String, traits: [String: AnalyticsValue]) async
    func reset() async

    /// Records `commands` for delivery, fixing their place in the caller's order.
    ///
    /// Synchronous, and that is the entire point of this pair rather than an incidental
    /// detail. `AnalyticsReducer` calls it from a reducer body, which processes one action at
    /// a time, so the order commands are recorded in IS the order the actions ran in. An
    /// `async` entry point would hand that ordering back to the scheduler, which is the bug
    /// this replaced: two actions' events used to race because each dispatched its own
    /// detached task.
    func enqueue(_ commands: [AnalyticsCommand])

    /// Delivers everything recorded so far, in the order it was recorded.
    ///
    /// Every action that emits returns one of these, and exactly one caller does the
    /// delivering while the rest return at once, because the queue they added to is already
    /// spoken for. That is not a dropped batch: appending and claiming happen under one lock,
    /// so a caller that finds the queue claimed has necessarily added its commands *before*
    /// the delivering caller's final look at it.
    func flush() async
}

extension AnalyticsService {

    public func send(_ command: AnalyticsCommand) async {
        switch command {
        case .track(let event):
            await track(event)

        case .screen(let value):
            await screen(value)

        case .identify(let userId, let traits):
            await identify(userId: userId, traits: traits)

        case .reset:
            await reset()
        }
    }

    public func send(_ commands: [AnalyticsCommand]) async {
        for command in commands {
            await send(command)
        }
    }
}

public protocol AnalyticsProvider: Sendable {
    func handle(_ command: AnalyticsCommand) async
}

/// The ordered queue behind `AnalyticsServiceImpl`.
///
/// A class rather than a value so every copy of the service shares one queue, and so the
/// `Mutex` has somewhere to live that does not make the service itself non-copyable. Two
/// operations, each one lock acquisition, which is what keeps the ordering argument in
/// `AnalyticsService.flush` a single sentence rather than a proof.
private final class AnalyticsMailbox: Sendable {

    private struct Queue {
        var pending: [[AnalyticsCommand]] = []
        var isDelivering = false
    }

    private let state = Mutex(Queue())

    func append(_ commands: [AnalyticsCommand]) {
        state.withLock { $0.pending.append(commands) }
    }

    /// True when the caller becomes the delivering one. False when someone else already is,
    /// in which case the caller's batch is that one's to deliver.
    func claimDelivery() -> Bool {
        state.withLock { queue in
            guard !queue.isDelivering else { return false }
            queue.isDelivering = true
            return true
        }
    }

    /// The next batch, or `nil` once the queue is empty - which also releases delivery, in
    /// the same lock acquisition that finds it empty. Splitting those two would open the
    /// window where a batch is appended to a queue nobody is delivering.
    func next() -> [AnalyticsCommand]? {
        state.withLock { queue in
            guard !queue.pending.isEmpty else {
                queue.isDelivering = false
                return nil
            }
            return queue.pending.removeFirst()
        }
    }
}

/// Live `AnalyticsService`. Fans every command out to each registered
/// `AnalyticsProvider` in the order given at init.
public struct AnalyticsServiceImpl: AnalyticsService {
    public let providers: [any AnalyticsProvider]
    /// Per instance, so two stores never share a queue. In tests that is what keeps one
    /// suite's events out of another's recorder.
    private let mailbox = AnalyticsMailbox()

    public init(providers: [any AnalyticsProvider]) {
        self.providers = providers
    }

    public func enqueue(_ commands: [AnalyticsCommand]) {
        mailbox.append(commands)
    }

    public func flush() async {
        guard mailbox.claimDelivery() else { return }
        while let batch = mailbox.next() {
            await send(batch)
        }
    }

    public func track(_ event: AnalyticsEvent) async {
        await broadcast(.track(event))
    }

    public func screen(_ screen: AnalyticsScreen) async {
        await broadcast(.screen(screen))
    }

    public func identify(userId: String, traits: [String: AnalyticsValue]) async {
        await broadcast(.identify(userId: userId, traits: traits))
    }

    public func reset() async {
        await broadcast(.reset)
    }

    private func broadcast(_ command: AnalyticsCommand) async {
        for provider in providers {
            await provider.handle(command)
        }
    }
}

extension DependencyValues {

    public var analyticsService: any AnalyticsService & Sendable {
        get { self[AnalyticsServiceKey.self] }
        set { self[AnalyticsServiceKey.self] = newValue }
    }

    public enum AnalyticsServiceKey: DependencyKey {
        #if DEBUG
        // Dev: log every analytics command to the console and never emit
        // production events. The live PostHog provider is wired only in the
        // Release branch below.
        public static let liveValue: any AnalyticsService & Sendable = AnalyticsServiceImpl(
            providers: [ConsoleAnalyticsProvider()]
        )
        #else
        // Release: forward to PostHog when a project token is present in the
        // app's Info.plist (bridged there from the POSTHOG_PROJECT_TOKEN build
        // setting). A missing or empty token leaves the provider list empty, so
        // events are accepted and dropped rather than crashing an
        // un-provisioned build.
        public static let liveValue: any AnalyticsService & Sendable = {
            var providers: [any AnalyticsProvider] = []
            if let projectToken = Bundle.main.postHogProjectToken {
                providers.append(PostHogAnalyticsProvider(projectToken: projectToken))
            }
            return AnalyticsServiceImpl(providers: providers)
        }()
        #endif
    }
}
