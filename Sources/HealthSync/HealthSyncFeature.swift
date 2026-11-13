import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing

/// Background coordinator. No UI surface — mounted by the parent (eventually
/// AppRoot) and runs invisibly for the lifetime of the app.
///
/// Owns two responsibilities:
///  1. Probe HealthKit access on every launch and arm the step observer.
///     The permission *request* lives in onboarding (shown before the app is
///     reachable), so `.start` never presents the sheet — it reads the current
///     steps-read status and picks up changes the user made in the Health
///     app. `.refreshAccess` runs the same probe on every return to
///     the foreground, which is the only way a grant made in the Health app
///     reaches a process that is already running. A probe that finds Health's
///     store locked answers nothing, so it changes nothing and is asked again
///     when the device is unlocked.
///  2. Subscribe to `HKObserverQuery` step updates → write the latest
///     cumulative count into `@Shared(.appStorage) currentLifetimeSteps` →
///     reload widget timelines so the home-screen widget reflects the walk.
///
/// Nothing is ever written to Health: the request is steps read alone.
@Reducer
public struct HealthSyncFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        @Shared public var lifetimeSteps: Int
        /// The active tank, read only to anchor the step observer at its
        /// `startedAt` so `lifetimeSteps` counts steps since this tank began.
        @Shared public var currentTank: Tank?

        /// Whether Pixfin can READ steps from Health, probed via
        /// `stepsReadAccess()` - Apple hides read-auth status for read-only
        /// types, so a successful read is the only positive signal. Gates the
        /// step observer. The last *known* answer: a probe that found the store
        /// locked leaves it where it was.
        public var canReadSteps: Bool
        public var isObserving: Bool
        /// Whether a KNOWN steps answer has landed at least once this process.
        /// Distinguishes "not probed yet" from "probed, and the answer is false",
        /// which `canReadSteps` alone cannot - they are both `false`. Without it
        /// the access delegate can only fire on a change, and so never fires for
        /// a user who has had no access since launch. A probe that found Health's
        /// store locked does not count: it answered nothing, so the first real
        /// answer still has to be reported as one.
        public var hasResolvedAccess: Bool

        public init(
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            canReadSteps: Bool = false,
            isObserving: Bool = false,
            hasResolvedAccess: Bool = false
        ) {
            self._lifetimeSteps = lifetimeSteps
            self._currentTank = currentTank
            self.canReadSteps = canReadSteps
            self.isObserving = isObserving
            self.hasResolvedAccess = hasResolvedAccess
        }
    }

    public enum Action: Sendable {
        case start
        /// Re-probe access without the rest of a launch. Sent by the parent on
        /// every return to the foreground: a user who grants Steps in the Health
        /// app comes straight back to the app, and nothing else re-reads the
        /// answer until the next process launch - so without this the tank's
        /// connect prompt stays up, the step observer stays unarmed, and the tank
        /// stays unfinishable until the app is killed. Also sent when the
        /// onboarding replay closes: its Connect button can put Apple's sheet up
        /// over the app, and a grant made there involves no return at all. Same
        /// body as `.start`; the result path dedupes the delegate and guards the
        /// observer, so it is safe to send as often as the scene activates.
        case refreshAccess
        /// Protected data became available - the device was unlocked - while a
        /// probe that found Health's store locked was waiting for it. Same body
        /// as `.refreshAccess`. Only ever sent by the wait such a probe starts,
        /// which ends on the first unlock or on any probe that gets a real
        /// answer, so an unlock re-probes only while the answer is actually open.
        case protectedDataBecameAvailable
        /// Read the step count once, now, rather than waiting for the observer to
        /// fire. Sent by the parent on every return to the foreground.
        ///
        /// `HKObserverQuery` reports when HealthKit *writes a batch of samples*, which
        /// is minutes apart at best and, for a backgrounded app, capped at hourly by
        /// `enableBackgroundDelivery`. Nothing re-read the count on a return, so the
        /// walk a user had just finished did not reach the bar until the observer
        /// happened to fire - they opened the app to the number it showed an hour ago.
        /// The probe that runs beside this asks about *access* and throws its count
        /// away, so it was never going to cover it.
        case refreshSteps
        case reanchor
        case authorizationResult(stepsAccess: StepsReadAccess)
        case stepObservationStarted
        case stepCountReceived(Int)
        case observationFinished
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case stepsUpdated(Int)
        case healthAccessChanged(Bool)
    }

    @Dependency(\.healthKitService) var healthKitService
    @Dependency(\.protectedDataService) var protectedDataService

    private enum CancelID { case observation, protectedData }

    /// Waits for the device's next unlock and asks again.
    ///
    /// Started only by a probe that found Health's store locked, and cancelled by any probe that
    /// gets a real answer, so it runs only while the last probe answered nothing. One wait at a
    /// time: a second locked probe replaces the first rather than stacking another listener.
    private func awaitUnlockEffect() -> Effect<Action> {
        .run { [protectedDataService] send in
            for await _ in protectedDataService.becameAvailable() {
                await send(.protectedDataBecameAvailable)
                return
            }
        }
        .cancellable(id: CancelID.protectedData, cancelInFlight: true)
    }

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

            case .start, .refreshAccess, .protectedDataBecameAvailable:
                // Probe Health access on every launch (and again on every return to
                // the foreground, and when the onboarding replay closes), then arm the
                // step observer.
                // The permission *request* is NOT made here - onboarding presents
                // the Health sheet before the app is reachable, so access is normally
                // decided by the time this runs. (Not always: the tour is a pager, and
                // a swipe past the Health page leaves it unasked. The replay in
                // Settings is where that gets asked, which is why its close re-runs
                // this.) Steps-read is resolved via a probe read, because Apple hides
                // read-auth status. A user who declined re-enables in the Health app
                // (surfaced via Settings → Apple Health), not a launch re-prompt.
                //
                // `.refreshAccess` is what turns a grant made during that trip into
                // a live change: the process is still running, so no launch will
                // re-read it, and the result path below dedupes the delegate and
                // guards the observer, so re-running this is free.
                //
                // Three-valued rather than a Bool, because a launch can happen on a
                // locked device - a message from the watch relaunches the app in a
                // pocket - and a read made then cannot open Health's store at all.
                return .run { [healthKitService] send in
                    let stepsAccess = await healthKitService.stepsReadAccess()
                    await send(.authorizationResult(stepsAccess: stepsAccess))
                }

            case .refreshSteps:
                // Nothing to read against without access, and nothing to anchor at
                // without a tank - `observationStartDate` falls back to `.distantPast`,
                // which would pull the whole device-lifetime total into the slice.
                guard state.canReadSteps, state.currentTank != nil else { return .none }
                let since = state.observationStartDate
                return .run { [healthKitService] send in
                    // A failed read - a locked store, a permission since revoked -
                    // leaves the count where it was. The observer is still armed and
                    // the next return asks again.
                    guard let count = try? await healthKitService.cumulativeSteps(since: since)
                    else { return }
                    await send(.stepCountReceived(count))
                }

            case .reanchor:
                // (Re)anchor the step observer at the active tank's `startedAt`
                // so `lifetimeSteps` counts steps since this tank, not the prior
                // window. Fires for a user-created tank (`.tankStarted`) and for
                // a tank restored from CloudKit after launch. No-op without
                // steps-read access OR without a tank: a tankless observer
                // anchors at `.distantPast` and pulls the whole device-lifetime
                // step total into `lifetimeSteps`.
                guard state.canReadSteps, state.currentTank != nil else { return .none }
                state.isObserving = true
                return observeEffect(since: state.observationStartDate)

            case let .authorizationResult(stepsAccess):
                let canReadSteps: Bool
                switch stepsAccess {
                case .readable:
                    canReadSteps = true
                case .notReadable:
                    canReadSteps = false
                case .unknown:
                    // Health's store was locked, so this probe answered nothing, and
                    // nothing may be done on the strength of it. It used to read as a
                    // denial (see `StepsReadAccess`), which told the tank and Settings
                    // that access was off and left the observer unarmed for the rest
                    // of the process.
                    //
                    // So `canReadSteps` keeps the last known answer, the delegate and
                    // its analytics stay silent, `hasResolvedAccess` stays unset - the
                    // first real answer is still a first resolve and is reported as
                    // one - and the observer is not armed. The question is asked again
                    // when the device is unlocked, and on the first activation of a
                    // process that launched in the background (sent by `AppFeature`).
                    return awaitUnlockEffect()
                }

                // Emit on the FIRST resolve as well as on a change, and that is
                // the whole point rather than a detail. `canReadSteps` starts
                // false, so a change-only rule stays silent for exactly the users
                // who have no step access - their launch resolves false to false
                // - and the surfaces that need telling would only ever hear from
                // the users who are fine. A tank cannot complete without steps,
                // so "still no access" is the message, not the absence of one.
                let shouldEmit = !state.hasResolvedAccess || state.canReadSteps != canReadSteps
                state.hasResolvedAccess = true
                state.canReadSteps = canReadSteps

                // A real answer closes the question, so an unlock no longer needs to
                // ask it. A no-op when no locked probe is waiting.
                let stopAwaitingUnlock: Effect<Action> = .cancel(id: CancelID.protectedData)

                // Tracks steps-read access - the load-bearing permission for the
                // core loop. The tank shows a connect prompt from it and Settings
                // refreshes its status line; deduped so a launch that changes
                // nothing stays quiet.
                let accessDelegate: Effect<Action> = shouldEmit
                    ? .send(.delegate(.healthAccessChanged(canReadSteps)))
                    : .none

                // Arm the step observer only with steps-read access AND an active
                // tank — its `startedAt` is the anchor; arming tankless queries
                // from `.distantPast` and pulls the whole device-lifetime step
                // total into `lifetimeSteps`. The tank arriving later
                // (user-created or CloudKit restore) drives `.reanchor`, which
                // arms at the right anchor.
                guard canReadSteps, state.currentTank != nil, !state.isObserving else {
                    return .merge(stopAwaitingUnlock, accessDelegate)
                }
                state.isObserving = true
                return .merge(
                    stopAwaitingUnlock,
                    accessDelegate,
                    observeEffect(since: state.observationStartDate)
                )

            case .stepObservationStarted:
                return .none

            case .stepCountReceived(let count):
                let previous = state.lifetimeSteps
                // No widget reload here: the count lands in a slice `WatchSyncFeature`
                // observes, which writes the widget's snapshot and then reloads it. A
                // reload from here ran before that write, so it only ever drew the old
                // count, and in the background it spent the widget's reload budget.
                state.$lifetimeSteps.withLock { $0 = count }
                return previous == count
                    ? .none
                    : .send(.delegate(.stepsUpdated(count)))

            case .observationFinished:
                state.isObserving = false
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
