import Dependencies
#if canImport(UIKit)
import UIKit
#endif

/// Reads the live foreground/background state of the app.
///
/// Exists so a reducer can decide whether a milestone push should fire: a tank
/// completion detected while the app is visible needs no banner (the user is
/// watching the in-scene celebration), while one detected while the app is in
/// the background - including a HealthKit background relaunch of a terminated
/// app - should notify. Reading `applicationState` live at the decision point is
/// authoritative. The view-driven `isForeground` flag is not: it defaults to
/// `true` and only a view sets it. A background relaunch usually connects the
/// scene and builds the views, which then deliver their phase, but a launch that
/// connects no scene never sets it, and a step delivery can complete the tank
/// before the view has delivered anything, so the flag can't gate this.
public protocol ApplicationStateService: Sendable {
    /// `true` only when the app is in the background. `.inactive` (e.g. the
    /// launch transition before the scene becomes active, Control Center, an
    /// incoming-call banner) reads `false` — the user is still effectively
    /// looking at the app, so completions in that window stay silent.
    func isBackground() async -> Bool
}

public struct UIApplicationStateService: ApplicationStateService {

    public init() {}

    public func isBackground() async -> Bool {
        #if os(iOS)
        return await MainActor.run { UIApplication.shared.applicationState == .background }
        #else
        return false
        #endif
    }
}

extension DependencyValues {

    public var applicationStateService: any ApplicationStateService & Sendable {
        get { self[ApplicationStateServiceKey.self] }
        set { self[ApplicationStateServiceKey.self] = newValue }
    }

    public enum ApplicationStateServiceKey: DependencyKey {
        public static let liveValue: any ApplicationStateService & Sendable = UIApplicationStateService()
    }
}
