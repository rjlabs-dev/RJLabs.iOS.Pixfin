import Dependencies
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Reports protected data becoming available again - in practice, the device being unlocked.
///
/// Exists for the one read the app makes that a locked device refuses. HealthKit's store is
/// encrypted while the device is locked, so a steps probe made from a launch nobody opened can
/// answer neither "readable" nor "denied", and has to be asked again once the store opens.
/// Nothing in HealthKit says when that is; this notification does. Wrapped as a dependency so the
/// reducer that waits on it never touches UIKit and can be driven from a test.
public protocol ProtectedDataService: Sendable {
    /// Yields each time protected data becomes available, for as long as it is iterated.
    ///
    /// Only unlocks after the stream is created are reported. An unlock that lands in the moment
    /// between a failed read and the subscription is missed, and the question then waits for the
    /// next unlock or for the app to be opened - the first activation of a process launched in
    /// the background asks again on its own.
    func becameAvailable() -> AsyncStream<Void>
}

public struct ProtectedDataServiceImpl: ProtectedDataService {

    public init() {}

    public func becameAvailable() -> AsyncStream<Void> {
        #if os(iOS)
        return AsyncStream { continuation in
            // Registered synchronously inside the build closure, so there is no gap between
            // handing the stream out and listening. The notification name is declared
            // nonisolated, so this needs no hop to the main actor.
            let observer = NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                object: nil,
                queue: nil
            ) { _ in
                continuation.yield()
            }
            let token = ObserverToken(observer: observer)
            continuation.onTermination = { _ in
                NotificationCenter.default.removeObserver(token.observer)
            }
        }
        #else
        // No protected-data notification off iOS, and nothing off iOS waits on one.
        return AsyncStream { $0.finish() }
        #endif
    }
}

#if os(iOS)
/// Carries the observer token into the stream's termination handler. Safe: the token is only
/// ever handed back to `NotificationCenter`, which accepts it from any thread.
private struct ObserverToken: @unchecked Sendable {
    let observer: any NSObjectProtocol
}
#endif

extension DependencyValues {

    public var protectedDataService: any ProtectedDataService & Sendable {
        get { self[ProtectedDataServiceKey.self] }
        set { self[ProtectedDataServiceKey.self] = newValue }
    }

    public enum ProtectedDataServiceKey: DependencyKey {
        public static let liveValue: any ProtectedDataService & Sendable = ProtectedDataServiceImpl()
    }
}
