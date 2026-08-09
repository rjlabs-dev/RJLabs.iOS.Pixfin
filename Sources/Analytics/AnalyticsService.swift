import Dependencies
import Foundation
import Models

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
