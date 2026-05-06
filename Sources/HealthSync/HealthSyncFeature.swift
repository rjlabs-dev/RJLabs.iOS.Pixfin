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
///     via `writeWater(amountML:on:)`. The parent forwards the delegate
///     action; HealthSync never imports WaterLog.
@Reducer
public struct HealthSyncFeature {

    public init() {}

    /// Default per-water-log volume in millilitres — one standard reusable
    /// water bottle. Used when mirroring `delegate(.logged)` to HealthKit.
    /// Once HydrationEntry carries a per-log amount, this becomes the
    /// fallback for entries logged without an explicit volume.
    public static let defaultWaterLogVolumeML: Int = 500

    @ObservableState
    public struct State: Equatable {

        @Shared(.currentLifetimeSteps) public var lifetimeSteps: Int

        public var hasFunctionalAccess: Bool
        public var isObserving: Bool

        public init(
            hasFunctionalAccess: Bool = false,
            isObserving: Bool = false
        ) {
            self.hasFunctionalAccess = hasFunctionalAccess
            self.isObserving = isObserving
        }
    }

    public enum Action: Sendable {
        case start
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
    @Dependency(\.date.now) var now

    private enum CancelID { case observation }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                return .run { [healthKitService] send in
                    let granted = (try? await healthKitService.requestAuthorization()) ?? false
                    await send(.authorizationResult(granted))
                }

            case .authorizationResult(let granted):
                let changed = state.hasFunctionalAccess != granted
                state.hasFunctionalAccess = granted
                guard granted else {
                    return changed
                        ? .send(.delegate(.healthAccessChanged(false)))
                        : .none
                }
                guard !state.isObserving else {
                    return changed
                        ? .send(.delegate(.healthAccessChanged(true)))
                        : .none
                }
                state.isObserving = true
                let startDate = state.observationStartDate(now: now)
                let accessDelegate: Effect<Action> = changed
                    ? .send(.delegate(.healthAccessChanged(true)))
                    : .none
                let observe: Effect<Action> = .run { [healthKitService] send in
                    await send(.stepObservationStarted)
                    for await count in healthKitService.stepUpdates(since: startDate) {
                        await send(.stepCountReceived(count))
                    }
                    await send(.observationFinished)
                }
                .cancellable(id: CancelID.observation, cancelInFlight: true)
                return .merge(accessDelegate, observe)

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
                        try await healthKitService.writeWater(
                            amountML: HealthSyncFeature.defaultWaterLogVolumeML,
                            on: entry.loggedAt
                        )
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

    /// Date the step-observer query covers. Today's start when there's no
    /// active tank yet; the active tank's `startedAt` once one exists. The
    /// caller passes in `now` so the reducer stays deterministic in tests.
    fileprivate func observationStartDate(now: Date) -> Date {
        Calendar.current.startOfDay(for: now)
    }
}
