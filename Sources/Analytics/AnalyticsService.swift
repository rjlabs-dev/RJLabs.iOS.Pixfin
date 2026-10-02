import AppDependencies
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
    ///
    /// "Everything" is subject to one filter, and `AnalyticsServiceImpl.flush()` is where it
    /// lives: while the app is backgrounded, a command is dropped unless its event is
    /// `isDeliverableInBackground`. Enqueue and flush are the only route a command takes to a
    /// provider, which is what makes that one place enough.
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

/// Reads as "the app is never backgrounded", so nothing is ever gated.
///
/// The default for `AnalyticsServiceImpl`, which is what keeps every existing suite
/// recording the events it asserts on: a test cares what a reducer *emits*, not what
/// the delivery policy does with it. Deliberately NOT `InertApplicationStateService`
/// from `AppTesting` - that one never returns, and a flush awaiting it would hang.
public struct ForegroundApplicationStateService: ApplicationStateService {
    public init() {}
    public func isBackground() async -> Bool { false }
}

/// Live `AnalyticsService`. Fans every command out to each registered
/// `AnalyticsProvider` in the order given at init.
public struct AnalyticsServiceImpl: AnalyticsService {
    public let providers: [any AnalyticsProvider]
    /// Per instance, so two stores never share a queue. In tests that is what keeps one
    /// suite's events out of another's recorder.
    private let mailbox = AnalyticsMailbox()
    /// Read once per `flush`, to decide whether the batch may leave the app at all.
    private let applicationState: any ApplicationStateService & Sendable

    public init(
        providers: [any AnalyticsProvider],
        applicationState: any ApplicationStateService & Sendable = ForegroundApplicationStateService()
    ) {
        self.providers = providers
        self.applicationState = applicationState
    }

    public func enqueue(_ commands: [AnalyticsCommand]) {
        mailbox.append(commands)
    }

    /// Delivers everything recorded so far, dropping whatever may not leave the app
    /// from the background.
    ///
    /// THE BACKGROUND GATE LIVES HERE, and here alone. iOS relaunches a terminated
    /// Pixfin on its own - a HealthKit step delivery, a message from the watch - and
    /// that relaunch connects the scene and builds the views, so a device nobody
    /// touched used to emit a launch's worth of events and inflate active days,
    /// sessions and retention with launches no user made. Individual surfaces had
    /// been gated one at a time (`tank_viewed`, `widget_active`, the What's New
    /// auto-present); this replaces that whack-a-mole with a default.
    ///
    /// Default-deny: while `applicationState` reports background, a command is
    /// dropped unless its event is on the `isDeliverableInBackground` allowlist -
    /// which carries the things that genuinely happen out of sight (a creature
    /// growing or a tank completing off a step delivery, the two push events that
    /// fire *only* in the background, and an offer code redeemed while the app was
    /// closed). See that property for why an allowlist and not a blanket drop.
    ///
    /// `flush` is the complete choke point on purpose: nothing in the app calls
    /// `track` / `screen` / `send` directly, so every command in the product reaches
    /// a provider through this loop. A future caller that bypasses it also bypasses
    /// the gate - keep `enqueue` + `flush` the only route.
    ///
    /// State is read ONCE per flush rather than per command. It hops to the main
    /// actor, and a batch's commands are microseconds apart, so per-command reads
    /// would buy nothing and cost a hop each - on a path that already runs during
    /// launch, where the main thread is busiest.
    ///
    /// Dropped, never deferred. Holding them for the next foreground would need the
    /// queue persisted across the process being killed, which is the common end of a
    /// background wake; an in-memory hold would lose exactly the events worth keeping
    /// while adding the machinery. The allowlist keeps those instead.
    public func flush() async {
        guard mailbox.claimDelivery() else { return }
        let isBackground = await applicationState.isBackground()
        while let batch = mailbox.next() {
            await send(batch.filter { Self.isDeliverable($0, isBackground: isBackground) })
        }
    }

    /// Whether one command may leave the app given the live foreground state.
    ///
    /// `.screen` is gated outright: a screen view is by definition a claim that
    /// someone is looking at it, so there is no background case where one is honest.
    /// `.identify` and `.reset` pass - neither records activity, nothing in the app
    /// sends them, and withholding a `reset` would silently skip clearing the stored
    /// anonymous id rather than merely losing a datapoint.
    static func isDeliverable(_ command: AnalyticsCommand, isBackground: Bool) -> Bool {
        guard isBackground else { return true }
        switch command {
        case .track(let event):  return event.id.isDeliverableInBackground
        case .screen:            return false
        case .identify, .reset:  return true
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
        //
        // NOT gated, deliberately, where Release is. Nothing leaves the device
        // here, so gating would only silence console logging - and it would put
        // `UIApplication.shared` on a path any test can reach: this value is what
        // a suite gets whenever it does not override `analyticsService`, and a
        // `.xctest` bundle is not an app. The gate is covered by
        // `AnalyticsBackgroundDeliveryTests` against a stub, which is better
        // evidence than watching a console go quiet.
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
            // `UIApplicationStateService` reads `applicationState` live, and reads
            // `.inactive` as foreground - which is what a normal launch and a
            // Control Center pull-down both look like, so neither is mistaken for a
            // background wake.
            return AnalyticsServiceImpl(
                providers: providers,
                applicationState: UIApplicationStateService()
            )
        }()
        #endif
    }
}
