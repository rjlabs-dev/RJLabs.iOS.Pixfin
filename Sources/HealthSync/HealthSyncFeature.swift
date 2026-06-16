import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing
import WidgetKit

/// Background coordinator. No UI surface — mounted by the parent (eventually
/// AppRoot) and runs invisibly for the lifetime of the app.
///
/// Owns three responsibilities:
///  1. Silent-retry HealthKit authorization on every launch. iOS won't
///     re-show the system sheet for already-decided types, so dispatching
///     `.start` on each launch is idempotent — picks up state changes the
///     user made in Settings without nagging anyone.
///  2. Subscribe to `HKObserverQuery` step updates → write the latest
///     cumulative count into `@Shared(.appStorage) currentLifetimeSteps` →
///     reload widget timelines so the home-screen widget reflects the walk.
///  3. Mirror every `WaterLogFeature.delegate(.logged(entry))` to HealthKit
///     via `writeWater(on:)`. The parent forwards the delegate
///     action; HealthSync never imports WaterLog.
@Reducer
public struct HealthSyncFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        @Shared public var lifetimeSteps: Int
        /// The active tank, read only to anchor the step observer at its
        /// `startedAt` so `lifetimeSteps` counts steps since this tank began.
        @Shared public var currentTank: Tank?

        public var hasFunctionalAccess: Bool
        public var isObserving: Bool

        public init(
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            hasFunctionalAccess: Bool = false,
            isObserving: Bool = false
        ) {
            self._lifetimeSteps = lifetimeSteps
            self._currentTank = currentTank
            self.hasFunctionalAccess = hasFunctionalAccess
            self.isObserving = isObserving
        }
    }

    public enum Action: Sendable {
        case start
        case reanchor
        case authorizationResult(Bool)
        case stepObservationStarted
        case stepCountReceived(Int)
        case observationFinished
        case waterLogged(HydrationEntry)
        case waterWriteFailed
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case stepsUpdated(Int)
        case healthAccessChanged(Bool)
    }

    @Dependency(\.healthKitService) var healthKitService

    private enum CancelID { case observation }

    /// Long-running step observer anchored at `startDate`. Cancellable so a
    /// re-anchor (new tank) cancels the previous window in flight.
    private func observeEffect(since startDate: Date) -> Effect<Action> {
        .run { [healthKitService] send in
            await send(.stepObservationStarted)
            for await count in healthKitService.stepUpdates(since: startDate) {
                await send(.stepCountReceived(count))
            }
            await send(.observationFinished)
        }
        .cancellable(id: CancelID.observation, cancelInFlight: true)
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                // Idempotent silent-retry on every launch: iOS won't re-show
                // the system sheet for already-decided types, and in DEBUG the
                // mock service answers without presenting one at all.
                return .run { [healthKitService] send in
                    let granted = (try? await healthKitService.requestAuthorization()) ?? false
                    await send(.authorizationResult(granted))
                }

            case .reanchor:
                // (Re)anchor the step observer at the active tank's `startedAt`
                // so `lifetimeSteps` counts steps since this tank, not the prior
                // window. Fires for a user-created tank (`.tankStarted`) and for
                // a tank restored from CloudKit after launch. No-op without
                // functional access OR without a tank: a tankless observer
                // anchors at `.distantPast` and pulls the whole device-lifetime
                // step total into `lifetimeSteps`.
                guard state.hasFunctionalAccess, state.currentTank != nil else { return .none }
                state.isObserving = true
                return observeEffect(since: state.observationStartDate)

            case .authorizationResult(let granted):
                let changed = state.hasFunctionalAccess != granted
                state.hasFunctionalAccess = granted
                guard granted else {
                    return changed
                        ? .send(.delegate(.healthAccessChanged(false)))
                        : .none
                }
                // Only observe once a tank exists — its `startedAt` is the
                // observer's anchor. Arming while tankless queries from
                // `.distantPast` and pulls the whole device-lifetime step total
                // into `lifetimeSteps`. The tank arriving later (user creates
                // one, or CloudKit restore seats one) drives `.reanchor`, which
                // arms the observer at the right anchor then.
                guard state.currentTank != nil, !state.isObserving else {
                    return changed
                        ? .send(.delegate(.healthAccessChanged(true)))
                        : .none
                }
                state.isObserving = true
                let accessDelegate: Effect<Action> = changed
                    ? .send(.delegate(.healthAccessChanged(true)))
                    : .none
                return .merge(accessDelegate, observeEffect(since: state.observationStartDate))

            case .stepObservationStarted:
                return .none

            case .stepCountReceived(let count):
                let previous = state.lifetimeSteps
                state.$lifetimeSteps.withLock { $0 = count }
                WidgetCenter.shared.reloadAllTimelines()
                return previous == count
                    ? .none
                    : .send(.delegate(.stepsUpdated(count)))

            case .observationFinished:
                state.isObserving = false
                return .none

            case .waterLogged(let entry):
                guard state.hasFunctionalAccess else { return .none }
                return .run { [healthKitService] send in
                    do {
                        try await healthKitService.writeWater(on: entry.loggedAt)
                    } catch {
                        await send(.waterWriteFailed)
                    }
                }

            case .waterWriteFailed:
                // Soft failure — HealthKit write isn't load-bearing for the
                // app's own state (the user's hydration log lives in the
                // HydrationRepository); we just don't mirror to Apple Health.
                // Logging hook lands once `LoggerService` is wired.
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { _, action in
            switch action {
            case let .delegate(.healthAccessChanged(granted)):
                return [.track(.init(
                    id: .healthSyncAuthorizationChanged,
                    properties: [.granted: .bool(granted)]
                ))]

            case .stepObservationStarted:
                return [.track(.init(id: .healthSyncObservationStarted))]

            case .waterWriteFailed:
                return [.track(.init(id: .healthSyncWaterWriteFailed))]

            default:
                return []
            }
        }
    }
}

extension HealthSyncFeature.State {

    /// Anchor for the step-observer query: the active tank's `startedAt`, so
    /// `lifetimeSteps` counts steps walked *since this tank began*. The anchor
    /// is fixed for the tank's life (re-anchored on `.reanchor` when a new tank
    /// starts), which keeps the bar valid across day boundaries — the old
    /// `startOfDay` anchor reset it every midnight. Falls back to `.distantPast`
    /// only before the first tank exists, when the value is unused.
    fileprivate var observationStartDate: Date {
        currentTank?.startedAt ?? .distantPast
    }
}
