import Dependencies
import Foundation

public protocol AnalyticsService: Sendable {
    func track(_ event: AnalyticsEvent) async
    func screen(_ screen: AnalyticsScreen) async
    func identify(userId: String, traits: [String: AnalyticsValue]) async
    func reset() async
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

/// Live `AnalyticsService`. Fans every command out to each registered
/// `AnalyticsProvider` in the order given at init.
public struct AnalyticsServiceImpl: AnalyticsService {
    public let providers: [any AnalyticsProvider]

    public init(providers: [any AnalyticsProvider]) {
        self.providers = providers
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
        // Dev: log every analytics command to the console. Release ships no
        // providers for now — real ones (TelemetryDeck, Sentry) plug in here
        // when they land; until then events are accepted and dropped.
        public static let liveValue: any AnalyticsService & Sendable = AnalyticsServiceImpl(
            providers: [ConsoleAnalyticsProvider()]
        )
        #else
        public static let liveValue: any AnalyticsService & Sendable = AnalyticsServiceImpl(
            providers: []
        )
        #endif
    }
}
